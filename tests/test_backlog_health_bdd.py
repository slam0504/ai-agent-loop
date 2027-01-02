"""BDD acceptance tests for backlog-health (AALBH_S01_1..AALBH_S02_1)."""

from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import time
import unittest
from typing import Any, Dict, List, Mapping, Optional, Sequence, Tuple

WORKTREE_ROOT = Path(__file__).resolve().parent.parent
LOOP_CTL = WORKTREE_ROOT / "scripts" / "loop-ctl.sh"

FORBIDDEN_HOME_PREFIXES = ("/" + "Users/", "/" + "home/")
EXPECTED_SUBSYSTEMS = (
    "workflow",
    "rag-harness",
    "agent-context",
    "kev-harness",
    "mcts-dual-system",
)
BACKLOG_METRIC_FIELDS = (
    "pending_count",
    "oldest_age_days",
    "stale_count",
    "conflict_count",
    "draft_candidate_count",
)
THRESHOLDS = {
    "pending_count": (5, 20),
    "oldest_age_days": (7, 14),
    "stale_count": (5, 15),
    "conflict_count": (2, 10),
    "draft_candidate_count": (5, 12),
}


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


class AalBacklogHealthBddTests(unittest.TestCase):
    """BDD acceptance tests for AALBH_S01 and AALBH_S02."""

    def setUp(self) -> None:
        scratch_root = WORKTREE_ROOT / ".scratch"
        created_scratch = not scratch_root.exists()
        scratch_root.mkdir(parents=True, exist_ok=True)
        self._tmp = tempfile.TemporaryDirectory(prefix="aalbh_", dir=str(scratch_root))

        def _cleanup_tmp() -> None:
            self._tmp.cleanup()
            if created_scratch:
                try:
                    scratch_root.rmdir()
                except OSError:
                    pass

        self.addCleanup(_cleanup_tmp)
        self._work_dir = Path(self._tmp.name)
        self._home_dir = self._work_dir / "home"
        self._home_dir.mkdir(parents=True, exist_ok=True)
        self._roots = self._build_fake_subsystems(self._work_dir / "subsystems")
        self._rag_db = self._work_dir / "rag.sqlite"
        conn = sqlite3.connect(str(self._rag_db))
        conn.execute("CREATE TABLE IF NOT EXISTS docs (doc_id TEXT PRIMARY KEY)")
        conn.commit()
        conn.close()

    def _test_id(self) -> str:
        return (
            "test_backlog_health_bdd.AalBacklogHealthBddTests::"
            f"{self._testMethodName}"
        )

    def _build_fake_subsystems(self, base: Path) -> Dict[str, Path]:
        wf_root = base / "workflow"
        wf_scripts = wf_root / "teamwork-workflow" / "skill" / "scripts"
        wf_lib = wf_root / "lib"
        wf_scripts.mkdir(parents=True, exist_ok=True)
        wf_lib.mkdir(parents=True, exist_ok=True)

        for py_name in ("l0-triage.py", "l0-circuit-breaker.py", "l0-state-gate.py"):
            (wf_scripts / py_name).write_text("import sys; print('ok')\n", encoding="utf-8")

        dispatch_sh = wf_lib / "wf-dispatch.sh"
        dispatch_sh.write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
        dispatch_sh.chmod(0o755)

        pre_audit = wf_scripts / "pre-audit-pending.sh"
        pre_audit.write_text(
            """#!/usr/bin/env bash
set -euo pipefail
RAG_QUEUE=""
STAGING_DIR=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --rag-queue) RAG_QUEUE="${2:-}"; shift 2 ;;
    --staging-dir) STAGING_DIR="${2:-}"; shift 2 ;;
    --profile|--corpus-root) shift 2 ;;
    --json) shift ;;
    *) shift ;;
  esac
done
if [ -z "$RAG_QUEUE" ] || [ ! -f "$RAG_QUEUE" ]; then
  printf '{"gate":"pending-surface","ok":true,"state":"unavailable","pending_count":null,"reason":"rag_queue_missing","line":"Pending RAG Approvals: unavailable"}\\n'
  exit 0
fi
if [ -z "$STAGING_DIR" ] || [ ! -d "$STAGING_DIR" ]; then
  printf '{"gate":"pending-surface","ok":true,"state":"unavailable","pending_count":null,"reason":"staging_dir_unavailable","line":"Pending RAG Approvals: unavailable"}\\n'
  exit 0
fi
OUT=$(python3 -B "$RAG_QUEUE" list --staging-dir "$STAGING_DIR" 2>/dev/null || true)
python3 -B - "$OUT" <<'PY'
import json, sys
raw = sys.argv[1].strip()
if not raw:
    print(json.dumps({"gate":"pending-surface","ok":True,"state":"unknown","pending_count":None,"reason":"empty_output","line":"Pending RAG Approvals: unknown (empty_output)"}))
    raise SystemExit(0)
obj = json.loads(raw)
payload = obj.get("payload", {})
if not obj.get("ok"):
    err = payload.get("error", "error")
    state = "unavailable" if err == "STAGING_DIR_UNAVAILABLE" else "unknown"
    print(json.dumps({"gate":"pending-surface","ok":True,"state":state,"pending_count":None,"reason":err.lower(),"line":f"Pending RAG Approvals: {state}"}))
    raise SystemExit(0)
cnt = payload.get("pending_count", 0)
state = "zero" if cnt == 0 else "count"
print(json.dumps({"gate":"pending-surface","ok":True,"state":state,"pending_count":cnt,"reason":None,"line":f"Pending RAG Approvals: {cnt}"}))
PY
""",
            encoding="utf-8",
        )
        pre_audit.chmod(0o755)

        rag_root = base / "rag-harness"
        rag_lib = rag_root / "setup" / "rag-lib"
        (rag_lib / "teamwork").mkdir(parents=True, exist_ok=True)
        (rag_lib / "rag.py").write_text("print('ok')\n", encoding="utf-8")
        (rag_lib / "teamwork" / "tw_adapter.py").write_text("print('ok')\n", encoding="utf-8")
        (rag_lib / "rag_queue.py").write_text(
            """#!/usr/bin/env python3
import json, os, stat, sys, time

if "--help" in sys.argv or "-h" in sys.argv:
    print("usage: rag_queue.py list")
    raise SystemExit(0)

staging_dir = None
i = 1
while i < len(sys.argv):
    if sys.argv[i] == "--staging-dir" and i + 1 < len(sys.argv):
        staging_dir = sys.argv[i + 1]
        i += 2
    else:
        i += 1

if not staging_dir or not os.path.isdir(staging_dir) or not os.access(staging_dir, os.R_OK):
    print(json.dumps({"ok": False, "role": "queue", "payload": {"error": "STAGING_DIR_UNAVAILABLE"}}))
    raise SystemExit(1)

now = time.time()
ages = []
for dp, dns, fns in os.walk(staging_dir):
    dns[:] = [d for d in sorted(dns) if d not in ("rejected", "promoted") and not d.startswith(".")]
    for fn in sorted(fns):
        if fn.startswith(".") or not fn.endswith(".md"):
            continue
        full = os.path.join(dp, fn)
        st = os.lstat(full)
        if not stat.S_ISREG(st.st_mode):
            continue
        ages.append(max(0, int((now - st.st_mtime) // 86400)))

print(json.dumps({
    "ok": True,
    "role": "queue",
    "payload": {
        "pending_count": len(ages),
        "oldest_age_days": max(ages, default=0),
    },
}))
raise SystemExit(0)
""",
            encoding="utf-8",
        )

        ac_root = base / "agent-context"
        ac_ml = ac_root / "src" / "agent_context" / "memory_lifecycle"
        ac_ml.mkdir(parents=True, exist_ok=True)
        (ac_root / "src" / "agent_context" / "__init__.py").write_text("", encoding="utf-8")
        (ac_root / "src" / "agent_context" / "cli.py").write_text("print('ok')\n", encoding="utf-8")
        (ac_ml / "__init__.py").write_text("", encoding="utf-8")
        (ac_ml / "cli.py").write_text(
            """import json, os, sys

if "--help" in sys.argv or "-h" in sys.argv:
    print("usage: python -m agent_context.memory_lifecycle.cli")
    raise SystemExit(0)

fixture_path = None
rag_db = None
i = 1
while i < len(sys.argv):
    if sys.argv[i] == "--memory-fixture" and i + 1 < len(sys.argv):
        fixture_path = sys.argv[i + 1]
        i += 2
    elif sys.argv[i] == "--rag-db" and i + 1 < len(sys.argv):
        rag_db = sys.argv[i + 1]
        i += 2
    else:
        i += 1

if not fixture_path or not os.path.isfile(fixture_path):
    print(json.dumps({"ok": False, "error": {"code": "RESOURCE_UNAVAILABLE"}}))
    raise SystemExit(2)

try:
    with open(fixture_path, "r", encoding="utf-8") as fh:
        data = json.load(fh)
    if not isinstance(data, dict) or not isinstance(data.get("entries"), list):
        raise ValueError("invalid entries")
except Exception:
    print(json.dumps({"ok": False, "error": {"code": "PARSE_ERROR"}}))
    raise SystemExit(3)

entries = data["entries"]
rag_available = bool(rag_db and os.path.isfile(rag_db) and os.access(rag_db, os.R_OK))
stale = [e for e in entries if e.get("stale")]
conflicts = [e for e in entries if e.get("conflict")] if rag_available else []
drafts = [e for e in entries if e.get("draft")]
print(json.dumps({
    "ok": True,
    "mode": "dry-run-readonly",
    "rag_available": rag_available,
    "total_entries": len(entries),
    "stale_candidates": stale,
    "conflicts": conflicts,
    "draft_candidates": drafts,
}))
raise SystemExit(0)
""",
            encoding="utf-8",
        )

        kevh_root = base / "kev-harness"
        (kevh_root / "scripts").mkdir(parents=True, exist_ok=True)
        for sh_name in ("run_all.sh", "health_check.sh"):
            p = kevh_root / "scripts" / sh_name
            p.write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
            p.chmod(0o755)
        (kevh_root / "scripts" / "verify_specs.py").write_text("print('ok')\n", encoding="utf-8")

        mcts_root = base / "mcts-dual-system"
        (mcts_root / "src" / "mcts_engine").mkdir(parents=True, exist_ok=True)
        (mcts_root / "scripts").mkdir(parents=True, exist_ok=True)
        (mcts_root / "src" / "mcts_engine" / "__main__.py").write_text("print('ok')\n", encoding="utf-8")
        (mcts_root / "scripts" / "verify_arch.py").write_text("print('ok')\n", encoding="utf-8")

        return {
            "workflow": wf_root,
            "rag": rag_root,
            "ac": ac_root,
            "kevh": kevh_root,
            "mcts": mcts_root,
        }

    def _isolated_env(
        self, extra_env: Optional[Mapping[str, str]] = None
    ) -> Dict[str, str]:
        env = os.environ.copy()
        for key in (
            "WORKFLOW_RAG_STAGING_DIR",
            "WORKFLOW_RAG_PROFILE",
            "WORKFLOW_RAG_CORPUS_ROOT",
            "WORKFLOW_RAG_DB",
            "WORKFLOW_RAG_HARNESS_ROOT",
            "WORKFLOW_RAG_QUEUE_SCRIPT",
            "WORKFLOW_CONFIG",
            "WORKFLOW_HOME",
            "LOOP_CTL_WORKFLOW_ROOT",
            "LOOP_CTL_RAG_ROOT",
            "LOOP_CTL_AC_ROOT",
            "LOOP_CTL_AC_PYTHON",
            "WORKFLOW_AC_PYTHON",
            "LOOP_CTL_AC_MEMORY_DIR",
            "LOOP_CTL_AC_MEMORY_FIXTURE",
            "LOOP_CTL_KEVH_ROOT",
            "LOOP_CTL_MCTS_ROOT",
            "LOOP_CTL_ROUTING_TELEMETRY",
            "LOOP_CTL_ROUTING_TELEMETRY_ROOT",
            "KEV_HARNESS_PRIVATE_DIR",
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

    def _base_root_args(self) -> List[str]:
        return [
            "--workflow-root", str(self._roots["workflow"]),
            "--rag-root", str(self._roots["rag"]),
            "--ac-root", str(self._roots["ac"]),
            "--ac-python", sys.executable,
            "--kevh-root", str(self._roots["kevh"]),
            "--mcts-root", str(self._roots["mcts"]),
            "--as-of", "2026-12-27",
        ]

    def _create_backlog_fixture(
        self,
        name: str,
        *,
        pending_count: int,
        oldest_age_days: int,
        stale_count: int,
        conflict_count: int,
        draft_count: int,
    ) -> Tuple[Path, Path]:
        tier_dir = self._work_dir / f"fixture_{name}"
        staging_dir = tier_dir / "staging"
        staging_dir.mkdir(parents=True, exist_ok=True)
        now = time.time()
        for idx in range(pending_count):
            age_d = oldest_age_days if idx == 0 else min(idx, oldest_age_days)
            draft_path = staging_dir / f"draft-{idx:03d}.md"
            draft_path.write_text(
                f"---\ndoc_id: \"draft-{idx:03d}\"\nstatus: draft\n---\n# Draft {idx}\n",
                encoding="utf-8",
            )
            mtime = now - (age_d * 86400) - 120
            os.utime(draft_path, (mtime, mtime))

        total_entries = max(stale_count, conflict_count, draft_count, 1)
        entries = []
        for idx in range(total_entries):
            entries.append({
                "entry_id": f"{name}-mem-{idx:03d}",
                "stale": idx < stale_count,
                "conflict": idx < conflict_count,
                "draft": idx < draft_count,
            })
        mem_file = tier_dir / "memory.json"
        mem_file.write_text(json.dumps({"entries": entries}), encoding="utf-8")
        return staging_dir, mem_file

    def _snapshot_tree_meta(self, root_dir: Path) -> Dict[str, Tuple[int, str]]:
        snap: Dict[str, Tuple[int, str]] = {}
        for dp, dns, fns in os.walk(root_dir):
            dns.sort()
            for fn in sorted(fns):
                full = Path(dp) / fn
                rel = str(full.relative_to(root_dir)).replace(os.sep, "/")
                st = full.lstat()
                digest = hashlib.sha256(full.read_bytes()).hexdigest()
                snap[rel] = (st.st_mtime_ns, digest)
        return snap

    def _load_loop_ctl_ns(self) -> Dict[str, Any]:
        """Load embedded Python helpers from loop-ctl.sh into an isolated namespace."""
        script_text = LOOP_CTL.read_text(encoding="utf-8")
        marker = '"$PY_BIN" -B -c \'\nfrom __future__ import annotations\n'
        self.assertIn(marker, script_text)
        py_src = (
            "from __future__ import annotations\n"
            + script_text.split(marker, 1)[1].rsplit("\n'", 1)[0]
        )
        ns: Dict[str, Any] = {"__name__": "loop_ctl_embedded"}
        exec(compile(py_src, str(LOOP_CTL), "exec"), ns)
        return ns

    def _assert_per_metric_threshold_matrix(self) -> None:
        """Verify 0, warn-1, warn, degraded-1, degraded for every metric in isolation."""
        ns = self._load_loop_ctl_ns()
        evaluate_backlog_health = ns["evaluate_backlog_health"]
        for metric_name, (warn_th, deg_th) in THRESHOLDS.items():
            cases = (
                (0, "ok", None, None),
                (warn_th - 1, "ok", None, None),
                (warn_th, "warn", "warn", warn_th),
                (deg_th - 1, "warn", "warn", warn_th),
                (deg_th, "degraded", "degraded", deg_th),
            )
            for value, exp_overall, exp_level, exp_th in cases:
                metrics = {m: 0 for m in BACKLOG_METRIC_FIELDS}
                metrics[metric_name] = value
                bh = evaluate_backlog_health(metrics, no_link=False)
                self.assertEqual(bh["overall_status"], exp_overall, f"{metric_name}={value}")
                self.assertIs(bh["blocking"], False)
                self.assertEqual(bh["recommended_exit_code"], 0)
                if exp_level is None:
                    self.assertEqual(bh["warnings"], [], f"{metric_name}={value}")
                else:
                    self.assertEqual(len(bh["warnings"]), 1, f"{metric_name}={value}")
                    w = bh["warnings"][0]
                    self.assertEqual(w["metric"], metric_name)
                    self.assertEqual(w["level"], exp_level)
                    self.assertEqual(w["value"], value)
                    self.assertEqual(w["threshold"], exp_th)

    def test_AALBH_S01_1_backlog_health_thresholds_and_immutability(self) -> None:
        """AALBH_S01_1: low/medium/high backlog fixtures yield ok/warn/degraded, exit 0, no path leak, immutable fixtures."""
        record_data_source(
            "AALBH_S01_1",
            self._test_id(),
            "fake",
            "isolated low/medium/high staging drafts + memory JSON fixtures via loop-ctl.sh status and doctor --deep",
        )
        self.assertEqual(self._work_dir.parent, WORKTREE_ROOT / ".scratch")
        self._assert_per_metric_threshold_matrix()

        tiers = (
            ("low", 2, 2, 1, 1, 1, "ok", None),
            ("medium", 8, 9, 6, 3, 5, "warn", "warn"),
            ("high", 24, 18, 16, 11, 13, "degraded", "degraded"),
            ("warn_minus_1", 4, 6, 4, 1, 4, "ok", None),
            ("at_warn", 5, 7, 5, 2, 5, "warn", "warn"),
            ("deg_minus_1", 19, 13, 14, 9, 11, "warn", "warn"),
            ("at_deg", 20, 14, 15, 10, 12, "degraded", "degraded"),
        )

        for tier_name, p_cnt, age_d, st_cnt, cf_cnt, dr_cnt, expected_overall, expected_level in tiers:
            staging_dir, mem_file = self._create_backlog_fixture(
                tier_name,
                pending_count=p_cnt,
                oldest_age_days=age_d,
                stale_count=st_cnt,
                conflict_count=cf_cnt,
                draft_count=dr_cnt,
            )
            tier_root = staging_dir.parent
            snap_before = self._snapshot_tree_meta(tier_root)

            expected_values = {
                "pending_count": p_cnt,
                "oldest_age_days": age_d,
                "stale_count": st_cnt,
                "conflict_count": cf_cnt,
                "draft_candidate_count": dr_cnt,
            }

            for sub_args in (["status", "--json"], ["doctor", "--deep", "--json"]):
                cmd_label = f"{tier_name}/{' '.join(sub_args)}"
                proc = self._run_loop_ctl(
                    [
                        *sub_args,
                        *self._base_root_args(),
                        "--staging-dir", str(staging_dir),
                        "--ac-memory-fixture", str(mem_file),
                        "--rag-db", str(self._rag_db),
                    ]
                )
                self.assertEqual(proc.returncode, 0, f"{cmd_label}: rc={proc.returncode}, stderr={proc.stderr}")
                # AC-ASSERT: AALBH_S01_1 stdout 與 JSON 不得包含宿主絕對路徑
                self._assert_no_host_path_leak(proc.stdout, cmd_label)

                payload = json.loads(proc.stdout)
                # AC-ASSERT: AALBH_S01_1 回傳結構化 backlog_health（ok/warn/degraded、warnings、blocking=false、recommended_exit_code=0）
                self.assertIn("backlog_health", payload, f"{cmd_label}: missing backlog_health")
                bh = payload["backlog_health"]
                self.assertEqual(bh["overall_status"], expected_overall, f"{cmd_label}: {bh}")
                self.assertIs(bh["blocking"], False, cmd_label)
                self.assertEqual(bh["recommended_exit_code"], 0, cmd_label)
                self.assertEqual(bh["observable_fields"], list(BACKLOG_METRIC_FIELDS), cmd_label)
                self.assertEqual(bh["unobservable_fields"], [], cmd_label)

                warnings = bh["warnings"]
                if expected_level is None:
                    self.assertEqual(warnings, [], cmd_label)
                else:
                    self.assertEqual(len(warnings), 5, f"{cmd_label}: {warnings}")
                    by_metric = {w["metric"]: w for w in warnings}
                    self.assertEqual(set(by_metric.keys()), set(BACKLOG_METRIC_FIELDS), cmd_label)
                    for metric_name, w in by_metric.items():
                        warn_th, deg_th = THRESHOLDS[metric_name]
                        exp_th = warn_th if expected_level == "warn" else deg_th
                        self.assertEqual(w["level"], expected_level, f"{cmd_label}/{metric_name}")
                        self.assertEqual(w["value"], expected_values[metric_name], f"{cmd_label}/{metric_name}")
                        self.assertEqual(w["threshold"], exp_th, f"{cmd_label}/{metric_name}")
                        self.assertEqual(w["action"], "advisory_only_review_backlog", f"{cmd_label}/{metric_name}")

            snap_after = self._snapshot_tree_meta(tier_root)
            # AC-ASSERT: AALBH_S01_1 唯讀不異動夾具檔案 SHA-256 與 mtime
            self.assertEqual(snap_before, snap_after, f"{tier_name}: fixture mutated!")

        mixed_cases = (
            (
                "mixed_warn_degraded",
                (20, 6, 5, 9, 4),
                "degraded",
                {
                    "pending_count": ("degraded", 20, 20),
                    "stale_count": ("warn", 5, 5),
                    "conflict_count": ("warn", 9, 2),
                },
            ),
            (
                "mixed_ok_warn",
                (4, 7, 4, 1, 11),
                "warn",
                {
                    "oldest_age_days": ("warn", 7, 7),
                    "draft_candidate_count": ("warn", 11, 5),
                },
            ),
        )
        for case_name, (p_cnt, age_d, st_cnt, cf_cnt, dr_cnt), exp_overall, exp_warns in mixed_cases:
            staging_dir, mem_file = self._create_backlog_fixture(
                case_name,
                pending_count=p_cnt,
                oldest_age_days=age_d,
                stale_count=st_cnt,
                conflict_count=cf_cnt,
                draft_count=dr_cnt,
            )
            for sub_args in (["status", "--json"], ["doctor", "--deep", "--json"]):
                cmd_label = f"{case_name}/{' '.join(sub_args)}"
                proc = self._run_loop_ctl(
                    [
                        *sub_args,
                        *self._base_root_args(),
                        "--staging-dir", str(staging_dir),
                        "--ac-memory-fixture", str(mem_file),
                        "--rag-db", str(self._rag_db),
                    ]
                )
                self.assertEqual(proc.returncode, 0, f"{cmd_label}: rc={proc.returncode}, stderr={proc.stderr}")
                self._assert_no_host_path_leak(proc.stdout, cmd_label)
                bh = json.loads(proc.stdout)["backlog_health"]
                self.assertEqual(bh["overall_status"], exp_overall, cmd_label)
                self.assertEqual(bh["warning_count"], len(exp_warns), cmd_label)
                by_metric = {w["metric"]: w for w in bh["warnings"]}
                self.assertEqual(set(by_metric.keys()), set(exp_warns.keys()), cmd_label)
                for m_name, (exp_lvl, exp_val, exp_th) in exp_warns.items():
                    w = by_metric[m_name]
                    self.assertEqual((w["level"], w["value"], w["threshold"]), (exp_lvl, exp_val, exp_th), cmd_label)

    def test_AALBH_S01_2_doctor_default_lightweight_and_nolink_standalone(self) -> None:
        """AALBH_S01_2: default doctor keeps deep=False with null unobservable fields; --no-link returns standalone."""
        record_data_source(
            "AALBH_S01_2",
            self._test_id(),
            "fake",
            "default doctor (no --deep) and --no-link standalone invocations on loop-ctl.sh",
        )

        staging_dir, mem_file = self._create_backlog_fixture(
            "doc_default",
            pending_count=8,
            oldest_age_days=9,
            stale_count=6,
            conflict_count=3,
            draft_count=5,
        )

        # (1) Default doctor --json (without --deep)
        proc_doc = self._run_loop_ctl(
            [
                "doctor",
                "--json",
                *self._base_root_args(),
                "--staging-dir", str(staging_dir),
                "--ac-memory-fixture", str(mem_file),
                "--rag-db", str(self._rag_db),
            ]
        )
        self.assertEqual(proc_doc.returncode, 0, f"doctor default: stderr={proc_doc.stderr}")
        self._assert_no_host_path_leak(proc_doc.stdout, "doctor_default")
        doc_payload = json.loads(proc_doc.stdout)

        for key in ("schema", "ok", "mode", "subsystems", "summary"):
            self.assertIn(key, doc_payload, f"doctor_default: missing {key}")
        self.assertEqual(doc_payload["schema"], "loop-doctor/1")
        self.assertIs(doc_payload["ok"], True)

        # AC-ASSERT: AALBH_S01_2 預設 doctor 維持輕量 deep=False，未深掃描欄位列於 unobservable_fields 且值為 null
        bh_doc = doc_payload["backlog_health"]
        self.assertIs(bh_doc["blocking"], False)
        self.assertEqual(bh_doc["recommended_exit_code"], 0)
        for unobs in ("oldest_age_days", "stale_count", "conflict_count", "draft_candidate_count"):
            self.assertIn(unobs, bh_doc["unobservable_fields"], f"missing unobservable {unobs}")
            self.assertNotIn(unobs, bh_doc["observable_fields"], f"unexpected observable {unobs}")
            if "metrics" in bh_doc:
                self.assertIsNone(bh_doc["metrics"][unobs], f"expected null for {unobs}")
        ac_sub = doc_payload["subsystems"]["agent-context"]
        self.assertIsNone(ac_sub["stale_count"])
        self.assertIsNone(ac_sub["conflict_count"])
        self.assertIsNone(ac_sub["draft_candidate_count"])
        self.assertIn("pending_count", bh_doc["observable_fields"])
        self.assertEqual(bh_doc["overall_status"], "warn")

        # (2) --no-link mode on doctor and status
        for subcmd, expected_schema, required_keys in (
            ("doctor", "loop-doctor/1", ("schema", "ok", "mode", "subsystems", "summary")),
            ("status", "loop-status/1", ("schema", "ok", "mode", "as_of", "subsystems", "pending_approvals", "routing_telemetry")),
        ):
            proc_nl = self._run_loop_ctl([subcmd, "--no-link", "--json"])
            self.assertEqual(proc_nl.returncode, 0, f"{subcmd} --no-link: stderr={proc_nl.stderr}")
            self._assert_no_host_path_leak(proc_nl.stdout, f"{subcmd}_no_link")
            nl_payload = json.loads(proc_nl.stdout)
            for req_key in required_keys:
                self.assertIn(req_key, nl_payload, f"{subcmd} --no-link: missing {req_key}")
            self.assertEqual(nl_payload["schema"], expected_schema)
            self.assertEqual(nl_payload["mode"], "no-link")

            # AC-ASSERT: AALBH_S01_2 --no-link 模式下 backlog_health.overall_status 為 standalone 且不破壞既有頂層鍵
            bh_nl = nl_payload["backlog_health"]
            self.assertEqual(bh_nl["overall_status"], "standalone")
            self.assertEqual(bh_nl["warnings"], [])
            self.assertIs(bh_nl["blocking"], False)
            self.assertEqual(bh_nl["recommended_exit_code"], 0)
            self.assertEqual(bh_nl["observable_fields"], [])
            self.assertEqual(bh_nl["unobservable_fields"], list(BACKLOG_METRIC_FIELDS))

    def test_AALBH_S01_3_unconfigured_missing_corrupt_fail_safe(self) -> None:
        """AALBH_S01_3: unconfigured sources, missing staging dir, or corrupt JSON stay exit 0 with null unobservable fields."""
        record_data_source(
            "AALBH_S01_3",
            self._test_id(),
            "fake",
            "unconfigured sources, nonexistent staging_dir, and corrupt JSON memory fixture via loop-ctl.sh",
        )

        valid_staging, valid_mem = self._create_backlog_fixture(
            "s01_3_valid",
            pending_count=6,
            oldest_age_days=8,
            stale_count=5,
            conflict_count=2,
            draft_count=5,
        )
        missing_staging = self._work_dir / "nonexistent_staging"
        corrupt_mem = self._work_dir / "corrupt_memory.json"
        corrupt_mem.write_text("{broken-json\n", encoding="utf-8")

        cases = [
            (
                "unconfigured",
                [],
                set(),
                set(BACKLOG_METRIC_FIELDS),
            ),
            (
                "missing_staging",
                ["--staging-dir", str(missing_staging), "--ac-memory-fixture", str(valid_mem), "--rag-db", str(self._rag_db)],
                {"stale_count", "conflict_count", "draft_candidate_count"},
                {"pending_count", "oldest_age_days"},
            ),
            (
                "corrupt_memory",
                ["--staging-dir", str(valid_staging), "--ac-memory-fixture", str(corrupt_mem), "--rag-db", str(self._rag_db)],
                {"pending_count", "oldest_age_days"},
                {"stale_count", "conflict_count", "draft_candidate_count"},
            ),
        ]

        for label, extra_flags, exp_obs, exp_unobs in cases:
            for sub_args in (["doctor", "--deep", "--json"], ["status", "--json"]):
                cmd_label = f"{label}/{' '.join(sub_args)}"
                proc = self._run_loop_ctl([*sub_args, *self._base_root_args(), *extra_flags])
                # AC-ASSERT: AALBH_S01_3 缺源、缺目錄或毀損夾具維持非阻塞 exit 0
                self.assertEqual(proc.returncode, 0, f"{cmd_label}: rc={proc.returncode}, stderr={proc.stderr}")
                self._assert_no_host_path_leak(proc.stdout, cmd_label)
                self.assertNotIn(".private/", proc.stdout, cmd_label)

                payload = json.loads(proc.stdout)
                for sub_name in EXPECTED_SUBSYSTEMS:
                    self.assertIn(sub_name, payload["subsystems"], f"{cmd_label}: missing {sub_name}")
                self.assertEqual(payload["subsystems"]["workflow"]["status"], "available", cmd_label)

                bh = payload["backlog_health"]
                self.assertIs(bh["blocking"], False, cmd_label)
                self.assertEqual(bh["recommended_exit_code"], 0, cmd_label)
                # AC-ASSERT: AALBH_S01_3 失敗或不可用指標歸入 unobservable_fields 不誤報 0
                self.assertEqual(set(bh["observable_fields"]), exp_obs, cmd_label)
                self.assertEqual(set(bh["unobservable_fields"]), exp_unobs, cmd_label)
                if "metrics" in bh:
                    for field in exp_unobs:
                        self.assertIsNone(bh["metrics"][field], f"{cmd_label}: {field} must be null")

        self.assertFalse((valid_staging / "rejected").exists())
        self.assertFalse((valid_staging / "promoted").exists())

        # Partial directory / file read failures in fallback oldest_age_days scan must return null (not 0).
        partial_roots = self._build_fake_subsystems(self._work_dir / "partial_subsystems")
        partial_pre_audit = partial_roots["workflow"] / "teamwork-workflow" / "skill" / "scripts" / "pre-audit-pending.sh"
        partial_pre_audit.write_text(
            '#!/usr/bin/env bash\n'
            'printf \'{"gate":"pending-surface","ok":true,"state":"count","pending_count":2,"reason":null,"line":"Pending RAG Approvals: 2"}\\n\'\n',
            encoding="utf-8",
        )
        partial_pre_audit.chmod(0o755)
        partial_rag_queue = partial_roots["rag"] / "setup" / "rag-lib" / "rag_queue.py"
        partial_rag_queue.write_text(
            '#!/usr/bin/env python3\nimport json, sys\n'
            'print(json.dumps({"ok": False, "role": "queue", "payload": {"error": "WALK_FAILED"}}))\n'
            'raise SystemExit(1)\n',
            encoding="utf-8",
        )

        partial_cases = (
            ("partial_walk_chmod000", 0o000),
            ("partial_lstat_chmod444", 0o444),
        )
        for p_label, lock_mode in partial_cases:
            p_staging = self._work_dir / p_label / "staging"
            p_staging.mkdir(parents=True, exist_ok=True)
            readable_draft = p_staging / "draft-000.md"
            readable_draft.write_text("# fresh\n", encoding="utf-8")
            now_ts = time.time()
            os.utime(readable_draft, (now_ts - 60, now_ts - 60))

            locked_sub = p_staging / "locked_sub"
            locked_sub.mkdir(parents=True, exist_ok=True)
            hidden_old = locked_sub / "draft-old.md"
            hidden_old.write_text("# old\n", encoding="utf-8")
            os.utime(hidden_old, (now_ts - 20 * 86400, now_ts - 20 * 86400))

            def _restore_perm(target: Path = locked_sub) -> None:
                if target.exists():
                    target.chmod(0o700)

            self.addCleanup(_restore_perm)
            locked_sub.chmod(lock_mode)
            try:
                for sub_args in (["doctor", "--deep", "--json"], ["status", "--json"]):
                    cmd_label = f"{p_label}/{' '.join(sub_args)}"
                    proc = self._run_loop_ctl(
                        [
                            *sub_args,
                            "--workflow-root", str(partial_roots["workflow"]),
                            "--rag-root", str(partial_roots["rag"]),
                            "--ac-root", str(partial_roots["ac"]),
                            "--ac-python", sys.executable,
                            "--kevh-root", str(partial_roots["kevh"]),
                            "--mcts-root", str(partial_roots["mcts"]),
                            "--as-of", "2026-12-27",
                            "--staging-dir", str(p_staging),
                            "--ac-memory-fixture", str(valid_mem),
                            "--rag-db", str(self._rag_db),
                        ]
                    )
                    self.assertEqual(proc.returncode, 0, f"{cmd_label}: rc={proc.returncode}, stderr={proc.stderr}")
                    self._assert_no_host_path_leak(proc.stdout, cmd_label)
                    payload = json.loads(proc.stdout)
                    bh = payload["backlog_health"]
                    self.assertIs(bh["blocking"], False, cmd_label)
                    self.assertEqual(bh["recommended_exit_code"], 0, cmd_label)
                    self.assertEqual(
                        set(bh["observable_fields"]),
                        {"pending_count", "stale_count", "conflict_count", "draft_candidate_count"},
                        cmd_label,
                    )
                    self.assertEqual(bh["unobservable_fields"], ["oldest_age_days"], cmd_label)
                    self.assertIsNone(bh["metrics"]["oldest_age_days"], cmd_label)
                    self.assertEqual(bh["metrics"]["pending_count"], 2, cmd_label)
            finally:
                _restore_perm()

        # Mixed regular + symlink candidate draft in fallback oldest_age_days scan must fail closed (None, not 0).
        sym_staging = self._work_dir / "symlink_fallback" / "staging"
        sym_staging.mkdir(parents=True, exist_ok=True)
        sym_fresh = sym_staging / "draft-000.md"
        sym_fresh.write_text("# fresh regular\n", encoding="utf-8")
        now_ts = time.time()
        os.utime(sym_fresh, (now_ts - 60, now_ts - 60))
        ext_target = self._work_dir / "external_old_target.md"
        ext_target.write_text("# external old target\n", encoding="utf-8")
        os.utime(ext_target, (now_ts - 20 * 86400, now_ts - 20 * 86400))
        os.symlink(ext_target, sym_staging / "draft-link.md")

        for sub_args in (["doctor", "--deep", "--json"], ["status", "--json"]):
            cmd_label = f"symlink_fallback/{' '.join(sub_args)}"
            proc = self._run_loop_ctl(
                [
                    *sub_args,
                    "--workflow-root", str(partial_roots["workflow"]),
                    "--rag-root", str(partial_roots["rag"]),
                    "--ac-root", str(partial_roots["ac"]),
                    "--ac-python", sys.executable,
                    "--kevh-root", str(partial_roots["kevh"]),
                    "--mcts-root", str(partial_roots["mcts"]),
                    "--as-of", "2026-12-27",
                    "--staging-dir", str(sym_staging),
                    "--ac-memory-fixture", str(valid_mem),
                    "--rag-db", str(self._rag_db),
                ]
            )
            self.assertEqual(proc.returncode, 0, f"{cmd_label}: rc={proc.returncode}, stderr={proc.stderr}")
            self._assert_no_host_path_leak(proc.stdout, cmd_label)
            payload = json.loads(proc.stdout)
            bh = payload["backlog_health"]
            self.assertIs(bh["blocking"], False, cmd_label)
            self.assertEqual(bh["recommended_exit_code"], 0, cmd_label)
            self.assertEqual(
                set(bh["observable_fields"]),
                {"pending_count", "stale_count", "conflict_count", "draft_candidate_count"},
                cmd_label,
            )
            self.assertEqual(bh["unobservable_fields"], ["oldest_age_days"], cmd_label)
            self.assertIsNone(bh["metrics"]["oldest_age_days"], cmd_label)
            self.assertEqual(bh["metrics"]["pending_count"], 2, cmd_label)

        # Real subprocess emitting invalid UTF-8 bytes (0xff) on stdout or stderr must not crash loop-ctl.sh.
        bad_utf8_stdout_roots = self._build_fake_subsystems(self._work_dir / "bad_utf8_stdout_subsystems")
        bad_pre_audit = bad_utf8_stdout_roots["workflow"] / "teamwork-workflow" / "skill" / "scripts" / "pre-audit-pending.sh"
        bad_pre_audit.write_text(
            '#!/usr/bin/env bash\n'
            'printf \'{"gate":"pending-surface","ok":true,"state":"count","pending_count":2,"reason":null,"line":"Pending RAG Approvals: 2"}\\n\'\n',
            encoding="utf-8",
        )
        bad_pre_audit.chmod(0o755)
        bad_rag_queue = bad_utf8_stdout_roots["rag"] / "setup" / "rag-lib" / "rag_queue.py"
        bad_rag_queue.write_text(
            "#!/usr/bin/env python3\nimport sys\nsys.stdout.buffer.write(b'\\xff')\nsys.stdout.buffer.flush()\nraise SystemExit(1)\n",
            encoding="utf-8",
        )
        for sub_args in (["doctor", "--deep", "--json"], ["status", "--json"]):
            cmd_label = f"invalid_utf8_stdout/{' '.join(sub_args)}"
            proc = self._run_loop_ctl(
                [
                    *sub_args,
                    "--workflow-root", str(bad_utf8_stdout_roots["workflow"]),
                    "--rag-root", str(bad_utf8_stdout_roots["rag"]),
                    "--ac-root", str(bad_utf8_stdout_roots["ac"]),
                    "--ac-python", sys.executable,
                    "--kevh-root", str(bad_utf8_stdout_roots["kevh"]),
                    "--mcts-root", str(bad_utf8_stdout_roots["mcts"]),
                    "--as-of", "2026-12-27",
                    "--staging-dir", str(missing_staging),
                    "--ac-memory-fixture", str(valid_mem),
                    "--rag-db", str(self._rag_db),
                ]
            )
            self.assertEqual(proc.returncode, 0, f"{cmd_label}: rc={proc.returncode}, stderr={proc.stderr}")
            self._assert_no_host_path_leak(proc.stdout, cmd_label)
            payload = json.loads(proc.stdout)
            bh = payload["backlog_health"]
            self.assertIs(bh["blocking"], False, cmd_label)
            self.assertEqual(bh["recommended_exit_code"], 0, cmd_label)
            self.assertEqual(
                set(bh["observable_fields"]),
                {"pending_count", "stale_count", "conflict_count", "draft_candidate_count"},
                cmd_label,
            )
            self.assertEqual(bh["unobservable_fields"], ["oldest_age_days"], cmd_label)
            self.assertIsNone(bh["metrics"]["oldest_age_days"], cmd_label)

        bad_utf8_stderr_roots = self._build_fake_subsystems(self._work_dir / "bad_utf8_stderr_subsystems")
        bad_pre_audit_err = bad_utf8_stderr_roots["workflow"] / "teamwork-workflow" / "skill" / "scripts" / "pre-audit-pending.sh"
        bad_pre_audit_err.write_text(
            "#!/usr/bin/env bash\nprintf '\\377' >&2\nexit 1\n",
            encoding="utf-8",
        )
        bad_pre_audit_err.chmod(0o755)
        for sub_args in (["doctor", "--deep", "--json"], ["status", "--json"]):
            cmd_label = f"invalid_utf8_stderr/{' '.join(sub_args)}"
            proc = self._run_loop_ctl(
                [
                    *sub_args,
                    "--workflow-root", str(bad_utf8_stderr_roots["workflow"]),
                    "--rag-root", str(bad_utf8_stderr_roots["rag"]),
                    "--ac-root", str(bad_utf8_stderr_roots["ac"]),
                    "--ac-python", sys.executable,
                    "--kevh-root", str(bad_utf8_stderr_roots["kevh"]),
                    "--mcts-root", str(bad_utf8_stderr_roots["mcts"]),
                    "--as-of", "2026-12-27",
                    "--staging-dir", str(valid_staging),
                    "--ac-memory-fixture", str(valid_mem),
                    "--rag-db", str(self._rag_db),
                ]
            )
            self.assertEqual(proc.returncode, 0, f"{cmd_label}: rc={proc.returncode}, stderr={proc.stderr}")
            self._assert_no_host_path_leak(proc.stdout, cmd_label)
            payload = json.loads(proc.stdout)
            bh = payload["backlog_health"]
            self.assertIs(bh["blocking"], False, cmd_label)
            self.assertEqual(bh["recommended_exit_code"], 0, cmd_label)
            self.assertEqual(
                set(bh["observable_fields"]),
                {"stale_count", "conflict_count", "draft_candidate_count"},
                cmd_label,
            )
            self.assertEqual(
                set(bh["unobservable_fields"]),
                {"pending_count", "oldest_age_days"},
                cmd_label,
            )
            self.assertIsNone(bh["metrics"]["pending_count"], cmd_label)
            self.assertIsNone(bh["metrics"]["oldest_age_days"], cmd_label)

        # Real subprocess emitting deeply nested JSON ("["*1200 + "0" + "]"*1200) must not crash on Python 3.9 RecursionError.
        deep_json_roots = self._build_fake_subsystems(self._work_dir / "deep_json_subsystems")
        deep_pre_audit = deep_json_roots["workflow"] / "teamwork-workflow" / "skill" / "scripts" / "pre-audit-pending.sh"
        deep_pre_audit.write_text(
            '#!/usr/bin/env bash\n'
            'printf \'{"gate":"pending-surface","ok":true,"state":"count","pending_count":2,"reason":null,"line":"Pending RAG Approvals: 2"}\\n\'\n',
            encoding="utf-8",
        )
        deep_pre_audit.chmod(0o755)
        deep_rag_queue = deep_json_roots["rag"] / "setup" / "rag-lib" / "rag_queue.py"
        deep_rag_queue.write_text(
            '#!/usr/bin/env python3\n'
            'import sys\n'
            'sys.stdout.write("[" * 1200 + "0" + "]" * 1200 + "\\n")\n'
            'sys.stdout.flush()\n',
            encoding="utf-8",
        )
        for sub_args in (["doctor", "--deep", "--json"], ["status", "--json"]):
            cmd_label = f"deep_nested_json/{' '.join(sub_args)}"
            proc = self._run_loop_ctl(
                [
                    *sub_args,
                    "--workflow-root", str(deep_json_roots["workflow"]),
                    "--rag-root", str(deep_json_roots["rag"]),
                    "--ac-root", str(deep_json_roots["ac"]),
                    "--ac-python", sys.executable,
                    "--kevh-root", str(deep_json_roots["kevh"]),
                    "--mcts-root", str(deep_json_roots["mcts"]),
                    "--as-of", "2026-12-27",
                    "--staging-dir", str(missing_staging),
                    "--ac-memory-fixture", str(valid_mem),
                    "--rag-db", str(self._rag_db),
                ]
            )
            self.assertEqual(proc.returncode, 0, f"{cmd_label}: rc={proc.returncode}, stderr={proc.stderr}")
            self._assert_no_host_path_leak(proc.stdout, cmd_label)
            payload = json.loads(proc.stdout)
            bh = payload["backlog_health"]
            self.assertIs(bh["blocking"], False, cmd_label)
            self.assertEqual(bh["recommended_exit_code"], 0, cmd_label)
            self.assertEqual(
                set(bh["observable_fields"]),
                {"pending_count", "stale_count", "conflict_count", "draft_candidate_count"},
                cmd_label,
            )
            self.assertEqual(bh["unobservable_fields"], ["oldest_age_days"], cmd_label)
            self.assertIsNone(bh["metrics"]["oldest_age_days"], cmd_label)
            self.assertEqual(bh["metrics"]["pending_count"], 2, cmd_label)

    def test_dashboard_skips_oldest_age_days_probe(self) -> None:
        """Dashboard must not execute extra oldest_age_days probing or emit backlog_health."""
        staging_dir, mem_file = self._create_backlog_fixture(
            "dash_skip",
            pending_count=2,
            oldest_age_days=10,
            stale_count=1,
            conflict_count=1,
            draft_count=1,
        )
        marker_file = self._work_dir / "rag_queue_calls.log"
        dash_roots = self._build_fake_subsystems(self._work_dir / "dash_subsystems")
        dash_pre_audit = dash_roots["workflow"] / "teamwork-workflow" / "skill" / "scripts" / "pre-audit-pending.sh"
        dash_pre_audit.write_text(
            '#!/usr/bin/env bash\n'
            'printf \'{"gate":"pending-surface","ok":true,"state":"count","pending_count":2,"reason":null,"line":"Pending RAG Approvals: 2"}\\n\'\n',
            encoding="utf-8",
        )
        dash_pre_audit.chmod(0o755)
        dash_rag_queue = dash_roots["rag"] / "setup" / "rag-lib" / "rag_queue.py"
        dash_rag_queue.write_text(
            f'#!/usr/bin/env python3\nimport json, pathlib, sys\n'
            f'pathlib.Path({str(marker_file)!r}).open("a", encoding="utf-8").write("called\\n")\n'
            f'print(json.dumps({{"ok": True, "role": "queue", "payload": {{"pending_count": 2, "oldest_age_days": 10}}}}))\n',
            encoding="utf-8",
        )

        proc = self._run_loop_ctl(
            [
                "dashboard",
                "--json",
                "--workflow-root", str(dash_roots["workflow"]),
                "--rag-root", str(dash_roots["rag"]),
                "--ac-root", str(dash_roots["ac"]),
                "--ac-python", sys.executable,
                "--kevh-root", str(dash_roots["kevh"]),
                "--mcts-root", str(dash_roots["mcts"]),
                "--as-of", "2026-12-27",
                "--staging-dir", str(staging_dir),
                "--ac-memory-fixture", str(mem_file),
                "--rag-db", str(self._rag_db),
            ]
        )
        self.assertEqual(proc.returncode, 0, f"dashboard: rc={proc.returncode}, stderr={proc.stderr}")
        payload = json.loads(proc.stdout)
        self.assertNotIn("backlog_health", payload)
        self.assertIsNone(payload["subsystems"]["rag-harness"]["oldest_age_days"])
        self.assertFalse(marker_file.exists(), "dashboard triggered rag_queue.py for oldest_age_days")

    def test_AALBH_S02_1_existing_control_plane_redline_threshold_suites(self) -> None:
        """AALBH_S02_1: existing control-plane, redline, threshold-sync, and docs-contract suites pass."""
        record_data_source(
            "AALBH_S02_1",
            self._test_id(),
            "fake",
            "existing verification suites under tests/ in worktree",
        )

        suites = (
            "tests/test_loop_ctl.sh",
            "tests/test_redline_invariants.sh",
            "tests/test_threshold_sync.sh",
            "tests/test_docs_architecture_contract.sh",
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
            # AC-ASSERT: AALBH_S02_1 四套既有控制面、紅線、門檻同步與文件契約測試全數 exit 0
            self.assertEqual(
                proc.returncode,
                0,
                f"{rel_script} failed (rc={proc.returncode}):\n"
                f"STDOUT:\n{proc.stdout[-1500:]}\nSTDERR:\n{proc.stderr[-1500:]}",
            )
