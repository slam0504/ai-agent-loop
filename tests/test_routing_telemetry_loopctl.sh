#!/usr/bin/env bash
# Verification suite for routing-telemetry-p1 (loop-ctl.sh & HUD read-only aggregation).
# Compatible with macOS /bin/bash 3.2+ and Python 3.9.6+.
set -euo pipefail

export LC_ALL=C
export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd -P)"
LOOP_CTL="${REPO_ROOT}/scripts/loop-ctl.sh"
FIXTURE_DIR="${REPO_ROOT}/tests/fixtures/routing-telemetry"

# Prefer macOS system /usr/bin/python3 (3.9.6) so minimum supported Python is exercised.
if [ -x "/usr/bin/python3" ] && /usr/bin/python3 -B -c 'import sys; raise SystemExit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1; then
  PY_BIN="/usr/bin/python3"
  export PATH="/usr/bin:${PATH}"
else
  PY_BIN="$(command -v python3)"
fi

SCRATCH_BASE="${REPO_ROOT}/.scratch"
mkdir -p "$SCRATCH_BASE"
WORK_TMP="${SCRATCH_BASE}/test_rt_loopctl_$$"
ISO_HOME="${WORK_TMP}/home"
mkdir -p "$ISO_HOME"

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

sha256_file() {
  "$PY_BIN" -B -c '
import hashlib, sys
with open(sys.argv[1], "rb") as fh:
    print(hashlib.sha256(fh.read()).hexdigest())
' "$1"
}

assert_no_host_path_leak() {
  local label="$1"
  local content_file="$2"
  if grep -Fq -- "/Users/" "$content_file" || grep -Fq -- "/home/" "$content_file"; then
    fail_case "${label}: leaked host absolute path (/Users/ or /home/)"
    return 1
  fi
  return 0
}

run_isolated_loop_ctl() {
  local out_file="$1"
  local err_file="$2"
  shift 2
  set +e
  (
    cd "$REPO_ROOT"
    unset LOOP_CTL_ROUTING_TELEMETRY LOOP_CTL_ROUTING_TELEMETRY_ROOT WORKFLOW_CONFIG WORKFLOW_HOME AC_RUN_DIR
    HOME="$ISO_HOME" \
      LC_ALL=C \
      PYTHONDONTWRITEBYTECODE=1 \
      LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1 \
      /bin/bash "$LOOP_CTL" "$@"
  ) >"$out_file" 2>"$err_file"
  LAST_RC=$?
  set -e
}

run_isolated_loop_ctl_with_env_rt() {
  local env_rt="$1"
  local out_file="$2"
  local err_file="$3"
  shift 3
  set +e
  (
    cd "$REPO_ROOT"
    unset LOOP_CTL_ROUTING_TELEMETRY_ROOT WORKFLOW_CONFIG WORKFLOW_HOME AC_RUN_DIR
    HOME="$ISO_HOME" \
      LC_ALL=C \
      PYTHONDONTWRITEBYTECODE=1 \
      LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1 \
      LOOP_CTL_ROUTING_TELEMETRY="$env_rt" \
      /bin/bash "$LOOP_CTL" "$@"
  ) >"$out_file" 2>"$err_file"
  LAST_RC=$?
  set -e
}

check_rt_json() {
  local label="$1"
  local json_file="$2"
  local expect_state="$3"
  local expect_reason="$4"
  local expect_events="$5"
  local expect_tasks="$6"
  if "$PY_BIN" -B -c '
import json, sys

label, path, exp_state, exp_reason, exp_ev, exp_tk = sys.argv[1:7]
with open(path, "r", encoding="utf-8") as fh:
    data = json.load(fh)

expected_subs = ("workflow", "rag-harness", "agent-context", "kev-harness", "mcts-dual-system")
subs = data.get("subsystems")
assert isinstance(subs, dict), f"{label}: missing subsystems"
for name in expected_subs:
    assert name in subs, f"{label}: missing subsystem {name}"

rt = data.get("routing_telemetry")
assert isinstance(rt, dict), f"{label}: missing routing_telemetry"
actual_state = rt.get("state")
assert actual_state == exp_state, f"{label}: expected state={exp_state!r}, got {actual_state!r}"

if exp_reason != "*":
    want_reason = None if exp_reason == "NONE" else exp_reason
    actual_reason = rt.get("reason")
    assert actual_reason == want_reason, f"{label}: expected reason={want_reason!r}, got {actual_reason!r}"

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
if exp_state != "available":
    for k in metric_keys:
        val = rt.get(k)
        assert k in rt and val is None, f"{label}: expected {k}=None, got {val!r}"
else:
    if exp_ev != "*":
        actual_ev = rt.get("event_count")
        assert actual_ev == int(exp_ev), f"{label}: expected event_count={exp_ev}, got {actual_ev!r}"
    if exp_tk != "*":
        actual_tk = rt.get("task_count")
        assert actual_tk == int(exp_tk), f"{label}: expected task_count={exp_tk}, got {actual_tk!r}"
' "$label" "$json_file" "$expect_state" "$expect_reason" "$expect_events" "$expect_tasks"; then
    pass_case "$label"
  else
    fail_case "$label"
  fi
}

