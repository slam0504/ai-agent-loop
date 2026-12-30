#!/usr/bin/env bash
# Cross-repo E2E & drift verification suite for routing-telemetry-p2.
# Compatible with macOS /bin/bash 3.2+, Python 3.9.6+, and shellcheck -S warning.
set -euo pipefail

export LC_ALL=C
export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd -P)"
LOOP_CTL="${REPO_ROOT}/scripts/loop-ctl.sh"
FIXTURE_DIR="${REPO_ROOT}/tests/fixtures/routing-telemetry"

ORIG_LOOP_CTL_WORKFLOW_ROOT="${LOOP_CTL_WORKFLOW_ROOT:-}"
ORIG_WORKFLOW_HOME="${WORKFLOW_HOME:-}"

usage() {
  printf '%s\n' \
    'Usage: tests/test_routing_telemetry_e2e.sh [OPTIONS]' \
    '' \
    'Options:' \
    '  --workflow-root <dir>   Path to sibling workflow repository' \
    '  --workflow-root=<dir>   Path to sibling workflow repository' \
    '  -h, --help              Show this help message'
}

WF_ROOT_ARG=""
while [ "$#" -gt 0 ]; do
  case "$1" in
    --workflow-root)
      if [ "$#" -lt 2 ] || [ -z "${2:-}" ]; then
        printf '[FAIL] --workflow-root requires a non-empty directory\n' >&2
        exit 64
      fi
      WF_ROOT_ARG="$2"
      shift 2
      ;;
    --workflow-root=*)
      WF_ROOT_ARG="${1#--workflow-root=}"
      if [ -z "$WF_ROOT_ARG" ]; then
        printf '[FAIL] --workflow-root requires a non-empty directory\n' >&2
        exit 64
      fi
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf '[FAIL] unknown option: %s\n' "$1" >&2
      usage >&2
      exit 64
      ;;
  esac
done

if [ -x "/usr/bin/python3" ] && /usr/bin/python3 -B -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1; then
  PY_BIN="/usr/bin/python3"
  export PATH="/usr/bin:${PATH}"
else
  PY_BIN="$(command -v python3 2>/dev/null || true)"
fi

if [ -z "$PY_BIN" ] || ! "$PY_BIN" -B -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1; then
  printf '[FAIL] Python 3.9+ is required\n' >&2
  exit 1
fi

resolve_workflow_root() {
  local cand=""
  local marker="teamwork-workflow/skill/scripts/l0-routing-telemetry.py"

  if [ -n "$WF_ROOT_ARG" ]; then
    if [ -d "$WF_ROOT_ARG" ] && [ -f "${WF_ROOT_ARG}/${marker}" ]; then
      (cd -P "$WF_ROOT_ARG" && pwd)
      return 0
    fi
    return 1
  fi

  if [ -n "$ORIG_LOOP_CTL_WORKFLOW_ROOT" ] && [ -d "$ORIG_LOOP_CTL_WORKFLOW_ROOT" ] && [ -f "${ORIG_LOOP_CTL_WORKFLOW_ROOT}/${marker}" ]; then
    (cd -P "$ORIG_LOOP_CTL_WORKFLOW_ROOT" && pwd)
    return 0
  fi

  if [ -n "$ORIG_WORKFLOW_HOME" ] && [ -d "$ORIG_WORKFLOW_HOME" ] && [ -f "${ORIG_WORKFLOW_HOME}/${marker}" ]; then
    (cd -P "$ORIG_WORKFLOW_HOME" && pwd)
    return 0
  fi

  for cand in "${REPO_ROOT}/../workflow-rt" "${REPO_ROOT}/../workflow"; do
    if [ -d "$cand" ] && [ -f "${cand}/${marker}" ]; then
      (cd -P "$cand" && pwd)
      return 0
    fi
  done

  return 1
}

WF_ROOT=""
if ! WF_ROOT="$(resolve_workflow_root)"; then
  printf '[FAIL] workflow repository with l0-routing-telemetry.py not found (pass --workflow-root <dir> or set LOOP_CTL_WORKFLOW_ROOT)\n' >&2
  exit 1
fi

