#!/usr/bin/env bash
# M10 Wave 1 Integration & Live Approval Queue E2E Verification Suite (Bash 3.2+).
# Part A: Cross-repo live Approval Queue + Dashboard E2E closed loop (isolated in ./.scratch/).
# Part B: Wave 1 four affected repos regression suite chain.
# Usage: bash tests/test_wave1_integration.sh [--e2e-only] [--full-ac-pytest]
set -euo pipefail

export LC_ALL=C
export PYTHONDONTWRITEBYTECODE=1

E2E_ONLY=0
FULL_AC_PYTEST=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --e2e-only)
      E2E_ONLY=1
      shift
      ;;
    --full-ac-pytest)
      FULL_AC_PYTEST=1
      shift
      ;;
    -h|--help)
      printf 'Usage: %s [--e2e-only] [--full-ac-pytest]\n' "$0"
      exit 0
      ;;
    *)
      printf 'Error: unknown option: %s\n' "$1" >&2
      exit 64
      ;;
  esac
done

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd -P)"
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

# Fail-closed check for required Wave 1 sibling repos
missing_repos=0
for req_dir in "$WORKFLOW_ROOT" "$RAG_ROOT" "$AC_ROOT"; do
  if [ ! -d "$req_dir" ]; then
    printf '[FATAL] required Wave 1 sibling repo not found: %s\n' "$req_dir" >&2
    missing_repos=$((missing_repos + 1))
  fi
done
if [ "$missing_repos" -gt 0 ]; then
  printf '[FATAL] fail-closed: missing %d required Wave 1 sibling repo(s) under %s (set WAVE1_PLAYGROUND_ROOT to override)\n' \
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
WORK_TMP="${SCRATCH_BASE}/m10_wave1_e2e_$$"
mkdir -p "$WORK_TMP"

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

run_capture() {
  local out_file="$1"
  local err_file="$2"
  shift 2
  set +e
  "$@" >"$out_file" 2>"$err_file"
  LAST_RC=$?
  set -e
}

RAG_CLI="${RAG_ROOT}/setup/rag-lib/rag.py"
RAG_DRAFT="${RAG_ROOT}/setup/rag-lib/rag_draft.py"
RAG_QUEUE="${RAG_ROOT}/setup/rag-lib/rag_queue.py"
PRE_AUDIT_PENDING="${WORKFLOW_ROOT}/teamwork-workflow/skill/scripts/pre-audit-pending.sh"

# ============================================================================
# Part A: Cross-repo Live Approval Queue + Dashboard E2E Closed Loop
# ============================================================================
printf '=== Part A: Wave 1 Live Approval Queue + Dashboard E2E ===\n'

E2E_CORPUS="${WORK_TMP}/corpus"
E2E_STAGING="${WORK_TMP}/staging"
E2E_DB="${WORK_TMP}/rag_e2e.sqlite"
E2E_MANIFEST="${WORK_TMP}/corpora_manifest.json"
E2E_INPUT_DRAFT="${WORK_TMP}/incoming_draft.md"
E2E_DASH_HTML="${WORK_TMP}/dash.html"
E2E_DOC_ID="wave1-e2e-doc-001"
E2E_DEST="${E2E_CORPUS}/docs/${E2E_DOC_ID}.md"

mkdir -p "${E2E_CORPUS}/docs" "$E2E_STAGING"

# Step 1: Create isolated corpus, manifest, and build isolated SQLite DB via rag.py index
python3 -B -c '
import json, os, sys
corpus_root, corpus_docs, manifest_path, input_draft, doc_id = sys.argv[1:6]

base_md = """---
title: "Wave 1 E2E Baseline Doc"
doc_id: "wave1-base-001"
document_type: "guide"
status: approved
owner: "maintainer"
sources:
  - path: "docs/starter-base.md"
    lines: "1-5"
---

# Wave 1 E2E Baseline Doc

Approved baseline document for isolated Wave 1 integration testing.
"""
with open(os.path.join(corpus_docs, "starter-base.md"), "w", encoding="utf-8", newline="\n") as f:
    f.write(base_md)

