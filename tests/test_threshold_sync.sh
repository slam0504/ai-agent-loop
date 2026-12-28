#!/usr/bin/env bash
# M14 Cross-Repo Threshold Consistency & Anti-Drift Verification Suite.
# Strictly read-only (zero writes to any repo; adversarial anti-fake-green runs in-memory).
# Bash 3.2+ compatible, zero heredoc / zero temp file writes (safe under RO TMPDIR).
set -euo pipefail

export LC_ALL=C
export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd -P)"

resolve_playground_root() {
  if [ -n "${WAVE1_PLAYGROUND_ROOT:-}" ]; then
    printf '%s\n' "$WAVE1_PLAYGROUND_ROOT"
    return 0
  fi
  if [ -n "${PLAYGROUND_ROOT:-}" ]; then
    printf '%s\n' "$PLAYGROUND_ROOT"
    return 0
  fi
  local common_dir main_repo
  common_dir="$(git -C "$REPO_ROOT" rev-parse --git-common-dir 2>/dev/null || true)"
  if [ -n "$common_dir" ]; then
    case "$common_dir" in
      /*) ;;
      *) common_dir="${REPO_ROOT}/${common_dir}" ;;
    esac
    if [ -d "$common_dir" ]; then
      main_repo="$(cd "${common_dir}/.." && pwd -P)"
      dirname "$main_repo"
      return 0
    fi
  fi
  dirname "$REPO_ROOT"
}

RESOLVED_PLAYGROUND_ROOT="$(resolve_playground_root)"
WORKFLOW_ROOT="${RESOLVED_PLAYGROUND_ROOT}/workflow"
RAG_ROOT="${RESOLVED_PLAYGROUND_ROOT}/rag-harness"
AC_ROOT="${RESOLVED_PLAYGROUND_ROOT}/project/agent-context-mcp-server"
KEVH_ROOT="${RESOLVED_PLAYGROUND_ROOT}/kev-harness"
MCTS_ROOT="${RESOLVED_PLAYGROUND_ROOT}/mcts-dual-system"

missing_repos=0
for req_dir in "$WORKFLOW_ROOT" "$RAG_ROOT" "$AC_ROOT" "$KEVH_ROOT" "$MCTS_ROOT"; do
  if [ ! -d "$req_dir" ]; then
    printf '[FATAL] required sibling repository not found: %s\n' "$req_dir" >&2
    missing_repos=$((missing_repos + 1))
  fi
done
if [ "$missing_repos" -gt 0 ]; then
  printf '[FATAL] fail-closed: missing %d required sibling repo(s) under %s\n' \
    "$missing_repos" "$RESOLVED_PLAYGROUND_ROOT" >&2
  exit 1
fi

printf '=== M14 Cross-Repo Threshold Sync & Anti-Drift Verification ===\n'

print_env_versions() {
  local py_ver entry label dir sha
  py_ver="$(python3 -B -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}.{sys.version_info.micro}")' 2>/dev/null || printf 'unknown')"
  printf 'Runtime python3=%s\n' "$py_ver"
  for entry in \
    "workflow:${WORKFLOW_ROOT}" \
    "rag-harness:${RAG_ROOT}" \
    "project/agent-context-mcp-server:${AC_ROOT}" \
    "mcts-dual-system:${MCTS_ROOT}" \
    "kev-harness:${KEVH_ROOT}"; do
    label="${entry%%:*}"
    dir="${entry#*:}"
    sha="$(git -C "$dir" rev-parse --short HEAD 2>/dev/null || printf 'unknown')"
    printf 'Sibling %s HEAD: %s\n' "$label" "$sha"
  done
}
print_env_versions

python3 -B -c '
from __future__ import annotations

import copy
import importlib.util
import json
import re
import sys
from pathlib import Path
from typing import Any, Dict, List, Set, Tuple

workflow_root = Path(sys.argv[1])
rag_root = Path(sys.argv[2])
ac_root = Path(sys.argv[3])
kevh_root = Path(sys.argv[4])
mcts_root = Path(sys.argv[5])

# Add read-only module search paths for constant extraction
for p in (
    mcts_root / "src",
    kevh_root / "src",
    ac_root / "src",
    rag_root / "setup" / "rag-lib",
):
    s = str(p)
    if s not in sys.path:
        sys.path.insert(0, s)

from mcts_engine import export_kevh as mcts_export_kevh
from mcts_engine import shadow as mcts_shadow
from kevh.dataset import bridge_import as kevh_bridge_import


def _load_module_from_file(mod_name: str, file_path: Path) -> Any:
    spec = importlib.util.spec_from_file_location(mod_name, str(file_path))
    assert spec is not None and spec.loader is not None, f"cannot load {file_path}"
    mod = importlib.util.module_from_spec(spec)
    sys.modules[mod_name] = mod
    spec.loader.exec_module(mod)
    return mod


# Load domain.py and queue.py directly via file path to avoid package __init__ third-party deps
# (PyYAML in agent-context) and stdlib queue name collision.
ac_domain = _load_module_from_file(
    "ac_memory_lifecycle_domain_sync",
    ac_root / "src" / "agent_context" / "memory_lifecycle" / "domain.py",
)
rag_q = _load_module_from_file(
    "rag_harness_queue_sync",
    rag_root / "setup" / "rag-lib" / "queue.py",
)

CANONICAL_METRICS: Dict[str, Tuple[str, Any]] = {
    "triage_misroute_rate": ("<=", 0.1),
    "circuit_breaker_false_positive_rate": ("<=", 0.05),
    "approval_queue_surface_rate": ("==", 1.0),
    "multi_corpus_rebuild_integrity": ("==", 1.0),
    "stale_conflict_detection_recall": (">=", 0.9),
    "draft_candidate_valid_rate": (">=", 0.9),
    "ece_calibrated": ("<=", 0.05),
    "abstain_rate": ("<=", 0.35),
    "system1_calls_after_rollback": ("==", 0),
    "shadow_obs_persistence_rate": ("==", 1.0),
    "distill_bridge_schema_pass_rate": ("==", 1.0),
    "split_zero_leakage": ("==", True),
}
CANONICAL_L1_NODES: Set[str] = {"WF-01", "WF-03", "WF-08", "WF-12", "WF-15"}


def _parse_contract_table(md_text: str) -> Dict[str, Tuple[str, Any]]:
    """Parse Section 2 benchmark-contract.md 12-metric table into {metric: (op, value)}."""
    parsed: Dict[str, Tuple[str, Any]] = {}
    row_re = re.compile(
        r"^\|\s*\d+\s*\|\s*`([a-z0-9_]+)`\s*\|\s*`?(<=|>=|==)\s*(true|false|[0-9]+(?:\.[0-9]+)?)`?"
    )
    for line in md_text.splitlines():
        m = row_re.match(line.strip())
        if not m:
            continue
        metric_name, op, raw_val = m.group(1), m.group(2), m.group(3)
        if raw_val == "true":
            val: Any = True
        elif raw_val == "false":
            val = False
        elif "." in raw_val:
            val = float(raw_val)
        else:
            val = int(raw_val)
        parsed[metric_name] = (op, val)
    return parsed


def _values_equal(a: Any, b: Any) -> bool:
    if isinstance(a, bool) or isinstance(b, bool):
        return isinstance(a, bool) and isinstance(b, bool) and a is b
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return abs(float(a) - float(b)) <= 1e-12
    return a == b


def collect_live_state() -> Dict[str, Any]:
    wf_thresholds = json.loads(
        (workflow_root / "teamwork-workflow" / "skill" / "config" / "thresholds.json").read_text(
            encoding="utf-8"
        )
    )
    contract_md = (
        workflow_root / "teamwork-workflow" / "skill" / "scripts" / "metrics" / "benchmark-contract.md"
    ).read_text(encoding="utf-8")
    contract_metrics = _parse_contract_table(contract_md)

    kevh_thresholds = json.loads(
        (kevh_root / "config" / "thresholds.json").read_text(encoding="utf-8")
    )
    kevh_nodes_doc = json.loads(
        (kevh_root / "config" / "nodes.json").read_text(encoding="utf-8")
    )
    kevh_nodes_l1 = {
        str(n["id"]) for n in kevh_nodes_doc.get("nodes", []) if n.get("tier") == "L1"
    }

    ac_fixture_thresholds = json.loads(
        (ac_root / "tests" / "fixtures" / "memory_lifecycle" / "thresholds.json").read_text(
            encoding="utf-8"
        )
    )

    return {
        "workflow_thresholds": wf_thresholds,
        "contract_metrics": contract_metrics,
        "kevh_thresholds": kevh_thresholds,
        "kevh_nodes_l1": kevh_nodes_l1,
        "kevh_bridge_l1": set(kevh_bridge_import.ALLOWED_L1_NODE_IDS),
        "kevh_bridge_schema_version": kevh_bridge_import.BRIDGE_SCHEMA_VERSION,
        "mcts_max_ece": mcts_shadow.MAX_ECE_CEILING,
        "mcts_shadow_only": bool(mcts_shadow.FIXED_SHADOW_FLAGS.get("shadow_only")),
        "mcts_l1_allowlist": set(mcts_export_kevh.L1_NODE_ALLOWLIST),
        "mcts_bridge_schema_version": mcts_export_kevh.BRIDGE_SCHEMA_VERSION,
        "ac_recall_threshold": ac_domain.RECALL_THRESHOLD,
        "ac_draft_valid_threshold": ac_domain.DRAFT_VALID_RATE_THRESHOLD,
        "ac_fixture_thresholds": ac_fixture_thresholds,
        "rag_queue_statuses": {
            "pending": rag_q.QUEUE_STATUS_PENDING,
            "rejected": rag_q.QUEUE_STATUS_REJECTED,
            "promoted": rag_q.QUEUE_STATUS_PROMOTED,
            "promoted_index_pending": rag_q.QUEUE_STATUS_PROMOTED_INDEX_PENDING,
        },
        "rag_surface_rate_empty": rag_q.compute_approval_queue_surface_rate(0, 0),
        "rag_surface_rate_full": rag_q.compute_approval_queue_surface_rate(2, 2),
    }


def check_sync(state: Dict[str, Any]) -> List[str]:
    """Pure cross-repo threshold and invariant sync checker; returns list of drift errors."""
    errors: List[str] = []

    wf = state["workflow_thresholds"]
    wf_ver = wf.get("version")
    wf_min_samples = wf.get("min_samples_per_class")
    wf_downgrade_max = wf.get("triage_high_risk_downgrade_max")
    wf_cb_failures = wf.get("circuit_breaker_consecutive_failures")
    if wf_ver != 1:
        errors.append(f"workflow thresholds.json version != 1: {wf_ver!r}")
    if wf_min_samples != 1:
        errors.append(f"workflow min_samples_per_class != 1: {wf_min_samples!r}")
    if wf_downgrade_max != 0:
        errors.append(f"workflow triage_high_risk_downgrade_max != 0: {wf_downgrade_max!r}")
    if wf_cb_failures != 3:
        errors.append(f"workflow circuit_breaker_consecutive_failures != 3: {wf_cb_failures!r}")

    wf_metrics = wf.get("metrics", {})
    if set(wf_metrics.keys()) != set(CANONICAL_METRICS.keys()):
        errors.append(
            f"workflow metrics keys mismatch: got {sorted(wf_metrics.keys())}, "
            f"expected {sorted(CANONICAL_METRICS.keys())}"
        )

    contract_metrics = state["contract_metrics"]
    if set(contract_metrics.keys()) != set(CANONICAL_METRICS.keys()):
        errors.append(
            f"benchmark-contract.md metrics keys mismatch: got {sorted(contract_metrics.keys())}, "
            f"expected {sorted(CANONICAL_METRICS.keys())}"
        )

    for metric_name, (exp_op, exp_val) in CANONICAL_METRICS.items():
        wf_entry = wf_metrics.get(metric_name)
        if not isinstance(wf_entry, dict):
            errors.append(f"workflow thresholds.json missing metric {metric_name}")
        else:
            wf_op = wf_entry.get("op")
            wf_val = wf_entry.get("value")
            if wf_op != exp_op or not _values_equal(wf_val, exp_val):
                errors.append(
                    f"workflow thresholds.json drift on {metric_name}: "
                    f"got ({wf_op!r}, {wf_val!r}), expected ({exp_op!r}, {exp_val!r})"
                )

        c_entry = contract_metrics.get(metric_name)
        if c_entry is None:
            errors.append(f"benchmark-contract.md missing metric {metric_name}")
        else:
            c_op, c_val = c_entry
            if c_op != exp_op or not _values_equal(c_val, exp_val):
                errors.append(
                    f"benchmark-contract.md drift on {metric_name}: "
                    f"got ({c_op!r}, {c_val!r}), expected ({exp_op!r}, {exp_val!r})"
                )

    # Cross-repo alignment: kev-harness thresholds.json
    kevh_t = state["kevh_thresholds"]
    kevh_ece = kevh_t.get("ece_max")
    kevh_abs = kevh_t.get("abstain_rate_max")
    wf_ece = wf_metrics.get("ece_calibrated", {}).get("value")
    wf_abs = wf_metrics.get("abstain_rate", {}).get("value")
    if not _values_equal(kevh_ece, wf_ece):
        errors.append(
            f"kev-harness ece_max ({kevh_ece!r}) != workflow ece_calibrated ({wf_ece!r})"
        )
    if not _values_equal(kevh_abs, wf_abs):
        errors.append(
            f"kev-harness abstain_rate_max ({kevh_abs!r}) != workflow abstain_rate ({wf_abs!r})"
        )

    # Cross-repo alignment: mcts-dual-system shadow.py & export_kevh.py
    mcts_ece = state["mcts_max_ece"]
    mcts_shadow_only = state["mcts_shadow_only"]
    if not _values_equal(mcts_ece, wf_ece):
        errors.append(
            f"mcts MAX_ECE_CEILING ({mcts_ece!r}) != workflow ece_calibrated ({wf_ece!r})"
        )
    if mcts_shadow_only is not True:
        errors.append(f"mcts FIXED_SHADOW_FLAGS.shadow_only != True: {mcts_shadow_only!r}")

    # Cross-repo alignment: L1 allowlist across kev-harness nodes.json, bridge_import.py, mcts export_kevh.py
    for label, node_set in (
        ("kev-harness/config/nodes.json", state["kevh_nodes_l1"]),
        ("kev-harness bridge_import.ALLOWED_L1_NODE_IDS", state["kevh_bridge_l1"]),
        ("mcts export_kevh.L1_NODE_ALLOWLIST", state["mcts_l1_allowlist"]),
    ):
        if node_set != CANONICAL_L1_NODES:
            errors.append(
                f"{label} L1 set drift: got {sorted(node_set)}, expected {sorted(CANONICAL_L1_NODES)}"
            )

    mcts_schema_ver = state["mcts_bridge_schema_version"]
    kevh_schema_ver = state["kevh_bridge_schema_version"]
    if mcts_schema_ver != kevh_schema_ver:
        errors.append(
            f"bridge schema version mismatch: mcts={mcts_schema_ver!r} vs kevh={kevh_schema_ver!r}"
        )

    # Cross-repo alignment: agent-context memory_lifecycle domain.py & fixture thresholds.json
    wf_recall = wf_metrics.get("stale_conflict_detection_recall", {}).get("value")
    wf_draft = wf_metrics.get("draft_candidate_valid_rate", {}).get("value")
    ac_recall = state["ac_recall_threshold"]
    ac_draft = state["ac_draft_valid_threshold"]
    if not _values_equal(ac_recall, wf_recall):
        errors.append(
            f"agent-context RECALL_THRESHOLD ({ac_recall!r}) != workflow ({wf_recall!r})"
        )
    if not _values_equal(ac_draft, wf_draft):
        errors.append(
            f"agent-context DRAFT_VALID_RATE_THRESHOLD ({ac_draft!r}) != workflow ({wf_draft!r})"
        )
    ac_ft = state["ac_fixture_thresholds"]
    ac_ft_recall = ac_ft.get("stale_conflict_detection_recall")
    ac_ft_draft = ac_ft.get("draft_candidate_valid_rate")
    if not _values_equal(ac_ft_recall, wf_recall):
        errors.append(
            f"agent-context fixture recall ({ac_ft_recall!r}) != workflow ({wf_recall!r})"
        )
    if not _values_equal(ac_ft_draft, wf_draft):
        errors.append(
            f"agent-context fixture draft_valid_rate ({ac_ft_draft!r}) != workflow ({wf_draft!r})"
        )

    # Cross-repo alignment: rag-harness queue.py constants & surface rate contract
    expected_statuses = {
        "pending": "pending",
        "rejected": "rejected",
        "promoted": "promoted",
        "promoted_index_pending": "promoted_index_pending",
    }
    rag_statuses = state["rag_queue_statuses"]
    if rag_statuses != expected_statuses:
        errors.append(f"rag-harness queue status constants drift: {rag_statuses!r}")
    rag_empty = state["rag_surface_rate_empty"]
    if rag_empty is not None:
        errors.append(
            f"rag-harness compute_approval_queue_surface_rate(0, 0) must be None, got {rag_empty!r}"
        )
    wf_surface = wf_metrics.get("approval_queue_surface_rate", {}).get("value")
    rag_full = state["rag_surface_rate_full"]
    if not _values_equal(rag_full, wf_surface):
        errors.append(
            f"rag-harness full surface rate ({rag_full!r}) != workflow ({wf_surface!r})"
        )

    return errors


# 1. Verify live cross-repo state
live_state = collect_live_state()
live_errors = check_sync(live_state)
if live_errors:
    for err in live_errors:
        print(f"[FAIL] live sync error: {err}", file=sys.stderr)
    sys.exit(1)
l1_csv = ",".join(sorted(CANONICAL_L1_NODES))
print(
    f"[PASS] Live cross-repo sync verified: 12/12 metrics, 5/5 L1 nodes "
    f"({l1_csv}), 6 repos aligned"
)

# 2. Adversarial in-memory anti-fake-green self-verification (zero file writes)
mutations: List[Tuple[str, Any]] = []

mut1 = copy.deepcopy(live_state)
mut1["workflow_thresholds"]["metrics"]["ece_calibrated"]["value"] = 0.09
mutations.append(("ece_calibrated drifted to 0.09", mut1))

mut2 = copy.deepcopy(live_state)
mut2["workflow_thresholds"]["triage_high_risk_downgrade_max"] = 1
mutations.append(("triage_high_risk_downgrade_max drifted to 1", mut2))

mut3 = copy.deepcopy(live_state)
mut3["kevh_nodes_l1"] = set(mut3["kevh_nodes_l1"]) - {"WF-15"}
mutations.append(("removed L1 node WF-15 from kev-harness nodes.json", mut3))

anti_fail = 0
for label, mutated_state in mutations:
    errs = check_sync(mutated_state)
    if errs:
        print(f"[PASS] Anti-drift caught ({label}): {errs[0]}")
    else:
        print(f"[FAIL] Anti-drift MISSED ({label})!", file=sys.stderr)
        anti_fail += 1

if anti_fail > 0:
    sys.exit(1)

print("=== M14 Threshold Sync Summary: PASS=4 FAIL=0 ===")
' "$WORKFLOW_ROOT" "$RAG_ROOT" "$AC_ROOT" "$KEVH_ROOT" "$MCTS_ROOT"
