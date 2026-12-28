#!/usr/bin/env bash
# M14 Cross-Repo End-to-End Verification Suite (Wave 1 + Wave 2, 6-repo offline chain).
# Bash 3.2+ compatible, zero /tmp writes, zero mutation of real rag.sqlite or .private/.
set -euo pipefail

export LC_ALL=C
export PYTHONDONTWRITEBYTECODE=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd -P)"
FIXTURE_DIR="${REPO_ROOT}/tests/fixtures/e2e"
LOOP_CTL="${REPO_ROOT}/scripts/loop-ctl.sh"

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

AC_PYTHON="${WAVE1_AC_PYTHON:-/Users/eason/.cache/agent-context-py314-venv/bin/python}"
KEVH_PYTHON="${KEVH_PYTHON:-${KEVH_ROOT}/.venv/bin/python}"

# Fail-closed check for all required sibling repositories and runtimes
missing_deps=0
for req_dir in "$WORKFLOW_ROOT" "$RAG_ROOT" "$AC_ROOT" "$KEVH_ROOT" "$MCTS_ROOT"; do
  if [ ! -d "$req_dir" ]; then
    printf '[FATAL] required sibling repository not found: %s\n' "$req_dir" >&2
    missing_deps=$((missing_deps + 1))
  fi
done
if [ ! -x "$AC_PYTHON" ]; then
  printf '[FATAL] agent-context python not executable: %s (set WAVE1_AC_PYTHON to override)\n' "$AC_PYTHON" >&2
  missing_deps=$((missing_deps + 1))
fi
if [ ! -x "$KEVH_PYTHON" ]; then
  printf '[FATAL] kev-harness python not executable: %s (set KEVH_PYTHON to override)\n' "$KEVH_PYTHON" >&2
  missing_deps=$((missing_deps + 1))
fi
if [ "$missing_deps" -gt 0 ]; then
  printf '[FATAL] fail-closed: missing %d required dependency(ies) under %s\n' \
    "$missing_deps" "$RESOLVED_PLAYGROUND_ROOT" >&2
  exit 1
fi

SCRATCH_BASE="${REPO_ROOT}/.scratch"
mkdir -p "$SCRATCH_BASE"
WORK_TMP="${SCRATCH_BASE}/m14_e2e_$$"
mkdir -p "$WORK_TMP"

WF_SCRATCH_BASE="${WORKFLOW_ROOT}/.scratch"
WF_SCRATCH_TMP="${WF_SCRATCH_BASE}/m14_e2e_breaker_$$"
WF_BREAKER_EXEC="${WORKFLOW_ROOT}/teamwork-workflow/skill/scripts/l0-circuit-breaker.py"

cleanup() {
  rm -rf "$WORK_TMP"
  if [ -d "${WF_SCRATCH_BASE}/m14_e2e_breaker_$$" ]; then
    rm -rf "${WF_SCRATCH_BASE}/m14_e2e_breaker_$$" 2>/dev/null || true
    rmdir "$WF_SCRATCH_BASE" 2>/dev/null || true
  fi
  rmdir "$SCRATCH_BASE" 2>/dev/null || true
}
trap cleanup EXIT

if ! mkdir -p "$WF_SCRATCH_TMP" 2>/dev/null; then
  # Single-repo sandbox fallback: mirror workflow skill dir under ./.scratch so trace stays in .scratch/
  WF_LOCAL_ROOT="${WORK_TMP}/wf_sandbox"
  mkdir -p "${WF_LOCAL_ROOT}/teamwork-workflow" "${WF_LOCAL_ROOT}/.scratch/m14_e2e_breaker"
  cp -R "${WORKFLOW_ROOT}/teamwork-workflow/skill" "${WF_LOCAL_ROOT}/teamwork-workflow/skill"
  WF_SCRATCH_TMP="${WF_LOCAL_ROOT}/.scratch/m14_e2e_breaker"
  WF_BREAKER_EXEC="${WF_LOCAL_ROOT}/teamwork-workflow/skill/scripts/l0-circuit-breaker.py"
fi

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

L0_TRIAGE="${WORKFLOW_ROOT}/teamwork-workflow/skill/scripts/l0-triage.py"
L0_BREAKER="${WORKFLOW_ROOT}/teamwork-workflow/skill/scripts/l0-circuit-breaker.py"
PRE_AUDIT_PENDING="${WORKFLOW_ROOT}/teamwork-workflow/skill/scripts/pre-audit-pending.sh"
RAG_CLI="${RAG_ROOT}/setup/rag-lib/rag.py"
RAG_DRAFT="${RAG_ROOT}/setup/rag-lib/rag_draft.py"
RAG_QUEUE="${RAG_ROOT}/setup/rag-lib/rag_queue.py"