PY_VER="$("$PY_BIN" -B -c 'import platform; print(platform.python_version())')"
printf '[INFO] Running routing-telemetry loop-ctl suite with %s (%s)\n' "$PY_BIN" "$PY_VER"

# ============================================================================
# B1: dashboard --out must refuse overwriting routing telemetry source
# ============================================================================
B1_REAL_DIR="${WORK_TMP}/b1_real"
mkdir -p "$B1_REAL_DIR"
B1_SRC="${B1_REAL_DIR}/rt_copy.jsonl"
cp "${FIXTURE_DIR}/valid_multi.jsonl" "$B1_SRC"
B1_ORIG_SHA="$(sha256_file "$B1_SRC")"

B1_REL_SRC="$("$PY_BIN" -B -c 'import os, sys; print(os.path.relpath(sys.argv[1], sys.argv[2]))' "$B1_SRC" "$REPO_ROOT")"
B1_OUT_SYMLINK="${WORK_TMP}/b1_out_link.html"
ln -s "$B1_SRC" "$B1_OUT_SYMLINK"
B1_ALIAS_DIR="${WORK_TMP}/b1_alias_dir"
ln -s "$B1_REAL_DIR" "$B1_ALIAS_DIR"
B1_HARDLINK="${WORK_TMP}/b1_out_hardlink.html"
ln "$B1_SRC" "$B1_HARDLINK"

check_b1_blocked() {
  local label="$1"
  local out_file="$2"
  local err_file="$3"
  local rc="$4"
  local cur_sha
  cur_sha="$(sha256_file "$B1_SRC")"
  if [ "$rc" -ne 2 ]; then
    fail_case "${label}: expected exit 2 (EXIT_BLOCKED), got ${rc}"
    return
  fi
  if [ "$cur_sha" != "$B1_ORIG_SHA" ]; then
    fail_case "${label}: routing telemetry source SHA-256 changed (${B1_ORIG_SHA} -> ${cur_sha})"
    return
  fi
  if ! assert_no_host_path_leak "${label}.stdout" "$out_file"; then
    return
  fi
  if ! assert_no_host_path_leak "${label}.stderr" "$err_file"; then
    return
  fi
  pass_case "${label} (exit 2, SHA-256 unchanged, zero path leak)"
}

run_isolated_loop_ctl "${WORK_TMP}/b1_abs.out" "${WORK_TMP}/b1_abs.err" \
  dashboard --out "$B1_SRC" --json --routing-telemetry "$B1_SRC"
check_b1_blocked "B1a: CLI same absolute path" "${WORK_TMP}/b1_abs.out" "${WORK_TMP}/b1_abs.err" "$LAST_RC"

run_isolated_loop_ctl "${WORK_TMP}/b1_rel.out" "${WORK_TMP}/b1_rel.err" \
  dashboard --out "$B1_REL_SRC" --json --routing-telemetry "$B1_SRC"
check_b1_blocked "B1b: CLI relative path alias" "${WORK_TMP}/b1_rel.out" "${WORK_TMP}/b1_rel.err" "$LAST_RC"

run_isolated_loop_ctl "${WORK_TMP}/b1_sym.out" "${WORK_TMP}/b1_sym.err" \
  dashboard --out "$B1_OUT_SYMLINK" --json --routing-telemetry "$B1_SRC"
check_b1_blocked "B1c: CLI symlink --out pointing to source" "${WORK_TMP}/b1_sym.out" "${WORK_TMP}/b1_sym.err" "$LAST_RC"