WF_SCRIPTS="${WF_ROOT}/teamwork-workflow/skill/scripts"
INIT_RUN_SH="${WF_SCRIPTS}/init-run.sh"
PRE_AUDIT_SH="${WF_SCRIPTS}/pre-audit.sh"
STATE_GATE_PY="${WF_SCRIPTS}/l0-state-gate.py"

for req_script in "$INIT_RUN_SH" "$PRE_AUDIT_SH" "$STATE_GATE_PY" "$LOOP_CTL"; do
  if [ ! -f "$req_script" ]; then
    printf '[FAIL] required entrypoint missing: %s\n' "$(basename "$req_script")" >&2
    exit 1
  fi
done

SCRATCH_BASE="${REPO_ROOT}/.scratch"
mkdir -p "$SCRATCH_BASE"
WORK_TMP="${SCRATCH_BASE}/test_rt_e2e_$$"
ISO_HOME="${WORK_TMP}/home"
ISO_TMP="${WORK_TMP}/tmp"
mkdir -p "$ISO_HOME" "$ISO_TMP"

cleanup() {
  rm -rf "$WORK_TMP"
  rmdir "$SCRATCH_BASE" 2>/dev/null || true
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

assert_no_host_path_leak() {
  local label="$1"
  local target_file="$2"
  local u_pfx="/""Users/"
  local h_pfx="/""home/"
  if grep -Fq -- "$u_pfx" "$target_file" || grep -Fq -- "$h_pfx" "$target_file"; then
    fail_case "${label}: leaked host path prefix"
    return 1
  fi
  return 0
}

run_isolated() {
  local workdir="$1"
  local out_file="$2"
  local err_file="$3"
  shift 3
  set +e
  (
    cd "$workdir"
    unset LOOP_CTL_ROUTING_TELEMETRY LOOP_CTL_ROUTING_TELEMETRY_ROOT \
      LOOP_CTL_WORKFLOW_ROOT WORKFLOW_CONFIG WORKFLOW_HOME AC_RUN_DIR \
      GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE \
      GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES \
      GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT
    HOME="$ISO_HOME" \
      TMPDIR="$ISO_TMP" \
      LC_ALL=C \
      PYTHONDONTWRITEBYTECODE=1 \
      LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1 \
      "$@"
  ) >"$out_file" 2>"$err_file"
  LAST_RC=$?
  set -e
}

# ============================================================================
# Part 1: Cross-repo E2E (init-run -> pre-audit -> summarize -> status -> dashboard)
# ============================================================================
SYNTH_REPO="${WORK_TMP}/synth-repo"
mkdir -p "$SYNTH_REPO"
printf '# Synthetic E2E Repo\n' > "${SYNTH_REPO}/README.md"

run_isolated "$SYNTH_REPO" "${WORK_TMP}/git_init.out" "${WORK_TMP}/git_init.err" \
  env GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$SYNTH_REPO" init
if [ "$LAST_RC" -ne 0 ]; then
  printf '[FAIL] synthetic git init failed (exit %d)\n' "$LAST_RC" >&2
  exit 1
fi

run_isolated "$SYNTH_REPO" "${WORK_TMP}/git_add.out" "${WORK_TMP}/git_add.err" \
  env GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git -C "$SYNTH_REPO" add README.md
if [ "$LAST_RC" -ne 0 ]; then
  printf '[FAIL] synthetic git add failed (exit %d)\n' "$LAST_RC" >&2
  exit 1
fi

run_isolated "$SYNTH_REPO" "${WORK_TMP}/git_commit.out" "${WORK_TMP}/git_commit.err" \
  env GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
  git -C "$SYNTH_REPO" -c user.name=Test -c user.email=test@example.local commit -m "init"
if [ "$LAST_RC" -ne 0 ]; then
  printf '[FAIL] synthetic git commit failed (exit %d)\n' "$LAST_RC" >&2
  exit 1
fi

MILESTONES_FILE="${WORK_TMP}/milestones.md"
cat <<'EOF' > "$MILESTONES_FILE"
# Synthetic Milestones

### M1: Synthetic
- **目標**：Cross-repo telemetry parity verification
- **允許修改檔案**：`README.md`
EOF

LOW_JSON="${WORK_TMP}/triage-low.json"
printf '%s\n' '{"changed_files":1,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.1,"coverage_gap":0.1,"risk_tags":[]}' > "$LOW_JSON"

TRIPPED_JSON="${WORK_TMP}/breaker-tripped.json"
printf '%s\n' '{"state":"closed","consecutive_failures":3,"outcome":"failure"}' > "$TRIPPED_JSON"

RUN_DIR="${WORK_TMP}/e2e-run"
TELEMETRY_FILE="${RUN_DIR}/routing-telemetry.jsonl"
REVIEW_PACK="${RUN_DIR}/review-pack.md"
HUD_HTML="${RUN_DIR}/hud.html"

run_isolated "$WF_ROOT" "${WORK_TMP}/step1_init.out" "${WORK_TMP}/step1_init.err" \
  /bin/bash "$INIT_RUN_SH" \
  --triage-input "$LOW_JSON" \
  --adopted-route standard \
  "$RUN_DIR" e2e-cross-1 "$SYNTH_REPO"
if [ "$LAST_RC" -eq 0 ]; then
  pass_case "E2E Step 1: init-run.sh --triage-input (exit 0)"
else
  fail_case "E2E Step 1: init-run.sh failed (exit ${LAST_RC})"
fi

run_isolated "$WF_ROOT" "${WORK_TMP}/step2_preaudit.out" "${WORK_TMP}/step2_preaudit.err" \
  /bin/bash "$PRE_AUDIT_SH" \
  --workdir "$SYNTH_REPO" \
  --milestones "$MILESTONES_FILE" \
  --milestone M1 \
  --round 1 \
  --verify-cmd "true" \
  --output "$REVIEW_PACK" \
  --telemetry-file "$TELEMETRY_FILE" \
  --telemetry-allowed-root "$RUN_DIR" \
  --breaker-input "$TRIPPED_JSON" \
  --task-id e2e-cross-1 \
  --record-outcome escalated
if [ "$LAST_RC" -eq 0 ]; then
  pass_case "E2E Step 2: pre-audit.sh --breaker-input --record-outcome escalated (exit 0, 2A recommend-only)"
else
  fail_case "E2E Step 2: pre-audit.sh failed (exit ${LAST_RC})"
fi

WF_SUM_OUT="${WORK_TMP}/step3_summarize.out"
WF_SUM_ERR="${WORK_TMP}/step3_summarize.err"
run_isolated "$WF_ROOT" "$WF_SUM_OUT" "$WF_SUM_ERR" \
  "$PY_BIN" -B "$STATE_GATE_PY" telemetry summarize \
  --json --allowed-root "$RUN_DIR" --file "$TELEMETRY_FILE"
if [ "$LAST_RC" -eq 0 ]; then
  pass_case "E2E Step 3: workflow l0-state-gate.py telemetry summarize --json (exit 0)"
else
  fail_case "E2E Step 3: workflow summarize failed (exit ${LAST_RC})"
fi

STATUS_OUT="${WORK_TMP}/step4_status.out"
STATUS_ERR="${WORK_TMP}/step4_status.err"
run_isolated "$REPO_ROOT" "$STATUS_OUT" "$STATUS_ERR" \
  /bin/bash "$LOOP_CTL" status --json \
  --workflow-root "$WF_ROOT" \
  --routing-telemetry "$TELEMETRY_FILE" \
  --routing-telemetry-root "$RUN_DIR"
if [ "$LAST_RC" -eq 0 ]; then
  pass_case "E2E Step 4: loop-ctl.sh status --json (exit 0)"
else
  fail_case "E2E Step 4: loop-ctl.sh status failed (exit ${LAST_RC})"
fi

DASH_OUT="${WORK_TMP}/step5_dash.out"
DASH_ERR="${WORK_TMP}/step5_dash.err"
run_isolated "$REPO_ROOT" "$DASH_OUT" "$DASH_ERR" \
  /bin/bash "$LOOP_CTL" dashboard --out "$HUD_HTML" --json \
  --workflow-root "$WF_ROOT" \
  --routing-telemetry "$TELEMETRY_FILE" \
  --routing-telemetry-root "$RUN_DIR"
if [ "$LAST_RC" -eq 0 ]; then
  pass_case "E2E Step 5: loop-ctl.sh dashboard --out --json (exit 0)"
else
  fail_case "E2E Step 5: loop-ctl.sh dashboard failed (exit ${LAST_RC})"
fi

if assert_no_host_path_leak "E2E status stdout" "$STATUS_OUT" && \
   assert_no_host_path_leak "E2E status stderr" "$STATUS_ERR" && \
   assert_no_host_path_leak "E2E dashboard stdout" "$DASH_OUT" && \
   assert_no_host_path_leak "E2E dashboard stderr" "$DASH_ERR" && \
   [ -f "$HUD_HTML" ] && \
   assert_no_host_path_leak "E2E hud.html" "$HUD_HTML"; then
  pass_case "E2E Path Hygiene: zero host path leak in status, dashboard, and hud.html"
fi

if "$PY_BIN" -B -c '
import json
import re
import sys

jsonl_path, pack_path, wf_sum_path, status_path, dash_path = sys.argv[1:6]

with open(jsonl_path, "r", encoding="utf-8") as fh:
    events = [json.loads(line) for line in fh if line.strip()]
assert len(events) == 3, f"expected 3 JSONL events, got {len(events)}"
assert {ev.get("task_id") for ev in events} == {"e2e-cross-1"}
triage_evs = [ev for ev in events if ev.get("event_type") == "triage"]
breaker_evs = [ev for ev in events if ev.get("event_type") == "breaker"]
outcome_evs = [ev for ev in events if ev.get("event_type") == "outcome"]
assert len(triage_evs) == 1 and len(breaker_evs) == 1 and len(outcome_evs) == 1
assert triage_evs[0]["l0_route"] == "fast"
assert triage_evs[0]["adopted_route"] == "standard"
assert breaker_evs[0]["should_trip"] is True
assert breaker_evs[0]["recommended_action"] != "continue"
assert breaker_evs[0]["executed_abort"] is False
assert outcome_evs[0]["result"] == "escalated"

with open(pack_path, "r", encoding="utf-8") as fh:
    pack_text = fh.read()
end_marker = "<<<審查包結束>>>"
heading = "### 路由遙測"
assert end_marker in pack_text and heading in pack_text
h_idx = pack_text.index(heading)
e_idx = pack_text.index(end_marker)
assert h_idx < e_idx
sec_lines = []
for idx, line in enumerate(pack_text[h_idx:e_idx].splitlines()):
    if idx > 0 and re.match(r"^#{2,3}\s+", line):
        break
    sec_lines.append(line)
section = "\n".join(sec_lines)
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
    assert expected_line in section, f"review-pack missing {expected_line!r}"

with open(wf_sum_path, "r", encoding="utf-8") as fh:
    wf_sum = json.load(fh)
with open(status_path, "r", encoding="utf-8") as fh:
    status_rt = json.load(fh)["routing_telemetry"]
with open(dash_path, "r", encoding="utf-8") as fh:
    dash_rt = json.load(fh)["routing_telemetry"]

expected = {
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
    "reason": None,
}
for name, obj in (("workflow", wf_sum), ("status", status_rt), ("dashboard", dash_rt)):
    for key, val in expected.items():
        assert obj.get(key) == val, f"{name}: {key}={obj.get(key)!r} != {val!r}"
' "$TELEMETRY_FILE" "$REVIEW_PACK" "$WF_SUM_OUT" "$STATUS_OUT" "$DASH_OUT"; then
  pass_case "E2E Step 6: 5-way same-snapshot parity (JSONL, review-pack, workflow, status, dashboard)"
else
  fail_case "E2E Step 6: 5-way same-snapshot parity check failed"
fi

# ============================================================================
# Part 2: Cross-repo Drift Tests across 6 fixtures
# ============================================================================
for fixture_name in valid_multi.jsonl empty.jsonl corrupt.jsonl downgrade.jsonl abort_true.jsonl forbidden_key.jsonl; do
  fixture_path="${FIXTURE_DIR}/${fixture_name}"
  if [ ! -f "$fixture_path" ]; then
    fail_case "Drift (${fixture_name}): fixture missing"
    continue
  fi

  wf_out="${WORK_TMP}/drift_wf_${fixture_name}.out"
  wf_err="${WORK_TMP}/drift_wf_${fixture_name}.err"
  run_isolated "$WF_ROOT" "$wf_out" "$wf_err" \
    "$PY_BIN" -B "$STATE_GATE_PY" telemetry summarize \
    --json --allowed-root "$FIXTURE_DIR" --file "$fixture_path"
  wf_rc=$LAST_RC

  aal_out="${WORK_TMP}/drift_aal_${fixture_name}.out"
  aal_err="${WORK_TMP}/drift_aal_${fixture_name}.err"
  run_isolated "$REPO_ROOT" "$aal_out" "$aal_err" \
    /bin/bash "$LOOP_CTL" status --json \
    --workflow-root "$WF_ROOT" \
    --routing-telemetry "$fixture_path" \
    --routing-telemetry-root "$FIXTURE_DIR"
  aal_rc=$LAST_RC

  assert_no_host_path_leak "Drift (${fixture_name}) loop-ctl stdout" "$aal_out" || continue
  assert_no_host_path_leak "Drift (${fixture_name}) loop-ctl stderr" "$aal_err" || continue

  if "$PY_BIN" -B -c '
import json
import sys

fname, wf_rc_s, wf_out_p, aal_rc_s, aal_out_p = sys.argv[1:6]
wf_rc = int(wf_rc_s)
aal_rc = int(aal_rc_s)

with open(wf_out_p, "r", encoding="utf-8") as fh:
    wf = json.load(fh)
with open(aal_out_p, "r", encoding="utf-8") as fh:
    aal = json.load(fh)["routing_telemetry"]

metric_keys = (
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

if fname == "valid_multi.jsonl":
    assert wf_rc == 0 and aal_rc == 0, f"{fname}: rc wf={wf_rc} aal={aal_rc}"
    assert wf.get("state") == "available" and aal.get("state") == "available"
    assert wf.get("reason") is None and aal.get("reason") is None
    for k in metric_keys:
        assert wf.get(k) == aal.get(k), f"{fname}: {k} wf={wf.get(k)!r} != aal={aal.get(k)!r}"
        assert wf.get(k) is not None, f"{fname}: {k} must not be None"
elif fname == "empty.jsonl":
    assert wf_rc == 0 and aal_rc == 0, f"{fname}: rc wf={wf_rc} aal={aal_rc}"
    wf_state = wf.get("state")
    aal_state = aal.get("state")
    assert wf_state == "zero", f"{fname}: wf state={wf_state!r}"
    assert aal_state == "available", f"{fname}: aal state={aal_state!r}"
    assert wf.get("reason") is None and aal.get("reason") is None
    for k in metric_keys:
        assert wf.get(k) == aal.get(k), f"{fname}: {k} wf={wf.get(k)!r} != aal={aal.get(k)!r}"
    assert wf["event_count"] == 0 and wf["task_count"] == 0
else:
    assert wf_rc == 2, f"{fname}: wf_rc={wf_rc} != 2"
    assert aal_rc == 0, f"{fname}: aal_rc={aal_rc} != 0"
    assert wf.get("state") == "unknown" and aal.get("state") == "unknown"
    assert isinstance(wf.get("reason"), str) and wf.get("reason")
    assert isinstance(aal.get("reason"), str) and aal.get("reason")
    for k in metric_keys:
        assert k in wf and wf[k] is None, f"{fname}: wf[{k}]={wf.get(k)!r} != None"
        assert k in aal and aal[k] is None, f"{fname}: aal[{k}]={aal.get(k)!r} != None"
' "$fixture_name" "$wf_rc" "$wf_out" "$aal_rc" "$aal_out"; then
    pass_case "Drift (${fixture_name}): workflow & loop-ctl parity verified"
  else
    fail_case "Drift (${fixture_name}): parity check failed"
  fi
done

printf 'SUMMARY: PASS=%d FAIL=%d\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -ne 0 ]; then
  exit 1
fi
exit 0