draft_md = f"""---
title: "Wave 1 E2E Staged Proposal"
doc_id: "{doc_id}"
document_type: "guide"
status: draft
owner: "maintainer"
sources:
  - path: "docs/starter-base.md"
    lines: "1-5"
---

# Wave 1 E2E Staged Proposal

Candidate knowledge note staged for human approval closed-loop test.
"""
with open(input_draft, "w", encoding="utf-8", newline="\n") as f:
    f.write(draft_md)

with open(manifest_path, "w", encoding="utf-8", newline="\n") as f:
    json.dump([{"profile": "starter", "corpus_root": corpus_root}], f, indent=2)
' "$E2E_CORPUS" "${E2E_CORPUS}/docs" "$E2E_MANIFEST" "$E2E_INPUT_DRAFT" "$E2E_DOC_ID"

run_capture "${WORK_TMP}/a1_index.out" "${WORK_TMP}/a1_index.err" \
  python3 -B "$RAG_CLI" index --db "$E2E_DB" --corpus "starter:${E2E_CORPUS}" --include-manifest
assert_exit_code "PartA-1: rag.py index builds isolated SQLite DB" 0 "$LAST_RC"

# Step 2: Stage valid pending draft via rag_draft.py stage & verify rag_queue.py list count == 1
run_capture "${WORK_TMP}/a2_stage.out" "${WORK_TMP}/a2_stage.err" \
  python3 -B "$RAG_DRAFT" stage \
    --profile starter \
    --staging-dir "$E2E_STAGING" \
    --doc-id "$E2E_DOC_ID" \
    --input "$E2E_INPUT_DRAFT" \
    --corpus-root "$E2E_CORPUS"
assert_exit_code "PartA-2a: rag_draft.py stage creates pending draft" 0 "$LAST_RC"

run_capture "${WORK_TMP}/a2_list.out" "${WORK_TMP}/a2_list.err" \
  python3 -B "$RAG_QUEUE" list --profile starter --staging-dir "$E2E_STAGING" --corpus-root "$E2E_CORPUS"
assert_exit_code "PartA-2b: rag_queue.py list" 0 "$LAST_RC"

if python3 -B -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d["ok"] is True and d["payload"]["pending_count"] == 1, d
assert d["payload"]["items"][0]["doc_id"] == sys.argv[2], d
' "${WORK_TMP}/a2_list.out" "$E2E_DOC_ID"; then
  pass_case "PartA-2c: rag_queue.py list reports count == 1 for ${E2E_DOC_ID}"
else
  fail_case "PartA-2c: rag_queue.py list did not report count == 1"
fi

# Step 3: Run real workflow pre-audit-pending.sh --json -> state == "count", pending_count == 1
run_capture "${WORK_TMP}/a3_pending.out" "${WORK_TMP}/a3_pending.err" \
  /bin/bash "$PRE_AUDIT_PENDING" \
    --rag-queue "$RAG_QUEUE" \
    --profile starter \
    --staging-dir "$E2E_STAGING" \
    --corpus-root "$E2E_CORPUS" \
    --json
assert_exit_code "PartA-3a: pre-audit-pending.sh --json" 0 "$LAST_RC"

if python3 -B -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d.get("state") == "count", d
assert d.get("pending_count") == 1, d
' "${WORK_TMP}/a3_pending.out"; then
  pass_case "PartA-3b: pre-audit-pending.sh reports state=count, pending_count=1"
else
  fail_case "PartA-3b: pre-audit-pending.sh JSON assertion failed"
fi

# Step 4: Run real loop-ctl.sh pending/status/dashboard -> count == 1 & zero host path leaks
LOOP_COMMON_ARGS=(
  --workflow-root "$WORKFLOW_ROOT"
  --rag-root "$RAG_ROOT"
  --ac-root "$AC_ROOT"
  --staging-dir "$E2E_STAGING"
  --rag-db "$E2E_DB"
  --ac-python "$AC_PYTHON"
  --as-of 2026-12-27
)
if [ -d "$KEVH_ROOT" ]; then
  LOOP_COMMON_ARGS+=(--kevh-root "$KEVH_ROOT")
fi
if [ -d "$MCTS_ROOT" ]; then
  LOOP_COMMON_ARGS+=(--mcts-root "$MCTS_ROOT")
fi