printf '=== M14 Cross-Repo 6-Stage Offline E2E Suite ===\n'

# ============================================================================
# Stage 1: Triage + Circuit Breaker (workflow M2/M3/M4)
# ============================================================================
printf '\n--- Stage 1: Triage + Circuit Breaker (workflow) ---\n'

run_capture "${WORK_TMP}/s1_low.out" "${WORK_TMP}/s1_low.err" \
  python3 -B "$L0_TRIAGE" --input "${FIXTURE_DIR}/triage_low_risk.json"
assert_exit_code "Stage1-1a: l0-triage.py low-risk fixture" 0 "$LAST_RC"

if python3 -B -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d.get("ok") is True, d
assert d.get("risk_level") == "low", d
assert d.get("route") == "fast", d
' "${WORK_TMP}/s1_low.out"; then
  pass_case "Stage1-1b: low-risk task routes to fast"
else
  fail_case "Stage1-1b: low-risk routing assertion failed"
fi

run_capture "${WORK_TMP}/s1_high.out" "${WORK_TMP}/s1_high.err" \
  python3 -B "$L0_TRIAGE" --input "${FIXTURE_DIR}/triage_high_risk.json"
assert_exit_code "Stage1-2a: l0-triage.py high-risk fixture" 0 "$LAST_RC"

if python3 -B -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d.get("ok") is True, d
assert d.get("risk_level") == "high", d
assert d.get("route") != "fast", d
' "${WORK_TMP}/s1_high.out"; then
  pass_case "Stage1-2b: high-risk task never routes to fast"
else
  fail_case "Stage1-2b: high-risk routing assertion failed"
fi

run_capture "${WORK_TMP}/s1_downgrade.out" "${WORK_TMP}/s1_downgrade.err" \
  python3 -B "$L0_TRIAGE" --input "${FIXTURE_DIR}/triage_high_risk.json" --force-route fast
assert_exit_code "Stage1-3: illegal downgrade of high-risk task hard-blocked" 2 "$LAST_RC"

CB_TRACE_OUT="${WF_SCRATCH_TMP}/breaker_trace.json"
run_capture "${WORK_TMP}/s1_cb.out" "${WORK_TMP}/s1_cb.err" \
  python3 -B "$WF_BREAKER_EXEC" --input "${FIXTURE_DIR}/breaker_3_failures.json" --trace-out "$CB_TRACE_OUT"
assert_exit_code "Stage1-4a: l0-circuit-breaker.py trips on 3 consecutive failures" 1 "$LAST_RC"

if python3 -B -c '
import json, os, sys
out = json.load(open(sys.argv[1], encoding="utf-8"))
trace_file = sys.argv[2]
assert out.get("should_trip") is True, out
assert out.get("executed_abort") is False, out
assert out.get("recommended_action") in ("abort_replan", "escalate_mcts"), out
tp = out.get("trace_path") or ""
assert tp.startswith(".scratch/") and not tp.startswith("/tmp"), tp
assert os.path.isfile(trace_file), f"missing trace file: {trace_file}"
td = json.load(open(trace_file, encoding="utf-8"))
assert td.get("executed_abort") is False, td
assert td.get("recommended_action") in ("abort_replan", "escalate_mcts"), td
' "${WORK_TMP}/s1_cb.out" "$CB_TRACE_OUT"; then
  pass_case "Stage1-4b: circuit breaker trace in .scratch/, executed_abort=false, recommend-only"
else
  fail_case "Stage1-4b: circuit breaker output/trace assertion failed"
fi

# ============================================================================
# Stage 2: Memory Lifecycle (agent-context M7)
# ============================================================================
printf '\n--- Stage 2: Memory Lifecycle (agent-context) ---\n'

S2_INPUT_DIR="${WORK_TMP}/stage2_input"
S2_RAG_DB="${WORK_TMP}/stage2_rag.sqlite"
mkdir -p "$S2_INPUT_DIR"
cp "${FIXTURE_DIR}/memory_entries.json" "${S2_INPUT_DIR}/memory_entries.json"

