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

if grep -q '<<' "$LOOP_CTL"; then
  fail_case "SC-01h: scripts/loop-ctl.sh still contains heredoc (<<)"
else
  pass_case "SC-01h: zero heredocs in scripts/loop-ctl.sh"
fi

TMPDIR="/nonexistent/ro-sandbox" run_capture "${WORK_TMP}/sc01_ro_tmp.out" "${WORK_TMP}/sc01_ro_tmp.err" \
  /bin/bash "$LOOP_CTL" status --no-link --json
assert_exit_code "SC-01i: execute with non-writable TMPDIR (no heredoc temp files)" 0 "$LAST_RC"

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
# Compatibility evolution (M9 / Contract C3): SC-03a passes no --rag-db and mock_ac
# does not report rag_available=True; previously conflict_count returned 1 unconditionally.
# M9 requires conflict_count=None with conflict_reason/reason="rag_db_unavailable" when
# RAG DB is unprovided/unreadable or rag_available != True.
assert subs["agent-context"]["rag_available"] is False
assert subs["agent-context"]["conflict_count"] is None
assert subs["agent-context"]["conflict_reason"] == "rag_db_unavailable"
assert subs["agent-context"]["reason"] == "rag_db_unavailable"
assert subs["agent-context"]["draft_candidate_count"] == 1
assert subs["agent-context"]["total_entries"] == 3
assert subs["kev-harness"]["stage"] == "To-Be/Shadow"
assert subs["kev-harness"]["status"] == "shadow"
assert subs["kev-harness"]["l1_enabled"] is False
assert subs["kev-harness"]["entrypoints_available"] is True
assert subs["kev-harness"]["active_traffic_allowed"] is False
assert subs["kev-harness"]["node_effective_modes"] == {
    "WF-01": "l2_only",
    "WF-03": "l2_only",
    "WF-08": "l2_only",
    "WF-12": "l2_only",
    "WF-15": "l2_only",
}
assert subs["mcts-dual-system"]["stage"] == "To-Be/Shadow"
assert subs["mcts-dual-system"]["status"] == "shadow"
assert st["pending_approvals"]["state"] == "count"
assert st["pending_approvals"]["count"] == 2
assert st["pending_approvals"]["reason"] is None
PY
pass_case "SC-03a: status JSON all available verified"

# Compatibility evolution (M9 / Contract C3):
# Previously SC-03b asserted summary.healthy == 5 based solely on entrypoint presence.
# M9 splits entrypoints_ready (script entrypoints) from data_sources_configured
# (rag-harness staging dir + agent-context memory source) and redefines healthy as
# "entrypoint ready AND no unconfigured observation data source gap".
SC03_EMPTY_HOME="${WORK_TMP}/sc03_empty_home"
mkdir -p "$SC03_EMPTY_HOME"
run_capture "${WORK_TMP}/sc03_doctor.out" "${WORK_TMP}/sc03_doctor.err" \
  env -u WORKFLOW_RAG_STAGING_DIR -u LOOP_CTL_AC_MEMORY_DIR -u LOOP_CTL_AC_MEMORY_FIXTURE \
  HOME="$SC03_EMPTY_HOME" LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1 \
  /bin/bash "$LOOP_CTL" doctor --json \
  --workflow-root "$MOCK_WF" \
  --rag-root "$MOCK_RAG" \
  --ac-root "$MOCK_AC" \
  --ac-python "$SYS_PY" \
  --kevh-root "$MOCK_KEVH" \
  --mcts-root "$MOCK_MCTS"
assert_exit_code "SC-03b: doctor entrypoints ready, data sources unconfigured" 0 "$LAST_RC"
assert_no_host_path_leak "SC-03b: doctor unconfigured sources" "${WORK_TMP}/sc03_doctor.out"

python3 -B - "${WORK_TMP}/sc03_doctor.out" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
assert doc["schema"] == "loop-doctor/1"
s = doc["summary"]
assert s["entrypoints_ready"] == 5, s
assert s["data_sources_configured"] == 0, s
assert s["healthy"] == 3 and s["healthy"] < 5, s
assert s["unavailable"] == 0, s
assert s["unconfigured_sources"] == [
    "agent-context:memory_source_unconfigured",
    "rag-harness:staging_dir_unavailable",
], s
PY
pass_case "SC-03b: doctor summary splits entrypoints_ready=5 vs healthy=3 when data sources unconfigured"

SC03_STAGING="${WORK_TMP}/sc03_staging"
mkdir -p "$SC03_STAGING"
run_capture "${WORK_TMP}/sc03c_doctor.out" "${WORK_TMP}/sc03c_doctor.err" \
  env -u WORKFLOW_RAG_STAGING_DIR -u LOOP_CTL_AC_MEMORY_DIR -u LOOP_CTL_AC_MEMORY_FIXTURE \
  HOME="$SC03_EMPTY_HOME" LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1 \
  /bin/bash "$LOOP_CTL" doctor --json \
  --workflow-root "$MOCK_WF" \
  --rag-root "$MOCK_RAG" \
  --staging-dir "$SC03_STAGING" \
  --ac-root "$MOCK_AC" \
  --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" \
  --kevh-root "$MOCK_KEVH" \
  --mcts-root "$MOCK_MCTS"
assert_exit_code "SC-03c: doctor all entrypoints & data sources configured" 0 "$LAST_RC"
assert_no_host_path_leak "SC-03c: doctor all configured" "${WORK_TMP}/sc03c_doctor.out"

python3 -B - "${WORK_TMP}/sc03c_doctor.out" <<'PY'
import json, sys
doc = json.load(open(sys.argv[1]))
assert doc["schema"] == "loop-doctor/1"
s = doc["summary"]
assert s["entrypoints_ready"] == 5, s
assert s["data_sources_configured"] == 2, s
assert s["healthy"] == 5, s
assert s["unavailable"] == 0, s
assert s["unconfigured_sources"] == [], s
PY
pass_case "SC-03c: doctor summary healthy==5 and unconfigured_sources==[] when all sources configured"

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
# SC-04c: Regression for WORKFLOW_RAG_PROFILE & WORKFLOW_RAG_CORPUS_ROOT forwarding
# ============================================================================
EMPTY_STAGING="${WORK_TMP}/empty_staging"
CORPUS_DIR="${WORK_TMP}/corpus_dir"
VALID_PROFILE="${WORK_TMP}/valid_profile.json"
mkdir -p "$EMPTY_STAGING" "$CORPUS_DIR"
printf '{"project_id":"test"}\n' > "$VALID_PROFILE"

MOCK_PENDING_MODE="respect_env_and_args" \
WORKFLOW_RAG_PROFILE="/nonexistent/profile.json" \
WORKFLOW_RAG_CORPUS_ROOT="$CORPUS_DIR" \
MOCK_EXPECT_ARG_PROFILE="/nonexistent/profile.json" \
MOCK_EXPECT_ENV_PROFILE="/nonexistent/profile.json" \
MOCK_EXPECT_ARG_CORPUS="$CORPUS_DIR" \
MOCK_EXPECT_ENV_CORPUS="$CORPUS_DIR" \
  run_capture "${WORK_TMP}/sc04c_pre_badprof.out" "${WORK_TMP}/sc04c_pre_badprof.err" \
  /bin/bash "$LOOP_CTL" pending --json --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" --staging-dir "$EMPTY_STAGING"
assert_exit_code "SC-04c1: pre-audit-pending preserves bad WORKFLOW_RAG_PROFILE" 0 "$LAST_RC"
assert_no_host_path_leak "SC-04c1: pre-audit-pending bad profile" "${WORK_TMP}/sc04c_pre_badprof.out"

MOCK_RAG_QUEUE_MODE="respect_args" \
WORKFLOW_RAG_PROFILE="/nonexistent/profile.json" \
WORKFLOW_RAG_CORPUS_ROOT="$CORPUS_DIR" \
MOCK_EXPECT_ARG_PROFILE="/nonexistent/profile.json" \
MOCK_EXPECT_ARG_CORPUS="$CORPUS_DIR" \
  run_capture "${WORK_TMP}/sc04c_rq_badprof.out" "${WORK_TMP}/sc04c_rq_badprof.err" \
  /bin/bash "$LOOP_CTL" pending --json --workflow-root "${WORK_TMP}/no-such-wf" --rag-root "$MOCK_RAG" --staging-dir "$EMPTY_STAGING"
assert_exit_code "SC-04c2: rag_queue fallback forwards bad WORKFLOW_RAG_PROFILE" 0 "$LAST_RC"
assert_no_host_path_leak "SC-04c2: rag_queue bad profile" "${WORK_TMP}/sc04c_rq_badprof.out"

MOCK_PENDING_MODE="respect_env_and_args" \
WORKFLOW_RAG_PROFILE="$VALID_PROFILE" \
WORKFLOW_RAG_CORPUS_ROOT="$CORPUS_DIR" \
  run_capture "${WORK_TMP}/sc04c_pre_okprof.out" "${WORK_TMP}/sc04c_pre_okprof.err" \
  /bin/bash "$LOOP_CTL" pending --json --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" --staging-dir "$EMPTY_STAGING"
assert_exit_code "SC-04c3: pre-audit-pending valid profile + empty staging -> zero" 0 "$LAST_RC"

MOCK_RAG_QUEUE_MODE="respect_args" \
WORKFLOW_RAG_PROFILE="$VALID_PROFILE" \
WORKFLOW_RAG_CORPUS_ROOT="$CORPUS_DIR" \
  run_capture "${WORK_TMP}/sc04c_rq_okprof.out" "${WORK_TMP}/sc04c_rq_okprof.err" \
  /bin/bash "$LOOP_CTL" pending --json --workflow-root "${WORK_TMP}/no-such-wf" --rag-root "$MOCK_RAG" --staging-dir "$EMPTY_STAGING"
assert_exit_code "SC-04c4: rag_queue fallback valid profile + empty staging -> zero" 0 "$LAST_RC"

python3 -B - "$WORK_TMP" <<'PY'
import json, os, sys
base = sys.argv[1]
def load(name):
    return json.load(open(os.path.join(base, name)))["pending_approvals"]

for bad in ("sc04c_pre_badprof.out", "sc04c_rq_badprof.out"):
    d = load(bad)
    assert d["state"] == "unknown", (bad, d)
    assert d["count"] is None, (bad, d)

for okf in ("sc04c_pre_okprof.out", "sc04c_rq_okprof.out"):
    d = load(okf)
    assert d["state"] == "zero", (okf, d)
    assert d["count"] == 0, (okf, d)
PY
pass_case "SC-04c: WORKFLOW_RAG_PROFILE & WORKFLOW_RAG_CORPUS_ROOT regression verified"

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
# SC-06: Offline single-page Cyberpunk Neural HUD v2 (zero external assets, zero /Users/)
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

python3 -B - "$DASH_HTML" "${WORK_TMP}/sc06_dash.out" "${REPO_ROOT}/scripts/loop_dashboard_hud.py" <<'PY'
import importlib.util, json, re, sys