run_capture "${WORK_TMP}/a4_pending.out" "${WORK_TMP}/a4_pending.err" \
  env WORKFLOW_RAG_PROFILE=starter WORKFLOW_RAG_CORPUS_ROOT="$E2E_CORPUS" \
  /bin/bash "$LOOP_CTL" pending "${LOOP_COMMON_ARGS[@]}" --json
assert_exit_code "PartA-4a: loop-ctl.sh pending --json" 0 "$LAST_RC"
assert_no_host_path_leak "PartA-4a (loop-ctl pending)" "${WORK_TMP}/a4_pending.out"

run_capture "${WORK_TMP}/a4_status.out" "${WORK_TMP}/a4_status.err" \
  env WORKFLOW_RAG_PROFILE=starter WORKFLOW_RAG_CORPUS_ROOT="$E2E_CORPUS" \
  /bin/bash "$LOOP_CTL" status "${LOOP_COMMON_ARGS[@]}" --json
assert_exit_code "PartA-4b: loop-ctl.sh status --json" 0 "$LAST_RC"
assert_no_host_path_leak "PartA-4b (loop-ctl status)" "${WORK_TMP}/a4_status.out"

run_capture "${WORK_TMP}/a4_dash.out" "${WORK_TMP}/a4_dash.err" \
  env WORKFLOW_RAG_PROFILE=starter WORKFLOW_RAG_CORPUS_ROOT="$E2E_CORPUS" \
  /bin/bash "$LOOP_CTL" dashboard "${LOOP_COMMON_ARGS[@]}" --out "$E2E_DASH_HTML" --json
assert_exit_code "PartA-4c: loop-ctl.sh dashboard --out --json" 0 "$LAST_RC"
assert_no_host_path_leak "PartA-4c (loop-ctl dashboard JSON)" "${WORK_TMP}/a4_dash.out"
if [ -f "$E2E_DASH_HTML" ]; then
  assert_no_host_path_leak "PartA-4c (loop-ctl dashboard HTML)" "$E2E_DASH_HTML"
else
  fail_case "PartA-4c: dashboard HTML was not written to ${E2E_DASH_HTML}"
fi

if python3 -B -c '
import json, sys
for path in sys.argv[1:]:
    d = json.load(open(path, encoding="utf-8"))
    pa = d.get("pending_approvals", {})
    assert pa.get("state") == "count", (path, pa)
    assert pa.get("count") == 1, (path, pa)
' "${WORK_TMP}/a4_pending.out" "${WORK_TMP}/a4_status.out" "${WORK_TMP}/a4_dash.out"; then
  pass_case "PartA-4d: loop-ctl.sh pending/status/dashboard all report pending_approvals state=count, count=1"
else
  fail_case "PartA-4d: loop-ctl.sh pending_approvals count mismatch"
fi

# Step 5: Approve without --confirm -> rejected & formal corpus unchanged
run_capture "${WORK_TMP}/a5_noconfirm.out" "${WORK_TMP}/a5_noconfirm.err" \
  python3 -B "$RAG_QUEUE" approve "$E2E_DOC_ID" \
    --profile starter \
    --staging-dir "$E2E_STAGING" \
    --corpus-root "$E2E_CORPUS" \
    --dest "$E2E_DEST" \
    --approved-by wave1-reviewer \
    --approval-ref WAVE1-E2E-001

if [ "$LAST_RC" -ne 0 ] && [ ! -e "$E2E_DEST" ]; then
  pass_case "PartA-5: rag_queue.py approve without --confirm rejected (exit ${LAST_RC}) and corpus unchanged"
else
  fail_case "PartA-5: approve without --confirm was not properly blocked (rc=${LAST_RC})"
fi

# Step 6: Approve with --confirm (without --rebuild) -> promoted_index_pending + formal file written
run_capture "${WORK_TMP}/a6_approve.out" "${WORK_TMP}/a6_approve.err" \
  python3 -B "$RAG_QUEUE" approve "$E2E_DOC_ID" \
    --confirm \
    --profile starter \
    --staging-dir "$E2E_STAGING" \
    --corpus-root "$E2E_CORPUS" \
    --dest "$E2E_DEST" \
    --approved-by wave1-reviewer \
    --approval-ref WAVE1-E2E-001 \
    --approved-at "2026-12-27T00:00:00Z"
assert_exit_code "PartA-6a: rag_queue.py approve --confirm (no --rebuild)" 0 "$LAST_RC"