python3 -B -c '
import json, sqlite3, sys
db_path = sys.argv[1]
conn = sqlite3.connect(db_path)
try:
    conn.execute(
        """
        CREATE TABLE docs (
            project TEXT,
            doc_id TEXT,
            title TEXT,
            document_type TEXT,
            status TEXT,
            supersedes_json TEXT,
            fm_json TEXT
        )
        """
    )
    conn.execute(
        "INSERT INTO docs VALUES (?, ?, ?, ?, ?, ?, ?)",
        (
            "starter",
            "e2e-ruling-new-002",
            "Current Approved Routing Policy",
            "decision",
            "approved",
            json.dumps(["e2e-ruling-old-001"]),
            json.dumps({"subject": "routing-policy", "status": "approved"}),
        ),
    )
    conn.commit()
finally:
    conn.close()
' "$S2_RAG_DB"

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

S2_BEFORE="$(snapshot_meta "$S2_INPUT_DIR")"
run_capture "${WORK_TMP}/s2_cli.out" "${WORK_TMP}/s2_cli.err" \
  env PYTHONPATH="${AC_ROOT}/src" "$AC_PYTHON" -B -m agent_context.memory_lifecycle.cli \
    --memory-fixture "${S2_INPUT_DIR}/memory_entries.json" \
    --rag-db "$S2_RAG_DB" \
    --as-of 2026-12-28
assert_exit_code "Stage2-1a: memory_lifecycle.cli dry-run execution" 0 "$LAST_RC"

S2_AFTER="$(snapshot_meta "$S2_INPUT_DIR")"
if [ "$S2_BEFORE" = "$S2_AFTER" ]; then
  pass_case "Stage2-1b: memory_lifecycle.cli zero write-back (mtime_ns + size + SHA-256 identical)"
else
  fail_case "Stage2-1b: memory_lifecycle.cli mutated input fixture directory"
fi

if python3 -B -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d.get("ok") is True, d
assert d.get("mode") == "dry-run-readonly", d
assert d.get("rag_available") is True, d
stale_ids = {c["entry_id"] for c in d.get("stale_candidates", [])}
conflict_ids = {c["entry_id"] for c in d.get("conflicts", [])}
drafts = d.get("draft_candidates", [])
draft_source_ids = {sid for c in drafts for sid in c.get("source_entry_ids", [])}
assert "e2e-mem-stale-01" in stale_ids, stale_ids
assert "e2e-mem-conflict-01" in conflict_ids, conflict_ids
assert "e2e-mem-draft-01" in draft_source_ids, drafts
assert any(c.get("passed_w001_w008") is True for c in drafts), drafts
' "${WORK_TMP}/s2_cli.out"; then
  pass_case "Stage2-1c: detected stale, conflict, and valid W001-W008 draft candidates"
else
  fail_case "Stage2-1c: memory_lifecycle output missing expected stale/conflict/draft detections"
fi

# ============================================================================
# Stage 3: Approval Queue + Pending Surface + Dashboard (rag-harness + workflow + loop)
# ============================================================================
printf '\n--- Stage 3: Approval Queue + Pending Surface + Dashboard ---\n'

S3_CORPUS="${WORK_TMP}/s3_corpus"
S3_STAGING="${WORK_TMP}/s3_staging"
S3_DB="${WORK_TMP}/s3_rag.sqlite"
S3_MANIFEST="${WORK_TMP}/s3_corpora_manifest.json"
S3_INPUT_DRAFT="${WORK_TMP}/s3_incoming_draft.md"
S3_DASH_HTML="${WORK_TMP}/s3_dash.html"
S3_DOC_ID="m14-e2e-doc-001"
S3_DEST="${S3_CORPUS}/docs/${S3_DOC_ID}.md"

mkdir -p "${S3_CORPUS}/docs" "$S3_STAGING"

python3 -B -c '
import json, os, sys
corpus_root, corpus_docs, manifest_path, input_draft, doc_id = sys.argv[1:6]

base_md = """---
title: "M14 E2E Baseline Doc"
doc_id: "m14-base-001"
document_type: "guide"
status: approved
owner: "maintainer"
sources:
  - path: "docs/starter-base.md"
    lines: "1-5"
---

# M14 E2E Baseline Doc

Approved baseline document for M14 isolated E2E testing.
"""
with open(os.path.join(corpus_docs, "starter-base.md"), "w", encoding="utf-8", newline="\n") as f:
    f.write(base_md)

draft_md = f"""---
title: "M14 E2E Staged Proposal"
doc_id: "{doc_id}"
document_type: "guide"
status: draft
owner: "maintainer"
sources:
  - path: "docs/starter-base.md"
    lines: "1-5"
---

# M14 E2E Staged Proposal

Candidate knowledge note staged for M14 approval closed-loop test.
"""
with open(input_draft, "w", encoding="utf-8", newline="\n") as f:
    f.write(draft_md)

