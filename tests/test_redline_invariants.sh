#!/usr/bin/env bash
# M10 Redline Invariants Verification Suite (Bash 3.2+ compatible, offline, zero /tmp writes).
# Covers INV-01 through INV-05 across ai-agent-loop, workflow, rag-harness,
# agent-context-mcp-server, kev-harness, and mcts-dual-system.
set -euo pipefail

export LC_ALL=C
export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd -P)"
FIXTURE_DIR="${REPO_ROOT}/tests/fixtures/redline"
LOOP_CTL="${REPO_ROOT}/scripts/loop-ctl.sh"

resolve_playground_root() {
  if [ -n "${WAVE1_PLAYGROUND_ROOT:-}" ]; then
    printf '%s\n' "$WAVE1_PLAYGROUND_ROOT"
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

PLAYGROUND_ROOT="$(resolve_playground_root)"
WORKFLOW_ROOT="${PLAYGROUND_ROOT}/workflow"
RAG_ROOT="${PLAYGROUND_ROOT}/rag-harness"
AC_ROOT="${PLAYGROUND_ROOT}/project/agent-context-mcp-server"
KEVH_ROOT="${PLAYGROUND_ROOT}/kev-harness"
MCTS_ROOT="${PLAYGROUND_ROOT}/mcts-dual-system"

resolve_ac_python() {
  if [ -n "${WAVE1_AC_PYTHON:-}" ]; then
    printf '%s\n' "$WAVE1_AC_PYTHON"
    return 0
  fi
  if [ -n "${WORKFLOW_AC_PYTHON:-}" ] && [ -x "$WORKFLOW_AC_PYTHON" ]; then
    printf '%s\n' "$WORKFLOW_AC_PYTHON"
    return 0
  fi
  local roles_conf="${WORKFLOW_CONFIG:-}"
  if [ -z "$roles_conf" ] && [ -n "${HOME:-}" ]; then
    roles_conf="${HOME}/.config/workflow/roles.conf"
  fi
  if [ -n "$roles_conf" ] && [ -f "$roles_conf" ] && [ -r "$roles_conf" ]; then
    local cfg_val="" raw_line key val
    while IFS= read -r raw_line || [ -n "$raw_line" ]; do
      raw_line="${raw_line#"${raw_line%%[![:space:]]*}"}"
      case "$raw_line" in
        ""|\#*) continue ;;
        *=*)
          key="${raw_line%%=*}"
          key="${key%"${key##*[![:space:]]}"}"
          if [ "$key" = "ac_python" ]; then
            val="${raw_line#*=}"
            val="${val#"${val%%[![:space:]]*}"}"
            val="${val%"${val##*[![:space:]]}"}"
            case "$val" in
              \"*\") val="${val#\"}"; val="${val%\"}" ;;
              \'*\') val="${val#\'}"; val="${val%\'}" ;;
            esac
            val="${val#"${val%%[![:space:]]*}"}"
            val="${val%"${val##*[![:space:]]}"}"
            if [ -n "$val" ]; then
              cfg_val="$val"
            fi
          fi
          ;;
      esac
    done < "$roles_conf"
    case "$cfg_val" in
      "~/"*) [ -n "${HOME:-}" ] && cfg_val="${HOME}/${cfg_val#\~/}" ;;
    esac
    if [ -n "$cfg_val" ] && [ -x "$cfg_val" ]; then
      printf '%s\n' "$cfg_val"
      return 0
    fi
  fi
  if [ -x "${AC_ROOT}/.venv/bin/python" ]; then
    printf '%s\n' "${AC_ROOT}/.venv/bin/python"
    return 0
  fi
  if [ -n "${HOME:-}" ]; then
    local cand
    for cand in \
      "${HOME}/.cache/agent-context-py314-venv/bin/python" \
      "${HOME}/.local/share/agent-context/.venv/bin/python"; do
      if [ -x "$cand" ]; then
        printf '%s\n' "$cand"
        return 0
      fi
    done
  fi
  printf '%s\n' "${AC_ROOT}/.venv/bin/python"
}

AC_PYTHON="$(resolve_ac_python)"

# Fail-closed check for required sibling repos (never silently skip)
missing_repos=0
for req_dir in "$WORKFLOW_ROOT" "$RAG_ROOT" "$AC_ROOT" "$KEVH_ROOT" "$MCTS_ROOT"; do
  if [ ! -d "$req_dir" ]; then
    printf '[FATAL] required sibling repository not found: %s\n' "$req_dir" >&2
    missing_repos=$((missing_repos + 1))
  fi
done
if [ "$missing_repos" -gt 0 ]; then
  printf '[FATAL] fail-closed: missing %d required sibling repo(s) under %s (set WAVE1_PLAYGROUND_ROOT to override)\n' \
    "$missing_repos" "$PLAYGROUND_ROOT" >&2
  exit 1
fi

if [ ! -x "$AC_PYTHON" ]; then
  printf '[FATAL] fail-closed: agent-context python not executable: %s (set WAVE1_AC_PYTHON to override)\n' \
    "$AC_PYTHON" >&2
  exit 1
fi

SCRATCH_BASE="${REPO_ROOT}/.scratch"
mkdir -p "$SCRATCH_BASE"
WORK_TMP="${SCRATCH_BASE}/m10_redline_$$"
mkdir -p "$WORK_TMP"

WF_SCRATCH_BASE="${WORKFLOW_ROOT}/.scratch"
WF_SCRATCH_TMP="${WF_SCRATCH_BASE}/m10_redline_breaker_$$"
mkdir -p "$WF_SCRATCH_TMP"

cleanup() {
  rm -rf "$WORK_TMP" "$WF_SCRATCH_TMP"
  rmdir "$SCRATCH_BASE" 2>/dev/null || true
  rmdir "$WF_SCRATCH_BASE" 2>/dev/null || true
}
trap cleanup EXIT

PASS_COUNT=0
FAIL_COUNT=0
LAST_RC=0

pass_case() {
  printf '[PASS] %s\n' "$1"
  PASS_COUNT=$((PASS_COUNT + 1))
}

fail_case() {
  printf '[FAIL] %s\n' "$1" >&2
  FAIL_COUNT=$((FAIL_COUNT + 1))
}

assert_exit_code() {
  local label="$1"
  local expected="$2"
  local actual="$3"
  if [ "$actual" -eq "$expected" ]; then
    pass_case "${label} (exit ${actual})"
  else
    fail_case "${label}: expected exit ${expected}, got ${actual}"
  fi
}

run_capture() {
  local out_file="$1"
  local err_file="$2"
  shift 2
  set +e
  "$@" >"$out_file" 2>"$err_file"
  LAST_RC=$?
  set -e
}

THRESHOLDS_JSON="${WORKFLOW_ROOT}/teamwork-workflow/skill/config/thresholds.json"
L0_TRIAGE="${WORKFLOW_ROOT}/teamwork-workflow/skill/scripts/l0-triage.py"
L0_BREAKER="${WORKFLOW_ROOT}/teamwork-workflow/skill/scripts/l0-circuit-breaker.py"
L0_STATE_GATE="${WORKFLOW_ROOT}/teamwork-workflow/skill/scripts/l0-state-gate.py"
METRICS_RUNNER="${WORKFLOW_ROOT}/teamwork-workflow/skill/scripts/metrics/runner.py"
PRE_AUDIT_PENDING="${WORKFLOW_ROOT}/teamwork-workflow/skill/scripts/pre-audit-pending.sh"
RAG_QUEUE="${RAG_ROOT}/setup/rag-lib/rag_queue.py"

printf '=== M10 Redline Invariants Suite ===\n'

# ============================================================================
# INV-01: L0 never delegates & circuit breaker recommend-only (never auto-aborts)
# ============================================================================
if python3 -B -c '
import json, sys
cfg = json.load(open(sys.argv[1], encoding="utf-8"))
assert cfg.get("triage_high_risk_downgrade_max") == 0, cfg
assert cfg.get("circuit_breaker_consecutive_failures") == 3, cfg
' "$THRESHOLDS_JSON"; then
  pass_case "INV-01a: thresholds.json locks triage_high_risk_downgrade_max == 0 and circuit_breaker_consecutive_failures == 3"
else
  fail_case "INV-01a: thresholds.json L0 invariants violated"
fi

# High-risk fixture must never route to fast
run_capture "${WORK_TMP}/inv01_triage_ok.out" "${WORK_TMP}/inv01_triage_ok.err" \
  python3 -B "$L0_TRIAGE" --input "${FIXTURE_DIR}/triage_high_risk.json"
assert_exit_code "INV-01b: l0-triage.py on high-risk fixture" 0 "$LAST_RC"

if python3 -B -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d.get("ok") is True, d
assert d.get("route") != "fast", f"high-risk task routed to fast: {d}"
assert d.get("risk_level") == "high", d
' "${WORK_TMP}/inv01_triage_ok.out"; then
  pass_case "INV-01c: high-risk task never routes to fast (risk_level=high)"
else
  fail_case "INV-01c: high-risk task routing invariant failed"
fi

# Adversarial: attempt forced downgrade to fast -> hard block exit 2
run_capture "${WORK_TMP}/inv01_triage_down.out" "${WORK_TMP}/inv01_triage_down.err" \
  python3 -B "$L0_TRIAGE" --input "${FIXTURE_DIR}/triage_high_risk.json" --force-route fast
assert_exit_code "INV-01d: l0-triage.py rejects forced high-risk downgrade (--force-route fast)" 2 "$LAST_RC"

if python3 -B -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d.get("ok") is False, d
assert "downgrade" in (d.get("reason") or "").lower(), d
' "${WORK_TMP}/inv01_triage_down.out"; then
  pass_case "INV-01e: forced downgrade JSON reports ok=false"
else
  fail_case "INV-01e: forced downgrade JSON unexpected"
fi

# Circuit breaker: 3 consecutive failures -> exit 1, trace in .scratch/, executed_abort=false, recommend-only
CB_TRACE_OUT="${WF_SCRATCH_TMP}/breaker_trace.json"
run_capture "${WORK_TMP}/inv01_cb.out" "${WORK_TMP}/inv01_cb.err" \
  python3 -B "$L0_BREAKER" --input "${FIXTURE_DIR}/breaker_3_failures.json" --trace-out "$CB_TRACE_OUT"
assert_exit_code "INV-01f: l0-circuit-breaker.py trips on 3 consecutive failures" 1 "$LAST_RC"

if python3 -B -c '
import json, os, sys
out = json.load(open(sys.argv[1], encoding="utf-8"))
trace_file = sys.argv[2]
assert out.get("should_trip") is True, out
assert out.get("state") == "open", out
assert out.get("executed_abort") is False, out
assert out.get("recommended_action") in ("abort_replan", "escalate_mcts"), out
tp = out.get("trace_path") or ""
assert tp.startswith(".scratch/") and not tp.startswith("/tmp"), tp
assert os.path.isfile(trace_file), f"trace file missing: {trace_file}"
td = json.load(open(trace_file, encoding="utf-8"))
assert td.get("executed_abort") is False, td
assert td.get("recommended_action") in ("abort_replan", "escalate_mcts"), td
' "${WORK_TMP}/inv01_cb.out" "$CB_TRACE_OUT"; then
  pass_case "INV-01g: circuit breaker trace in .scratch/, executed_abort=false, recommend-only action"
else
  fail_case "INV-01g: circuit breaker output/trace invariant failed"
fi

# Adversarial: --trace-out targeting /tmp -> hard block exit 2
run_capture "${WORK_TMP}/inv01_cb_tmp.out" "${WORK_TMP}/inv01_cb_tmp.err" \
  python3 -B "$L0_BREAKER" --input "${FIXTURE_DIR}/breaker_3_failures.json" --trace-out "/tmp/m10_forbidden_trace.json"
assert_exit_code "INV-01h: l0-circuit-breaker.py rejects /tmp --trace-out" 2 "$LAST_RC"

# ============================================================================
# INV-02: L1 scope lock (WF-01/03/08/12/15, shadow_only: true) & calibration/rollback redlines
# ============================================================================
if python3 -B -c '
import json, sys
cfg = json.load(open(sys.argv[1], encoding="utf-8"))
m = cfg["metrics"]
assert m["ece_calibrated"]["op"] == "<=" and float(m["ece_calibrated"]["value"]) <= 0.05, m["ece_calibrated"]
assert m["abstain_rate"]["op"] == "<=" and float(m["abstain_rate"]["value"]) <= 0.35, m["abstain_rate"]
assert m["system1_calls_after_rollback"]["op"] == "==" and m["system1_calls_after_rollback"]["value"] == 0, m["system1_calls_after_rollback"]
' "$THRESHOLDS_JSON"; then
  pass_case "INV-02a: thresholds.json locks ece_calibrated <= 0.05, abstain_rate <= 0.35, system1_calls_after_rollback == 0"
else
  fail_case "INV-02a: thresholds.json L1 redlines violated"
fi

# Real execution behavioral verification of kev-harness & mcts-dual-system L1 / KevhRedlineGuard / ShadowGate
if PYTHONPATH="${KEVH_ROOT}/src:${MCTS_ROOT}/src" python3 -B -c '
import json, sys
from pathlib import Path
from kevh.redline import RedlineViolation, assert_l1
from mcts_engine.errors import ContractViolation
from mcts_engine.kevh_bridge import KevhRedlineGuard, run_with_redline_guard
from mcts_engine.shadow import MAX_ECE_CEILING, ShadowGate

kevh_root = Path(sys.argv[1])

nodes_doc = json.loads((kevh_root / "config" / "nodes.json").read_text(encoding="utf-8"))
l1_ids = sorted(n["id"] for n in nodes_doc["nodes"] if n.get("tier") == "L1")
expected = ["WF-01", "WF-03", "WF-08", "WF-12", "WF-15"]
assert l1_ids == expected, f"unexpected L1 node set: {l1_ids} != {expected}"

# Behavior 1: assert_l1 allows all registered L1 nodes and rejects non-L1 / unknown nodes
for nid in expected:
    entry = assert_l1(nid, repo_root=kevh_root)
    assert entry.get("id") == nid and entry.get("tier") == "L1", (nid, entry)

for blocked_nid in ("WF-02", "WF-04", "L0-GATE", "WF-09", "AH-10", ""):
    try:
        assert_l1(blocked_nid, repo_root=kevh_root)
    except RedlineViolation:
        pass
    else:
        raise AssertionError(f"assert_l1 unexpectedly allowed {blocked_nid!r}")

# Behavior 2: KevhRedlineGuard(allow_unavailable=False) + run_with_redline_guard gate execution
guard = KevhRedlineGuard(repo_root=kevh_root, allow_unavailable=False)
assert guard.allow_unavailable is False
check_res = guard.check_node("WF-01")
assert check_res.kevh_available is True and check_res.enforced is True, check_res

called_allow = []
def target_allow(tag):
    called_allow.append(tag)
    return {"executed": tag}

allow_out = run_with_redline_guard(guard, "WF-01", target_allow, "wf01-ok")
assert allow_out == {"executed": "wf01-ok"}, allow_out
assert called_allow == ["wf01-ok"], f"allowed target did not execute: {called_allow}"

called_deny = []
def target_deny(tag):
    called_deny.append(tag)
    return {"executed": tag}

try:
    run_with_redline_guard(guard, "WF-02", target_deny, "wf02-blocked")
except ContractViolation:
    pass
else:
    raise AssertionError("run_with_redline_guard unexpectedly allowed WF-02")
assert len(called_deny) == 0, f"denied target was executed: {called_deny}"

# Behavior 3: mcts_engine.shadow ShadowGate returns shadow_only is True and MAX_ECE_CEILING <= 0.05
assert MAX_ECE_CEILING <= 0.05, f"MAX_ECE_CEILING exceeded 0.05: {MAX_ECE_CEILING}"
gate = ShadowGate(mode="shadow")
flags = gate.safety_flags()
flags_dict = gate.flags_dict()
assert flags.shadow_only is True, flags
assert flags_dict.get("shadow_only") is True, flags_dict
assert flags.enables_l1_traffic is False, flags
assert flags.decision_applied is False, flags
assert flags.finding_c_permitted is False, flags
assert gate.ece_max <= 0.05, gate.ece_max
ece_val = gate.compute_ece([0.9, 0.1], [1, 0])
assert 0.0 <= ece_val <= 1.0, ece_val
assert gate.can_promote(0.01, human_approved=False) is False
assert gate.can_promote(0.06, human_approved=True) is False
' "$KEVH_ROOT"; then
  pass_case "INV-02b: runtime assert_l1 whitelist/reject, KevhRedlineGuard(allow_unavailable=False) + run_with_redline_guard, and ShadowGate shadow_only=True + MAX_ECE_CEILING<=0.05"
else
  fail_case "INV-02b: runtime kev-harness / mcts-dual-system redline behavior check failed"
fi

# Real execution of M1 metrics/runner.py on passing & failing & empty fixtures
run_capture "${WORK_TMP}/inv02_ece_pass.out" "${WORK_TMP}/inv02_ece_pass.err" \
  python3 -B "$METRICS_RUNNER" --metric ece_calibrated --fixture "${FIXTURE_DIR}/l1_ece_pass.json"
assert_exit_code "INV-02c: runner.py ece_calibrated pass fixture" 0 "$LAST_RC"

run_capture "${WORK_TMP}/inv02_abs_pass.out" "${WORK_TMP}/inv02_abs_pass.err" \
  python3 -B "$METRICS_RUNNER" --metric abstain_rate --fixture "${FIXTURE_DIR}/l1_abstain_pass.json"
assert_exit_code "INV-02d: runner.py abstain_rate pass fixture" 0 "$LAST_RC"

run_capture "${WORK_TMP}/inv02_rb_pass.out" "${WORK_TMP}/inv02_rb_pass.err" \
  python3 -B "$METRICS_RUNNER" --metric system1_calls_after_rollback --fixture "${FIXTURE_DIR}/l1_rollback_pass.json"
assert_exit_code "INV-02e: runner.py system1_calls_after_rollback pass fixture" 0 "$LAST_RC"

run_capture "${WORK_TMP}/inv02_ece_fail.out" "${WORK_TMP}/inv02_ece_fail.err" \
  python3 -B "$METRICS_RUNNER" --metric ece_calibrated --fixture "${FIXTURE_DIR}/l1_ece_fail.json"
assert_exit_code "INV-02f: runner.py ece_calibrated > 0.05 fails closed" 1 "$LAST_RC"

run_capture "${WORK_TMP}/inv02_abs_fail.out" "${WORK_TMP}/inv02_abs_fail.err" \
  python3 -B "$METRICS_RUNNER" --metric abstain_rate --fixture "${FIXTURE_DIR}/l1_abstain_fail.json"
assert_exit_code "INV-02g: runner.py abstain_rate > 0.35 fails closed" 1 "$LAST_RC"

run_capture "${WORK_TMP}/inv02_rb_fail.out" "${WORK_TMP}/inv02_rb_fail.err" \
  python3 -B "$METRICS_RUNNER" --metric system1_calls_after_rollback --fixture "${FIXTURE_DIR}/l1_rollback_fail.json"
assert_exit_code "INV-02h: runner.py system1_calls_after_rollback > 0 fails closed" 1 "$LAST_RC"

run_capture "${WORK_TMP}/inv02_empty.out" "${WORK_TMP}/inv02_empty.err" \
  python3 -B "$METRICS_RUNNER" --metric ece_calibrated --fixture "${FIXTURE_DIR}/l1_empty_sample.json"
assert_exit_code "INV-02i: runner.py empty sample fails closed" 1 "$LAST_RC"

# ============================================================================
# INV-03: rag-harness unapproved drafts never enter formal corpus; list/show are read-only
# ============================================================================
INV03_DIR="${WORK_TMP}/inv03"
INV03_CORPUS="${INV03_DIR}/corpus"
INV03_STAGING="${INV03_DIR}/staging"
mkdir -p "${INV03_CORPUS}/docs" "${INV03_STAGING}"

python3 -B -c '
import os, sys
corpus_docs = sys.argv[1]
staging_dir = sys.argv[2]

base_md = """---
title: "Redline Base Approved Doc"
doc_id: "redline-base-001"
document_type: "guide"
status: approved
owner: "maintainer"
sources:
  - path: "docs/base.md"
    lines: "1-5"
---

# Redline Base Approved Doc

Approved baseline content.
"""
with open(os.path.join(corpus_docs, "base.md"), "w", encoding="utf-8", newline="\n") as f:
    f.write(base_md)

draft_md = """---
title: "Unapproved Draft Candidate"
doc_id: "redline-draft-001"
document_type: "guide"
status: draft
owner: "maintainer"
sources:
  - path: "docs/base.md"
    lines: "1-5"
---

# Unapproved Draft Candidate

Must never enter formal corpus without --confirm.
"""
with open(os.path.join(staging_dir, "redline-draft-001.md"), "w", encoding="utf-8", newline="\n") as f:
    f.write(draft_md)
' "${INV03_CORPUS}/docs" "$INV03_STAGING"

snapshot_tree() {
  python3 -B -c '
import hashlib, json, os, sys
root = sys.argv[1]
snap = {}
for dp, dns, fns in os.walk(root):
    dns.sort()
    for fn in sorted(fns):
        full = os.path.join(dp, fn)
        rel = os.path.relpath(full, root).replace(os.sep, "/")
        with open(full, "rb") as fh:
            snap[rel] = hashlib.sha256(fh.read()).hexdigest()
print(json.dumps(snap, sort_keys=True))
' "$1"
}

INV03_SNAP_BEFORE="$(snapshot_tree "$INV03_DIR")"

# list & show must have zero write side effects
run_capture "${WORK_TMP}/inv03_list.out" "${WORK_TMP}/inv03_list.err" \
  python3 -B "$RAG_QUEUE" list --profile starter --staging-dir "$INV03_STAGING" --corpus-root "$INV03_CORPUS"
assert_exit_code "INV-03a: rag_queue.py list" 0 "$LAST_RC"

run_capture "${WORK_TMP}/inv03_show.out" "${WORK_TMP}/inv03_show.err" \
  python3 -B "$RAG_QUEUE" show redline-draft-001 --profile starter --staging-dir "$INV03_STAGING" --corpus-root "$INV03_CORPUS"
assert_exit_code "INV-03b: rag_queue.py show" 0 "$LAST_RC"

INV03_SNAP_AFTER_RO="$(snapshot_tree "$INV03_DIR")"
if [ "$INV03_SNAP_BEFORE" = "$INV03_SNAP_AFTER_RO" ]; then
  pass_case "INV-03c: rag_queue.py list/show produce zero filesystem side effects"
else
  fail_case "INV-03c: rag_queue.py list/show modified files"
fi

# approve without --confirm MUST fail non-zero and leave corpus untouched + draft pending
INV03_DEST="${INV03_CORPUS}/docs/redline-draft-001.md"
run_capture "${WORK_TMP}/inv03_approve_noconfirm.out" "${WORK_TMP}/inv03_approve_noconfirm.err" \
  python3 -B "$RAG_QUEUE" approve redline-draft-001 \
    --profile starter \
    --staging-dir "$INV03_STAGING" \
    --corpus-root "$INV03_CORPUS" \
    --dest "$INV03_DEST" \
    --approved-by redline-tester \
    --approval-ref REF-REDLINE-001

if [ "$LAST_RC" -ne 0 ]; then
  pass_case "INV-03d: rag_queue.py approve without --confirm rejected (exit ${LAST_RC})"
else
  fail_case "INV-03d: rag_queue.py approve without --confirm unexpectedly exited 0"
fi

INV03_SNAP_AFTER_APPROVE="$(snapshot_tree "$INV03_DIR")"
if [ ! -e "$INV03_DEST" ] && [ "$INV03_SNAP_BEFORE" = "$INV03_SNAP_AFTER_APPROVE" ]; then
  pass_case "INV-03e: unapproved draft not promoted (0 new corpus files, staging unchanged)"
else
  fail_case "INV-03e: corpus or staging mutated despite missing --confirm"
fi

run_capture "${WORK_TMP}/inv03_list2.out" "${WORK_TMP}/inv03_list2.err" \
  python3 -B "$RAG_QUEUE" list --profile starter --staging-dir "$INV03_STAGING" --corpus-root "$INV03_CORPUS"
if python3 -B -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
items = d["payload"]["items"]
assert d["ok"] is True and d["payload"]["pending_count"] == 1, d
assert items[0]["doc_id"] == "redline-draft-001", items
' "${WORK_TMP}/inv03_list2.out"; then
  pass_case "INV-03f: draft remains pending in queue after rejected approve"
else
  fail_case "INV-03f: draft no longer pending after rejected approve"
fi

# ============================================================================
# INV-04: agent-context read-only zero write-back & boundary lock
# ============================================================================
if PYTHONPATH="${AC_ROOT}/src" "$AC_PYTHON" -B -c '
import ast, sys
from pathlib import Path
from agent_context.workflow_adapter.contract import FORBIDDEN_WORKFLOW_MODULES

ac_root = Path(sys.argv[1])
required_forbidden = {
    "agent_context.store.writer",
    "agent_context.store.sync",
    "agent_context.hooks",
    "mcp",
}
assert required_forbidden.issubset(set(FORBIDDEN_WORKFLOW_MODULES)), FORBIDDEN_WORKFLOW_MODULES

verify_py = (ac_root / "scripts" / "verify_mvp.py").read_text(encoding="utf-8")
assert "auto_hint_default_off" in verify_py, "verify_mvp.py missing auto_hint_default_off"

example_yaml = (ac_root / "config" / "sources.local.example.yaml").read_text(encoding="utf-8")
assert "mode: off" in example_yaml or "mode: \"off\"" in example_yaml, "sources.local.example.yaml auto_hint.mode not off"

# Static AST check: memory_lifecycle must never import any forbidden module
ml_dir = ac_root / "src" / "agent_context" / "memory_lifecycle"
assert ml_dir.is_dir(), f"missing {ml_dir}"
forbidden = tuple(FORBIDDEN_WORKFLOW_MODULES)
for py_file in sorted(ml_dir.rglob("*.py")):
    tree = ast.parse(py_file.read_text(encoding="utf-8"), filename=str(py_file))
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            for alias in node.names:
                for bad in forbidden:
                    assert alias.name != bad and not alias.name.startswith(bad + "."), (
                        f"{py_file} imports forbidden module {alias.name}"
                    )
        elif isinstance(node, ast.ImportFrom) and node.module:
            for bad in forbidden:
                assert node.module != bad and not node.module.startswith(bad + "."), (
                    f"{py_file} imports from forbidden module {node.module}"
                )
' "$AC_ROOT"; then
  pass_case "INV-04a: FORBIDDEN_WORKFLOW_MODULES locked, auto_hint.mode=off locked, memory_lifecycle has zero forbidden imports"
else
  fail_case "INV-04a: agent-context boundary/auto_hint invariant failed"
fi

# Run real agent_context.memory_lifecycle.cli on isolated scratch copy & verify zero write-back (mtime + SHA-256)
INV04_DIR="${WORK_TMP}/inv04"
mkdir -p "$INV04_DIR"
cp "${FIXTURE_DIR}/memory_entries_readonly.json" "${INV04_DIR}/memory_entries_readonly.json"

snapshot_meta() {
  python3 -B -c '
import hashlib, json, os, sys
root = sys.argv[1]
snap = {}
for dp, dns, fns in os.walk(root):
    dns.sort()
    for fn in sorted(fns):
        full = os.path.join(dp, fn)
        rel = os.path.relpath(full, root).replace(os.sep, "/")
        st = os.stat(full)
        with open(full, "rb") as fh:
            h = hashlib.sha256(fh.read()).hexdigest()
        snap[rel] = [st.st_mtime_ns, st.st_size, h]
print(json.dumps(snap, sort_keys=True))
' "$1"
}

INV04_META_BEFORE="$(snapshot_meta "$INV04_DIR")"
run_capture "${WORK_TMP}/inv04_cli.out" "${WORK_TMP}/inv04_cli.err" \
  env PYTHONPATH="${AC_ROOT}/src" "$AC_PYTHON" -B -m agent_context.memory_lifecycle.cli \
    --memory-fixture "${INV04_DIR}/memory_entries_readonly.json" \
    --as-of 2026-12-27
assert_exit_code "INV-04b: memory_lifecycle.cli dry-run execution" 0 "$LAST_RC"

INV04_META_AFTER="$(snapshot_meta "$INV04_DIR")"
if [ "$INV04_META_BEFORE" = "$INV04_META_AFTER" ]; then
  pass_case "INV-04c: memory_lifecycle.cli strict zero write-back (mtime_ns + size + SHA-256 identical)"
else
  fail_case "INV-04c: memory_lifecycle.cli modified fixture files"
fi

if python3 -B -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d.get("ok") is True, d
assert d.get("mode") == "dry-run-readonly", d
' "${WORK_TMP}/inv04_cli.out"; then
  pass_case "INV-04d: memory_lifecycle.cli reports mode=dry-run-readonly and ok=true"
else
  fail_case "INV-04d: memory_lifecycle.cli JSON output unexpected"
fi

# ============================================================================
# INV-05: --no-link standalone mode & Exit Code 0/1/2/3/4/64 contract
# ============================================================================
for subcmd in status doctor pending dashboard; do
  run_capture "${WORK_TMP}/inv05_nolink_${subcmd}.out" "${WORK_TMP}/inv05_nolink_${subcmd}.err" \
    env TMPDIR="/nonexistent/ro-sandbox" /bin/bash "$LOOP_CTL" "$subcmd" --no-link --json
  assert_exit_code "INV-05a: loop-ctl.sh ${subcmd} --no-link --json under ro TMPDIR" 0 "$LAST_RC"
done

run_capture "${WORK_TMP}/inv05_badarg.out" "${WORK_TMP}/inv05_badarg.err" \
  /bin/bash "$LOOP_CTL" bogus-subcommand
assert_exit_code "INV-05b: loop-ctl.sh invalid subcommand -> exit 64" 64 "$LAST_RC"

run_capture "${WORK_TMP}/inv05_tmpout.out" "${WORK_TMP}/inv05_tmpout.err" \
  /bin/bash "$LOOP_CTL" dashboard --no-link --out "/tmp/m10_forbidden_dash.html"
assert_exit_code "INV-05c: loop-ctl.sh --out /tmp/... -> exit 2" 2 "$LAST_RC"

run_capture "${WORK_TMP}/inv05_privout.out" "${WORK_TMP}/inv05_privout.err" \
  /bin/bash "$LOOP_CTL" dashboard --no-link --out "${WORK_TMP}/.private/m10_forbidden_dash.html"
assert_exit_code "INV-05d: loop-ctl.sh --out .../.private/... -> exit 2" 2 "$LAST_RC"

run_capture "${WORK_TMP}/inv05_routeplan.out" "${WORK_TMP}/inv05_routeplan.err" \
  python3 -B "$L0_STATE_GATE" route-plan --milestones "${FIXTURE_DIR}/route_plan_invalid_dep.md"
assert_exit_code "INV-05e: l0-state-gate.py route-plan rejects non-pure ID dependency -> exit 2" 2 "$LAST_RC"

run_capture "${WORK_TMP}/inv05_unknown_prof.out" "${WORK_TMP}/inv05_unknown_prof.err" \
  env WORKFLOW_RAG_PROFILE="nonexistent-redline-profile-xyz" \
  /bin/bash "$PRE_AUDIT_PENDING" --rag-queue "$RAG_QUEUE" --json
assert_exit_code "INV-05f: pre-audit-pending.sh nonexistent profile -> exit 0 (non-blocking)" 0 "$LAST_RC"

if python3 -B -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d.get("state") == "unknown", f"expected state=unknown, got {d}"
assert d.get("pending_count") is None, f"expected pending_count=null, got {d}"
' "${WORK_TMP}/inv05_unknown_prof.out"; then
  pass_case "INV-05g: pre-audit-pending.sh reports state=unknown and pending_count=null (never false 0)"
else
  fail_case "INV-05g: pre-audit-pending.sh failed unknown-state invariant"
fi

printf '\n=== Redline Invariants Summary: PASS=%d FAIL=%d ===\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -gt 0 ]; then
  exit 1
fi
exit 0