run_isolated_loop_ctl "${WORK_TMP}/b1_alias.out" "${WORK_TMP}/b1_alias.err" \
  dashboard --out "${B1_ALIAS_DIR}/rt_copy.jsonl" --json --routing-telemetry "$B1_SRC"
check_b1_blocked "B1d: CLI symlinked parent directory alias" "${WORK_TMP}/b1_alias.out" "${WORK_TMP}/b1_alias.err" "$LAST_RC"

run_isolated_loop_ctl "${WORK_TMP}/b1_hard.out" "${WORK_TMP}/b1_hard.err" \
  dashboard --out "$B1_HARDLINK" --json --routing-telemetry "$B1_SRC"
check_b1_blocked "B1e: CLI hardlink --out to source" "${WORK_TMP}/b1_hard.out" "${WORK_TMP}/b1_hard.err" "$LAST_RC"

run_isolated_loop_ctl_with_env_rt "$B1_SRC" "${WORK_TMP}/b1_env.out" "${WORK_TMP}/b1_env.err" \
  dashboard --out "$B1_SRC" --json
check_b1_blocked "B1f: env LOOP_CTL_ROUTING_TELEMETRY same path" "${WORK_TMP}/b1_env.out" "${WORK_TMP}/b1_env.err" "$LAST_RC"

# ============================================================================
# B2: Deeply nested JSON (3,000B & 8,000B) safe degradation on Python 3.9.6
# ============================================================================
DEEP_3000="${WORK_TMP}/deep_3000.jsonl"
DEEP_8000="${WORK_TMP}/deep_8000.jsonl"
"$PY_BIN" -B -c '
import sys
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    fh.write(("[" * 1500) + ("]" * 1500) + "\n")
with open(sys.argv[2], "w", encoding="utf-8") as fh:
    fh.write(("[" * 4000) + ("]" * 4000) + "\n")
' "$DEEP_3000" "$DEEP_8000"

for subcmd in status dashboard; do
  run_isolated_loop_ctl "${WORK_TMP}/b2_3000_${subcmd}.out" "${WORK_TMP}/b2_3000_${subcmd}.err" \
    "$subcmd" --json --routing-telemetry "$DEEP_3000" --routing-telemetry-root "$WORK_TMP"
  if [ "$LAST_RC" -ne 0 ]; then
    fail_case "B2: 3000B nested JSON (${subcmd}) expected exit 0, got ${LAST_RC}"
  else
    assert_no_host_path_leak "B2 3000B (${subcmd})" "${WORK_TMP}/b2_3000_${subcmd}.out"
    check_rt_json "B2: 3000B nested JSON (${subcmd}, Python ${PY_VER})" \
      "${WORK_TMP}/b2_3000_${subcmd}.out" "unknown" "invalid_json" "*" "*"
  fi

  run_isolated_loop_ctl "${WORK_TMP}/b2_8000_${subcmd}.out" "${WORK_TMP}/b2_8000_${subcmd}.err" \
    "$subcmd" --json --routing-telemetry "$DEEP_8000" --routing-telemetry-root "$WORK_TMP"
  if [ "$LAST_RC" -ne 0 ]; then
    fail_case "B2: 8000B nested JSON (${subcmd}) expected exit 0, got ${LAST_RC}"
  else
    assert_no_host_path_leak "B2 8000B (${subcmd})" "${WORK_TMP}/b2_8000_${subcmd}.out"
    check_rt_json "B2: 8000B nested JSON (${subcmd}, Python ${PY_VER})" \
      "${WORK_TMP}/b2_8000_${subcmd}.out" "unknown" "invalid_json" "*" "*"
  fi
done

# ============================================================================
# B3: Unified dir_fd O_NOFOLLOW (allowed_root ancestor/self & no-root mode)
# ============================================================================
B3_ANCESTOR="${WORK_TMP}/b3_real_ancestor"
B3_ROOT="${B3_ANCESTOR}/allowed_root"
mkdir -p "$B3_ROOT"
B3_FILE="${B3_ROOT}/rt.jsonl"
cp "${FIXTURE_DIR}/valid_multi.jsonl" "$B3_FILE"

B3_LINK_ANCESTOR="${WORK_TMP}/b3_link_ancestor"
ln -s "$B3_ANCESTOR" "$B3_LINK_ANCESTOR"
B3_LINK_ROOT="${WORK_TMP}/b3_link_root"
ln -s "$B3_ROOT" "$B3_LINK_ROOT"
B3_LEAF_LINK="${B3_ROOT}/leaf_link.jsonl"
ln -s "$B3_FILE" "$B3_LEAF_LINK"