with open(manifest_path, "w", encoding="utf-8", newline="\n") as f:
    json.dump([{"profile": "starter", "corpus_root": corpus_root}], f, indent=2)
' "$S3_CORPUS" "${S3_CORPUS}/docs" "$S3_MANIFEST" "$S3_INPUT_DRAFT" "$S3_DOC_ID"

run_capture "${WORK_TMP}/s3_index.out" "${WORK_TMP}/s3_index.err" \
  python3 -B "$RAG_CLI" index --db "$S3_DB" --corpus "starter:${S3_CORPUS}" --include-manifest
assert_exit_code "Stage3-1: rag.py index builds isolated SQLite DB" 0 "$LAST_RC"

run_capture "${WORK_TMP}/s3_stage.out" "${WORK_TMP}/s3_stage.err" \
  python3 -B "$RAG_DRAFT" stage \
    --profile starter \
    --staging-dir "$S3_STAGING" \
    --doc-id "$S3_DOC_ID" \
    --input "$S3_INPUT_DRAFT" \
    --corpus-root "$S3_CORPUS"
assert_exit_code "Stage3-2a: rag_draft.py stage" 0 "$LAST_RC"

run_capture "${WORK_TMP}/s3_list.out" "${WORK_TMP}/s3_list.err" \
  python3 -B "$RAG_QUEUE" list --profile starter --staging-dir "$S3_STAGING" --corpus-root "$S3_CORPUS"
assert_exit_code "Stage3-2b: rag_queue.py list" 0 "$LAST_RC"

if python3 -B -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d["ok"] is True and d["payload"]["pending_count"] == 1, d
assert d["payload"]["items"][0]["doc_id"] == sys.argv[2], d
' "${WORK_TMP}/s3_list.out" "$S3_DOC_ID"; then
  pass_case "Stage3-2c: rag_queue.py list count == 1"
else
  fail_case "Stage3-2c: rag_queue.py list count mismatch"
fi

run_capture "${WORK_TMP}/s3_pre.out" "${WORK_TMP}/s3_pre.err" \
  /bin/bash "$PRE_AUDIT_PENDING" \
    --rag-queue "$RAG_QUEUE" \
    --profile starter \
    --staging-dir "$S3_STAGING" \
    --corpus-root "$S3_CORPUS" \
    --json
assert_exit_code "Stage3-3a: pre-audit-pending.sh --json" 0 "$LAST_RC"

if python3 -B -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d.get("state") == "count" and d.get("pending_count") == 1, d
' "${WORK_TMP}/s3_pre.out"; then
  pass_case "Stage3-3b: pre-audit-pending.sh state=count, pending_count=1"
else
  fail_case "Stage3-3b: pre-audit-pending.sh JSON assertion failed"
fi

LOOP_COMMON_ARGS=(
  --workflow-root "$WORKFLOW_ROOT"
  --rag-root "$RAG_ROOT"
  --ac-root "$AC_ROOT"
  --kevh-root "$KEVH_ROOT"
  --mcts-root "$MCTS_ROOT"
  --staging-dir "$S3_STAGING"
  --rag-db "$S3_DB"
  --ac-python "$AC_PYTHON"
  --as-of 2026-12-28
)

run_capture "${WORK_TMP}/s3_loop_pending.out" "${WORK_TMP}/s3_loop_pending.err" \
  env WORKFLOW_RAG_PROFILE=starter WORKFLOW_RAG_CORPUS_ROOT="$S3_CORPUS" \
  /bin/bash "$LOOP_CTL" pending "${LOOP_COMMON_ARGS[@]}" --json
assert_exit_code "Stage3-4a: loop-ctl.sh pending --json" 0 "$LAST_RC"
assert_no_host_path_leak "Stage3-4a (loop-ctl pending)" "${WORK_TMP}/s3_loop_pending.out"

run_capture "${WORK_TMP}/s3_loop_status.out" "${WORK_TMP}/s3_loop_status.err" \
  env WORKFLOW_RAG_PROFILE=starter WORKFLOW_RAG_CORPUS_ROOT="$S3_CORPUS" \
  /bin/bash "$LOOP_CTL" status "${LOOP_COMMON_ARGS[@]}" --json
assert_exit_code "Stage3-4b: loop-ctl.sh status --json" 0 "$LAST_RC"
assert_no_host_path_leak "Stage3-4b (loop-ctl status)" "${WORK_TMP}/s3_loop_status.out"

run_capture "${WORK_TMP}/s3_loop_dash.out" "${WORK_TMP}/s3_loop_dash.err" \
  env WORKFLOW_RAG_PROFILE=starter WORKFLOW_RAG_CORPUS_ROOT="$S3_CORPUS" \
  /bin/bash "$LOOP_CTL" dashboard "${LOOP_COMMON_ARGS[@]}" --out "$S3_DASH_HTML" --json
