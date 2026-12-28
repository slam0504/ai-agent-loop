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
import json, re, sys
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
    # HUD effects
    "clip-path",
    "repeating-linear-gradient",
    "box-shadow",
    "text-shadow",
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
):
    assert token in html_text, f"missing {token} in HTML"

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

lower_html = html_text.lower()
for forbidden in ("<link", "@import", "<script", "url(http", "http://", "https://"):
    assert forbidden not in lower_html, f"forbidden external/injection token found: {forbidden}"

payload = json.load(open(sys.argv[2], encoding="utf-8"))
assert payload["schema"] == "loop-dashboard/1"
assert payload["written"] is True
assert payload["out_name"] == "dashboard.html"
assert len(payload["dimensions"]) == 5
PY
pass_case "SC-06: dashboard HTML content, Night City HUD tokens & JSON verified"

# SC-06b: XSS escaping test (CLI end-to-end + _render_dashboard_html direct unit check)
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
printf '{"gate":"pending-surface","ok":true,"state":"unknown","pending_count":null,"reason":"<script>alert(1)</script>","line":"<script>alert(1)</script>"}\n'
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

python3 -B - "$LOOP_CTL" "$XSS_HTML" <<'PY'
import ast, sys

loop_ctl_text = open(sys.argv[1], encoding="utf-8").read()
xss_cli_html = open(sys.argv[2], encoding="utf-8").read()
assert "<script" not in xss_cli_html.lower(), "raw <script> leaked in CLI dashboard HTML"

marker = '"$PY_BIN" -B -c \'\n'
start = loop_ctl_text.rindex(marker) + len(marker)
end = loop_ctl_text.rindex("\n'")
py_src = loop_ctl_text[start:end]
tree = ast.parse(py_src)
tree.body = [
    node for node in tree.body
    if not (isinstance(node, ast.If) and isinstance(node.test, ast.Compare))
]
ns = {}
exec(compile(tree, sys.argv[1], "exec"), ns)

xss_payload = "<script>alert(1)</script>"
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
rendered = ns["_render_dashboard_html"](
    mode=xss_payload,
    as_of=xss_payload,
    subsystems=subs,
    pending=pending,
    dimensions=dims,
)
assert "&lt;script&gt;alert(1)&lt;/script&gt;" in rendered, "escaped &lt;script&gt; missing from _render_dashboard_html output"
assert "<script" not in rendered.lower(), "raw <script> found in _render_dashboard_html output"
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
if [ -n "$REAL_BASE" ] && [ -d "${REAL_BASE}/project/agent-context-mcp-server/src/agent_context/memory_lifecycle" ]; then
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
assert ac["conflict_count"] == 2, ac
assert ac["draft_candidate_count"] == 1, ac
assert ac["total_entries"] == 4, ac
PY
    pass_case "SC-09: real agent_context.memory_lifecycle.cli realistic fixture integration verified"
  fi
fi

printf '\nSummary: %d passed, %d failed\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -ne 0 ]; then
  exit 1
fi
exit 0