run_isolated_loop_ctl "${WORK_TMP}/b3_anc.out" "${WORK_TMP}/b3_anc.err" \
  status --json \
  --routing-telemetry "${B3_LINK_ANCESTOR}/allowed_root/rt.jsonl" \
  --routing-telemetry-root "${B3_LINK_ANCESTOR}/allowed_root"
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "B3a: allowed_root ancestor symlink expected exit 0, got ${LAST_RC}"
else
  check_rt_json "B3a: allowed_root ancestor symlink -> unknown/symlink_forbidden" \
    "${WORK_TMP}/b3_anc.out" "unknown" "symlink_forbidden" "*" "*"
fi

run_isolated_loop_ctl "${WORK_TMP}/b3_self.out" "${WORK_TMP}/b3_self.err" \
  status --json \
  --routing-telemetry "${B3_LINK_ROOT}/rt.jsonl" \
  --routing-telemetry-root "$B3_LINK_ROOT"
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "B3b: allowed_root self symlink expected exit 0, got ${LAST_RC}"
else
  check_rt_json "B3b: allowed_root self symlink -> unknown/symlink_forbidden" \
    "${WORK_TMP}/b3_self.out" "unknown" "symlink_forbidden" "*" "*"
fi

run_isolated_loop_ctl "${WORK_TMP}/b3_noroot_p.out" "${WORK_TMP}/b3_noroot_p.err" \
  status --json --routing-telemetry "${B3_LINK_ROOT}/rt.jsonl"
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "B3c: no-root parent symlink expected exit 0, got ${LAST_RC}"
else
  check_rt_json "B3c: no-root parent symlink -> unknown/symlink_forbidden" \
    "${WORK_TMP}/b3_noroot_p.out" "unknown" "symlink_forbidden" "*" "*"
fi

run_isolated_loop_ctl "${WORK_TMP}/b3_noroot_l.out" "${WORK_TMP}/b3_noroot_l.err" \
  status --json --routing-telemetry "$B3_LEAF_LINK"
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "B3d: no-root leaf symlink expected exit 0, got ${LAST_RC}"
else
  check_rt_json "B3d: no-root leaf symlink -> unknown/symlink_forbidden" \
    "${WORK_TMP}/b3_noroot_l.out" "unknown" "symlink_forbidden" "*" "*"
fi

run_isolated_loop_ctl "${WORK_TMP}/b3_noroot_ok.out" "${WORK_TMP}/b3_noroot_ok.err" \
  status --json --routing-telemetry "$B3_FILE"
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "B3e: no-root valid real file expected exit 0, got ${LAST_RC}"
else
  check_rt_json "B3e: no-root valid real file in .scratch -> available" \
    "${WORK_TMP}/b3_noroot_ok.out" "available" "NONE" "4" "2"
fi

# ============================================================================
# B4: Default .scratch boundary enforced when routing-telemetry-root is omitted
# ============================================================================
run_isolated_loop_ctl "${WORK_TMP}/b4_fixture.out" "${WORK_TMP}/b4_fixture.err" \
  status --json --routing-telemetry "${FIXTURE_DIR}/valid_multi.jsonl"
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "B4a: no-root repo fixture outside .scratch expected exit 0, got ${LAST_RC}"
elif assert_no_host_path_leak "B4a.stdout" "${WORK_TMP}/b4_fixture.out" && \
     assert_no_host_path_leak "B4a.stderr" "${WORK_TMP}/b4_fixture.err"; then
  check_rt_json "B4a: no-root repo fixture outside .scratch -> unknown/path_escape" \
    "${WORK_TMP}/b4_fixture.out" "unknown" "path_escape" "*" "*"
fi

run_isolated_loop_ctl "${WORK_TMP}/b4_etc.out" "${WORK_TMP}/b4_etc.err" \
  status --json --routing-telemetry "/etc/hosts"
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "B4b: no-root /etc/hosts expected exit 0, got ${LAST_RC}"
elif assert_no_host_path_leak "B4b.stdout" "${WORK_TMP}/b4_etc.out" && \
     assert_no_host_path_leak "B4b.stderr" "${WORK_TMP}/b4_etc.err"; then
  check_rt_json "B4b: no-root /etc/hosts -> unknown/path_escape" \
    "${WORK_TMP}/b4_etc.out" "unknown" "path_escape" "*" "*"