html_text = open(sys.argv[1], encoding="utf-8").read()
for token in (
    "<!DOCTYPE html>",
    "<style>",
    "感受",
    "記憶",
    "反射",
    "經驗",
    "學習",
    "Pending RAG Approvals: 2",
    "As-Is",
    "To-Be/Shadow",
    # Night City HUD palette
    "#07080f",
    "#0d1021",
    "#00f0ff",
    "#ff2a85",
    "#fcee0a",
    # HUD effects & SVG topology
    "clip-path",
    "repeating-linear-gradient",
    "box-shadow",
    "text-shadow",
    '<pattern id="shadow-hatch"',
    "<svg",
    # Offline cyber font stack
    "Michroma",
    "Orbitron",
    "Share Tech Mono",
    "Taipei Sans TC",
    "GenSekiGothic TW",
    # Accessibility & HUD section tags
    "@media (prefers-reduced-motion: reduce)",
    "SYS://01",
    "QUEUE://02",
    "NODES://03",
    "X:042 Y:118",
    "MEM_ALLOC // 0x7F",
):
    assert token in html_text, f"missing {token} in HTML"

# Verify scanlines and vignette both enforce pointer-events: none
for overlay_cls in ("scanlines", "vignette"):
    m_ov = re.search(rf"\.{overlay_cls}\s*\{{([^}}]*)\}}", html_text, re.DOTALL)
    assert m_ov is not None, f"missing .{overlay_cls} CSS rule"
    assert "pointer-events: none" in m_ov.group(1), f".{overlay_cls} missing pointer-events: none"

reduced_start = re.search(r"@media\s*\(\s*prefers-reduced-motion\s*:\s*reduce\s*\)\s*\{", html_text)
assert reduced_start is not None, "missing @media (prefers-reduced-motion: reduce) block"
depth = 0
block_end = None
for idx in range(reduced_start.end() - 1, len(html_text)):
    ch = html_text[idx]
    if ch == "{":
        depth += 1
    elif ch == "}":
        depth -= 1
        if depth == 0:
            block_end = idx
            break
assert block_end is not None, "unclosed @media (prefers-reduced-motion: reduce) block"
reduced_block = html_text[reduced_start.end():block_end]
assert "animation: none" in reduced_block, "missing animation: none inside prefers-reduced-motion block"
assert "transition: none" in reduced_block, "missing transition: none inside prefers-reduced-motion block"

lower_html = html_text.lower()
assert lower_html.count("<script") == 2, f"expected exactly 2 <script blocks, got {lower_html.count('<script')}"
for forbidden in ("<link", "@import", "<script src", "url(http", "http://", "https://", "eval(", "new function"):
    assert forbidden not in lower_html, f"forbidden external/injection token found: {forbidden}"

snap_match = re.search(
    r'<script\s+id="hud-snapshot"\s+type="application/json">(.*?)</script>',
    html_text,
    re.DOTALL,
)
assert snap_match is not None, "missing <script id='hud-snapshot' type='application/json'> block"
snap = json.loads(snap_match.group(1))
for key in ("mode", "as_of", "subsystems", "pending", "dimensions"):
    assert key in snap, f"missing {key} in hud-snapshot JSON"

payload = json.load(open(sys.argv[2], encoding="utf-8"))
assert payload["schema"] == "loop-dashboard/1"
assert payload["written"] is True
assert payload["out_name"] == "dashboard.html"
assert len(payload["dimensions"]) == 5

# Direct unit checks on loop_dashboard_hud.render_neural_hud_html
spec = importlib.util.spec_from_file_location("loop_dashboard_hud", sys.argv[3])
assert spec is not None and spec.loader is not None
hud_mod = importlib.util.module_from_spec(spec)
sys.modules["loop_dashboard_hud"] = hud_mod
spec.loader.exec_module(hud_mod)

def _mk_payload(stale_count, pending_state, pending_count):
    subs = {
        "workflow": {"stage": "As-Is", "status": "available", "available": True, "reason": None, "capabilities": {}},
        "rag-harness": {"stage": "As-Is", "status": "available", "available": True, "reason": None, "pending_state": pending_state, "pending_count": pending_count},
        "agent-context": {"stage": "As-Is", "status": "available", "available": True, "reason": None, "memory_lifecycle": "available", "stale_count": stale_count, "conflict_count": 0, "draft_candidate_count": 0, "total_entries": 10},
        "kev-harness": {"stage": "To-Be/Shadow", "status": "shadow", "available": True, "reason": "shadow_ready", "l1_enabled": False, "private_dir_mode": "UNSET"},
        "mcts-dual-system": {"stage": "To-Be/Shadow", "status": "shadow", "available": True, "reason": "shadow_ready"},
    }
    return {
        "mode": "linked",
        "as_of": "2026-12-27",
        "subsystems": subs,
        "pending": {
            "state": pending_state,
            "count": pending_count,
            "reason": "probe_unavailable" if pending_state == "unknown" else "",
            "line": f"Pending RAG Approvals: {pending_count if pending_count is not None else pending_state}",
            "source": "mock",
        },
        "dimensions": [
            {"id": "perception", "zh": "感受", "en": "Perception & Routing", "repo": "workflow", "stage": "As-Is", "status": "available", "summary": "ok"},
            {"id": "memory", "zh": "記憶", "en": "Dual-Layer Memory", "repo": "rag-harness + agent-context", "stage": "As-Is", "status": "available", "summary": "ok"},
            {"id": "reflection", "zh": "反射", "en": "System 1 Intuition", "repo": "kev-harness", "stage": "To-Be/Shadow", "status": "shadow", "summary": "shadow"},
            {"id": "experience", "zh": "經驗", "en": "Lifecycle & Approvals", "repo": "agent-context + rag-harness", "stage": "As-Is", "status": "available", "summary": f"stale={stale_count}"},
            {"id": "learning", "zh": "學習", "en": "System 2 MCTS & Distillation", "repo": "mcts-dual-system", "stage": "To-Be/Shadow", "status": "shadow", "summary": "shadow"},
        ],
    }

# Exact amber stale segments in BOTH topology SVG and inspector for stale=0, 6, 11, 61, None
def _assert_stale_counts(rendered_html, expected_count, label):
    svg_m = re.search(r'<svg\s+class="neural-svg"[^>]*>(.*?)</svg>', rendered_html, re.DOTALL)
    assert svg_m is not None, f"{label}: missing neural-svg"
    insp_m = re.search(r'<div\s+id="insp-visual"[^>]*>(.*?)</div>\s*<dl\s+id="insp-metrics"', rendered_html, re.DOTALL)
    assert insp_m is not None, f"{label}: missing insp-visual"
    svg_stale = svg_m.group(1).count('data-seg="stale"')
    insp_stale = insp_m.group(1).count('data-seg="stale"')
    assert svg_stale == expected_count, f"{label}: expected {expected_count} topology data-seg='stale', got {svg_stale}"
    assert insp_stale == expected_count, f"{label}: expected {expected_count} inspector data-seg='stale', got {insp_stale}"

for count in (0, 6, 11, 61):
    stale_html = hud_mod.render_neural_hud_html(_mk_payload(count, "zero", 0))
    _assert_stale_counts(stale_html, count, f"stale={count}")
    assert "/Users/" not in stale_html and "/home/" not in stale_html, f"host path leaked in stale={count} render"

# 3-state pending ticker checks: zero -> NOMINAL, count=2 -> ALERT, unknown -> UNKNOWN (never faked as 0)
zero_html = hud_mod.render_neural_hud_html(_mk_payload(0, "zero", 0))
assert "STATUS: NOMINAL" in zero_html and "ticker-nominal" in zero_html, "zero state must show NOMINAL"

alert_html = hud_mod.render_neural_hud_html(_mk_payload(0, "count", 2))
assert "ALERT: 2 PENDING APPROVAL(S)" in alert_html and "ticker-alert" in alert_html, "count=2 state must show ALERT"

unk_html = hud_mod.render_neural_hud_html(_mk_payload(None, "unknown", None))
_assert_stale_counts(unk_html, 0, "stale=None")
assert "STALE: UNKNOWN" in unk_html, "stale=None must display STALE: UNKNOWN"
assert "STATUS: UNKNOWN" in unk_html and "ticker-unknown" in unk_html, "unknown state must show UNKNOWN"
assert "STATUS: NOMINAL" not in unk_html, "unknown state must not fake NOMINAL"
assert "PENDING RAG APPROVALS: [ <strong>UNKNOWN</strong> ]" in unk_html, "unknown ticker count must display UNKNOWN, not 0"

# Verify audit_cmd in hud-snapshot has no fictional flags, leaks no host paths, and redacts absolute overrides as <path>
for dim in snap["dimensions"]:
    cmd = dim.get("audit_cmd", "")
    assert cmd.startswith("bash scripts/loop-ctl.sh "), f"unexpected audit_cmd: {cmd}"
    assert "/Users/" not in cmd and "/home/" not in cmd, f"host path leaked into audit_cmd: {cmd}"
    assert "--workflow-root <path>" in cmd and "--rag-root <path>" in cmd, (
        f"expected redacted <path> overrides in audit_cmd: {cmd}"
    )
    assert "snapshot.overrides: host absolute paths redacted as <path>" in dim.get("audit_logs", []), (
        f"missing snapshot.overrides redaction notice in audit_logs for {dim.get('id')}"
    )
    for bad_flag in ("--subsystem", "--read-only"):
        assert bad_flag not in cmd, f"fictional CLI flag {bad_flag} found in audit_cmd: {cmd}"
PY
pass_case "SC-06: dashboard HTML content, Night City HUD v2 tokens, snapshot JSON & unit checks verified"

# Verify no-link dashboard embeds verbatim --no-link console commands whose JSON output matches snapshot
DASH_NOLINK_HTML="${WORK_TMP}/dashboard_nolink.html"
run_capture "${WORK_TMP}/sc06_nolink.out" "${WORK_TMP}/sc06_nolink.err" \
  /bin/bash "$LOOP_CTL" dashboard --no-link --out "$DASH_NOLINK_HTML" --json
assert_exit_code "SC-06: dashboard --no-link --out --json" 0 "$LAST_RC"

SC06_CMDS=$(python3 -B - "$DASH_NOLINK_HTML" <<'PY'
import json, re, sys
html_text = open(sys.argv[1], encoding="utf-8").read()
snap_match = re.search(
    r'<script\s+id="hud-snapshot"\s+type="application/json">(.*?)</script>',
    html_text,
    re.DOTALL,
)
snap = json.loads(snap_match.group(1))
assert snap["mode"] == "no-link", snap["mode"]
seen = []
for entry in snap.get("audit_feed", []):
    if entry.get("kind") == "cmd":
        cmd = entry.get("text", "")
        if cmd and cmd not in seen:
            seen.append(cmd)
for dim in snap.get("dimensions", []):
    cmd = dim.get("audit_cmd", "")
    if cmd and cmd not in seen:
        seen.append(cmd)
for cmd in seen:
    assert "--no-link" in cmd, f"no-link snapshot command missing --no-link: {cmd}"
    print(cmd)
PY
)
SC06_CMD_IDX=0
while IFS= read -r raw_cmd; do
  [ -z "$raw_cmd" ] && continue
  SC06_CMD_IDX=$((SC06_CMD_IDX + 1))
  case "$raw_cmd" in
    "bash scripts/loop-ctl.sh "*)
      sub_args="${raw_cmd#bash scripts/loop-ctl.sh }"
      read -r -a arg_arr <<< "$sub_args"
      run_capture "${WORK_TMP}/sc06_cmd_${SC06_CMD_IDX}.out" "${WORK_TMP}/sc06_cmd_${SC06_CMD_IDX}.err" \
        /bin/bash "$LOOP_CTL" "${arg_arr[@]}"
      assert_exit_code "SC-06: verbatim audit_cmd (${sub_args})" 0 "$LAST_RC"
      python3 -B - "${WORK_TMP}/sc06_cmd_${SC06_CMD_IDX}.out" "$sub_args" <<'PY'