if python3 -B -c '
import json, os, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
dest = sys.argv[2]
assert d["ok"] is True, d
assert d["payload"]["promoted"] is True, d
assert d["payload"]["rebuilt"] is False, d
assert d["payload"]["queue_status"] == "promoted_index_pending", d
assert os.path.isfile(dest), f"missing promoted file: {dest}"
txt = open(dest, encoding="utf-8").read()
assert "status: approved" in txt, txt
' "${WORK_TMP}/a6_approve.out" "$E2E_DEST"; then
  pass_case "PartA-6b: status=promoted_index_pending and formal file written to isolated corpus"
else
  fail_case "PartA-6b: approve --confirm state or file assertion failed"
fi

# Step 7: repair-index -> status=promoted & isolated SQLite DB contains doc_id
run_capture "${WORK_TMP}/a7_repair.out" "${WORK_TMP}/a7_repair.err" \
  python3 -B "$RAG_QUEUE" repair-index \
    --db "$E2E_DB" \
    --corpora-config "$E2E_MANIFEST" \
    --staging-dir "$E2E_STAGING"
assert_exit_code "PartA-7a: rag_queue.py repair-index" 0 "$LAST_RC"

if python3 -B -c '
import json, sqlite3, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
db_path, doc_id = sys.argv[2], sys.argv[3]
assert d["ok"] is True, d
assert d["payload"]["queue_status"] == "promoted", d
assert doc_id in d["payload"].get("repaired_doc_ids", []), d

conn = sqlite3.connect(db_path)
try:
    rows = conn.execute("SELECT doc_id FROM docs WHERE doc_id = ?", (doc_id,)).fetchall()
finally:
    conn.close()
assert len(rows) >= 1, f"doc_id {doc_id} not found in isolated SQLite DB"
' "${WORK_TMP}/a7_repair.out" "$E2E_DB" "$E2E_DOC_ID"; then
  pass_case "PartA-7b: repair-index transitioned to promoted and indexed ${E2E_DOC_ID} in isolated SQLite DB"
else
  fail_case "PartA-7b: repair-index state or SQLite query assertion failed"
fi

# Step 8: Re-check pre-audit-pending.sh & loop-ctl.sh pending -> state == "zero", count == 0
run_capture "${WORK_TMP}/a8_pre.out" "${WORK_TMP}/a8_pre.err" \
  /bin/bash "$PRE_AUDIT_PENDING" \
    --rag-queue "$RAG_QUEUE" \
    --profile starter \
    --staging-dir "$E2E_STAGING" \
    --corpus-root "$E2E_CORPUS" \
    --json
assert_exit_code "PartA-8a: pre-audit-pending.sh --json after promotion" 0 "$LAST_RC"

run_capture "${WORK_TMP}/a8_loop.out" "${WORK_TMP}/a8_loop.err" \
  env WORKFLOW_RAG_PROFILE=starter WORKFLOW_RAG_CORPUS_ROOT="$E2E_CORPUS" \
  /bin/bash "$LOOP_CTL" pending "${LOOP_COMMON_ARGS[@]}" --json
assert_exit_code "PartA-8b: loop-ctl.sh pending --json after promotion" 0 "$LAST_RC"

if python3 -B -c '
import json, sys
pre = json.load(open(sys.argv[1], encoding="utf-8"))
lp = json.load(open(sys.argv[2], encoding="utf-8"))
assert pre.get("state") == "zero" and pre.get("pending_count") == 0, pre
pa = lp.get("pending_approvals", {})
assert pa.get("state") == "zero" and pa.get("count") == 0, pa
' "${WORK_TMP}/a8_pre.out" "${WORK_TMP}/a8_loop.out"; then
  pass_case "PartA-8c: closed loop verified (pre-audit-pending & loop-ctl both report state=zero, count=0)"
else
  fail_case "PartA-8c: post-promotion zero-state assertion failed"
fi

# ============================================================================
# Part B: Wave 1 Four Affected Repos Regression Suite Chain
# ============================================================================
SUMMARY_LINES=""
FAILED_LOGS_DIR="${REPO_ROOT}/.scratch/m10_failed_logs"

