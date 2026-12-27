#!/usr/bin/env bash
# BDD/TDD verification suite for scripts/loop-ctl.sh (macOS /bin/bash 3.2+).
set -euo pipefail

export LC_ALL=C
export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd -P)"
LOOP_CTL="${REPO_ROOT}/scripts/loop-ctl.sh"
FIXTURE_DIR="${REPO_ROOT}/tests/fixtures/loop_ctl"

SCRATCH_BASE="${REPO_ROOT}/.scratch"
mkdir -p "$SCRATCH_BASE"
WORK_TMP="${SCRATCH_BASE}/test_loop_ctl_$$"
mkdir -p "$WORK_TMP"

cleanup() {
  rm -rf "$WORK_TMP"
  rmdir "$SCRATCH_BASE" 2>/dev/null || true
}
trap cleanup EXIT

PASS_COUNT=0
FAIL_COUNT=0

pass_case() {
  printf '[PASS] %s\n' "$1"
  PASS_COUNT=$((PASS_COUNT + 1))
}

fail_case() {
  printf '[FAIL] %s\n' "$1" >&2
  FAIL_COUNT=$((FAIL_COUNT + 1))
}

assert_no_host_path_leak() {
  local label="$1"
  local content_file="$2"
  if grep -Fq -- "/Users/" "$content_file" || grep -Fq -- "/home/" "$content_file"; then
    fail_case "${label}: leaked host absolute path (/Users/ or /home/)"
    return 1
  fi
  if [ -n "${HOME:-}" ] && grep -Fq -- "$HOME" "$content_file"; then
    fail_case "${label}: leaked \$HOME path"
    return 1
  fi
  pass_case "${label}: zero host path leak"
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

# Ensure fixture shell scripts are executable
chmod +x \
  "${FIXTURE_DIR}/mock_workflow/teamwork-workflow/skill/scripts/pre-audit-pending.sh" \
  "${FIXTURE_DIR}/mock_workflow/lib/wf-dispatch.sh" \
  "${FIXTURE_DIR}/mock_kevh/scripts/run_all.sh" \
  "${FIXTURE_DIR}/mock_kevh/scripts/health_check.sh"

# ============================================================================
# SC-01: Bash 3.2 syntax check & CLI usage / exit 64 contract
# ============================================================================
if /bin/bash -n "$LOOP_CTL"; then
  pass_case "SC-01a: bash -n scripts/loop-ctl.sh"
else
  fail_case "SC-01a: bash -n scripts/loop-ctl.sh failed"
fi

run_capture "${WORK_TMP}/sc01_help.out" "${WORK_TMP}/sc01_help.err" /bin/bash "$LOOP_CTL" --help
assert_exit_code "SC-01b: --help" 0 "$LAST_RC"

run_capture "${WORK_TMP}/sc01_nosub.out" "${WORK_TMP}/sc01_nosub.err" /bin/bash "$LOOP_CTL"
assert_exit_code "SC-01c: missing subcommand" 64 "$LAST_RC"

run_capture "${WORK_TMP}/sc01_badsub.out" "${WORK_TMP}/sc01_badsub.err" /bin/bash "$LOOP_CTL" bogus-cmd
assert_exit_code "SC-01d: unknown subcommand" 64 "$LAST_RC"

run_capture "${WORK_TMP}/sc01_badopt.out" "${WORK_TMP}/sc01_badopt.err" /bin/bash "$LOOP_CTL" status --unknown-flag
assert_exit_code "SC-01e: unknown option" 64 "$LAST_RC"

run_capture "${WORK_TMP}/sc01_missingval.out" "${WORK_TMP}/sc01_missingval.err" /bin/bash "$LOOP_CTL" status --workflow-root
assert_exit_code "SC-01f: missing option value" 64 "$LAST_RC"

run_capture "${WORK_TMP}/sc01_baddate.out" "${WORK_TMP}/sc01_baddate.err" /bin/bash "$LOOP_CTL" status --no-link --as-of 2026-02-30
assert_exit_code "SC-01g: invalid --as-of date" 64 "$LAST_RC"

# ============================================================================
# SC-02: --no-link standalone mode (no external reads, no writes, exit 0)
# ============================================================================
POISON_CONF="${WORK_TMP}/nonexistent-roles.conf"
for cmd in status doctor pending dashboard; do
  out_f="${WORK_TMP}/sc02_${cmd}.out"
  err_f="${WORK_TMP}/sc02_${cmd}.err"
  WORKFLOW_CONFIG="$POISON_CONF" run_capture "$out_f" "$err_f" /bin/bash "$LOOP_CTL" "$cmd" --no-link --json
  assert_exit_code "SC-02 (${cmd} --no-link --json)" 0 "$LAST_RC"
  assert_no_host_path_leak "SC-02 (${cmd} --no-link)" "$out_f"
done

python3 -B - "${WORK_TMP}/sc02_status.out" "${WORK_TMP}/sc02_doctor.out" "${WORK_TMP}/sc02_pending.out" "${WORK_TMP}/sc02_dashboard.out" <<'PY'
import json, sys

st = json.load(open(sys.argv[1]))
assert st["schema"] == "loop-status/1"
assert st["ok"] is True
assert st["mode"] == "no-link"
assert st["pending_approvals"]["state"] == "unavailable"
assert st["pending_approvals"]["count"] is None
for k in ("workflow", "rag-harness", "agent-context", "kev-harness", "mcts-dual-system"):
    assert st["subsystems"][k]["status"] == "standalone", k

doc = json.load(open(sys.argv[2]))
assert doc["schema"] == "loop-doctor/1"
assert doc["mode"] == "no-link"
assert doc["summary"]["standalone"] == 5

pend = json.load(open(sys.argv[3]))
assert pend["mode"] == "no-link"
assert pend["pending_approvals"]["state"] == "unavailable"
assert pend["pending_approvals"]["count"] is None

dash = json.load(open(sys.argv[4]))
assert dash["schema"] == "loop-dashboard/1"
assert dash["mode"] == "no-link"
assert dash["written"] is False
assert len(dash["dimensions"]) == 5
PY
pass_case "SC-02: --no-link JSON contracts verified"

# ============================================================================
# SC-03: All 5 subsystems available via fixtures (As-Is + To-Be/Shadow)
# ============================================================================
MOCK_WF="${FIXTURE_DIR}/mock_workflow"
MOCK_RAG="${FIXTURE_DIR}/mock_rag"
MOCK_AC="${FIXTURE_DIR}/mock_ac"
MOCK_KEVH="${FIXTURE_DIR}/mock_kevh"
MOCK_MCTS="${FIXTURE_DIR}/mock_mcts"
MOCK_MEM_JSON="${FIXTURE_DIR}/memory_sample.json"
SYS_PY="$(command -v python3)"

MOCK_PENDING_MODE="count" KEVH_L1_ENABLED="0" run_capture \
  "${WORK_TMP}/sc03_status.out" "${WORK_TMP}/sc03_status.err" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" \
  --rag-root "$MOCK_RAG" \
  --ac-root "$MOCK_AC" \
  --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" \
  --kevh-root "$MOCK_KEVH" \
  --mcts-root "$MOCK_MCTS" \
  --as-of 2026-12-27
assert_exit_code "SC-03a: status all available" 0 "$LAST_RC"
assert_no_host_path_leak "SC-03a: status all available" "${WORK_TMP}/sc03_status.out"

python3 -B - "${WORK_TMP}/sc03_status.out" <<'PY'
import json, sys
st = json.load(open(sys.argv[1]))
assert st["schema"] == "loop-status/1"
assert st["ok"] is True
assert st["mode"] == "linked"
assert st["as_of"] == "2026-12-27"
subs = st["subsystems"]
assert subs["workflow"]["stage"] == "As-Is"
assert subs["workflow"]["status"] == "available"
assert subs["workflow"]["capabilities"]["triage"] == "available"
assert subs["workflow"]["capabilities"]["circuit_breaker"] == "available"
assert subs["workflow"]["capabilities"]["state_gate"] == "available"
assert subs["workflow"]["capabilities"]["pending_surface"] == "available"
assert subs["rag-harness"]["stage"] == "As-Is"
assert subs["rag-harness"]["status"] == "available"
assert subs["agent-context"]["stage"] == "As-Is"
assert subs["agent-context"]["status"] == "available"
assert subs["agent-context"]["stale_count"] == 1
assert subs["agent-context"]["conflict_count"] == 1
assert subs["agent-context"]["draft_candidate_count"] == 1
assert subs["agent-context"]["total_entries"] == 3
assert subs["kev-harness"]["stage"] == "To-Be/Shadow"
assert subs["kev-harness"]["status"] == "shadow"
assert subs["mcts-dual-system"]["stage"] == "To-Be/Shadow"
assert subs["mcts-dual-system"]["status"] == "shadow"
assert st["pending_approvals"]["state"] == "count"
assert st["pending_approvals"]["count"] == 2
assert st["pending_approvals"]["reason"] is None
PY
pass_case "SC-03a: status JSON all available verified"

run_capture "${WORK_TMP}/sc03_doctor.out" "${WORK_TMP}/sc03_doctor.err" \
  /bin/bash "$LOOP_CTL" doctor --json \
  --workflow-root "$MOCK_WF" \
  --rag-root "$MOCK_RAG" \
  --ac-root "$MOCK_AC" \
  --ac-python "$SYS_PY" \
  --kevh-root "$MOCK_KEVH" \
  --mcts-root "$MOCK_MCTS"
assert_exit_code "SC-03b: doctor all available" 0 "$LAST_RC"
assert_no_host_path_leak "SC-03b: doctor all available" "${WORK_TMP}/sc03_doctor.out"

python3 -B - "${WORK_TMP}/sc03_doctor.out" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
assert doc["schema"] == "loop-doctor/1"
assert doc["summary"]["healthy"] == 5
assert doc["summary"]["unavailable"] == 0
PY
pass_case "SC-03b: doctor summary healthy==5 verified"

# ============================================================================
# SC-04: pending 4-state contract (count / zero / unavailable / unknown)
#        both via pre-audit-pending.sh and direct rag_queue.py fallback
# ============================================================================
for pmode in count zero unavailable unknown_exit unknown_bad_json unknown_state; do
  MOCK_PENDING_MODE="$pmode" run_capture \
    "${WORK_TMP}/sc04_pre_${pmode}.out" "${WORK_TMP}/sc04_pre_${pmode}.err" \
    /bin/bash "$LOOP_CTL" pending --json --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG"
  assert_exit_code "SC-04a: pending via pre-audit-pending (${pmode})" 0 "$LAST_RC"
  assert_no_host_path_leak "SC-04a: pending (${pmode})" "${WORK_TMP}/sc04_pre_${pmode}.out"
done

for rmode in count zero unavailable unknown_fail unknown_bad_json; do
  MOCK_RAG_QUEUE_MODE="$rmode" run_capture \
    "${WORK_TMP}/sc04_rq_${rmode}.out" "${WORK_TMP}/sc04_rq_${rmode}.err" \
    /bin/bash "$LOOP_CTL" pending --json --workflow-root "${WORK_TMP}/no-such-wf" --rag-root "$MOCK_RAG"
  assert_exit_code "SC-04b: pending via rag_queue.py (${rmode})" 0 "$LAST_RC"
  assert_no_host_path_leak "SC-04b: pending rag_queue (${rmode})" "${WORK_TMP}/sc04_rq_${rmode}.out"
done

python3 -B - "$WORK_TMP" <<'PY'
import json, os, sys
base = sys.argv[1]

def load(name):
    return json.load(open(os.path.join(base, name)))["pending_approvals"]

assert load("sc04_pre_count.out")["state"] == "count"
assert load("sc04_pre_count.out")["count"] == 2
assert load("sc04_pre_zero.out")["state"] == "zero"
assert load("sc04_pre_zero.out")["count"] == 0
assert load("sc04_pre_unavailable.out")["state"] == "unavailable"
assert load("sc04_pre_unavailable.out")["count"] is None

for unk in ("sc04_pre_unknown_exit.out", "sc04_pre_unknown_bad_json.out", "sc04_pre_unknown_state.out"):
    d = load(unk)
    assert d["state"] == "unknown", (unk, d)
    assert d["count"] is None, (unk, d)  # Must NEVER report 0 on failure!

assert load("sc04_rq_count.out")["state"] == "count"
assert load("sc04_rq_count.out")["count"] == 3
assert load("sc04_rq_zero.out")["state"] == "zero"
assert load("sc04_rq_zero.out")["count"] == 0
assert load("sc04_rq_unavailable.out")["state"] == "unavailable"
assert load("sc04_rq_unavailable.out")["count"] is None

for unk in ("sc04_rq_unknown_fail.out", "sc04_rq_unknown_bad_json.out"):
    d = load(unk)
    assert d["state"] == "unknown", (unk, d)
    assert d["count"] is None, (unk, d)
PY
pass_case "SC-04: pending 4-state contract & never-0-on-failure verified"

# ============================================================================
# SC-05: Partial unavailable & all missing graceful degradation (exit 0)
# ============================================================================
MOCK_PENDING_MODE="zero" MOCK_AC_MODE="fail" run_capture \
  "${WORK_TMP}/sc05_partial.out" "${WORK_TMP}/sc05_partial.err" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" \
  --rag-root "$MOCK_RAG" \
  --ac-root "$MOCK_AC" \
  --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" \
  --kevh-root "${WORK_TMP}/missing-kevh" \
  --mcts-root "${WORK_TMP}/missing-mcts"
assert_exit_code "SC-05a: partial unavailable + failing ac" 0 "$LAST_RC"
assert_no_host_path_leak "SC-05a: partial unavailable" "${WORK_TMP}/sc05_partial.out"

python3 -B - "${WORK_TMP}/sc05_partial.out" <<'PY'
import json, sys
st = json.load(open(sys.argv[1]))
subs = st["subsystems"]
assert subs["workflow"]["status"] == "available"
assert subs["rag-harness"]["status"] == "available"
assert subs["agent-context"]["status"] == "unknown"
assert subs["agent-context"]["stale_count"] is None
assert subs["agent-context"]["conflict_count"] is None
assert subs["kev-harness"]["status"] == "unavailable"
assert subs["mcts-dual-system"]["status"] == "unavailable"
assert st["pending_approvals"]["state"] == "zero"
assert st["pending_approvals"]["count"] == 0
PY
pass_case "SC-05a: partial unavailable & ac unknown verified"

run_capture "${WORK_TMP}/sc05_allmiss.out" "${WORK_TMP}/sc05_allmiss.err" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "${WORK_TMP}/m1" \
  --rag-root "${WORK_TMP}/m2" \
  --ac-root "${WORK_TMP}/m3" \
  --kevh-root "${WORK_TMP}/m4" \
  --mcts-root "${WORK_TMP}/m5"
assert_exit_code "SC-05b: all missing" 0 "$LAST_RC"
assert_no_host_path_leak "SC-05b: all missing" "${WORK_TMP}/sc05_allmiss.out"

python3 -B - "${WORK_TMP}/sc05_allmiss.out" <<'PY'
import json, sys
st = json.load(open(sys.argv[1]))
for k in ("workflow", "rag-harness", "agent-context", "kev-harness", "mcts-dual-system"):
    assert st["subsystems"][k]["status"] == "unavailable", k
assert st["pending_approvals"]["state"] == "unavailable"
assert st["pending_approvals"]["count"] is None
PY
pass_case "SC-05b: all missing graceful degradation verified"

# ============================================================================
# SC-06: Offline single-page HTML dashboard (zero http/https, zero /Users/)
# ============================================================================
DASH_HTML="${WORK_TMP}/dashboard.html"
MOCK_PENDING_MODE="count" run_capture \
  "${WORK_TMP}/sc06_dash.out" "${WORK_TMP}/sc06_dash.err" \
  /bin/bash "$LOOP_CTL" dashboard --out "$DASH_HTML" --json \
  --workflow-root "$MOCK_WF" \
  --rag-root "$MOCK_RAG" \
  --ac-root "$MOCK_AC" \
  --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" \
  --kevh-root "$MOCK_KEVH" \
  --mcts-root "$MOCK_MCTS" \
  --as-of 2026-12-27
assert_exit_code "SC-06: dashboard --out --json" 0 "$LAST_RC"
assert_no_host_path_leak "SC-06: dashboard stdout" "${WORK_TMP}/sc06_dash.out"
assert_no_host_path_leak "SC-06: dashboard html" "$DASH_HTML"

if grep -Eiq 'https?://' "$DASH_HTML"; then
  fail_case "SC-06: dashboard HTML contains external http(s):// URL"
else
  pass_case "SC-06: dashboard HTML has zero http(s):// external resources"
fi

python3 -B - "$DASH_HTML" "${WORK_TMP}/sc06_dash.out" <<'PY'
import json, sys
html_text = open(sys.argv[1], encoding="utf-8").read()
for token in ("<!DOCTYPE html>", "<style>", "感受", "記憶", "反射", "經驗", "學習", "Pending RAG Approvals: 2", "As-Is", "To-Be/Shadow"):
    assert token in html_text, f"missing {token} in HTML"

payload = json.load(open(sys.argv[2], encoding="utf-8"))
assert payload["schema"] == "loop-dashboard/1"
assert payload["written"] is True
assert payload["out_name"] == "dashboard.html"
assert len(payload["dimensions"]) == 5
PY
pass_case "SC-06: dashboard HTML content & JSON verified"

# ============================================================================
# SC-07: --out security boundary checks (exit 2 for /tmp and .private)
# ============================================================================
run_capture "${WORK_TMP}/sc07_tmp.out" "${WORK_TMP}/sc07_tmp.err" \
  /bin/bash "$LOOP_CTL" dashboard --no-link --out "/tmp/forbidden-loop-dash-$$.html"
assert_exit_code "SC-07a: reject --out /tmp/..." 2 "$LAST_RC"
if [ -e "/tmp/forbidden-loop-dash-$$.html" ]; then
  fail_case "SC-07a: file should not exist in /tmp"
else
  pass_case "SC-07a: no file written to /tmp"
fi

run_capture "${WORK_TMP}/sc07_priv.out" "${WORK_TMP}/sc07_priv.err" \
  /bin/bash "$LOOP_CTL" dashboard --no-link --out "${WORK_TMP}/.private/dash.html"
assert_exit_code "SC-07b: reject --out .../.private/..." 2 "$LAST_RC"

mkdir -p "${WORK_TMP}/some_dir"
run_capture "${WORK_TMP}/sc07_dir.out" "${WORK_TMP}/sc07_dir.err" \
  /bin/bash "$LOOP_CTL" dashboard --no-link --out "${WORK_TMP}/some_dir"
assert_exit_code "SC-07c: reject --out existing directory" 2 "$LAST_RC"

# ============================================================================
# SC-08: Read-only smoke test against real sibling repos if present
# ============================================================================
REAL_BASE=""
for cand in "${REPO_ROOT}/.." "${REPO_ROOT}/../../../.."; do
  if [ -d "${cand}/workflow" ] && [ -d "${cand}/rag-harness" ]; then
    REAL_BASE="$(cd "$cand" && pwd -P)"
    break
  fi
done
if [ -n "$REAL_BASE" ]; then
  KEV_HARNESS_PRIVATE_DIR="" run_capture \
    "${WORK_TMP}/sc08_real.out" "${WORK_TMP}/sc08_real.err" \
    /bin/bash "$LOOP_CTL" status --json \
    --workflow-root "${REAL_BASE}/workflow" \
    --rag-root "${REAL_BASE}/rag-harness" \
    --ac-root "${REAL_BASE}/project/agent-context-mcp-server" \
    --kevh-root "${REAL_BASE}/kev-harness" \
    --mcts-root "${REAL_BASE}/mcts-dual-system"
  assert_exit_code "SC-08: real sibling repos status --json" 0 "$LAST_RC"
  assert_no_host_path_leak "SC-08: real sibling repos status" "${WORK_TMP}/sc08_real.out"
  python3 -B - "${WORK_TMP}/sc08_real.out" <<'PY'
import json, sys
st = json.load(open(sys.argv[1]))
assert st["schema"] == "loop-status/1"
assert st["ok"] is True
assert st["subsystems"]["workflow"]["status"] == "available"
assert st["subsystems"]["kev-harness"]["status"] == "shadow"
assert st["subsystems"]["mcts-dual-system"]["status"] == "shadow"
assert st["pending_approvals"]["state"] in ("count", "zero", "unavailable", "unknown")
PY
  pass_case "SC-08: real sibling repos read-only smoke verified"
fi

printf '\nSummary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -ne 0 ]; then
  exit 1
fi
exit 0