import json, sys
out = json.loads(open(sys.argv[1], encoding="utf-8").read())
sub_args = sys.argv[2]
assert out["mode"] == "no-link", (sub_args, out.get("mode"))
if sub_args.startswith("pending"):
    pa = out["pending_approvals"]
    assert pa["state"] == "unavailable" and pa["count"] is None, pa
PY
      ;;
    *)
      fail_case "SC-06: audit_cmd must invoke bash scripts/loop-ctl.sh, got: ${raw_cmd}"
      ;;
  esac
done <<EOF
${SC06_CMDS}
EOF
if [ "$SC06_CMD_IDX" -ge 3 ]; then
  pass_case "SC-06: all ${SC06_CMD_IDX} verbatim no-link hud-snapshot commands executed exit 0 and matched snapshot"
else
  fail_case "SC-06: expected at least 3 unique terminal commands in hud-snapshot, got ${SC06_CMD_IDX}"
fi

# Verify linked-mode custom source overrides (relative paths preserved, /nonexistent redacted, verbatim audit_cmd matches snapshot)
SC06_ORIG_PWD="$(pwd -P)"
cd "$REPO_ROOT"
LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1 WORKFLOW_CONFIG="/nonexistent/roles.conf" MOCK_PENDING_MODE="count" run_capture \
  "${WORK_TMP}/sc06_linked_adv.out" "${WORK_TMP}/sc06_linked_adv.err" \
  /bin/bash "$LOOP_CTL" dashboard --json \
  --workflow-root tests/fixtures/loop_ctl/mock_workflow \
  --rag-root tests/fixtures/loop_ctl/mock_rag \
  --ac-root /nonexistent \
  --kevh-root /nonexistent \
  --mcts-root /nonexistent
assert_exit_code "SC-06: linked custom sources dashboard --json" 0 "$LAST_RC"
assert_no_host_path_leak "SC-06: linked custom sources stdout" "${WORK_TMP}/sc06_linked_adv.out"

SC06_EXP_CMD=$(python3 -B - "${WORK_TMP}/sc06_linked_adv.out" "${WORK_TMP}/sc06_linked_adv.html" <<'PY'
import json, re, sys
dash = json.load(open(sys.argv[1], encoding="utf-8"))
assert dash["mode"] == "linked", dash["mode"]
assert dash["pending_approvals"]["state"] == "count", dash["pending_approvals"]
assert dash["pending_approvals"]["count"] == 2, dash["pending_approvals"]

html_text = dash["html"]
open(sys.argv[2], "w", encoding="utf-8").write(html_text)
assert "/Users/" not in html_text and "/home/" not in html_text, "host path leaked in linked HTML"
assert "/nonexistent" not in html_text, "raw /nonexistent leaked in linked HTML"

snap_match = re.search(
    r'<script\s+id="hud-snapshot"\s+type="application/json">(.*?)</script>',
    html_text,
    re.DOTALL,
)
assert snap_match is not None, "missing hud-snapshot in linked HTML"
snap = json.loads(snap_match.group(1))
assert snap["mode"] == "linked", snap["mode"]
dims = {d["id"]: d for d in snap["dimensions"]}

exp = dims["experience"]
exp_cmd = exp["audit_cmd"]
assert "--workflow-root tests/fixtures/loop_ctl/mock_workflow" in exp_cmd, exp_cmd
assert "--rag-root tests/fixtures/loop_ctl/mock_rag" in exp_cmd, exp_cmd
assert "/nonexistent" not in exp_cmd and "<path>" not in exp_cmd, exp_cmd
assert "snapshot.overrides: host absolute paths redacted as <path>" not in exp.get("audit_logs", []), exp

for did in ("perception", "reflection", "memory", "learning"):
    d = dims[did]
    assert "--ac-root <path>" in d["audit_cmd"], (did, d["audit_cmd"])
    assert "/nonexistent" not in d["audit_cmd"], (did, d["audit_cmd"])
    assert "snapshot.overrides: host absolute paths redacted as <path>" in d.get("audit_logs", []), (did, d)

print(exp_cmd)
PY
)
assert_no_host_path_leak "SC-06: linked custom sources html" "${WORK_TMP}/sc06_linked_adv.html"

case "$SC06_EXP_CMD" in
  "bash scripts/loop-ctl.sh "*)
    exp_sub_args="${SC06_EXP_CMD#bash scripts/loop-ctl.sh }"
    read -r -a exp_arg_arr <<< "$exp_sub_args"
    LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1 WORKFLOW_CONFIG="/nonexistent/roles.conf" MOCK_PENDING_MODE="count" run_capture \
      "${WORK_TMP}/sc06_linked_exp_cmd.out" "${WORK_TMP}/sc06_linked_exp_cmd.err" \
      /bin/bash "$LOOP_CTL" "${exp_arg_arr[@]}"
    assert_exit_code "SC-06: verbatim linked experience audit_cmd" 0 "$LAST_RC"
    assert_no_host_path_leak "SC-06: verbatim linked experience audit_cmd stdout" "${WORK_TMP}/sc06_linked_exp_cmd.out"
    python3 -B - "${WORK_TMP}/sc06_linked_exp_cmd.out" <<'PY'
import json, sys
out = json.load(open(sys.argv[1], encoding="utf-8"))
assert out["mode"] == "linked", out
pa = out["pending_approvals"]
assert pa["state"] == "count" and pa["count"] == 2, pa
PY
    pass_case "SC-06: linked custom sources verbatim experience audit_cmd executed exit 0 and matched snapshot"
    ;;
  *)
    fail_case "SC-06: unexpected linked experience audit_cmd: ${SC06_EXP_CMD}"
    ;;
esac
cd "$SC06_ORIG_PWD"

if command -v node >/dev/null 2>&1; then
  if python3 -B - "$DASH_HTML" <<'PY' | node --check -
import re, sys
html_text = open(sys.argv[1], encoding="utf-8").read()
scripts = re.findall(r"<script([^>]*)>(.*?)</script>", html_text, re.DOTALL)
assert len(scripts) == 2, f"expected 2 <script> tags, got {len(scripts)}"
sys.stdout.write(scripts[1][1])
PY
  then
    pass_case "SC-06: inline ES6 script syntax verified via node --check -"
  else
    fail_case "SC-06: inline ES6 script failed node --check -"
  fi

  if python3 -B - "$DASH_HTML" <<'PY' | node -