record_suite() {
  local repo="$1"
  local suite="$2"
  local rc="$3"
  local saved_log="${4:--}"
  local status="PASS"
  if [ "$rc" -ne 0 ]; then
    status="FAIL"
    FAIL_COUNT=$((FAIL_COUNT + 1))
  else
    PASS_COUNT=$((PASS_COUNT + 1))
  fi
  SUMMARY_LINES="${SUMMARY_LINES}${repo}|${suite}|${status}|${rc}|${saved_log}"$'\n'
}

run_repo_suite() {
  local repo="$1"
  local suite="$2"
  local workdir="$3"
  shift 3
  local safe_suite
  safe_suite="$(printf '%s' "$suite" | tr '/ ' '__')"
  local log_file="${WORK_TMP}/suite_${repo}_${safe_suite}.log"
  local saved_log="-"
  printf '[RUN]  %s :: %s\n' "$repo" "$suite"
  set +e
  (cd "$workdir" && "$@") >"$log_file" 2>&1
  local rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then
    printf '[PASS] %s :: %s (exit 0)\n' "$repo" "$suite"
    grep -v '^[[:space:]]*$' "$log_file" | tail -n 2 | sed 's/^/  | /' || true
  else
    mkdir -p "$FAILED_LOGS_DIR"
    saved_log="${FAILED_LOGS_DIR}/suite_${repo}_${safe_suite}_$$.log"
    cp "$log_file" "$saved_log"
    printf '[FAIL] %s :: %s (exit %d) [saved log: %s]\n' "$repo" "$suite" "$rc" "$saved_log" >&2
    tail -n 40 "$log_file" >&2 || true
  fi
  record_suite "$repo" "$suite" "$rc" "$saved_log"
}

