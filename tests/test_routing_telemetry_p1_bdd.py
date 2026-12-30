"""BDD acceptance tests for routing-telemetry-p1 (AALRT_S01_1..AALRT_S02_2)."""

from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import unittest
from typing import Any, Dict, List, Mapping, Optional, Sequence
import uuid

WORKTREE_ROOT = Path(__file__).resolve().parent.parent
LOOP_CTL = WORKTREE_ROOT / "scripts" / "loop-ctl.sh"
FIXTURE_DIR = WORKTREE_ROOT / "tests" / "fixtures" / "routing-telemetry"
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

EXPECTED_SUBSYSTEMS = (
    "workflow",
    "rag-harness",
    "agent-context",
    "kev-harness",
    "mcts-dual-system",
)

FORBIDDEN_HOME_PREFIXES = ("/" + "Users/", "/" + "home/")
FORBIDDEN_HTTP_SCHEMES = ("http" + "://", "https" + "://")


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


class AalRoutingTelemetryP1BddTests(unittest.TestCase):
    """BDD acceptance tests for AALRT_S01 and AALRT_S02."""

    def setUp(self) -> None:
        self._work_dir = SCRATCH_ROOT / f"rt_p1_{self._testMethodName}_{uuid.uuid4().hex[:8]}"
        self._home_dir = self._work_dir / "home"
        self._home_dir.mkdir(parents=True, exist_ok=True)

    def tearDown(self) -> None:
        shutil.rmtree(self._work_dir, ignore_errors=True)
        try:
            SCRATCH_ROOT.rmdir()
        except OSError:
            pass

    def _test_id(self) -> str:
        return (
            "test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::"
            f"{self._testMethodName}"
        )

    def _isolated_env(
        self, extra_env: Optional[Mapping[str, str]] = None
    ) -> Dict[str, str]:
        env = os.environ.copy()
        for key in (
            "LOOP_CTL_ROUTING_TELEMETRY",
            "LOOP_CTL_ROUTING_TELEMETRY_ROOT",
            "WORKFLOW_CONFIG",
            "WORKFLOW_HOME",
            "AC_RUN_DIR",
        ):
            env.pop(key, None)
        env["HOME"] = str(self._home_dir)
        env["LC_ALL"] = "C"
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        env["LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER"] = "1"
        if extra_env:
            env.update(extra_env)
        return env

    def _run_loop_ctl(
        self,
        args: Sequence[str],
        extra_env: Optional[Mapping[str, str]] = None,
    ) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            ["/bin/bash", str(LOOP_CTL), *args],
            cwd=str(WORKTREE_ROOT),
            env=self._isolated_env(extra_env),
            capture_output=True,
            text=True,
            check=False,
        )

    def _assert_no_host_path_leak(self, text: str, label: str) -> None:
        for prefix in FORBIDDEN_HOME_PREFIXES:
            self.assertNotIn(prefix, text, f"{label}: leaked host prefix {prefix}")

    def _assert_all_metrics_null(
        self, rt: Mapping[str, Any], label: str
    ) -> None:
        for key in METRIC_KEYS:
            self.assertIn(key, rt, f"{label}: missing key {key}")
            self.assertIsNone(
                rt[key],
                f"{label}: expected {key} to be None (null), got {rt[key]!r}",
            )

    def test_AALRT_S01_1_loop_ctl_valid_and_empty_routing_telemetry(self) -> None:
        """AALRT_S01_1: read valid_multi.jsonl and empty.jsonl via CLI flags & env vars."""
        record_data_source(
            "AALRT_S01_1",
            self._test_id(),
            "fake",
            "static JSONL fixtures in tests/fixtures/routing-telemetry via loop-ctl.sh",
        )

        valid_file = str(FIXTURE_DIR / "valid_multi.jsonl")
        empty_file = str(FIXTURE_DIR / "empty.jsonl")
        root_dir = str(FIXTURE_DIR)

        invocations = [
            (
                "cli_valid",
                [
                    "--routing-telemetry",
                    valid_file,
                    "--routing-telemetry-root",
                    root_dir,
                ],
                None,
                "valid",
            ),
            (
                "env_valid",
                [],
                {
                    "LOOP_CTL_ROUTING_TELEMETRY": valid_file,
                    "LOOP_CTL_ROUTING_TELEMETRY_ROOT": root_dir,
                },
                "valid",
            ),
            (
                "cli_empty",
                [
                    "--routing-telemetry",
                    empty_file,
                    "--routing-telemetry-root",
                    root_dir,
                ],
                None,
                "empty",
            ),
            (
                "env_empty",
                [],
                {
                    "LOOP_CTL_ROUTING_TELEMETRY": empty_file,
                    "LOOP_CTL_ROUTING_TELEMETRY_ROOT": root_dir,
                },
                "empty",
            ),
        ]

        for label, extra_flags, extra_env, kind in invocations:
            for subcmd_idx, subcmd in enumerate(("status", "dashboard")):
                html_out = self._work_dir / f"{label}_{subcmd}.html"
                cmd_args: List[str] = [subcmd]
                if subcmd == "dashboard":
                    cmd_args.extend(["--out", str(html_out)])
                cmd_args.append("--json")
                cmd_args.extend(extra_flags)

                proc = self._run_loop_ctl(cmd_args, extra_env=extra_env)
                self.assertEqual(
                    proc.returncode,
                    0,
                    f"{label}/{subcmd}: stderr={proc.stderr}",
                )
                # AC-ASSERT: AALRT_S01_1 stdout 與 JSON 不得洩漏本機家目錄路徑
                self._assert_no_host_path_leak(proc.stdout, f"{label}/{subcmd}")

                payload = json.loads(proc.stdout)
                # AC-ASSERT: AALRT_S01_1 routing_telemetry 頂層結構與 available 四態精確彙整
                self.assertIn("routing_telemetry", payload, f"{label}/{subcmd}: missing routing_telemetry")
                rt = payload["routing_telemetry"]
                self.assertEqual(rt["state"], "available", f"{label}/{subcmd}: state mismatch")
                self.assertIsNone(rt["reason"], f"{label}/{subcmd}: unexpected reason")

                if kind == "valid":
                    self.assertEqual(rt["event_count"], 4, f"{label}/{subcmd}")
                    self.assertEqual(rt["task_count"], 2, f"{label}/{subcmd}")
                    self.assertEqual(rt["triage_count"], 2, f"{label}/{subcmd}")
                    self.assertEqual(rt["breaker_event_count"], 1, f"{label}/{subcmd}")
                    self.assertEqual(rt["outcome_count"], 1, f"{label}/{subcmd}")
                    self.assertEqual(
                        rt["l0_route_distribution"],
                        {"fast": 1, "standard": 1, "mcts": 0},
                        f"{label}/{subcmd}",
                    )
                    self.assertEqual(
                        rt["adopted_route_distribution"],
                        {"fast": 1, "standard": 0, "mcts": 1},
                        f"{label}/{subcmd}",
                    )
                    self.assertEqual(rt["breaker_recommend_count"], 1, f"{label}/{subcmd}")
                    self.assertEqual(rt["downgrade_violations"], 0, f"{label}/{subcmd}")
                    self.assertIs(rt["executed_abort_all_false"], True, f"{label}/{subcmd}")
                else:
                    self.assertEqual(rt["event_count"], 0, f"{label}/{subcmd}")
                    self.assertEqual(rt["task_count"], 0, f"{label}/{subcmd}")
                    self.assertEqual(rt["triage_count"], 0, f"{label}/{subcmd}")
                    self.assertEqual(rt["breaker_event_count"], 0, f"{label}/{subcmd}")
                    self.assertEqual(rt["outcome_count"], 0, f"{label}/{subcmd}")
                    self.assertEqual(
                        rt["l0_route_distribution"],
                        {"fast": 0, "standard": 0, "mcts": 0},
                        f"{label}/{subcmd}",
                    )
                    self.assertEqual(
                        rt["adopted_route_distribution"],
                        {"fast": 0, "standard": 0, "mcts": 0},
                        f"{label}/{subcmd}",
                    )
                    self.assertEqual(rt["breaker_recommend_count"], 0, f"{label}/{subcmd}")
                    self.assertEqual(rt["downgrade_violations"], 0, f"{label}/{subcmd}")
                    self.assertIs(rt["executed_abort_all_false"], True, f"{label}/{subcmd}")

                if subcmd_idx == 1:
                    self.assertTrue(html_out.is_file(), f"{label}/{subcmd}: missing html_out")

    def test_AALRT_S01_2_loop_ctl_four_states_null_and_fail_safe(self) -> None:
        """AALRT_S01_2: unavailable, unknown (corrupt/oversize/violations/symlink/escape), standalone."""
        record_data_source(
            "AALRT_S01_2",
            self._test_id(),
            "fake",
            "isolated invalid/oversize/symlink/escape fixtures in .scratch via loop-ctl.sh",
        )

        # (1) Unavailable: unconfigured and missing file
        missing_file = self._work_dir / "missing.jsonl"
        unavailable_cases = [
            ("unconfigured", ["status", "--json"], None),
            (
                "missing_file",
                [
                    "status",
                    "--json",
                    "--routing-telemetry",
                    str(missing_file),
                    "--routing-telemetry-root",
                    str(self._work_dir),
                ],
                None,
            ),
        ]
        for label, args, extra_env in unavailable_cases:
            proc = self._run_loop_ctl(args, extra_env=extra_env)
            self.assertEqual(proc.returncode, 0, f"{label}: stderr={proc.stderr}")
            self._assert_no_host_path_leak(proc.stdout, label)
            payload = json.loads(proc.stdout)
            # AC-ASSERT: AALRT_S01_2 未配置或缺檔應回傳 unavailable 且數值全為 null
            self.assertIn("routing_telemetry", payload, f"{label}: missing routing_telemetry")
            rt = payload["routing_telemetry"]
            self.assertEqual(rt["state"], "unavailable", f"{label}: state mismatch")
            self._assert_all_metrics_null(rt, label)

        # (2) Unknown: corrupt, >1 MiB, forbidden_key, downgrade, abort_true, symlink, path escape
        oversize_file = self._work_dir / "oversize.jsonl"
        sample_line = (
            '{"schema":"routing-telemetry/1","event_type":"outcome",'
            '"task_id":"task-big","ts":"2026-12-30T12:00:00Z","result":"passed"}\n'
        )
        repeat_count = (1024 * 1024) // len(sample_line) + 10
        oversize_file.write_text(sample_line * repeat_count, encoding="utf-8")

        symlink_file = self._work_dir / "symlink_telemetry.jsonl"
        symlink_file.symlink_to(FIXTURE_DIR / "valid_multi.jsonl")

        escape_root = self._work_dir / "confined_root"
        escape_root.mkdir(parents=True, exist_ok=True)

        unknown_cases = [
            ("corrupt", FIXTURE_DIR / "corrupt.jsonl", FIXTURE_DIR),
            ("oversize", oversize_file, self._work_dir),
            ("forbidden_key", FIXTURE_DIR / "forbidden_key.jsonl", FIXTURE_DIR),
            ("downgrade", FIXTURE_DIR / "downgrade.jsonl", FIXTURE_DIR),
            ("abort_true", FIXTURE_DIR / "abort_true.jsonl", FIXTURE_DIR),
            ("symlink", symlink_file, self._work_dir),
            ("root_escape", FIXTURE_DIR / "valid_multi.jsonl", escape_root),
        ]
        for label, target_file, root_dir in unknown_cases:
            proc = self._run_loop_ctl(
                [
                    "status",
                    "--json",
                    "--routing-telemetry",
                    str(target_file),
                    "--routing-telemetry-root",
                    str(root_dir),
                ]
            )
            self.assertEqual(proc.returncode, 0, f"{label}: stderr={proc.stderr}")
            self._assert_no_host_path_leak(proc.stdout, label)
            payload = json.loads(proc.stdout)
            # AC-ASSERT: AALRT_S01_2 異常與越界輸入應降級為 unknown、數值全 null 且不阻擋其他子系統
            self.assertIn("routing_telemetry", payload, f"{label}: missing routing_telemetry")
            rt = payload["routing_telemetry"]
            self.assertEqual(rt["state"], "unknown", f"{label}: state mismatch")
            self.assertIsInstance(rt.get("reason"), str, f"{label}: reason not str")
            self.assertTrue(len(rt["reason"]) > 0, f"{label}: empty reason")
            self._assert_no_host_path_leak(rt["reason"], f"{label}.reason")
            if label == "downgrade":
                self.assertEqual(rt["reason"], "illegal_downgrade", label)
            elif label == "abort_true":
                self.assertEqual(rt["reason"], "executed_abort_violation", label)
            self._assert_all_metrics_null(rt, label)
            for sub_name in EXPECTED_SUBSYSTEMS:
                self.assertIn(sub_name, payload["subsystems"], f"{label}: missing subsystem {sub_name}")

        # (2b) Deeply nested JSON (3,000B and 8,000B) safe degradation on status & dashboard
        for depth_label, depth_pairs in (("deep_3000", 1500), ("deep_8000", 4000)):
            deep_file = self._work_dir / f"{depth_label}.jsonl"
            deep_file.write_text(("[" * depth_pairs) + ("]" * depth_pairs) + "\n", encoding="utf-8")
            for subcmd in ("status", "dashboard"):
                proc = self._run_loop_ctl(
                    [
                        subcmd,
                        "--json",
                        "--routing-telemetry",
                        str(deep_file),
                        "--routing-telemetry-root",
                        str(self._work_dir),
                    ]
                )
                self.assertEqual(proc.returncode, 0, f"{depth_label}/{subcmd}: stderr={proc.stderr}")
                self._assert_no_host_path_leak(proc.stdout, f"{depth_label}/{subcmd}")
                payload = json.loads(proc.stdout)
                rt = payload["routing_telemetry"]
                self.assertEqual(rt["state"], "unknown", f"{depth_label}/{subcmd}")
                self._assert_all_metrics_null(rt, f"{depth_label}/{subcmd}")
                for sub_name in EXPECTED_SUBSYSTEMS:
                    self.assertIn(sub_name, payload["subsystems"], f"{depth_label}/{subcmd}: {sub_name}")

        # (2c) Unified dir_fd O_NOFOLLOW: allowed_root ancestor/self symlinks & no-root mode
        b3_real_ancestor = self._work_dir / "b3_real_ancestor"
        b3_real_root = b3_real_ancestor / "allowed_root"
        b3_real_root.mkdir(parents=True, exist_ok=True)
        b3_real_file = b3_real_root / "rt.jsonl"
        shutil.copyfile(FIXTURE_DIR / "valid_multi.jsonl", b3_real_file)

        b3_link_ancestor = self._work_dir / "b3_link_ancestor"
        b3_link_ancestor.symlink_to(b3_real_ancestor)

        b3_link_root = self._work_dir / "b3_link_root"
        b3_link_root.symlink_to(b3_real_root)

        b3_no_root_leaf_link = b3_real_root / "leaf_link.jsonl"
        b3_no_root_leaf_link.symlink_to(b3_real_file)

        b3_reject_cases = [
            (
                "root_ancestor_symlink",
                [
                    "status",
                    "--json",
                    "--routing-telemetry",
                    str(b3_link_ancestor / "allowed_root" / "rt.jsonl"),
                    "--routing-telemetry-root",
                    str(b3_link_ancestor / "allowed_root"),
                ],
            ),
            (
                "root_self_symlink",
                [
                    "status",
                    "--json",
                    "--routing-telemetry",
                    str(b3_link_root / "rt.jsonl"),
                    "--routing-telemetry-root",
                    str(b3_link_root),
                ],
            ),
            (
                "no_root_parent_symlink",
                [
                    "status",
                    "--json",
                    "--routing-telemetry",
                    str(b3_link_root / "rt.jsonl"),
                ],
            ),
            (
                "no_root_leaf_symlink",
                [
                    "status",
                    "--json",
                    "--routing-telemetry",
                    str(b3_no_root_leaf_link),
                ],
            ),
        ]
        for label, args in b3_reject_cases:
            proc = self._run_loop_ctl(args)
            self.assertEqual(proc.returncode, 0, f"{label}: stderr={proc.stderr}")
            self._assert_no_host_path_leak(proc.stdout, label)
            payload = json.loads(proc.stdout)
            rt = payload["routing_telemetry"]
            self.assertEqual(rt["state"], "unknown", f"{label}: expected unknown")
            self.assertEqual(rt["reason"], "symlink_forbidden", f"{label}: expected symlink_forbidden")
            self._assert_all_metrics_null(rt, label)

        proc_no_root_ok = self._run_loop_ctl(
            ["status", "--json", "--routing-telemetry", str(b3_real_file)]
        )
        self.assertEqual(proc_no_root_ok.returncode, 0, f"no_root_valid: stderr={proc_no_root_ok.stderr}")
        self._assert_no_host_path_leak(proc_no_root_ok.stdout, "no_root_valid")
        payload_no_root_ok = json.loads(proc_no_root_ok.stdout)
        self.assertEqual(payload_no_root_ok["routing_telemetry"]["state"], "available", "no_root_valid")
        self.assertEqual(payload_no_root_ok["routing_telemetry"]["event_count"], 4, "no_root_valid")
        self.assertEqual(payload_no_root_ok["routing_telemetry"]["task_count"], 2, "no_root_valid")

        # (2d) Dual-repo closed enum whitelists & task_id contract sync
        contract_reject_rows = [
            (
                "free_text_risk_tag",
                '{"schema":"routing-telemetry/1","event_type":"triage","task_id":"task-tag","ts":"2026-12-30T12:00:00Z","features":{"changed_files_count":1,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.1,"coverage_gap":0.1,"matched_risk_tags":["請幫我整理這份文件"]},"score":0.1,"risk_level":"low","l0_route":"fast","adopted_route":"fast"}\n',
            ),
            (
                "unknown_reason_code",
                '{"schema":"routing-telemetry/1","event_type":"breaker","task_id":"task-rc","ts":"2026-12-30T12:00:00Z","state":"open","should_trip":true,"recommended_action":"abort_replan","executed_abort":false,"consecutive_failures":3,"reason_codes":["unknown_code"]}\n',
            ),
            (
                "task_id_dotdot",
                '{"schema":"routing-telemetry/1","event_type":"outcome","task_id":"..","ts":"2026-12-30T12:00:00Z","result":"passed"}\n',
            ),
            (
                "task_id_leading_dot",
                '{"schema":"routing-telemetry/1","event_type":"outcome","task_id":".a","ts":"2026-12-30T12:00:00Z","result":"passed"}\n',
            ),
            (
                "task_id_parent_slash",
                '{"schema":"routing-telemetry/1","event_type":"outcome","task_id":"../x","ts":"2026-12-30T12:00:00Z","result":"passed"}\n',
            ),
            (
                "task_id_inner_slash",
                '{"schema":"routing-telemetry/1","event_type":"outcome","task_id":"a/../b","ts":"2026-12-30T12:00:00Z","result":"passed"}\n',
            ),
        ]
        for label, row_text in contract_reject_rows:
            f_path = self._work_dir / f"{label}.jsonl"
            f_path.write_text(row_text, encoding="utf-8")
            proc = self._run_loop_ctl(
                [
                    "status",
                    "--json",
                    "--routing-telemetry",
                    str(f_path),
                    "--routing-telemetry-root",
                    str(self._work_dir),
                ]
            )
            self.assertEqual(proc.returncode, 0, f"{label}: stderr={proc.stderr}")
            self._assert_no_host_path_leak(proc.stdout, label)
            rt = json.loads(proc.stdout)["routing_telemetry"]
            self.assertEqual(rt["state"], "unknown", f"{label}: expected unknown")
            self._assert_all_metrics_null(rt, label)

        valid_dotdot_task = self._work_dir / "valid_task_id_dotdot.jsonl"
        valid_dotdot_task.write_text(
            '{"schema":"routing-telemetry/1","event_type":"outcome","task_id":"a..b","ts":"2026-12-30T12:00:00Z","result":"passed"}\n',
            encoding="utf-8",
        )
        proc_tid_ok = self._run_loop_ctl(
            [
                "status",
                "--json",
                "--routing-telemetry",
                str(valid_dotdot_task),
                "--routing-telemetry-root",
                str(self._work_dir),
            ]
        )
        self.assertEqual(proc_tid_ok.returncode, 0, f"task_id_a..b: stderr={proc_tid_ok.stderr}")
        rt_tid_ok = json.loads(proc_tid_ok.stdout)["routing_telemetry"]
        self.assertEqual(rt_tid_ok["state"], "available", "task_id_a..b")
        self.assertEqual(rt_tid_ok["event_count"], 1, "task_id_a..b")
        self.assertEqual(rt_tid_ok["task_count"], 1, "task_id_a..b")

        # (3) Standalone (--no-link)
        proc = self._run_loop_ctl(
            [
                "status",
                "--no-link",
                "--json",
                "--routing-telemetry",
                str(FIXTURE_DIR / "valid_multi.jsonl"),
                "--routing-telemetry-root",
                str(FIXTURE_DIR),
            ]
        )
        self.assertEqual(proc.returncode, 0, f"standalone: stderr={proc.stderr}")
        self._assert_no_host_path_leak(proc.stdout, "standalone")
        payload = json.loads(proc.stdout)
        # AC-ASSERT: AALRT_S01_2 --no-link 應回傳 standalone 且數值全為 null
        self.assertIn("routing_telemetry", payload)
        rt = payload["routing_telemetry"]
        self.assertEqual(rt["state"], "standalone")
        self._assert_all_metrics_null(rt, "standalone")

    def test_AALRT_S02_1_dashboard_hud_renders_four_states_safely(self) -> None:
        """AALRT_S02_1: dashboard --out --json renders 4 states safely with existing keys intact."""
        record_data_source(
            "AALRT_S02_1",
            self._test_id(),
            "fake",
            "dashboard --out .scratch/*.html --json across available/unavailable/unknown/standalone",
        )

        state_cases = [
            (
                "available",
                [
                    "--routing-telemetry",
                    str(FIXTURE_DIR / "valid_multi.jsonl"),
                    "--routing-telemetry-root",
                    str(FIXTURE_DIR),
                ],
            ),
            ("unavailable", []),
            (
                "unknown",
                [
                    "--routing-telemetry",
                    str(FIXTURE_DIR / "corrupt.jsonl"),
                    "--routing-telemetry-root",
                    str(FIXTURE_DIR),
                ],
            ),
            ("standalone", ["--no-link"]),
        ]

        for expected_state, extra_flags in state_cases:
            html_path = self._work_dir / f"hud_{expected_state}.html"
            proc = self._run_loop_ctl(
                ["dashboard", "--out", str(html_path), "--json", *extra_flags]
            )
            self.assertEqual(
                proc.returncode, 0, f"{expected_state}: stderr={proc.stderr}"
            )
            self._assert_no_host_path_leak(proc.stdout, f"json/{expected_state}")

            payload = json.loads(proc.stdout)
            # AC-ASSERT: AALRT_S02_1 保留既有 loop-dashboard/1 頂層鍵並附加 routing_telemetry
            for existing_key in (
                "schema",
                "ok",
                "mode",
                "as_of",
                "written",
                "out_name",
                "dimensions",
                "subsystems",
                "pending_approvals",
            ):
                self.assertIn(existing_key, payload, f"{expected_state}: missing {existing_key}")
            self.assertEqual(payload["schema"], "loop-dashboard/1", expected_state)
            self.assertIs(payload["written"], True, expected_state)
            self.assertIn("routing_telemetry", payload, expected_state)
            self.assertEqual(payload["routing_telemetry"]["state"], expected_state, expected_state)

            html_text = html_path.read_text(encoding="utf-8")
            # AC-ASSERT: AALRT_S02_1 離線 HTML 無 innerHTML、無外部 URL、無本機路徑洩漏
            self.assertNotIn("innerhtml", html_text.lower(), expected_state)
            for scheme in FORBIDDEN_HTTP_SCHEMES:
                self.assertNotIn(scheme, html_text.lower(), expected_state)
            self._assert_no_host_path_leak(html_text, f"html/{expected_state}")

            snap_match = re.search(
                r'<script\s+id="hud-snapshot"\s+type="application/json">(.*?)</script>',
                html_text,
                re.DOTALL,
            )
            self.assertIsNotNone(snap_match, f"{expected_state}: missing hud-snapshot script block")
            assert snap_match is not None
            snap = json.loads(snap_match.group(1))
            for snap_key in ("mode", "as_of", "subsystems", "pending", "dimensions"):
                self.assertIn(snap_key, snap, f"{expected_state}: snapshot missing {snap_key}")
            self.assertIn("routing_telemetry", snap, f"{expected_state}: snapshot missing routing_telemetry")
            self.assertEqual(snap["routing_telemetry"]["state"], expected_state, expected_state)

            visible_html = re.sub(
                r'<script\s+id="hud-snapshot"[^>]*>.*?</script>',
                "",
                html_text,
                flags=re.DOTALL,
            )
            visible_html = re.sub(
                r"<style[^>]*>.*?</style>", "", visible_html, flags=re.DOTALL
            )
            visible_normalized = re.sub(r"[_\s]+", " ", visible_html.lower())
            self.assertIn(
                "routing telemetry",
                visible_normalized,
                f"{expected_state}: HUD markup missing routing telemetry section/label",
            )
            self.assertIn(
                expected_state,
                visible_normalized,
                f"{expected_state}: HUD markup missing state token {expected_state}",
            )

            summary_match = re.search(
                r'<span\s+class="routing-summary">(.*?)</span>',
                visible_html,
                re.DOTALL,
            )
            self.assertIsNotNone(
                summary_match,
                f"{expected_state}: missing .routing-summary span in visible HUD HTML",
            )
            assert summary_match is not None
            routing_summary = summary_match.group(1)

            if expected_state == "available":
                self.assertEqual(payload["routing_telemetry"]["event_count"], 4, expected_state)
                self.assertEqual(payload["routing_telemetry"]["task_count"], 2, expected_state)
                for visible_metric in (
                    "events=4, tasks=2",
                    "triage=2 breaker=1 outcome=1",
                    "l0(fast=1 standard=1 mcts=0)",
                    "adopted(fast=1 standard=0 mcts=1)",
                    "breaker_recommend=1",
                    "downgrade_violations=0",
                    "executed_abort_all_false=true",
                ):
                    self.assertIn(
                        visible_metric,
                        routing_summary,
                        f"available: .routing-summary missing {visible_metric!r}",
                    )
            else:
                self.assertIn(
                    "METRICS: N/A",
                    routing_summary,
                    f"{expected_state}: .routing-summary missing 'METRICS: N/A'",
                )
                self._assert_all_metrics_null(
                    payload["routing_telemetry"], f"dash/{expected_state}"
                )
                self._assert_all_metrics_null(
                    snap["routing_telemetry"], f"snap/{expected_state}"
                )
                for zero_token in (
                    "routing telemetry: 0",
                    "routing events: 0",
                    "routing tasks: 0",
                    "events=0",
                    "tasks=0",
                ):
                    self.assertNotIn(zero_token, visible_normalized, expected_state)

        # B1 regression: dashboard --out must refuse overwriting telemetry source (abs/rel/symlink/alias/hardlink/env)
        b1_real_dir = self._work_dir / "b1_real"
        b1_real_dir.mkdir(parents=True, exist_ok=True)
        b1_src = b1_real_dir / "rt_source.jsonl"
        shutil.copyfile(FIXTURE_DIR / "valid_multi.jsonl", b1_src)
        b1_orig_sha = hashlib.sha256(b1_src.read_bytes()).hexdigest()

        b1_rel_src = os.path.relpath(str(b1_src), str(WORKTREE_ROOT))
        b1_out_symlink = self._work_dir / "b1_out_symlink.html"
        b1_out_symlink.symlink_to(b1_src)
        b1_alias_dir = self._work_dir / "b1_alias"
        b1_alias_dir.symlink_to(b1_real_dir)
        b1_hardlink = self._work_dir / "b1_out_hardlink.html"
        os.link(str(b1_src), str(b1_hardlink))

        b1_cases = [
            (
                "cli_same_abs",
                ["dashboard", "--out", str(b1_src), "--json", "--routing-telemetry", str(b1_src)],
                None,
            ),
            (
                "cli_same_rel",
                ["dashboard", "--out", b1_rel_src, "--json", "--routing-telemetry", str(b1_src)],
                None,
            ),
            (
                "cli_out_symlink",
                ["dashboard", "--out", str(b1_out_symlink), "--json", "--routing-telemetry", str(b1_src)],
                None,
            ),
            (
                "cli_parent_alias",
                ["dashboard", "--out", str(b1_alias_dir / "rt_source.jsonl"), "--json", "--routing-telemetry", str(b1_src)],
                None,
            ),
            (
                "cli_hardlink",
                ["dashboard", "--out", str(b1_hardlink), "--json", "--routing-telemetry", str(b1_src)],
                None,
            ),
            (
                "env_same_abs",
                ["dashboard", "--out", str(b1_src), "--json"],
                {"LOOP_CTL_ROUTING_TELEMETRY": str(b1_src)},
            ),
        ]
        for b1_label, b1_args, b1_env in b1_cases:
            proc_b1 = self._run_loop_ctl(b1_args, extra_env=b1_env)
            self.assertEqual(
                proc_b1.returncode,
                2,
                f"B1/{b1_label}: expected EXIT_BLOCKED(2), got {proc_b1.returncode}, stderr={proc_b1.stderr}",
            )
            self._assert_no_host_path_leak(proc_b1.stderr, f"B1/{b1_label}.stderr")
            self._assert_no_host_path_leak(proc_b1.stdout, f"B1/{b1_label}.stdout")
            cur_sha = hashlib.sha256(b1_src.read_bytes()).hexdigest()
            self.assertEqual(
                cur_sha,
                b1_orig_sha,
                f"B1/{b1_label}: routing telemetry source file was modified!",
            )

    def test_AALRT_S02_2_existing_loop_ctl_hud_redline_threshold_suites_pass(
        self,
    ) -> None:
        """AALRT_S02_2: existing loop-ctl, HUD, redline, and threshold suites pass."""
        record_data_source(
            "AALRT_S02_2",
            self._test_id(),
            "fake",
            "existing shell verification suites under tests/",
        )

        suites = (
            "tests/test_loop_ctl.sh",
            "tests/test_dashboard_hud_asset.sh",
            "tests/test_redline_invariants.sh",
            "tests/test_threshold_sync.sh",
        )
        suite_env = os.environ.copy()
        for key in (
            "AC_RUN_DIR",
            "LOOP_CTL_ROUTING_TELEMETRY",
            "LOOP_CTL_ROUTING_TELEMETRY_ROOT",
            "LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER",
        ):
            suite_env.pop(key, None)
        suite_env["LC_ALL"] = "C"
        suite_env["PYTHONDONTWRITEBYTECODE"] = "1"

        for rel_script in suites:
            proc = subprocess.run(
                ["/bin/bash", str(WORKTREE_ROOT / rel_script)],
                cwd=str(WORKTREE_ROOT),
                env=suite_env,
                capture_output=True,
                text=True,
                check=False,
            )
            # AC-ASSERT: AALRT_S02_2 既有總控、HUD、紅線與門檻同步套件全數 exit 0
            self.assertEqual(
                proc.returncode,
                0,
                f"{rel_script} failed (rc={proc.returncode}):\n"
                f"STDOUT:\n{proc.stdout[-1500:]}\nSTDERR:\n{proc.stderr[-1500:]}",
            )