import json, re, sys
html_text = open(sys.argv[1], encoding="utf-8").read()
snap_match = re.search(
    r'<script\s+id="hud-snapshot"\s+type="application/json">(.*?)</script>',
    html_text,
    re.DOTALL,
)
scripts = re.findall(r"<script([^>]*)>(.*?)</script>", html_text, re.DOTALL)
assert snap_match is not None and len(scripts) == 2
shim_prefix = r"""
const assert = require("assert");
const snapJson = """ + json.dumps(snap_match.group(1)) + r""";
const snapObj = JSON.parse(snapJson);

class ClassList {
  constructor(el) { this.el = el; this.set = new Set(); }
  _sync() { this.el._className = Array.from(this.set).join(" "); }
  add(c) { this.set.add(c); this._sync(); }
  remove(c) { this.set.delete(c); this._sync(); }
  toggle(c, force) {
    const on = force === undefined ? !this.set.has(c) : Boolean(force);
    if (on) this.set.add(c); else this.set.delete(c);
    this._sync();
    return on;
  }
  contains(c) { return this.set.has(c); }
}

class FakeEl {
  constructor(tag, id, cls, attrs) {
    this.tagName = String(tag || "div").toUpperCase();
    this.id = id || "";
    this._className = cls || "";
    this.classList = new ClassList(this);
    if (cls) cls.split(/\s+/).filter(Boolean).forEach((c) => this.classList.add(c));
    this.attrs = Object.assign({}, attrs || {});
    this.children = [];
    this.listeners = {};
    this._textContent = "";
    this.scrollTop = 0;
    this.scrollHeight = 100;
  }
  get className() { return this._className; }
  set className(v) {
    this._className = String(v || "");
    this.classList.set = new Set(this._className.split(/\s+/).filter(Boolean));
  }
  get firstChild() { return this.children[0] || null; }
  appendChild(ch) { this.children.push(ch); return ch; }
  removeChild(ch) {
    const idx = this.children.indexOf(ch);
    if (idx >= 0) this.children.splice(idx, 1);
    return ch;
  }
  setAttribute(k, v) { this.attrs[k] = String(v); }
  getAttribute(k) { return Object.prototype.hasOwnProperty.call(this.attrs, k) ? this.attrs[k] : null; }
  addEventListener(type, fn) {
    if (!this.listeners[type]) this.listeners[type] = [];
    this.listeners[type].push(fn);
  }
  trigger(type, ev) {
    (this.listeners[type] || []).forEach((fn) => fn(ev || {}));
  }
  querySelectorAll(sel) {
    const out = [];
    const cls = sel.startsWith(".") ? sel.slice(1) : null;
    const walk = (node) => {
      node.children.forEach((c) => {
        if (cls && c.classList.contains(cls)) out.push(c);
        walk(c);
      });
    };
    walk(this);
    return out;
  }
  get textContent() {
    if (this.children.length === 0) return this._textContent;
    return this._textContent + this.children.map((c) => c.textContent).join(" ");
  }
  set textContent(v) {
    this._textContent = String(v);
    this.children = [];
  }
  get innerHTML() { throw new Error("forbidden innerHTML read"); }
  set innerHTML(_v) { throw new Error("forbidden innerHTML write"); }
}

const byId = {};
const reg = (el) => { if (el.id) byId[el.id] = el; return el; };

const snapEl = reg(new FakeEl("script", "hud-snapshot"));
snapEl.textContent = snapJson;
const deck = new FakeEl("div", "", "command-deck", { "data-mode": "all" });
const inspTarget = reg(new FakeEl("h2", "insp-target"));
const inspStatus = reg(new FakeEl("span", "insp-status"));
const inspRepo = reg(new FakeEl("code", "insp-repo"));
const inspStage = reg(new FakeEl("strong", "insp-stage"));
const inspVisual = reg(new FakeEl("div", "insp-visual"));
const inspMetrics = reg(new FakeEl("dl", "insp-metrics"));
const inspSummary = reg(new FakeEl("p", "insp-summary"));
const inspAnomalies = reg(new FakeEl("ul", "insp-anomalies"));
const auditLog = reg(new FakeEl("div", "audit-log"));

const topoNodes = snapObj.dimensions.map((d) => new FakeEl("g", "", "topo-node", { "data-node-id": d.id }));
const topoEdges = (snapObj.edges || []).map((e) => new FakeEl("g", "", "topo-edge", { "data-from": e.from, "data-to": e.to }));
const stripCards = snapObj.dimensions.map((d) => new FakeEl("article", "", "dim-strip-card", { "data-node-id": d.id }));
const modeBtns = ["all", "as-is", "shadow"].map((m) => new FakeEl("button", "", "mode-btn", { "data-filter": m }));

global.window = {
  matchMedia: () => ({ matches: true }),
  setInterval: () => 1,
  clearInterval: () => {}
};
global.document = {
  getElementById: (id) => byId[id] || null,
  querySelector: (sel) => (sel === ".command-deck" ? deck : null),
  querySelectorAll: (sel) => {
    if (sel === ".topo-node") return topoNodes;
    if (sel === ".topo-edge") return topoEdges;
    if (sel === ".dim-strip-card") return stripCards;
    if (sel === ".mode-btn") return modeBtns;
    return [];
  },
  createElement: (tag) => new FakeEl(tag)
};
"""
verify_suffix = r"""
assert.strictEqual(topoNodes.length, 5, "expected 5 topoNodes");
const expectedTokens = {
  perception: ["CIRCUIT BREAKERS", "triage", "circuit_breaker", "state_gate"],
  memory: ["DUAL MEMORY BUFFER", "L-RAG", "L-AC", "SYNC HEARTBEAT"],
  reflection: ["SLEEP PULSE", "L1_ENABLED", "PRIVATE_DIR"],
  experience: ["HEALTH GAUGE"],
  learning: ["MCTS SEARCH TREE", "Root", "System 2 Expansion", "Sleep Distillation Shadow"]
};
topoNodes.forEach((node) => {
  const id = node.getAttribute("data-node-id");
  node.trigger("click");
  assert(
    inspVisual.children.length >= 1,
    `node ${id}: expected insp-visual children >= 1, got ${inspVisual.children.length}`
  );
  const txt = inspVisual.textContent;
  (expectedTokens[id] || []).forEach((tok) => {
    assert(txt.includes(tok), `node ${id}: missing '${tok}' in inspVisual text: ${txt}`);
  });
});

// Keyboard activation (Enter / Space) on topoNodes and stripCards
const percNode = topoNodes.find((n) => n.getAttribute("data-node-id") === "perception");
let enterPrevented = false;
percNode.trigger("keydown", { key: "Enter", preventDefault: () => { enterPrevented = true; } });
assert.strictEqual(enterPrevented, true, "Enter on topoNode must call preventDefault");
assert(inspTarget.textContent.includes("Perception & Routing"), "Enter on perception must update inspector");
assert(inspVisual.textContent.includes("CIRCUIT BREAKERS"), "Enter on perception must render micro-viz");

const memCard = stripCards.find((c) => c.getAttribute("data-node-id") === "memory");
let spacePrevented = false;
memCard.trigger("keydown", { key: " ", preventDefault: () => { spacePrevented = true; } });
assert.strictEqual(spacePrevented, true, "Space on stripCard must call preventDefault");
assert(inspTarget.textContent.includes("Dual-Layer Memory"), "Space on memory card must update inspector");
assert(inspVisual.textContent.includes("DUAL MEMORY BUFFER"), "Space on memory card must render micro-viz");

// Mode switch buttons (ALL / AS-IS / SHADOW)
const findModeBtn = (f) => modeBtns.find((b) => b.getAttribute("data-filter") === f);
["as-is", "shadow", "all"].forEach((targetMode) => {
  const btn = findModeBtn(targetMode);
  btn.trigger("click");
  assert.strictEqual(deck.getAttribute("data-mode"), targetMode, `deck data-mode must become ${targetMode}`);
  modeBtns.forEach((b) => {
    const active = b === btn;
    assert.strictEqual(b.classList.contains("is-active"), active, `modeBtn ${b.getAttribute("data-filter")} is-active`);
    assert.strictEqual(b.getAttribute("aria-selected"), active ? "true" : "false");
    assert.strictEqual(b.getAttribute("aria-pressed"), active ? "true" : "false");
  });
});

// Hover highlighting (mouseenter / mouseleave)
percNode.trigger("mouseenter");
const learnNode = topoNodes.find((n) => n.getAttribute("data-node-id") === "learning");
assert(learnNode.classList.contains("is-dimmed"), "unrelated node learning must be dimmed when hovering perception");
assert(!percNode.classList.contains("is-dimmed"), "hovered node perception must not be dimmed");
topoEdges.forEach((edge) => {
  const hit = edge.getAttribute("data-from") === "perception" || edge.getAttribute("data-to") === "perception";
  assert.strictEqual(edge.classList.contains("is-connected"), hit, "connected edge highlight mismatch");
  assert.strictEqual(edge.classList.contains("is-dimmed"), !hit, "unrelated edge dim mismatch");
});
percNode.trigger("mouseleave");
topoNodes.forEach((n) => assert(!n.classList.contains("is-dimmed"), "mouseleave must clear node dim"));
topoEdges.forEach((e) => {
  assert(!e.classList.contains("is-dimmed"), "mouseleave must clear edge dim");
  assert(!e.classList.contains("is-connected"), "mouseleave must clear edge highlight");
});
"""
sys.stdout.write(shim_prefix + "\n" + scripts[1][1] + "\n" + verify_suffix)
PY
  then
    pass_case "SC-06: inline ES6 DOM shim verified all 5 node clicks render non-empty inspector micro-viz"
  else
    fail_case "SC-06: inline ES6 DOM shim test failed"
  fi
else
  printf '[SKIP] SC-06: node not installed; skipped inline ES6 syntax check\n'
fi

# SC-06b: XSS escaping test (CLI end-to-end + loop_dashboard_hud.render_neural_hud_html direct unit check)
XSS_WF="${WORK_TMP}/xss_mock_wf"
mkdir -p "${XSS_WF}/teamwork-workflow/skill/scripts" "${XSS_WF}/lib"
cat > "${XSS_WF}/teamwork-workflow/skill/scripts/l0-triage.py" <<'PY'
print("ok")
PY
cat > "${XSS_WF}/teamwork-workflow/skill/scripts/l0-circuit-breaker.py" <<'PY'
print("ok")
PY
cat > "${XSS_WF}/teamwork-workflow/skill/scripts/l0-state-gate.py" <<'PY'
print("ok")
PY
cat > "${XSS_WF}/lib/wf-dispatch.sh" <<'SH'
#!/usr/bin/env bash
exit 0
SH
cat > "${XSS_WF}/teamwork-workflow/skill/scripts/pre-audit-pending.sh" <<'SH'
#!/usr/bin/env bash
printf '{"gate":"pending-surface","ok":true,"state":"unknown","pending_count":null,"reason":"</script><script>alert(1)</script>","line":"</script><script>alert(1)</script>"}\n'
exit 0
SH
chmod +x "${XSS_WF}/lib/wf-dispatch.sh" "${XSS_WF}/teamwork-workflow/skill/scripts/pre-audit-pending.sh"

XSS_HTML="${WORK_TMP}/xss_dash.html"
run_capture "${WORK_TMP}/sc06_xss.out" "${WORK_TMP}/sc06_xss.err" \
  /bin/bash "$LOOP_CTL" dashboard --out "$XSS_HTML" --json \
  --workflow-root "$XSS_WF" \
  --rag-root "$MOCK_RAG" \
  --ac-root "$MOCK_AC" \
  --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" \
  --kevh-root "$MOCK_KEVH" \
  --mcts-root "$MOCK_MCTS" \
  --as-of 2026-12-27
assert_exit_code "SC-06b: dashboard XSS mock CLI" 0 "$LAST_RC"
assert_no_host_path_leak "SC-06b: dashboard XSS HTML" "$XSS_HTML"

python3 -B - "${REPO_ROOT}/scripts/loop_dashboard_hud.py" "$XSS_HTML" <<'PY'
import importlib.util, json, re, sys

xss_cli_html = open(sys.argv[2], encoding="utf-8").read()
assert xss_cli_html.lower().count("<script") == 2, (
    f"CLI dashboard HTML script tag count != 2: {xss_cli_html.lower().count('<script')}"
)
assert "alert(1)</script>" not in xss_cli_html.lower(), "unescaped alert(1)</script> leaked in CLI dashboard HTML"

spec = importlib.util.spec_from_file_location("loop_dashboard_hud", sys.argv[1])
assert spec is not None and spec.loader is not None
hud_mod = importlib.util.module_from_spec(spec)
sys.modules["loop_dashboard_hud"] = hud_mod
spec.loader.exec_module(hud_mod)