assert_exit_code "Stage3-4c: loop-ctl.sh dashboard --out --json" 0 "$LAST_RC"
assert_no_host_path_leak "Stage3-4c (loop-ctl dashboard JSON)" "${WORK_TMP}/s3_loop_dash.out"
if [ -f "$S3_DASH_HTML" ]; then
  assert_no_host_path_leak "Stage3-4c (loop-ctl dashboard HTML)" "$S3_DASH_HTML"
else
  fail_case "Stage3-4c: dashboard HTML missing at ${S3_DASH_HTML}"
fi

if python3 -B -c '
import json, sys
for path in sys.argv[1:]:
    d = json.load(open(path, encoding="utf-8"))
    pa = d.get("pending_approvals", {})
    assert pa.get("state") == "count" and pa.get("count") == 1, (path, pa)
' "${WORK_TMP}/s3_loop_pending.out" "${WORK_TMP}/s3_loop_status.out" "${WORK_TMP}/s3_loop_dash.out"; then
  pass_case "Stage3-4d: loop-ctl.sh pending/status/dashboard all report count=1"
else
  fail_case "Stage3-4d: loop-ctl.sh count assertion failed"
fi

run_capture "${WORK_TMP}/s3_noconfirm.out" "${WORK_TMP}/s3_noconfirm.err" \
  python3 -B "$RAG_QUEUE" approve "$S3_DOC_ID" \
    --profile starter \
    --staging-dir "$S3_STAGING" \
    --corpus-root "$S3_CORPUS" \
    --dest "$S3_DEST" \
    --approved-by m14-reviewer \
    --approval-ref M14-E2E-001
if [ "$LAST_RC" -ne 0 ] && [ ! -e "$S3_DEST" ]; then
  pass_case "Stage3-5: approve without --confirm rejected (exit ${LAST_RC}) and corpus unchanged"
else
  fail_case "Stage3-5: approve without --confirm not properly blocked"
fi

run_capture "${WORK_TMP}/s3_approve.out" "${WORK_TMP}/s3_approve.err" \
  python3 -B "$RAG_QUEUE" approve "$S3_DOC_ID" \
    --confirm \
    --profile starter \
    --staging-dir "$S3_STAGING" \
    --corpus-root "$S3_CORPUS" \
    --dest "$S3_DEST" \
    --approved-by m14-reviewer \
    --approval-ref M14-E2E-001 \
    --approved-at "2026-12-28T00:00:00Z"
assert_exit_code "Stage3-6a: rag_queue.py approve --confirm" 0 "$LAST_RC"

if python3 -B -c '
import json, os, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d["ok"] is True and d["payload"]["queue_status"] == "promoted_index_pending", d
assert os.path.isfile(sys.argv[2]), "promoted file missing"
' "${WORK_TMP}/s3_approve.out" "$S3_DEST"; then
  pass_case "Stage3-6b: approve --confirm transitioned to promoted_index_pending"
else
  fail_case "Stage3-6b: approve --confirm state assertion failed"
fi

run_capture "${WORK_TMP}/s3_repair.out" "${WORK_TMP}/s3_repair.err" \
  python3 -B "$RAG_QUEUE" repair-index \
    --db "$S3_DB" \
    --corpora-config "$S3_MANIFEST" \
    --staging-dir "$S3_STAGING"
assert_exit_code "Stage3-7a: rag_queue.py repair-index" 0 "$LAST_RC"

if python3 -B -c '
import json, sqlite3, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d["ok"] is True and d["payload"]["queue_status"] == "promoted", d
conn = sqlite3.connect(sys.argv[2])
try:
    rows = conn.execute("SELECT doc_id FROM docs WHERE doc_id = ?", (sys.argv[3],)).fetchall()
finally:
    conn.close()
assert len(rows) >= 1, "doc_id not indexed in isolated SQLite DB"
' "${WORK_TMP}/s3_repair.out" "$S3_DB" "$S3_DOC_ID"; then
  pass_case "Stage3-7b: repair-index transitioned to promoted and indexed ${S3_DOC_ID}"
else
  fail_case "Stage3-7b: repair-index verification failed"
fi

run_capture "${WORK_TMP}/s3_pre_zero.out" "${WORK_TMP}/s3_pre_zero.err" \
  /bin/bash "$PRE_AUDIT_PENDING" \
    --rag-queue "$RAG_QUEUE" \
    --profile starter \
    --staging-dir "$S3_STAGING" \
    --corpus-root "$S3_CORPUS" \
    --json
