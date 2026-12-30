"""BDD acceptance tests for routing-telemetry-p2 (AALRT_S03_1..AALRT_S03_2)."""

from __future__ import annotations

import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import unittest
from typing import Any, Dict, List, Mapping, Optional, Sequence
import uuid

WORKTREE_ROOT = Path(__file__).resolve().parent.parent
LOOP_CTL = WORKTREE_ROOT / "scripts" / "loop-ctl.sh"
E2E_SCRIPT = WORKTREE_ROOT / "tests" / "test_routing_telemetry_e2e.sh"
FIXTURE_DIR = WORKTREE_ROOT / "tests" / "fixtures" / "routing-telemetry"
DAILY_LOOP_DOC = WORKTREE_ROOT / "docs" / "daily-loop.md"
README_DOC = WORKTREE_ROOT / "README.md"
SCRATCH_ROOT = WORKTREE_ROOT / ".scratch"

METRIC_KEYS = (
    "event_count",
    "task_count",
    "triage_count",
    "breaker_event_count",
    "outcome_count",
    "l0_route_distribution",
    "adopted_route_distribution",
    "breaker_recommend_count",
    "downgrade_violations",
    "executed_abort_all_false",
)

FORBIDDEN_HOME_PREFIXES = ("/" + "Users/", "/" + "home/")

GIT_ENV_VARS = (
    "GIT_DIR",
    "GIT_WORK_TREE",
    "GIT_COMMON_DIR",
    "GIT_INDEX_FILE",
    "GIT_OBJECT_DIRECTORY",
    "GIT_ALTERNATE_OBJECT_DIRECTORIES",
    "GIT_CONFIG_PARAMETERS",
    "GIT_CONFIG_COUNT",
)

REVIEW_PACK_END = "<<<審查包結束>>>"
TELEMETRY_HEADING = "### 路由遙測"


def record_data_source(case_id: str, test_id: str, mode: str, detail: str) -> None:
    """Append a data-source usage record to $AC_RUN_DIR/data-sources.jsonl if set."""
    run_dir = os.environ.get("AC_RUN_DIR")
    if not run_dir:
        return
    row = {"case": case_id, "test": test_id, "mode": mode, "detail": detail}
    with (Path(run_dir) / "data-sources.jsonl").open(
        "a", encoding="utf-8", newline="\n"
    ) as fh:
        fh.write(json.dumps(row, ensure_ascii=False) + "\n")