if [ "$E2E_ONLY" -eq 0 ]; then
  printf '\n=== Part B: Wave 1 Four-Repo Regression Suites ===\n'

  CLEAN_REPOS_DIR="${WORK_TMP}/clean_repos"
  CLEAN_WORKFLOW_ROOT="${CLEAN_REPOS_DIR}/workflow"
  CLEAN_RAG_ROOT="${CLEAN_REPOS_DIR}/rag-harness"
  mkdir -p "$CLEAN_REPOS_DIR"

  printf '[PREP] Cloning clean HEAD snapshots for workflow and rag-harness into %s\n' "$CLEAN_REPOS_DIR"
  git clone --local --quiet "$WORKFLOW_ROOT" "$CLEAN_WORKFLOW_ROOT"
  git clone --local --quiet "$RAG_ROOT" "$CLEAN_RAG_ROOT"

  # 1. ai-agent-loop
  run_repo_suite "ai-agent-loop" "test_loop_ctl.sh" "$REPO_ROOT" \
    env LOOP_CTL_AC_PYTHON="$AC_PYTHON" PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_loop_ctl.sh
  run_repo_suite "ai-agent-loop" "test_docs_architecture_contract.sh" "$REPO_ROOT" \
    /bin/bash tests/test_docs_architecture_contract.sh
  run_repo_suite "ai-agent-loop" "test_docs_install_flow.sh" "$REPO_ROOT" \
    /bin/bash tests/test_docs_install_flow.sh

  # 2. workflow (isolated clean clone: existing run-all + Wave 1 M1/M2/M3/M4/M8 suites)
  run_repo_suite "workflow" "tests/run-all.sh" "$CLEAN_WORKFLOW_ROOT" \
    /bin/bash tests/run-all.sh
  run_repo_suite "workflow" "pre-audit.sh --fixture-only" "$CLEAN_WORKFLOW_ROOT" \
    /bin/bash teamwork-workflow/skill/scripts/pre-audit.sh --fixture-only
  run_repo_suite "workflow" "tests/metrics/run.sh" "$CLEAN_WORKFLOW_ROOT" \
    env PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/metrics/run.sh
  run_repo_suite "workflow" "tests/metrics/test_empty_sample_exit1.sh" "$CLEAN_WORKFLOW_ROOT" \
    env PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/metrics/test_empty_sample_exit1.sh
  run_repo_suite "workflow" "tests/triage/run.sh" "$CLEAN_WORKFLOW_ROOT" \
    env PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/triage/run.sh
  run_repo_suite "workflow" "tests/triage/test_no_high_risk_downgrade.sh" "$CLEAN_WORKFLOW_ROOT" \
    env PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/triage/test_no_high_risk_downgrade.sh
  run_repo_suite "workflow" "tests/breaker/run.sh" "$CLEAN_WORKFLOW_ROOT" \
    env PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/breaker/run.sh
  run_repo_suite "workflow" "tests/breaker/test_recommend_only.sh" "$CLEAN_WORKFLOW_ROOT" \
    env PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/breaker/test_recommend_only.sh
  run_repo_suite "workflow" "tests/integration/triage_breaker/run.sh" "$CLEAN_WORKFLOW_ROOT" \
    env PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/integration/triage_breaker/run.sh
  run_repo_suite "workflow" "tests/pending/run.sh" "$CLEAN_WORKFLOW_ROOT" \
    env PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/pending/run.sh
  run_repo_suite "workflow" "tests/pending/test_four_states.sh" "$CLEAN_WORKFLOW_ROOT" \
    env PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/pending/test_four_states.sh

  # 3. rag-harness (isolated clean clone)
  RAG_PY="${RAG_PYTHON:-}"
  if [ -z "$RAG_PY" ]; then
    if [ -x /usr/bin/python3 ]; then
      RAG_PY="/usr/bin/python3"
    else
      RAG_PY="python3"
    fi
  fi
  run_repo_suite "rag-harness" "run_rag_all.sh" "$CLEAN_RAG_ROOT" \
    /bin/bash setup/rag-lib/tests/run_rag_all.sh
  run_repo_suite "rag-harness" "m5_m6_queue_tests" "$CLEAN_RAG_ROOT" \
    env PYTHONDONTWRITEBYTECODE=1 "$RAG_PY" -B -m unittest \
    setup/rag-lib/tests/test_queue_readonly.py \
    setup/rag-lib/tests/test_approve_promote.py \
    setup/rag-lib/tests/test_multi_corpus_rebuild.py -v
  run_repo_suite "rag-harness" "test_link_prompt.sh" "$CLEAN_RAG_ROOT" \
    /bin/bash setup/tests/test_link_prompt.sh

  # 4. project/agent-context-mcp-server
  run_repo_suite "agent-context" "pytest_memory_and_verify" "$AC_ROOT" \
    env PATH="/opt/homebrew/bin:${PATH}" PYTHONPATH=src "$AC_PYTHON" \
    -m pytest tests/test_memory_lifecycle.py tests/test_verify_mvp.py -q -W error
  run_repo_suite "agent-context" "pytest_full_suite" "$AC_ROOT" \
    env PATH="/opt/homebrew/bin:${PATH}" PYTHONPATH=src "$AC_PYTHON" \
    -m pytest tests -q -W error -W ignore::pytest.PytestUnraisableExceptionWarning
  if [ "$FULL_AC_PYTEST" -eq 1 ]; then
    run_repo_suite "agent-context" "scripts/verify_mvp.py (full)" "$AC_ROOT" \
      env PATH="/opt/homebrew/bin:${PATH}" PYTHONPATH=src "$AC_PYTHON" \
      scripts/verify_mvp.py
  else
    run_repo_suite "agent-context" "scripts/verify_mvp.py" "$AC_ROOT" \
      env PATH="/opt/homebrew/bin:${PATH}" PYTHONPATH=src "$AC_PYTHON" \
      scripts/verify_mvp.py --pytest-target tests/test_memory_lifecycle.py
  fi

  printf '\n=== Part B Per-Repo Summary Table ===\n'
  printf '%-16s | %-36s | %-6s | %-4s | %s\n' "Repository" "Suite" "Result" "Exit" "Preserved Log"
  printf '%-16s-+-%-36s-+-%-6s-+-%-4s-+-%s\n' "----------------" "------------------------------------" "------" "----" "-------------"
  printf '%s' "$SUMMARY_LINES" | while IFS='|' read -r r_repo r_suite r_status r_rc r_log; do
    [ -n "$r_repo" ] || continue
    printf '%-16s | %-36s | %-6s | %-4s | %s\n' "$r_repo" "$r_suite" "$r_status" "$r_rc" "$r_log"
  done
fi

printf '\n=== Wave 1 Integration Summary: PASS=%d FAIL=%d ===\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -gt 0 ]; then
  exit 1
fi
exit 0