assert_exit_code "Stage3-8a: pre-audit-pending.sh post-promotion" 0 "$LAST_RC"

run_capture "${WORK_TMP}/s3_loop_zero.out" "${WORK_TMP}/s3_loop_zero.err" \
  env WORKFLOW_RAG_PROFILE=starter WORKFLOW_RAG_CORPUS_ROOT="$S3_CORPUS" \
  /bin/bash "$LOOP_CTL" pending "${LOOP_COMMON_ARGS[@]}" --json
assert_exit_code "Stage3-8b: loop-ctl.sh pending post-promotion" 0 "$LAST_RC"

if python3 -B -c '
import json, sys
pre = json.load(open(sys.argv[1], encoding="utf-8"))
lp = json.load(open(sys.argv[2], encoding="utf-8"))
assert pre.get("state") == "zero" and pre.get("pending_count") == 0, pre
pa = lp.get("pending_approvals", {})
assert pa.get("state") == "zero" and pa.get("count") == 0, pa
' "${WORK_TMP}/s3_pre_zero.out" "${WORK_TMP}/s3_loop_zero.out"; then
  pass_case "Stage3-8c: closed loop verified (state=zero, count=0)"
else
  fail_case "Stage3-8c: post-promotion zero-state assertion failed"
fi

# ============================================================================
# Stage 4: Shadow Observation Persistence (mcts-dual-system M11)
# ============================================================================
printf '\n--- Stage 4: Shadow Observation Persistence (mcts-dual-system) ---\n'

S4_REPO="${WORK_TMP}/s4_repo"
S4_EMPTY_REPO="${WORK_TMP}/s4_empty_repo"
mkdir -p "${S4_REPO}/.private" "${S4_EMPTY_REPO}/.private"

if PYTHONPATH="${MCTS_ROOT}/src" python3 -B -c '
import sys
from dataclasses import replace
from decimal import Decimal
from pathlib import Path
from typing import Sequence

from mcts_engine import calibration, shadow_store
from mcts_engine.config import load_config
from mcts_engine.engine import DecisionEngine
from mcts_engine.errors import ContractViolation
from mcts_engine.fake_evaluator import FakeFastEvaluator
from mcts_engine.models import Candidate, StateSnapshot
from mcts_engine.shadow import FIXED_SHADOW_FLAGS

mcts_root = Path(sys.argv[1])
s4_repo = Path(sys.argv[2])
s4_empty_repo = Path(sys.argv[3])

schemas_dir = mcts_root / "schemas"
cfg_path = mcts_root / "fixtures" / "engine-config" / "valid-shadow.json"
base_cfg = load_config(cfg_path, schema_dir=schemas_dir)
cfg = replace(base_cfg, search=replace(base_cfg.search, max_iterations=1, top_k=2))

fake_sys1 = FakeFastEvaluator(model=cfg.system1.model_id)
fake_sys1.queue_choice({"a": 0.1, "b": 0.9})

class _FixedPolicy:
    def generate_candidates(
        self, state: StateSnapshot, *, temperature: float = 0.2
    ) -> Sequence[Candidate]:
        del state, temperature
        return (
            Candidate(action_id="a", description="first option", probability=0.8),
            Candidate(action_id="b", description="second option [goal_reached]", probability=0.2),
        )

class _FixedExecutor:
    def execute(
        self,
        golden_trajectory: Sequence[str],
        final_state: StateSnapshot,
        *,
        temperature: float = 0.0,
    ) -> str:
        del golden_trajectory, final_state, temperature
        return "done"

engine = DecisionEngine(
    cfg,
    _FixedPolicy(),
    _FixedExecutor(),
    system1_client=fake_sys1,
    env={cfg.rollback.env_var: "1"},
    schema_dir=schemas_dir,
)
result = engine.run("solve m14 shadow task", tree_id="tree-m14-e2e")

assert result.search_tree_snapshot is not None
nodes_by_id = {n["node_id"]: n for n in result.search_tree_snapshot["nodes"]}
l2_probs = {c["action_id"]: c["probability"] for c in nodes_by_id["root"]["candidate_actions"]}
assert abs(l2_probs["a"] - 0.75) < 1e-6, l2_probs
assert abs(l2_probs["b"] - 0.25) < 1e-6, l2_probs