fi

run_isolated_loop_ctl_with_env_rt "${FIXTURE_DIR}/valid_multi.jsonl" \
  "${WORK_TMP}/b4_env.out" "${WORK_TMP}/b4_env.err" \
  status --json
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "B4c: no-root env outside .scratch expected exit 0, got ${LAST_RC}"
elif assert_no_host_path_leak "B4c.stdout" "${WORK_TMP}/b4_env.out" && \
     assert_no_host_path_leak "B4c.stderr" "${WORK_TMP}/b4_env.err"; then
  check_rt_json "B4c: no-root env outside .scratch -> unknown/path_escape" \
    "${WORK_TMP}/b4_env.out" "unknown" "path_escape" "*" "*"
fi

B4_DASH_HTML="${WORK_TMP}/b4_dash.html"
run_isolated_loop_ctl "${WORK_TMP}/b4_dash.out" "${WORK_TMP}/b4_dash.err" \
  dashboard --out "$B4_DASH_HTML" --json --routing-telemetry "${FIXTURE_DIR}/valid_multi.jsonl"
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "B4d: no-root dashboard outside .scratch expected exit 0, got ${LAST_RC}"
elif [ ! -f "$B4_DASH_HTML" ]; then
  fail_case "B4d: no-root dashboard did not write HTML output"
elif assert_no_host_path_leak "B4d.stdout" "${WORK_TMP}/b4_dash.out" && \
     assert_no_host_path_leak "B4d.stderr" "${WORK_TMP}/b4_dash.err" && \
     assert_no_host_path_leak "B4d.html" "$B4_DASH_HTML"; then
  check_rt_json "B4d: no-root dashboard outside .scratch -> unknown/path_escape & zero path leak" \
    "${WORK_TMP}/b4_dash.out" "unknown" "path_escape" "*" "*"
fi

run_isolated_loop_ctl "${WORK_TMP}/b4_missing.out" "${WORK_TMP}/b4_missing.err" \
  status --json --routing-telemetry "${WORK_TMP}/no_such_file.jsonl"
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "B4e: no-root missing file inside .scratch expected exit 0, got ${LAST_RC}"
elif assert_no_host_path_leak "B4e.stdout" "${WORK_TMP}/b4_missing.out" && \
     assert_no_host_path_leak "B4e.stderr" "${WORK_TMP}/b4_missing.err"; then
  check_rt_json "B4e: no-root missing file inside .scratch -> unavailable/file_not_found" \
    "${WORK_TMP}/b4_missing.out" "unavailable" "file_not_found" "*" "*"
fi

# ============================================================================
# Dual-repo closed enum whitelists & task_id contract sync
# ============================================================================
FREE_TAG_FILE="${WORK_TMP}/free_tag.jsonl"
BAD_REASON_FILE="${WORK_TMP}/bad_reason.jsonl"
EMPTY_REASON_FILE="${WORK_TMP}/empty_reason.jsonl"
DOTDOT_TASK_FILE="${WORK_TMP}/dotdot_task.jsonl"
BAD_TID_1="${WORK_TMP}/bad_tid_1.jsonl"
BAD_TID_2="${WORK_TMP}/bad_tid_2.jsonl"
BAD_TID_3="${WORK_TMP}/bad_tid_3.jsonl"
BAD_TID_4="${WORK_TMP}/bad_tid_4.jsonl"

printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"triage","task_id":"task-tag","ts":"2026-12-30T12:00:00Z","features":{"changed_files_count":1,"cross_module_edges":0,"similar_failure_count":0,"spec_ambiguity":0.1,"coverage_gap":0.1,"matched_risk_tags":["請幫我整理這份文件"]},"score":0.1,"risk_level":"low","l0_route":"fast","adopted_route":"fast"}' > "$FREE_TAG_FILE"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"breaker","task_id":"task-rc","ts":"2026-12-30T12:00:00Z","state":"open","should_trip":true,"recommended_action":"abort_replan","executed_abort":false,"consecutive_failures":3,"reason_codes":["consecutive_failures"]}' > "$BAD_REASON_FILE"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"breaker","task_id":"task-rc-ok","ts":"2026-12-30T12:00:00Z","state":"closed","should_trip":false,"recommended_action":"continue","executed_abort":false,"consecutive_failures":0,"reason_codes":[]}' > "$EMPTY_REASON_FILE"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"outcome","task_id":"a..b","ts":"2026-12-30T12:00:00Z","result":"passed"}' > "$DOTDOT_TASK_FILE"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"outcome","task_id":"..","ts":"2026-12-30T12:00:00Z","result":"passed"}' > "$BAD_TID_1"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"outcome","task_id":".a","ts":"2026-12-30T12:00:00Z","result":"passed"}' > "$BAD_TID_2"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"outcome","task_id":"../x","ts":"2026-12-30T12:00:00Z","result":"passed"}' > "$BAD_TID_3"
printf '%s\n' '{"schema":"routing-telemetry/1","event_type":"outcome","task_id":"a/../b","ts":"2026-12-30T12:00:00Z","result":"passed"}' > "$BAD_TID_4"