class AalRoutingTelemetryP2BddTests(unittest.TestCase):
    """BDD acceptance tests for AALRT_S03 cross-repo parity and docs sync."""

    def setUp(self) -> None:
        self._scratch_existed = SCRATCH_ROOT.exists()
        self._work_dir = (
            SCRATCH_ROOT / f"rt_p2_{self._testMethodName}_{uuid.uuid4().hex[:8]}"
        )
        self._home_dir = self._work_dir / "home"
        self._home_dir.mkdir(parents=True, exist_ok=True)

    def tearDown(self) -> None:
        shutil.rmtree(self._work_dir, ignore_errors=True)
        if not self._scratch_existed and SCRATCH_ROOT.is_dir():
            try:
                if not any(SCRATCH_ROOT.iterdir()):
                    SCRATCH_ROOT.rmdir()
            except OSError:
                pass

    def _test_id(self) -> str:
        return (
            "test_routing_telemetry_p2_bdd.AalRoutingTelemetryP2BddTests::"
            f"{self._testMethodName}"
        )

    def _resolve_workflow_root(self) -> Path:
        candidates: List[Path] = []
        for env_key in ("LOOP_CTL_WORKFLOW_ROOT", "WORKFLOW_HOME"):
            val = os.environ.get(env_key, "").strip()
            if val:
                candidates.append(Path(val))
        candidates.append(WORKTREE_ROOT.parent / "workflow-rt")
        candidates.append(WORKTREE_ROOT.parent / "workflow")

        for cand in candidates:
            scripts_dir = cand / "teamwork-workflow" / "skill" / "scripts"
            if (
                (scripts_dir / "l0-routing-telemetry.py").is_file()
                and (scripts_dir / "init-run.sh").is_file()
                and (scripts_dir / "pre-audit.sh").is_file()
                and (scripts_dir / "l0-state-gate.py").is_file()
            ):
                return cand

        self.skipTest(
            "AC-MISSING: workflow repo with routing-telemetry scripts "
            "(set LOOP_CTL_WORKFLOW_ROOT)"
        )
        raise AssertionError("unreachable")

    def _isolated_env(
        self,
        extra_env: Optional[Mapping[str, str]] = None,
        *,
        disable_sibling_autodiscover: bool = True,
        isolate_home: bool = True,
    ) -> Dict[str, str]:
        env = os.environ.copy()
        for key in (
            "LOOP_CTL_ROUTING_TELEMETRY",
            "LOOP_CTL_ROUTING_TELEMETRY_ROOT",
            "LOOP_CTL_WORKFLOW_ROOT",
            "WORKFLOW_CONFIG",
            "WORKFLOW_HOME",
            "AC_RUN_DIR",
            *GIT_ENV_VARS,
        ):
            env.pop(key, None)
        if isolate_home:
            env["HOME"] = str(self._home_dir)
        env["LC_ALL"] = "C"
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        if disable_sibling_autodiscover:
            env["LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER"] = "1"
        else:
            env.pop("LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER", None)
        if extra_env:
            env.update(extra_env)
        return env

    def _run_cmd(
        self,
        cmd: Sequence[str],
        *,
        cwd: Optional[Path] = None,
        env: Optional[Mapping[str, str]] = None,
    ) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            list(cmd),
            cwd=str(cwd or WORKTREE_ROOT),
            env=dict(env) if env is not None else self._isolated_env(),
            capture_output=True,
            text=True,
            encoding="utf-8",
            check=False,
        )

    def _assert_no_host_path_leak(self, text: str, label: str) -> None:
        for prefix in FORBIDDEN_HOME_PREFIXES:
            self.assertNotIn(prefix, text, f"{label}: leaked host prefix {prefix}")

    def _assert_all_metrics_null(
        self, payload: Mapping[str, Any], label: str
    ) -> None:
        for key in METRIC_KEYS:
            self.assertIn(key, payload, f"{label}: missing key {key}")
            self.assertIsNone(
                payload[key],
                f"{label}: expected {key} to be None (null), got {payload[key]!r}",
            )

    def _init_synthetic_repo(self, repo_dir: Path) -> Path:
        repo_dir.mkdir(parents=True, exist_ok=True)
        (repo_dir / "README.md").write_text("# Synthetic E2E Repo\n", encoding="utf-8")
        git_env = self._isolated_env()
        git_env["GIT_CONFIG_NOSYSTEM"] = "1"
        git_env["GIT_CONFIG_GLOBAL"] = "/dev/null"
        for git_args in (
            ["init"],
            ["add", "README.md"],
            [
                "-c",
                "user.name=Test",
                "-c",
                "user.email=test@example.local",
                "commit",
                "-m",
                "init",
            ],
        ):
            proc = self._run_cmd(["git", "-C", str(repo_dir), *git_args], cwd=repo_dir, env=git_env)
            self.assertEqual(
                proc.returncode,
                0,
                f"git {' '.join(git_args)} failed: {proc.stderr}",
            )
        return repo_dir

    def _extract_telemetry_section(self, pack_text: str, label: str) -> str:
        self.assertIn(
            REVIEW_PACK_END,
            pack_text,
            f"[{label}] review-pack missing {REVIEW_PACK_END!r}",
        )
        self.assertIn(
            TELEMETRY_HEADING,
            pack_text,
            f"[{label}] review-pack missing {TELEMETRY_HEADING!r}",
        )
        h_idx = pack_text.index(TELEMETRY_HEADING)
        e_idx = pack_text.index(REVIEW_PACK_END)
        self.assertLess(h_idx, e_idx, f"[{label}] telemetry heading after end marker")
        section_lines: List[str] = []
        for idx, line in enumerate(pack_text[h_idx:e_idx].splitlines()):
            if idx > 0 and re.match(r"^#{2,3}\s+", line):
                break
            section_lines.append(line)
        return "\n".join(section_lines)

    def test_AALRT_S03_1_cross_repo_same_snapshot_and_invalid_parity(self) -> None:
        """AALRT_S03_1: cross-repo E2E script & 5-way same-snapshot/invalid parity."""
        wf_root = self._resolve_workflow_root()
        record_data_source(
            "AALRT_S03_1",
            self._test_id(),
            "sandbox",
            "sibling workflow repo real scripts (init-run.sh, pre-audit.sh, l0-state-gate.py) + loop-ctl.sh + test_routing_telemetry_e2e.sh under .scratch",
        )

        # 1. Verify and run tests/test_routing_telemetry_e2e.sh --workflow-root <wf_root>
        # AC-ASSERT: AALRT_S03_1 跨倉 E2E 腳本存在、回傳 exit 0 且輸出無本機路徑洩漏
        self.assertTrue(
            E2E_SCRIPT.is_file(),
            f"missing cross-repo E2E script: {E2E_SCRIPT.relative_to(WORKTREE_ROOT)}",
        )
        e2e_proc = self._run_cmd(
            ["/bin/bash", str(E2E_SCRIPT), "--workflow-root", str(wf_root)],
            env=self._isolated_env(disable_sibling_autodiscover=False),
        )
        self.assertEqual(
            e2e_proc.returncode,
            0,
            f"test_routing_telemetry_e2e.sh failed (rc={e2e_proc.returncode}):\n"
            f"STDOUT:\n{e2e_proc.stdout}\nSTDERR:\n{e2e_proc.stderr}",
        )
        self._assert_no_host_path_leak(e2e_proc.stdout, "e2e_script.stdout")
        self._assert_no_host_path_leak(e2e_proc.stderr, "e2e_script.stderr")

        # 2. Direct cross-repo 5-way parity check on same snapshot in ./.scratch/
        wf_scripts = wf_root / "teamwork-workflow" / "skill" / "scripts"
        init_run_sh = wf_scripts / "init-run.sh"
        pre_audit_sh = wf_scripts / "pre-audit.sh"
        state_gate_py = wf_scripts / "l0-state-gate.py"

        synth_repo = self._init_synthetic_repo(self._work_dir / "synth-repo")
        milestones_path = self._work_dir / "milestones.md"
        milestones_path.write_text(
            "# Synthetic Milestones\n\n"
            "### M1: Synthetic\n"
            "- **目標**：Cross-repo telemetry parity verification\n"
            "- **允許修改檔案**：`README.md`\n",
            encoding="utf-8",
        )
        low_json = self._work_dir / "triage-low.json"
        low_json.write_text(
            json.dumps(
                {
                    "changed_files": 1,
                    "cross_module_edges": 0,
                    "similar_failure_count": 0,
                    "spec_ambiguity": 0.1,
                    "coverage_gap": 0.1,
                    "risk_tags": [],
                }
            )
            + "\n",
            encoding="utf-8",
        )
        tripped_json = self._work_dir / "breaker-tripped.json"
        tripped_json.write_text(
            json.dumps(
                {
                    "state": "closed",
                    "consecutive_failures": 3,
                    "outcome": "failure",
                }
            )
            + "\n",
            encoding="utf-8",
        )

        run_dir = self._work_dir / "e2e-run"
        task_id = "aal-e2e-task1"
        telemetry_file = run_dir / "routing-telemetry.jsonl"
        review_pack = run_dir / "review-pack.md"
        hud_html = run_dir / "hud.html"

        init_proc = self._run_cmd(
            [
                "/bin/bash",
                str(init_run_sh),
                "--triage-input",
                str(low_json),
                "--adopted-route",
                "standard",
                str(run_dir),
                task_id,
                str(synth_repo),
            ],
            cwd=wf_root,
        )
        self.assertEqual(
            init_proc.returncode,
            0,
            f"init-run.sh failed: STDOUT={init_proc.stdout}\nSTDERR={init_proc.stderr}",
        )

        pre_proc = self._run_cmd(
            [
                "/bin/bash",
                str(pre_audit_sh),
                "--workdir",
                str(synth_repo),
                "--milestones",
                str(milestones_path),
                "--milestone",
                "M1",
                "--round",
                "1",
                "--verify-cmd",
                "true",
                "--output",
                str(review_pack),
                "--telemetry-file",
                str(telemetry_file),
                "--telemetry-allowed-root",
                str(run_dir),
                "--breaker-input",
                str(tripped_json),
                "--task-id",
                task_id,
                "--record-outcome",
                "escalated",
            ],
            cwd=wf_root,
        )
        self.assertEqual(
            pre_proc.returncode,
            0,
            f"pre-audit.sh failed: STDOUT={pre_proc.stdout}\nSTDERR={pre_proc.stderr}",
        )

        sum_proc = self._run_cmd(
            [
                sys.executable,
                "-B",
                str(state_gate_py),
                "telemetry",
                "summarize",
                "--json",
                "--allowed-root",
                str(run_dir),
                "--file",
                str(telemetry_file),
            ],
            cwd=wf_root,
        )
        self.assertEqual(
            sum_proc.returncode,
            0,
            f"l0-state-gate.py summarize failed: STDOUT={sum_proc.stdout}\nSTDERR={sum_proc.stderr}",
        )

        status_proc = self._run_cmd(
            [
                "/bin/bash",
                str(LOOP_CTL),
                "status",
                "--json",
                "--workflow-root",
                str(wf_root),
                "--routing-telemetry",
                str(telemetry_file),
                "--routing-telemetry-root",
                str(run_dir),
            ]
        )
        self.assertEqual(
            status_proc.returncode,
            0,
            f"loop-ctl status failed: STDOUT={status_proc.stdout}\nSTDERR={status_proc.stderr}",
        )
        self._assert_no_host_path_leak(status_proc.stdout, "loop-ctl status.stdout")

        dash_proc = self._run_cmd(
            [
                "/bin/bash",
                str(LOOP_CTL),
                "dashboard",
                "--out",
                str(hud_html),
                "--json",
                "--workflow-root",
                str(wf_root),
                "--routing-telemetry",
                str(telemetry_file),
                "--routing-telemetry-root",
                str(run_dir),
            ]
        )
        self.assertEqual(
            dash_proc.returncode,
            0,
            f"loop-ctl dashboard failed: STDOUT={dash_proc.stdout}\nSTDERR={dash_proc.stderr}",
        )
        self._assert_no_host_path_leak(dash_proc.stdout, "loop-ctl dashboard.stdout")
        self.assertTrue(hud_html.is_file(), "dashboard did not write hud.html")
        self._assert_no_host_path_leak(
            hud_html.read_text(encoding="utf-8"), "hud.html"
        )

        # AC-ASSERT: AALRT_S03_1 五處（JSONL、review-pack、workflow summarize、loop-ctl status、dashboard）同一快照逐欄一致
        # (a) JSONL raw events
        raw_lines = [
            ln for ln in telemetry_file.read_text(encoding="utf-8").splitlines() if ln.strip()
        ]
        self.assertEqual(len(raw_lines), 3, f"expected 3 JSONL lines, got {raw_lines!r}")
        events = [json.loads(ln) for ln in raw_lines]
        self.assertEqual(
            {ev.get("task_id") for ev in events},
            {task_id},
            f"unexpected task_ids in JSONL: {events!r}",
        )
        triage_evs = [ev for ev in events if ev.get("event_type") == "triage"]
        breaker_evs = [ev for ev in events if ev.get("event_type") == "breaker"]
        outcome_evs = [ev for ev in events if ev.get("event_type") == "outcome"]
        self.assertEqual(len(triage_evs), 1)
        self.assertEqual(len(breaker_evs), 1)
        self.assertEqual(len(outcome_evs), 1)
        self.assertEqual(triage_evs[0]["l0_route"], "fast")
        self.assertEqual(triage_evs[0]["adopted_route"], "standard")
        self.assertIs(breaker_evs[0]["should_trip"], True)
        self.assertNotEqual(breaker_evs[0]["recommended_action"], "continue")
        self.assertIs(breaker_evs[0]["executed_abort"], False)
        self.assertEqual(outcome_evs[0]["result"], "escalated")

        # (b) review-pack ### 路由遙測 section
        rp_section = self._extract_telemetry_section(
            review_pack.read_text(encoding="utf-8"), "e2e-review-pack"
        )
        for expected_line in (
            "- state: available",
            "- event_count: 3",
            "- task_count: 1",
            "- triage_count: 1",
            "- breaker_event_count: 1",
            "- outcome_count: 1",
            "- l0_route_distribution: fast=1, standard=0, mcts=0",
            "- adopted_route_distribution: fast=0, standard=1, mcts=0",
            "- breaker_recommend_count: 1",
            "- downgrade_violations: 0",
            "- executed_abort_all_false: true",
        ):
            self.assertIn(expected_line, rp_section, f"review-pack missing {expected_line!r}")

        # (c)-(e) workflow summarize, loop-ctl status, loop-ctl dashboard
        wf_sum = json.loads(sum_proc.stdout)
        status_rt = json.loads(status_proc.stdout)["routing_telemetry"]
        dash_rt = json.loads(dash_proc.stdout)["routing_telemetry"]

        expected_summary = {
            "state": "available",
            "event_count": 3,
            "task_count": 1,
            "triage_count": 1,
            "breaker_event_count": 1,
            "outcome_count": 1,
            "l0_route_distribution": {"fast": 1, "standard": 0, "mcts": 0},
            "adopted_route_distribution": {"fast": 0, "standard": 1, "mcts": 0},
            "breaker_recommend_count": 1,
            "downgrade_violations": 0,
            "executed_abort_all_false": True,
        }
        for source_name, obj in (
            ("workflow summarize", wf_sum),
            ("loop-ctl status", status_rt),
            ("loop-ctl dashboard", dash_rt),
        ):
            for key, expected_val in expected_summary.items():
                self.assertEqual(
                    obj.get(key),
                    expected_val,
                    f"{source_name}: mismatch for {key}: got {obj.get(key)!r}, expected {expected_val!r}",
                )

        # 3. Invalid fixture parity: corrupt.jsonl, downgrade.jsonl, abort_true.jsonl
        # AC-ASSERT: AALRT_S03_1 雙倉對違規夾具（corrupt、downgrade、abort_true）口徑完全對齊為 unknown + 全 null
        for fixture_name in ("corrupt.jsonl", "downgrade.jsonl", "abort_true.jsonl"):
            fixture_path = FIXTURE_DIR / fixture_name
            self.assertTrue(fixture_path.is_file(), f"missing fixture {fixture_name}")

            wf_inv = self._run_cmd(
                [
                    sys.executable,
                    "-B",
                    str(state_gate_py),
                    "telemetry",
                    "summarize",
                    "--json",
                    "--allowed-root",
                    str(FIXTURE_DIR),
                    "--file",
                    str(fixture_path),
                ],
                cwd=wf_root,
            )
            self.assertEqual(
                wf_inv.returncode,
                2,
                f"workflow summarize({fixture_name}) expected exit 2, got {wf_inv.returncode}; stderr={wf_inv.stderr}",
            )
            wf_inv_json = json.loads(wf_inv.stdout)
            self.assertEqual(wf_inv_json.get("state"), "unknown", fixture_name)
            self._assert_all_metrics_null(wf_inv_json, f"workflow/{fixture_name}")

            aal_inv = self._run_cmd(
                [
                    "/bin/bash",
                    str(LOOP_CTL),
                    "status",
                    "--json",
                    "--workflow-root",
                    str(wf_root),
                    "--routing-telemetry",
                    str(fixture_path),
                    "--routing-telemetry-root",
                    str(FIXTURE_DIR),
                ]
            )
            self.assertEqual(
                aal_inv.returncode,
                0,
                f"loop-ctl status({fixture_name}) expected exit 0, got {aal_inv.returncode}; stderr={aal_inv.stderr}",
            )
            self._assert_no_host_path_leak(aal_inv.stdout, f"loop-ctl/{fixture_name}")
            aal_inv_rt = json.loads(aal_inv.stdout)["routing_telemetry"]
            self.assertEqual(aal_inv_rt.get("state"), "unknown", fixture_name)
            self._assert_all_metrics_null(aal_inv_rt, f"loop-ctl/{fixture_name}")

    def test_AALRT_S03_2_docs_updated_and_contract_wave1_pass(self) -> None:
        """AALRT_S03_2: daily-loop.md & README.md updated and contract/wave1 suites pass."""
        record_data_source(
            "AALRT_S03_2",
            self._test_id(),
            "fake",
            "static doc contract assertions on docs/daily-loop.md and README.md plus contract/wave1 shell suites",
        )

        # 1. Verify docs/daily-loop.md and README.md document flags, env vars, and 4-state semantics
        required_tokens = (
            "--routing-telemetry",
            "--routing-telemetry-root",
            "LOOP_CTL_ROUTING_TELEMETRY",
            "LOOP_CTL_ROUTING_TELEMETRY_ROOT",
            "available",
            "unavailable",
            "unknown",
            "standalone",
            "null",
        )
        # AC-ASSERT: AALRT_S03_2 daily-loop.md 與 README.md 皆載明遙測旗標、環境變數與四態 null 語意
        for doc_path in (DAILY_LOOP_DOC, README_DOC):
            self.assertTrue(doc_path.is_file(), f"missing doc file: {doc_path.name}")
            doc_text = doc_path.read_text(encoding="utf-8")
            for token in required_tokens:
                self.assertTrue(
                    token in doc_text,
                    f"{doc_path.relative_to(WORKTREE_ROOT)} missing required token {token!r}",
                )
            self.assertIsNotNone(
                re.search(r"(?:null[^\n]{0,60}0|0[^\n]{0,60}null)", doc_text),
                f"{doc_path.relative_to(WORKTREE_ROOT)} must clarify non-available uses null rather than 0",
            )

        # 2. Run test_docs_architecture_contract.sh and test_wave1_integration.sh
        # AC-ASSERT: AALRT_S03_2 test_docs_architecture_contract.sh 與 test_wave1_integration.sh 全數 exit 0
        suite_env = self._isolated_env(
            disable_sibling_autodiscover=False,
            isolate_home=False,
        )
        for rel_script in (
            "tests/test_docs_architecture_contract.sh",
            "tests/test_wave1_integration.sh",
        ):
            proc = self._run_cmd(
                ["/bin/bash", str(WORKTREE_ROOT / rel_script)],
                env=suite_env,
            )
            self.assertEqual(
                proc.returncode,
                0,
                f"{rel_script} failed (rc={proc.returncode}):\n"
                f"STDOUT:\n{proc.stdout[-1500:]}\nSTDERR:\n{proc.stderr[-1500:]}",
            )