extracted = shadow_store.extract_shadow_observations(
    engine.shadow_observations,
    tree_id="tree-m14-e2e",
    effective_mode=result.effective_mode,
    stop_reason=result.stop_reason,
    viable=result.viable,
)
outcome = shadow_store.persist_shadow_observations(
    s4_repo,
    extracted,
    output_rel_path="shadow/m14-obs.jsonl",
    env={},
)
assert outcome.shadow_obs_persistence_rate == 1.0, outcome
assert outcome.shadow_only is True, outcome
assert outcome.output_path.is_file(), outcome.output_path

rows = calibration.load_observations_file(outcome.output_path)
assert len(rows) == 2, rows
by_sid = {r["sample_id"]: r for r in rows}
assert by_sid["tree-m14-e2e:root:a"]["predicted_probability"] == Decimal("0.1"), by_sid
assert by_sid["tree-m14-e2e:root:b"]["predicted_probability"] == Decimal("0.9"), by_sid
for row in rows:
    assert row["shadow_only"] is True, row
    assert row["safety_flags"] == dict(FIXED_SHADOW_FLAGS), row

# Empty observations must fail-closed with zero writes
try:
    shadow_store.extract_shadow_observations([], tree_id="tree-m14-empty")
except ContractViolation:
    pass
else:
    raise AssertionError("extract_shadow_observations failed to reject empty input")

try:
    shadow_store.persist_shadow_observations(
        s4_empty_repo,
        [],
        output_rel_path="shadow/empty.jsonl",
        env={},
    )
except ContractViolation:
    pass
else:
    raise AssertionError("persist_shadow_observations failed to reject empty input")

assert list((s4_empty_repo / ".private").iterdir()) == [], "empty persist wrote files!"
' "$MCTS_ROOT" "$S4_REPO" "$S4_EMPTY_REPO"; then
  pass_case "Stage4-1: DecisionEngine + FakeFastEvaluator shadow persistence (0.1/0.9 != L2 0.75/0.25, rate=1.0, empty fail-closed)"
else
  fail_case "Stage4-1: Shadow Observation persistence verification failed"
fi

# ============================================================================
# Stage 5: Distill Bridge Export -> Import & Zero-Leakage Split (M12 -> M13)
# ============================================================================
printf '\n--- Stage 5: Distill Bridge Export -> Import & Zero-Leakage Split ---\n'

S5_PRIVATE="${WORK_TMP}/stage5_private"
mkdir -p "$S5_PRIVATE"
S5_BRIDGE_JSON="${S5_PRIVATE}/distill_bridge.json"
S5_SPLITS_DIR="${S5_PRIVATE}/splits"

run_capture "${WORK_TMP}/s5_export.out" "${WORK_TMP}/s5_export.err" \
  env KEV_HARNESS_PRIVATE_DIR="$S5_PRIVATE" PYTHONPATH="${MCTS_ROOT}/src" \
  python3 -B -m mcts_engine.export_kevh \
    --input "${FIXTURE_DIR}/distill_bridge_records.json" \
    --output distill_bridge.json \
    --repo-root "$MCTS_ROOT" \
    --require-kevh \
    --kevh-root "$KEVH_ROOT"
assert_exit_code "Stage5-1a: mcts_engine.export_kevh --require-kevh" 0 "$LAST_RC"

if python3 -B -c '
import json, os, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
assert d.get("ok") is True, d
assert d.get("distill_bridge_schema_pass_rate") == 1.0, d
assert d.get("kevh_guard_enforced") is True, d
assert d.get("shadow_only") is True, d
assert os.path.isfile(sys.argv[2]), f"missing exported file: {sys.argv[2]}"
' "${WORK_TMP}/s5_export.out" "$S5_BRIDGE_JSON"; then
  pass_case "Stage5-1b: export_kevh verified (pass_rate=1.0, kevh_guard_enforced=true, shadow_only=true)"
else
  fail_case "Stage5-1b: export_kevh summary verification failed"
fi

run_capture "${WORK_TMP}/s5_import.out" "${WORK_TMP}/s5_import.err" \
  env KEV_HARNESS_PRIVATE_DIR="$S5_PRIVATE" PYTHONPATH="${KEVH_ROOT}/src" \
  "$KEVH_PYTHON" -B -m kevh.dataset.bridge_import \
    --input "$S5_BRIDGE_JSON" \
    --output-dir splits \
    --repo-root "$KEVH_ROOT" \
    --json
assert_exit_code "Stage5-2a: kevh.dataset.bridge_import import" 0 "$LAST_RC"