run_isolated_loop_ctl "${WORK_TMP}/c_tag.out" "${WORK_TMP}/c_tag.err" \
  status --json --routing-telemetry "$FREE_TAG_FILE" --routing-telemetry-root "$WORK_TMP"
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "Contract-1: expected exit 0, got ${LAST_RC}"
else
  check_rt_json "Contract-1: free-text matched_risk_tags rejected" \
    "${WORK_TMP}/c_tag.out" "unknown" "invalid_risk_tag" "*" "*"
fi

run_isolated_loop_ctl "${WORK_TMP}/c_rc.out" "${WORK_TMP}/c_rc.err" \
  status --json --routing-telemetry "$BAD_REASON_FILE" --routing-telemetry-root "$WORK_TMP"
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "Contract-2: expected exit 0, got ${LAST_RC}"
else
  check_rt_json "Contract-2: unknown breaker reason_codes rejected" \
    "${WORK_TMP}/c_rc.out" "unknown" "invalid_reason_code" "*" "*"
fi

run_isolated_loop_ctl "${WORK_TMP}/c_rc_ok.out" "${WORK_TMP}/c_rc_ok.err" \
  status --json --routing-telemetry "$EMPTY_REASON_FILE" --routing-telemetry-root "$WORK_TMP"
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "Contract-3: expected exit 0, got ${LAST_RC}"
else
  check_rt_json "Contract-3: empty breaker reason_codes accepted" \
    "${WORK_TMP}/c_rc_ok.out" "available" "NONE" "1" "1"
fi

run_isolated_loop_ctl "${WORK_TMP}/c_tid_ok.out" "${WORK_TMP}/c_tid_ok.err" \
  status --json --routing-telemetry "$DOTDOT_TASK_FILE" --routing-telemetry-root "$WORK_TMP"
if [ "$LAST_RC" -ne 0 ]; then
  fail_case "Contract-4: expected exit 0, got ${LAST_RC}"
else
  check_rt_json "Contract-4: valid task_id='a..b' accepted" \
    "${WORK_TMP}/c_tid_ok.out" "available" "NONE" "1" "1"
fi

for pair in "bad1:${BAD_TID_1}" "bad2:${BAD_TID_2}" "bad3:${BAD_TID_3}" "bad4:${BAD_TID_4}"; do
  tag="${pair%%:*}"
  fpath="${pair#*:}"
  run_isolated_loop_ctl "${WORK_TMP}/c_tid_${tag}.out" "${WORK_TMP}/c_tid_${tag}.err" \
    status --json --routing-telemetry "$fpath" --routing-telemetry-root "$WORK_TMP"
  if [ "$LAST_RC" -ne 0 ]; then
    fail_case "Contract-5 (${tag}): expected exit 0, got ${LAST_RC}"
  else
    check_rt_json "Contract-5 (${tag}): invalid task_id rejected" \
      "${WORK_TMP}/c_tid_${tag}.out" "unknown" "*" "*" "*"
  fi
done

# ============================================================================
# BDD unittest suite (AALRT_S01_1..AALRT_S02_2)
# ============================================================================
if PYTHONDONTWRITEBYTECODE=1 "$PY_BIN" -B -m unittest discover -s "${REPO_ROOT}/tests" -p "test_routing_telemetry_p1_bdd.py" -v; then
  pass_case "BDD unittest suite (test_routing_telemetry_p1_bdd.py)"
else
  fail_case "BDD unittest suite (test_routing_telemetry_p1_bdd.py)"
fi

printf 'SUMMARY: PASS=%d FAIL=%d\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -ne 0 ]; then
  exit 1
fi
exit 0