xss_payload = "</script><script>alert(1)</script>"
subs = {
    name: {"stage": "As-Is", "status": "unknown", "reason": xss_payload}
    for name in ("workflow", "rag-harness", "agent-context", "kev-harness", "mcts-dual-system")
}
pending = {
    "state": "unknown",
    "count": None,
    "reason": xss_payload,
    "line": f"Pending RAG Approvals: {xss_payload}",
    "source": xss_payload,
}
dims = [
    {
        "id": "perception",
        "zh": "感受",
        "en": "Perception & Routing",
        "repo": "workflow",
        "stage": "As-Is",
        "status": "unknown",
        "summary": xss_payload,
    }
]
rendered = hud_mod.render_neural_hud_html(
    {
        "mode": xss_payload,
        "as_of": xss_payload,
        "subsystems": subs,
        "pending": pending,
        "dimensions": dims,
    }
)
assert rendered.lower().count("<script") == 2, (
    f"expected exactly 2 <script> blocks in XSS render, got {rendered.lower().count('<script')}"
)
assert "alert(1)</script>" not in rendered.lower(), "unescaped alert(1)</script> found in render_neural_hud_html output"
assert "&lt;/script&gt;&lt;script&gt;alert(1)&lt;/script&gt;" in rendered, (
    "escaped &lt;/script&gt;&lt;script&gt;alert(1)&lt;/script&gt; missing from static HTML"
)
assert "&lt;script&gt;" in rendered, "escaped &lt;script&gt; missing from static HTML"
snap_match = re.search(
    r'<script\s+id="hud-snapshot"\s+type="application/json">(.*?)</script>',
    rendered,
    re.DOTALL,
)
assert snap_match is not None, "hud-snapshot script block broken by XSS payload"
snap = json.loads(snap_match.group(1))
assert snap["mode"] == xss_payload, "escaped JSON snapshot did not preserve payload cleanly"
PY
pass_case "SC-06b: dashboard XSS escaping verified"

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
CAND_BASES=()
if GIT_COMMON_DIR=$(git -C "$REPO_ROOT" rev-parse --git-common-dir 2>/dev/null || true); then
  if [ -n "$GIT_COMMON_DIR" ]; then
    case "$GIT_COMMON_DIR" in
      /*) COMMON_ABS="$GIT_COMMON_DIR" ;;
      *) COMMON_ABS="${REPO_ROOT}/${GIT_COMMON_DIR}" ;;
    esac
    if [ -d "$COMMON_ABS" ]; then
      CAND_BASES+=("$(cd "${COMMON_ABS}/../.." && pwd -P)")
    fi
  fi
fi
CAND_BASES+=("${REPO_ROOT}/.." "${REPO_ROOT}/../../../..")
if [ -n "${HOME:-}" ]; then
  CAND_BASES+=("${HOME}/playground")
fi

for cand in "${CAND_BASES[@]}"; do
  if [ -d "${cand}/workflow" ] && [ -d "${cand}/rag-harness" ]; then
    REAL_BASE="$(cd "$cand" && pwd -P)"
    break
  fi
done

if [ -n "$REAL_BASE" ]; then
  SC08_STAGING="${WORK_TMP}/sc08_empty_staging"
  SC08_ROLES="${WORK_TMP}/sc08_empty_roles.conf"
  mkdir -p "$SC08_STAGING"
  : > "$SC08_ROLES"

  KEV_HARNESS_PRIVATE_DIR="" WORKFLOW_CONFIG="$SC08_ROLES" run_capture \
    "${WORK_TMP}/sc08_real.out" "${WORK_TMP}/sc08_real.err" \
    /bin/bash "$LOOP_CTL" status --json \
    --roles-conf "$SC08_ROLES" \
    --staging-dir "$SC08_STAGING" \
    --workflow-root "${REAL_BASE}/workflow" \
    --rag-root "${REAL_BASE}/rag-harness" \
    --ac-root "${REAL_BASE}/project/agent-context-mcp-server" \
    --kevh-root "${REAL_BASE}/kev-harness" \
    --mcts-root "${REAL_BASE}/mcts-dual-system"
  assert_exit_code "SC-08a: real sibling repos status --json" 0 "$LAST_RC"
  assert_no_host_path_leak "SC-08a: real sibling repos status" "${WORK_TMP}/sc08_real.out"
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
  pass_case "SC-08a: real sibling repos read-only smoke verified"

  WORKFLOW_RAG_PROFILE="/nonexistent/profile.json" WORKFLOW_CONFIG="$SC08_ROLES" run_capture \
    "${WORK_TMP}/sc08_adv_pre.out" "${WORK_TMP}/sc08_adv_pre.err" \
    /bin/bash "$LOOP_CTL" pending --json \
    --roles-conf "$SC08_ROLES" \
    --workflow-root "${REAL_BASE}/workflow" \
    --rag-root "${REAL_BASE}/rag-harness" \
    --staging-dir "$SC08_STAGING"
  assert_exit_code "SC-08b: real pre-audit-pending + nonexistent profile" 0 "$LAST_RC"
  assert_no_host_path_leak "SC-08b: real pre-audit-pending" "${WORK_TMP}/sc08_adv_pre.out"

  WORKFLOW_RAG_PROFILE="/nonexistent/profile.json" WORKFLOW_CONFIG="$SC08_ROLES" run_capture \
    "${WORK_TMP}/sc08_adv_rq.out" "${WORK_TMP}/sc08_adv_rq.err" \
    /bin/bash "$LOOP_CTL" pending --json \
    --roles-conf "$SC08_ROLES" \
    --workflow-root "${WORK_TMP}/no-wf" \
    --rag-root "${REAL_BASE}/rag-harness" \
    --staging-dir "$SC08_STAGING"
  assert_exit_code "SC-08c: real rag_queue.py fallback + nonexistent profile" 0 "$LAST_RC"
  assert_no_host_path_leak "SC-08c: real rag_queue.py fallback" "${WORK_TMP}/sc08_adv_rq.out"

  python3 -B - "${WORK_TMP}/sc08_adv_pre.out" "${WORK_TMP}/sc08_adv_rq.out" <<'PY'
import json, sys
for p in sys.argv[1:]:
    d = json.load(open(p))["pending_approvals"]
    assert d["state"] == "unknown", (p, d)
    assert d["count"] is None, (p, d)
PY
  pass_case "SC-08b/c: real sibling pending adversarial nonexistent profile -> unknown/null"
else
  printf '[SKIP] SC-08: real sibling repos (workflow, rag-harness) not found via git-common-dir or parent directories\n'
fi

# ============================================================================
# SC-09: Real agent_context.memory_lifecycle.cli integration with realistic fixture
# ============================================================================
REAL_AC_ROOT=""
if [ -n "${LOOP_CTL_TEST_AC_ROOT:-}" ] && [ -d "${LOOP_CTL_TEST_AC_ROOT}/src/agent_context/memory_lifecycle" ]; then
  REAL_AC_ROOT="${LOOP_CTL_TEST_AC_ROOT}"
elif [ -n "$REAL_BASE" ] && [ -d "${REAL_BASE}/project/agent-context-mcp-server/src/agent_context/memory_lifecycle" ]; then
  REAL_AC_ROOT="${REAL_BASE}/project/agent-context-mcp-server"
else
  for cand in "${CAND_BASES[@]}"; do
    if [ -d "${cand}/project/agent-context-mcp-server/src/agent_context/memory_lifecycle" ]; then
      REAL_AC_ROOT="${cand}/project/agent-context-mcp-server"
      break
    fi
  done
fi

if [ -z "$REAL_AC_ROOT" ]; then
  printf '[SKIP] SC-09: sibling repo project/agent-context-mcp-server not found\n'
else
  REAL_AC_PY=""
  AC_PY_CANDIDATES=()
  if [ -n "${LOOP_CTL_AC_PYTHON:-}" ]; then
    AC_PY_CANDIDATES+=("$LOOP_CTL_AC_PYTHON")
  fi
  if [ -n "${WORKFLOW_AC_PYTHON:-}" ]; then
    AC_PY_CANDIDATES+=("$WORKFLOW_AC_PYTHON")
  fi
  AC_PY_CANDIDATES+=("${REAL_AC_ROOT}/.venv/bin/python")
  if [ -n "${HOME:-}" ]; then
    AC_PY_CANDIDATES+=("${HOME}/.local/share/agent-context/.venv/bin/python")
  fi
  for sys_cand in /opt/homebrew/bin/python3.13 /opt/homebrew/bin/python3 "$(command -v python3 || true)"; do
    if [ -n "$sys_cand" ]; then
      AC_PY_CANDIDATES+=("$sys_cand")
    fi
  done

  for py_cand in "${AC_PY_CANDIDATES[@]}"; do
    if [ -x "$py_cand" ] && PYTHONPATH="${REAL_AC_ROOT}/src" "$py_cand" -B -m agent_context.memory_lifecycle.cli --help >/dev/null 2>&1; then
      REAL_AC_PY="$py_cand"
      break
    fi
  done

  if [ -z "$REAL_AC_PY" ]; then
    printf '[SKIP] SC-09: project/agent-context-mcp-server present but no Python environment with PyYAML/agent_context deps found\n'
  else
    SC09_DB="${WORK_TMP}/sc09_rag_rulings.sqlite"
    SC09_ROLES="${WORK_TMP}/sc09_empty_roles.conf"
    : > "$SC09_ROLES"
    python3 -B - "${FIXTURE_DIR}/rag_rulings_fixture.sql" "$SC09_DB" <<'PY'
import pathlib, sqlite3, sys
sql_text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
conn = sqlite3.connect(sys.argv[2])
conn.executescript(sql_text)
conn.close()
PY
    MOCK_PENDING_MODE="zero" WORKFLOW_CONFIG="$SC09_ROLES" run_capture \
      "${WORK_TMP}/sc09_real_ac.out" "${WORK_TMP}/sc09_real_ac.err" \
      /bin/bash "$LOOP_CTL" status --json \
      --roles-conf "$SC09_ROLES" \
      --workflow-root "$MOCK_WF" \
      --rag-root "$MOCK_RAG" \
      --ac-root "$REAL_AC_ROOT" \
      --ac-python "$REAL_AC_PY" \
      --ac-memory-fixture "${FIXTURE_DIR}/memory_lifecycle_entries.json" \
      --rag-db "$SC09_DB" \
      --kevh-root "$MOCK_KEVH" \
      --mcts-root "$MOCK_MCTS" \
      --as-of 2026-12-27
    assert_exit_code "SC-09: real agent_context.memory_lifecycle.cli status --json" 0 "$LAST_RC"
    assert_no_host_path_leak "SC-09: real agent_context.memory_lifecycle.cli" "${WORK_TMP}/sc09_real_ac.out"
    python3 -B - "${WORK_TMP}/sc09_real_ac.out" <<'PY'
import json, sys
st = json.load(open(sys.argv[1]))
ac = st["subsystems"]["agent-context"]
assert ac["status"] == "available", ac
assert ac["memory_lifecycle"] == "available", ac
assert ac["stale_count"] == 1, ac
assert ac["rag_available"] is True, ac
assert ac["conflict_count"] == 2, ac
assert ac["conflict_reason"] is None, ac
assert ac["draft_candidate_count"] == 1, ac
assert ac["total_entries"] == 4, ac
PY
    pass_case "SC-09: real agent_context.memory_lifecycle.cli realistic fixture integration verified"
  fi
fi

# ============================================================================
# SC-10: Wave 2 calibration telemetry & default staging directory autodiscovery
# ============================================================================
SC10_KEVH="${WORK_TMP}/sc10_kevh"
SC10_MCTS="${WORK_TMP}/sc10_mcts"
SC10_KEVH_EMPTY="${WORK_TMP}/sc10_kevh_empty"
SC10_MCTS_EMPTY="${WORK_TMP}/sc10_mcts_empty"
cp -R "$MOCK_KEVH" "$SC10_KEVH"
cp -R "$MOCK_MCTS" "$SC10_MCTS"
cp -R "$MOCK_KEVH" "$SC10_KEVH_EMPTY"
cp -R "$MOCK_MCTS" "$SC10_MCTS_EMPTY"
chmod +x "${SC10_KEVH}/scripts/run_all.sh" "${SC10_KEVH}/scripts/health_check.sh" \
  "${SC10_KEVH_EMPTY}/scripts/run_all.sh" "${SC10_KEVH_EMPTY}/scripts/health_check.sh"

# SC-10a: Valid calibration JSON (top-level + nested report)
mkdir -p "${SC10_KEVH}/.private" "${SC10_MCTS}/.private/reports"
cat > "${SC10_KEVH}/.private/calibration-report.json" <<'JSON'
{
  "schema_version": 1,
  "sample_count": 42,
  "ece": 0.021,
  "ece_max": 0.05,
  "abstain_rate": 0.12,
  "system1_calls_after_rollback": 0,
  "human_approved": true,
  "can_promote": true,
  "recommendation": "promote"
}
JSON
cat > "${SC10_MCTS}/.private/reports/calibration_report.json" <<'JSON'
{
  "command": "calibrate",
  "report": {
    "schema_version": 1,
    "sample_count": 18,
    "ece": 0.044,
    "ece_max": 0.05,
    "human_approved": false,
    "can_promote": false,
    "recommendation": "hold"
  }
}
JSON

MOCK_PENDING_MODE="zero" run_capture \
  "${WORK_TMP}/sc10_avail.out" "${WORK_TMP}/sc10_avail.err" \
  env -u KEV_HARNESS_PRIVATE_DIR \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" \
  --rag-root "$MOCK_RAG" \
  --ac-root "$MOCK_AC" \
  --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" \
  --kevh-root "$SC10_KEVH" \
  --mcts-root "$SC10_MCTS" \
  --as-of 2026-12-27
assert_exit_code "SC-10a: status --json with valid calibration telemetry" 0 "$LAST_RC"
assert_no_host_path_leak "SC-10a: valid calibration telemetry" "${WORK_TMP}/sc10_avail.out"

# SC-10b: Forced public mode (KEV_HARNESS_PRIVATE_DIR="") must ignore .private/
KEV_HARNESS_PRIVATE_DIR="" MOCK_PENDING_MODE="zero" run_capture \
  "${WORK_TMP}/sc10_pub.out" "${WORK_TMP}/sc10_pub.err" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" \
  --rag-root "$MOCK_RAG" \
  --ac-root "$MOCK_AC" \
  --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" \
  --kevh-root "$SC10_KEVH" \
  --mcts-root "$SC10_MCTS" \
  --as-of 2026-12-27
assert_exit_code "SC-10b: status --json forced public mode" 0 "$LAST_RC"
assert_no_host_path_leak "SC-10b: forced public mode" "${WORK_TMP}/sc10_pub.out"

# SC-10c: Corrupted JSON and symlinked calibration JSON -> unknown + null (never false 0)
SC10_KEVH_BAD="${WORK_TMP}/sc10_kevh_bad"
SC10_MCTS_SYM="${WORK_TMP}/sc10_mcts_sym"
cp -R "$MOCK_KEVH" "$SC10_KEVH_BAD"
cp -R "$MOCK_MCTS" "$SC10_MCTS_SYM"
chmod +x "${SC10_KEVH_BAD}/scripts/run_all.sh" "${SC10_KEVH_BAD}/scripts/health_check.sh"
mkdir -p "${SC10_KEVH_BAD}/.private" "${SC10_MCTS_SYM}/.private"
printf '{broken-json\n' > "${SC10_KEVH_BAD}/.private/calibration-report.json"
ln -s "${SC10_KEVH}/.private/calibration-report.json" "${SC10_MCTS_SYM}/.private/calibration-report.json"

MOCK_PENDING_MODE="zero" run_capture \
  "${WORK_TMP}/sc10_bad.out" "${WORK_TMP}/sc10_bad.err" \
  env -u KEV_HARNESS_PRIVATE_DIR \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" \
  --rag-root "$MOCK_RAG" \
  --ac-root "$MOCK_AC" \
  --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" \
  --kevh-root "$SC10_KEVH_BAD" \
  --mcts-root "$SC10_MCTS_SYM" \
  --as-of 2026-12-27
assert_exit_code "SC-10c: status --json corrupted & symlinked calibration JSON" 0 "$LAST_RC"
assert_no_host_path_leak "SC-10c: corrupted & symlinked calibration JSON" "${WORK_TMP}/sc10_bad.out"

# SC-10d: --no-link -> standalone
run_capture "${WORK_TMP}/sc10_nolink.out" "${WORK_TMP}/sc10_nolink.err" \
  /bin/bash "$LOOP_CTL" status --no-link --json
assert_exit_code "SC-10d: status --no-link --json" 0 "$LAST_RC"

# SC-10e: Missing .private -> unavailable
MOCK_PENDING_MODE="zero" run_capture \
  "${WORK_TMP}/sc10_unavail.out" "${WORK_TMP}/sc10_unavail.err" \
  env -u KEV_HARNESS_PRIVATE_DIR \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" \
  --rag-root "$MOCK_RAG" \
  --ac-root "$MOCK_AC" \
  --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" \
  --kevh-root "$SC10_KEVH_EMPTY" \
  --mcts-root "$SC10_MCTS_EMPTY" \
  --as-of 2026-12-27
assert_exit_code "SC-10e: status --json missing .private" 0 "$LAST_RC"

# SC-10f: Custom KEV_HARNESS_PRIVATE_DIR -> available
SC10_CUSTOM_PRIV="${WORK_TMP}/sc10_custom_priv"
mkdir -p "$SC10_CUSTOM_PRIV"
cat > "${SC10_CUSTOM_PRIV}/calibration_report.json" <<'JSON'
{"ece": 0.015, "ece_max": 0.05, "sample_count": 10, "human_approved": true, "can_promote": true, "recommendation": "promote"}
JSON
KEV_HARNESS_PRIVATE_DIR="$SC10_CUSTOM_PRIV" MOCK_PENDING_MODE="zero" run_capture \
  "${WORK_TMP}/sc10_custom.out" "${WORK_TMP}/sc10_custom.err" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" \
  --rag-root "$MOCK_RAG" \
  --ac-root "$MOCK_AC" \
  --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" \
  --kevh-root "$SC10_KEVH_EMPTY" \
  --mcts-root "$SC10_MCTS_EMPTY" \
  --as-of 2026-12-27
assert_exit_code "SC-10f: status --json with configured KEV_HARNESS_PRIVATE_DIR" 0 "$LAST_RC"
assert_no_host_path_leak "SC-10f: configured KEV_HARNESS_PRIVATE_DIR" "${WORK_TMP}/sc10_custom.out"

python3 -B - \
  "${WORK_TMP}/sc10_avail.out" \
  "${WORK_TMP}/sc10_pub.out" \
  "${WORK_TMP}/sc10_bad.out" \
  "${WORK_TMP}/sc10_nolink.out" \
  "${WORK_TMP}/sc10_unavail.out" \
  "${WORK_TMP}/sc10_custom.out" <<'PY'
import json, sys

def load(path):
    return json.load(open(path, encoding="utf-8"))["subsystems"]

null_keys = (
    "ece",
    "ece_max",
    "abstain_rate",
    "system1_calls_after_rollback",
    "sample_count",
    "human_approved",
    "can_promote",
    "recommendation",
)

avail = load(sys.argv[1])
kt = avail["kev-harness"]["calibration_telemetry"]
assert kt["state"] == "available", kt
assert kt["ece"] == 0.021, kt
assert kt["ece_max"] == 0.05, kt
assert kt["abstain_rate"] == 0.12, kt
assert kt["system1_calls_after_rollback"] == 0, kt
assert kt["sample_count"] == 42, kt
assert kt["human_approved"] is True, kt
assert kt["can_promote"] is True, kt
assert kt["recommendation"] == "promote", kt

mt = avail["mcts-dual-system"]["calibration_telemetry"]
assert mt["state"] == "available", mt
assert mt["ece"] == 0.044, mt
assert mt["ece_max"] == 0.05, mt
assert mt["sample_count"] == 18, mt
assert mt["human_approved"] is False, mt
assert mt["can_promote"] is False, mt
assert mt["recommendation"] == "hold", mt
assert mt["abstain_rate"] is None, mt
assert mt["system1_calls_after_rollback"] is None, mt

pub = load(sys.argv[2])
for key in ("kev-harness", "mcts-dual-system"):
    ct = pub[key]["calibration_telemetry"]
    assert ct["state"] == "public_forced", (key, ct)
    for nk in null_keys:
        assert ct[nk] is None, (key, nk, ct)

bad = load(sys.argv[3])
for key in ("kev-harness", "mcts-dual-system"):
    ct = bad[key]["calibration_telemetry"]
    assert ct["state"] == "unknown", (key, ct)
    assert ct["ece"] is None, (key, ct)
    for nk in null_keys:
        assert ct[nk] is None, (key, nk, ct)

nolink = load(sys.argv[4])
for key in ("kev-harness", "mcts-dual-system"):
    ct = nolink[key]["calibration_telemetry"]
    assert ct["state"] == "standalone", (key, ct)
    for nk in null_keys:
        assert ct[nk] is None, (key, nk, ct)

unavail = load(sys.argv[5])
for key in ("kev-harness", "mcts-dual-system"):
    ct = unavail[key]["calibration_telemetry"]
    assert ct["state"] == "unavailable", (key, ct)
    for nk in null_keys:
        assert ct[nk] is None, (key, nk, ct)

custom = load(sys.argv[6])
for key in ("kev-harness", "mcts-dual-system"):
    ct = custom[key]["calibration_telemetry"]
    assert ct["state"] == "available", (key, ct)
    assert ct["ece"] == 0.015, (key, ct)
    assert ct["can_promote"] is True, (key, ct)
    assert ct["recommendation"] == "promote", (key, ct)
PY
pass_case "SC-10: calibration_telemetry contracts (available/public_forced/unknown/standalone/unavailable/configured) verified"

# SC-10g: Default staging dir autodiscovery (~/.local/share/rag-harness/staging)
SC10_WF_STAGING="${WORK_TMP}/sc10_wf_staging"
SC10_HOME="${WORK_TMP}/sc10_home"
SC10_EXP_STAGING="${SC10_HOME}/.local/share/rag-harness/staging"
mkdir -p "${SC10_WF_STAGING}/teamwork-workflow/skill/scripts" "${SC10_WF_STAGING}/lib" "$SC10_EXP_STAGING"
cp "${MOCK_WF}/teamwork-workflow/skill/scripts/l0-triage.py" "${SC10_WF_STAGING}/teamwork-workflow/skill/scripts/"
cp "${MOCK_WF}/teamwork-workflow/skill/scripts/l0-circuit-breaker.py" "${SC10_WF_STAGING}/teamwork-workflow/skill/scripts/"
cp "${MOCK_WF}/teamwork-workflow/skill/scripts/l0-state-gate.py" "${SC10_WF_STAGING}/teamwork-workflow/skill/scripts/"
cp "${MOCK_WF}/lib/wf-dispatch.sh" "${SC10_WF_STAGING}/lib/"
cat > "${SC10_WF_STAGING}/teamwork-workflow/skill/scripts/pre-audit-pending.sh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
ARG_STAGING=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --staging-dir) ARG_STAGING="${2:-}"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -n "${EXPECTED_STAGING_DIR:-}" ] && [ "$ARG_STAGING" = "$EXPECTED_STAGING_DIR" ]; then
  printf '{"gate":"pending-surface","ok":true,"state":"zero","pending_count":0,"reason":null,"line":"Pending RAG Approvals: 0"}\n'
else
  printf '{"gate":"pending-surface","ok":true,"state":"unavailable","pending_count":null,"reason":"staging_dir_unavailable","line":"Pending RAG Approvals: unavailable"}\n'
fi
SH
chmod +x "${SC10_WF_STAGING}/teamwork-workflow/skill/scripts/pre-audit-pending.sh"

run_capture "${WORK_TMP}/sc10_stg_auto.out" "${WORK_TMP}/sc10_stg_auto.err" \
  env -u WORKFLOW_RAG_STAGING_DIR -u LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER \
  HOME="$SC10_HOME" EXPECTED_STAGING_DIR="$SC10_EXP_STAGING" \
  /bin/bash "$LOOP_CTL" pending --json --workflow-root "$SC10_WF_STAGING" --rag-root "$MOCK_RAG"
assert_exit_code "SC-10g1: default staging dir autodiscovery" 0 "$LAST_RC"
assert_no_host_path_leak "SC-10g1: default staging dir autodiscovery" "${WORK_TMP}/sc10_stg_auto.out"

run_capture "${WORK_TMP}/sc10_stg_disabled.out" "${WORK_TMP}/sc10_stg_disabled.err" \
  env -u WORKFLOW_RAG_STAGING_DIR \
  HOME="$SC10_HOME" LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1 EXPECTED_STAGING_DIR="$SC10_EXP_STAGING" \
  /bin/bash "$LOOP_CTL" pending --json --workflow-root "$SC10_WF_STAGING" --rag-root "$MOCK_RAG"
assert_exit_code "SC-10g2: autodiscovery disabled under LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1" 0 "$LAST_RC"

SC10_SYMLINK_TARGET="${WORK_TMP}/sc10_sym_target"
mkdir -p "$SC10_SYMLINK_TARGET"
rmdir "$SC10_EXP_STAGING"
ln -s "$SC10_SYMLINK_TARGET" "$SC10_EXP_STAGING"
run_capture "${WORK_TMP}/sc10_stg_sym.out" "${WORK_TMP}/sc10_stg_sym.err" \
  env -u WORKFLOW_RAG_STAGING_DIR -u LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER \
  HOME="$SC10_HOME" EXPECTED_STAGING_DIR="$SC10_EXP_STAGING" \
  /bin/bash "$LOOP_CTL" pending --json --workflow-root "$SC10_WF_STAGING" --rag-root "$MOCK_RAG"
assert_exit_code "SC-10g3: symlinked default staging dir ignored" 0 "$LAST_RC"

python3 -B - \
  "${WORK_TMP}/sc10_stg_auto.out" \
  "${WORK_TMP}/sc10_stg_disabled.out" \
  "${WORK_TMP}/sc10_stg_sym.out" <<'PY'
import json, sys
auto_p = json.load(open(sys.argv[1], encoding="utf-8"))["pending_approvals"]
dis_p = json.load(open(sys.argv[2], encoding="utf-8"))["pending_approvals"]
sym_p = json.load(open(sys.argv[3], encoding="utf-8"))["pending_approvals"]
assert auto_p["state"] == "zero" and auto_p["count"] == 0, auto_p
assert dis_p["state"] == "unavailable" and dis_p["count"] is None, dis_p
assert sym_p["state"] == "unavailable" and sym_p["count"] is None, sym_p
PY
pass_case "SC-10g: default staging dir autodiscovery, disable-flag isolation, and symlink rejection verified"

# SC-10h: Overflow integer (10**400) & intermediate directory symlink (.private/reports -> outside)
SC10_KEVH_OVF="${WORK_TMP}/sc10_kevh_ovf"
SC10_MCTS_DIRSYM="${WORK_TMP}/sc10_mcts_dirsym"
SC10_OUTSIDE_REPORTS="${WORK_TMP}/sc10_outside_reports"
cp -R "$MOCK_KEVH" "$SC10_KEVH_OVF"
cp -R "$MOCK_MCTS" "$SC10_MCTS_DIRSYM"
chmod +x "${SC10_KEVH_OVF}/scripts/run_all.sh" "${SC10_KEVH_OVF}/scripts/health_check.sh"
mkdir -p "${SC10_KEVH_OVF}/.private" "${SC10_MCTS_DIRSYM}/.private" "$SC10_OUTSIDE_REPORTS"

python3 -B - "${SC10_KEVH_OVF}/.private/calibration-report.json" <<'PY'
import json, sys
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    json.dump({"ece": 10**400, "ece_max": 0.05, "sample_count": 10, "can_promote": False}, fh)
PY
cat > "${SC10_OUTSIDE_REPORTS}/calibration-report.json" <<'JSON'
{"ece": 0.01, "ece_max": 0.05, "sample_count": 99, "human_approved": true, "can_promote": true, "recommendation": "promote"}
JSON
ln -s "$SC10_OUTSIDE_REPORTS" "${SC10_MCTS_DIRSYM}/.private/reports"

MOCK_PENDING_MODE="zero" run_capture \
  "${WORK_TMP}/sc10_ovf_dirsym.out" "${WORK_TMP}/sc10_ovf_dirsym.err" \
  env -u KEV_HARNESS_PRIVATE_DIR \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" \
  --rag-root "$MOCK_RAG" \
  --ac-root "$MOCK_AC" \
  --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" \
  --kevh-root "$SC10_KEVH_OVF" \
  --mcts-root "$SC10_MCTS_DIRSYM" \
  --as-of 2026-12-27
assert_exit_code "SC-10h: status --json overflow (10**400) & intermediate dir symlink" 0 "$LAST_RC"
assert_no_host_path_leak "SC-10h: overflow & intermediate dir symlink" "${WORK_TMP}/sc10_ovf_dirsym.out"

python3 -B - "${WORK_TMP}/sc10_ovf_dirsym.out" "${WORK_TMP}/sc10_ovf_dirsym.err" <<'PY'
import json, sys
err_txt = open(sys.argv[2], encoding="utf-8").read()
assert err_txt == "", f"expected empty stderr, got: {err_txt!r}"
subs = json.load(open(sys.argv[1], encoding="utf-8"))["subsystems"]
null_keys = (
    "ece",
    "ece_max",
    "abstain_rate",
    "system1_calls_after_rollback",
    "sample_count",
    "human_approved",
    "can_promote",
    "recommendation",
)
for key in ("kev-harness", "mcts-dual-system"):
    ct = subs[key]["calibration_telemetry"]
    assert ct["state"] == "unknown", (key, ct)
    for nk in null_keys:
        assert ct[nk] is None, (key, nk, ct)
PY
pass_case "SC-10h: overflow (10**400) and intermediate directory symlink safe degradation verified"

# ============================================================================
# SC-11: M9 Contract C3 — conflict_count nullability, kev-harness mode split,
#        and doctor partial data-source summary
# ============================================================================
SC11_AC="${WORK_TMP}/sc11_ac"
mkdir -p "${SC11_AC}/src/agent_context/memory_lifecycle"
: > "${SC11_AC}/src/agent_context/__init__.py"
: > "${SC11_AC}/src/agent_context/cli.py"
: > "${SC11_AC}/src/agent_context/memory_lifecycle/__init__.py"
cat > "${SC11_AC}/src/agent_context/memory_lifecycle/cli.py" <<'PY'
import json, os, sys
if "--help" in sys.argv or "-h" in sys.argv:
    print("usage: sc11 mock memory_lifecycle.cli")
    raise SystemExit(0)
mode = os.environ.get("SC11_AC_MODE", "rag_false_empty")
if mode == "rag_false_empty":
    print(json.dumps({
        "ok": True,
        "mode": "dry-run-readonly",
        "rag_available": False,
        "total_entries": 2,
        "stale_candidates": [],
        "conflicts": [],
        "draft_candidates": [],
    }))
elif mode == "rag_true_zero":
    print(json.dumps({
        "ok": True,
        "mode": "dry-run-readonly",
        "rag_available": True,
        "total_entries": 2,
        "stale_candidates": [],
        "conflicts": [],
        "draft_candidates": [],
    }))
elif mode == "rag_true_one":
    print(json.dumps({
        "ok": True,
        "mode": "dry-run-readonly",
        "rag_available": True,
        "total_entries": 2,
        "stale_candidates": [],
        "conflicts": [{"entry_id": "m1"}],
        "draft_candidates": [],
    }))
raise SystemExit(0)
PY
SC11_RAG_DB="${WORK_TMP}/sc11_dummy_rag.sqlite"
printf 'stub' > "$SC11_RAG_DB"

# SC-11a: rag_available=False with empty conflicts -> conflict_count must be null (never 0)
SC11_AC_MODE="rag_false_empty" MOCK_PENDING_MODE="zero" run_capture \
  "${WORK_TMP}/sc11_rag_false.out" "${WORK_TMP}/sc11_rag_false.err" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" \
  --ac-root "$SC11_AC" --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" --rag-db "$SC11_RAG_DB" \
  --kevh-root "$MOCK_KEVH" --mcts-root "$MOCK_MCTS" --as-of 2026-12-27
assert_exit_code "SC-11a: status rag_available=false" 0 "$LAST_RC"
assert_no_host_path_leak "SC-11a: status rag_available=false" "${WORK_TMP}/sc11_rag_false.out"

# SC-11b: rag_available=True with readable rag_db -> integer conflict_count (0 and 1) & null conflict_reason
SC11_AC_MODE="rag_true_zero" MOCK_PENDING_MODE="zero" run_capture \
  "${WORK_TMP}/sc11_rag_true_0.out" "${WORK_TMP}/sc11_rag_true_0.err" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" \
  --ac-root "$SC11_AC" --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" --rag-db "$SC11_RAG_DB" \
  --kevh-root "$MOCK_KEVH" --mcts-root "$MOCK_MCTS" --as-of 2026-12-27
assert_exit_code "SC-11b1: status rag_available=true (0 conflicts)" 0 "$LAST_RC"

SC11_AC_MODE="rag_true_one" MOCK_PENDING_MODE="zero" run_capture \
  "${WORK_TMP}/sc11_rag_true_1.out" "${WORK_TMP}/sc11_rag_true_1.err" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" \
  --ac-root "$SC11_AC" --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" --rag-db "$SC11_RAG_DB" \
  --kevh-root "$MOCK_KEVH" --mcts-root "$MOCK_MCTS" --as-of 2026-12-27
assert_exit_code "SC-11b2: status rag_available=true (1 conflict)" 0 "$LAST_RC"

# SC-11c: missing/unreadable rag_db even if mock says rag_available=true -> null + rag_db_unavailable
SC11_AC_MODE="rag_true_one" MOCK_PENDING_MODE="zero" run_capture \
  "${WORK_TMP}/sc11_rag_missing.out" "${WORK_TMP}/sc11_rag_missing.err" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" \
  --ac-root "$SC11_AC" --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" --rag-db "${WORK_TMP}/nonexistent_rag.sqlite" \
  --kevh-root "$MOCK_KEVH" --mcts-root "$MOCK_MCTS" --as-of 2026-12-27
assert_exit_code "SC-11c: status missing rag_db" 0 "$LAST_RC"

# SC-11d: kev-harness l1_enabled / entrypoints_available / node_effective_modes / active_traffic_allowed
run_capture "${WORK_TMP}/sc11_kevh_default.out" "${WORK_TMP}/sc11_kevh_default.err" \
  env -u KEVH_L1_ENABLED -u KEVH_NODE_WF_01_MODE -u KEVH_NODE_WF_03_MODE -u KEVH_NODE_WF_08_MODE -u KEVH_NODE_WF_12_MODE -u KEVH_NODE_WF_15_MODE \
  MOCK_PENDING_MODE="zero" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" --ac-root "$SC11_AC" --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" --rag-db "$SC11_RAG_DB" --kevh-root "$MOCK_KEVH" --mcts-root "$MOCK_MCTS"

run_capture "${WORK_TMP}/sc11_kevh_on.out" "${WORK_TMP}/sc11_kevh_on.err" \
  env -u KEVH_NODE_WF_01_MODE -u KEVH_NODE_WF_03_MODE -u KEVH_NODE_WF_08_MODE -u KEVH_NODE_WF_12_MODE -u KEVH_NODE_WF_15_MODE \
  KEVH_L1_ENABLED="1" MOCK_PENDING_MODE="zero" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" --ac-root "$SC11_AC" --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" --rag-db "$SC11_RAG_DB" --kevh-root "$MOCK_KEVH" --mcts-root "$MOCK_MCTS"

KEVH_L1_ENABLED="1" KEVH_NODE_WF_03_MODE="0" KEVH_NODE_WF_12_MODE="l2_only" \
  MOCK_PENDING_MODE="zero" run_capture "${WORK_TMP}/sc11_kevh_partial.out" "${WORK_TMP}/sc11_kevh_partial.err" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" --ac-root "$SC11_AC" --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" --rag-db "$SC11_RAG_DB" --kevh-root "$MOCK_KEVH" --mcts-root "$MOCK_MCTS"

KEVH_L1_ENABLED="off" KEVH_NODE_WF_01_MODE="1" \
  MOCK_PENDING_MODE="zero" run_capture "${WORK_TMP}/sc11_kevh_global_off.out" "${WORK_TMP}/sc11_kevh_global_off.err" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" --ac-root "$SC11_AC" --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" --rag-db "$SC11_RAG_DB" --kevh-root "$MOCK_KEVH" --mcts-root "$MOCK_MCTS"

KEVH_L1_ENABLED="1" run_capture "${WORK_TMP}/sc11_kevh_missing.out" "${WORK_TMP}/sc11_kevh_missing.err" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" --ac-root "$SC11_AC" --ac-python "$SYS_PY" \
  --ac-memory-fixture "$MOCK_MEM_JSON" --rag-db "$SC11_RAG_DB" --kevh-root "${WORK_TMP}/no-kevh" --mcts-root "$MOCK_MCTS"

run_capture "${WORK_TMP}/sc11_nolink.out" "${WORK_TMP}/sc11_nolink.err" \
  /bin/bash "$LOOP_CTL" status --no-link --json

# SC-11e: doctor partial data source (staging configured, memory source unconfigured)
run_capture "${WORK_TMP}/sc11_doc_partial.out" "${WORK_TMP}/sc11_doc_partial.err" \
  env -u WORKFLOW_RAG_STAGING_DIR -u LOOP_CTL_AC_MEMORY_DIR -u LOOP_CTL_AC_MEMORY_FIXTURE \
  HOME="$SC03_EMPTY_HOME" LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1 \
  /bin/bash "$LOOP_CTL" doctor --json \
  --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" --staging-dir "$SC03_STAGING" \
  --ac-root "$MOCK_AC" --ac-python "$SYS_PY" --kevh-root "$MOCK_KEVH" --mcts-root "$MOCK_MCTS"
assert_exit_code "SC-11e: doctor partial data source" 0 "$LAST_RC"

# SC-11f: status with memory_source_unconfigured and missing rag_db -> conflict_reason="rag_db_unavailable" while preserving reason="memory_source_unconfigured"
run_capture "${WORK_TMP}/sc11_mem_unconf.out" "${WORK_TMP}/sc11_mem_unconf.err" \
  env -u WORKFLOW_RAG_STAGING_DIR -u LOOP_CTL_AC_MEMORY_DIR -u LOOP_CTL_AC_MEMORY_FIXTURE \
  HOME="$SC03_EMPTY_HOME" LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1 MOCK_PENDING_MODE="zero" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" --staging-dir "$SC03_STAGING" \
  --ac-root "$SC11_AC" --ac-python "$SYS_PY" --rag-db "${WORK_TMP}/nonexistent_rag.sqlite" \
  --kevh-root "$MOCK_KEVH" --mcts-root "$MOCK_MCTS" --as-of 2026-12-27
assert_exit_code "SC-11f: status memory_source_unconfigured" 0 "$LAST_RC"
assert_no_host_path_leak "SC-11f: status memory_source_unconfigured" "${WORK_TMP}/sc11_mem_unconf.out"

# SC-11g: status with ac_root_missing -> rag_available=False, conflict_count=None, conflict_reason="rag_db_unavailable", reason="ac_root_missing"
run_capture "${WORK_TMP}/sc11_ac_missing.out" "${WORK_TMP}/sc11_ac_missing.err" \
  env -u WORKFLOW_RAG_STAGING_DIR -u LOOP_CTL_AC_MEMORY_DIR -u LOOP_CTL_AC_MEMORY_FIXTURE \
  HOME="$SC03_EMPTY_HOME" LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1 MOCK_PENDING_MODE="zero" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$MOCK_WF" --rag-root "$MOCK_RAG" --staging-dir "$SC03_STAGING" \
  --ac-root "${WORK_TMP}/nonexistent_ac" --ac-python "$SYS_PY" --rag-db "${WORK_TMP}/nonexistent_rag.sqlite" \
  --kevh-root "$MOCK_KEVH" --mcts-root "$MOCK_MCTS" --as-of 2026-12-27
assert_exit_code "SC-11g: status ac_root_missing" 0 "$LAST_RC"

python3 -B - "$WORK_TMP" <<'PY'
import json, os, sys
base = sys.argv[1]
def load(name):
    return json.load(open(os.path.join(base, name), encoding="utf-8"))

ac_false = load("sc11_rag_false.out")["subsystems"]["agent-context"]
assert ac_false["rag_available"] is False, ac_false
assert ac_false["conflict_count"] is None, ac_false
assert ac_false["conflict_reason"] == "rag_db_unavailable", ac_false
assert ac_false["reason"] == "rag_db_unavailable", ac_false

ac_t0 = load("sc11_rag_true_0.out")["subsystems"]["agent-context"]
assert ac_t0["rag_available"] is True, ac_t0
assert ac_t0["conflict_count"] == 0 and not isinstance(ac_t0["conflict_count"], bool), ac_t0
assert ac_t0["conflict_reason"] is None, ac_t0
assert ac_t0["reason"] is None, ac_t0

ac_t1 = load("sc11_rag_true_1.out")["subsystems"]["agent-context"]
assert ac_t1["rag_available"] is True, ac_t1
assert ac_t1["conflict_count"] == 1 and not isinstance(ac_t1["conflict_count"], bool), ac_t1
assert ac_t1["conflict_reason"] is None, ac_t1
assert ac_t1["reason"] is None, ac_t1

ac_miss = load("sc11_rag_missing.out")["subsystems"]["agent-context"]
assert ac_miss["rag_available"] is False, ac_miss
assert ac_miss["conflict_count"] is None, ac_miss
assert ac_miss["conflict_reason"] == "rag_db_unavailable", ac_miss
assert ac_miss["reason"] == "rag_db_unavailable", ac_miss

expected_all_shadow = {nid: "shadow" for nid in ("WF-01", "WF-03", "WF-08", "WF-12", "WF-15")}
expected_all_l2 = {nid: "l2_only" for nid in ("WF-01", "WF-03", "WF-08", "WF-12", "WF-15")}
expected_all_standalone = {nid: "standalone" for nid in ("WF-01", "WF-03", "WF-08", "WF-12", "WF-15")}

k_def = load("sc11_kevh_default.out")["subsystems"]["kev-harness"]
assert k_def["l1_enabled"] is False, k_def
assert k_def["active_traffic_allowed"] is False, k_def
assert k_def["entrypoints_available"] is True, k_def
assert k_def["node_effective_modes"] == expected_all_shadow, k_def

k_on = load("sc11_kevh_on.out")["subsystems"]["kev-harness"]
assert k_on["l1_enabled"] is False, k_on
assert k_on["active_traffic_allowed"] is False, k_on
assert k_on["entrypoints_available"] is True, k_on
assert k_on["node_effective_modes"] == expected_all_shadow, k_on

k_part = load("sc11_kevh_partial.out")["subsystems"]["kev-harness"]
assert k_part["l1_enabled"] is False, k_part
assert k_part["active_traffic_allowed"] is False, k_part
assert k_part["entrypoints_available"] is True, k_part
assert k_part["node_effective_modes"] == {
    "WF-01": "shadow",
    "WF-03": "l2_only",
    "WF-08": "shadow",
    "WF-12": "l2_only",
    "WF-15": "shadow",
}, k_part

k_goff = load("sc11_kevh_global_off.out")["subsystems"]["kev-harness"]
assert k_goff["l1_enabled"] is False, k_goff
assert k_goff["active_traffic_allowed"] is False, k_goff
assert k_goff["node_effective_modes"] == expected_all_l2, k_goff

k_miss = load("sc11_kevh_missing.out")["subsystems"]["kev-harness"]
assert k_miss["l1_enabled"] is False, k_miss
assert k_miss["active_traffic_allowed"] is False, k_miss
assert k_miss["entrypoints_available"] is False, k_miss
assert k_miss["node_effective_modes"] == expected_all_shadow, k_miss

k_nl = load("sc11_nolink.out")["subsystems"]["kev-harness"]
assert k_nl["l1_enabled"] is False, k_nl
assert k_nl["active_traffic_allowed"] is False, k_nl
assert k_nl["entrypoints_available"] is False, k_nl
assert k_nl["node_effective_modes"] == expected_all_standalone, k_nl

doc_part = load("sc11_doc_partial.out")["summary"]
assert doc_part["entrypoints_ready"] == 5, doc_part
assert doc_part["data_sources_configured"] == 1, doc_part
assert doc_part["healthy"] == 4, doc_part
assert doc_part["unconfigured_sources"] == ["agent-context:memory_source_unconfigured"], doc_part

ac_unconf = load("sc11_mem_unconf.out")["subsystems"]["agent-context"]
assert ac_unconf["rag_available"] is False, ac_unconf
assert ac_unconf["conflict_count"] is None, ac_unconf
assert ac_unconf["conflict_reason"] == "rag_db_unavailable", ac_unconf
assert ac_unconf["reason"] == "memory_source_unconfigured", ac_unconf

ac_missing = load("sc11_ac_missing.out")["subsystems"]["agent-context"]
assert ac_missing["rag_available"] is False, ac_missing
assert ac_missing["conflict_count"] is None, ac_missing
assert ac_missing["conflict_reason"] == "rag_db_unavailable", ac_missing
assert ac_missing["reason"] == "ac_root_missing", ac_missing

ac_nl = load("sc11_nolink.out")["subsystems"]["agent-context"]
assert ac_nl["rag_available"] is False, ac_nl
assert ac_nl["conflict_count"] is None, ac_nl
assert ac_nl["conflict_reason"] == "rag_db_unavailable", ac_nl
assert ac_nl["reason"] == "no_link_mode", ac_nl
PY
pass_case "SC-11: M9 Contract C3 (conflict_count nullability, kev-harness mode split, doctor partial sources) verified"

printf '\nSummary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -ne 0 ]; then
  exit 1
fi
exit 0