if python3 -B -c '
import json, os, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
splits_dir = sys.argv[2]
assert d.get("ok") is True, d
assert d.get("split_zero_leakage") is True, d
assert d.get("train_count", 0) > 0, d
assert d.get("eval_count", 0) > 0, d
manifest_path = os.path.join(splits_dir, "manifest.json")
assert os.path.isfile(manifest_path), manifest_path
m = json.load(open(manifest_path, encoding="utf-8"))
lr = m.get("leakage_report", {})
assert lr.get("split_zero_leakage") is True, lr
for axis in (
    "sample_id_overlap_count",
    "group_id_overlap_count",
    "source_trajectory_id_overlap_count",
    "prompt_action_overlap_count",
):
    assert lr.get(axis) == 0, (axis, lr)
' "${WORK_TMP}/s5_import.out" "$S5_SPLITS_DIR"; then
  pass_case "Stage5-2b: bridge_import verified (split_zero_leakage=true, non-empty train/eval, 4 axes overlap=0)"
else
  fail_case "Stage5-2b: bridge_import verification failed"
fi

run_capture "${WORK_TMP}/s5_status.out" "${WORK_TMP}/s5_status.err" \
  env KEV_HARNESS_PRIVATE_DIR="$S5_PRIVATE" PYTHONPATH="${KEVH_ROOT}/src" \
  "$KEVH_PYTHON" -B -m kevh.dataset.bridge_import \
    --status --json \
    --split-dir "$S5_SPLITS_DIR" \
    --repo-root "$KEVH_ROOT"
assert_exit_code "Stage5-3a: kevh.dataset.bridge_import --status --json" 0 "$LAST_RC"
assert_no_host_path_leak "Stage5-3a (bridge_import --status)" "${WORK_TMP}/s5_status.out"

if python3 -B -c '
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
ss = d.get("split_status", {})
assert ss.get("ok") is True, d
assert ss.get("split_zero_leakage") is True, d
assert d.get("shadow_only") is True, d
' "${WORK_TMP}/s5_status.out"; then
  pass_case "Stage5-3b: bridge_import --status reports ok=true, split_zero_leakage=true"
else
  fail_case "Stage5-3b: bridge_import --status assertion failed"
fi

if PYTHONPATH="${KEVH_ROOT}/src" "$KEVH_PYTHON" -B -c '
from kevh.dataset.bridge_import import check_platform_support
res = check_platform_support("Linux", "x86_64")
assert res["supported"] is False, res
assert isinstance(res.get("reason"), str) and "Linux/x86_64" in res["reason"], res
'; then
  pass_case "Stage5-4: check_platform_support(Linux, x86_64) returns supported=False with explicit reason"
else
  fail_case "Stage5-4: check_platform_support unsupported platform check failed"
fi

# ============================================================================
# Stage 6: --no-link & Exit Code 0/1/2/3/4/64 Contract
# ============================================================================
printf '\n--- Stage 6: --no-link & Exit Code Contract ---\n'

for subcmd in status doctor pending dashboard; do
  run_capture "${WORK_TMP}/s6_nolink_${subcmd}.out" "${WORK_TMP}/s6_nolink_${subcmd}.err" \
    env TMPDIR="/nonexistent/ro-sandbox" /bin/bash "$LOOP_CTL" "$subcmd" --no-link --json
  assert_exit_code "Stage6-1: loop-ctl.sh ${subcmd} --no-link --json under ro TMPDIR" 0 "$LAST_RC"
done

run_capture "${WORK_TMP}/s6_badsub.out" "${WORK_TMP}/s6_badsub.err" \
  /bin/bash "$LOOP_CTL" invalid-subcmd-m14
assert_exit_code "Stage6-2: loop-ctl.sh invalid subcommand -> exit 64" 64 "$LAST_RC"

run_capture "${WORK_TMP}/s6_tmpout.out" "${WORK_TMP}/s6_tmpout.err" \
  /bin/bash "$LOOP_CTL" dashboard --no-link --out "/tmp/m14_forbidden_dash.html"
assert_exit_code "Stage6-3: loop-ctl.sh --out /tmp/... -> exit 2" 2 "$LAST_RC"

run_capture "${WORK_TMP}/s6_privout.out" "${WORK_TMP}/s6_privout.err" \
  /bin/bash "$LOOP_CTL" dashboard --no-link --out "${WORK_TMP}/.private/m14_forbidden_dash.html"
assert_exit_code "Stage6-4: loop-ctl.sh --out .../.private/... -> exit 2" 2 "$LAST_RC"

printf '\n=== M14 Cross-Repo E2E Summary: PASS=%d FAIL=%d ===\n' "$PASS_COUNT" "$FAIL_COUNT"
if [ "$FAIL_COUNT" -gt 0 ]; then
  exit 1
fi
exit 0
