#!/usr/bin/env bash
# Automated verification test for ai-agent-loop 5-project architecture & contract docs.
# Compatible with macOS built-in /bin/bash 3.2+.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd -P)"

ARCH_DOC="${ARCH_DOC_OVERRIDE:-${REPO_ROOT}/docs/architecture.md}"
README_FILE="${README_FILE_OVERRIDE:-${REPO_ROOT}/README.md}"
DAILY_LOOP_DOC="${DAILY_LOOP_DOC_OVERRIDE:-${REPO_ROOT}/docs/daily-loop.md}"
TROUBLESHOOTING_DOC="${TROUBLESHOOTING_DOC_OVERRIDE:-${REPO_ROOT}/docs/troubleshooting.md}"

FAIL_COUNT=0

# --- Shared Contract Keyword Constants (aligned with slice-m1.md) ---
ARCH_01_KEYWORDS=(
  "workflow"
  "rag-harness"
  "agent-context-mcp-server"
  "kev-harness"
  "mcts-dual-system"
  "邏輯與執行控制"
  "表層工作與情節記憶"
  "海馬迴"
  "深層語意長期記憶"
  "大腦皮質"
  "快思考直覺反射"
  "System 1"
  "多步沙盤推演與睡眠蒸餾"
  "前額葉"
  "System 2"
)

ARCH_02_KEYWORDS=(
  "As-Is"
  "To-Be"
  "Shadow"
  '```mermaid'
  "Expert Iteration"
  "DPO"
  "LoRA"
  ".private/"
)

ARCH_03_KEYWORDS=(
  "L0"
  "L1"
  "L2"
  "WF-01"
  "WF-09"
  "assert_l1()"
  "KevhRedlineGuard"
  "Choice"
  "Noul"
  "Score"
  "ECE <= 0.05"
  "shadow_only: true"
)

ARCH_04_KEYWORDS=(
  "State Builder"
  "先 RAG"
  "後 AC"
  "唯讀"
  "禁止寫回"
  ".private/"
  "KEV_HARNESS_PRIVATE_DIR"
  "fail-closed"
  "KEVH_L1_ENABLED=0"
  "未設定"
  "預設尋找儲存庫內未追蹤之"
  "並非"
  '設為空字串 `""` 或純空白'
  "強制進入純公開模式"
  "忽略本機"
  "指定路徑但目錄不可用"
  "嚴禁降級寫入公開追蹤檔案或"
  "public_sample"
  "純公開評測命令"
  "需要私密輸出的命令"
  "軌跡落盤"
  "蒸餾匯出"
  "校準報告"
)

README_05_KEYWORDS=(
  "workflow"
  "rag-harness"
  "agent-context-mcp-server"
  "kev-harness"
  "mcts-dual-system"
  "System 1"
  "System 2"
  "海馬迴"
  "大腦皮質"
  "前額葉"
  "docs/architecture.md"
  "KEV_HARNESS_PRIVATE_DIR"
  "KEVH_L1_ENABLED"
  "MCTS_SYSTEM2_API_KEY"
  "python -m mcts_engine run --goal"
  "--system2-url"
  "python -m mcts_engine export --trajectories"
  "--task-map"
  "python -m mcts_engine calibrate --observations"
  "--labels"
  "mcts-dual-system"
  "完整參數請見"
  "五專案如何互補與防漂移"
  "不提供互動式"
)

ARCH_PI_KEYWORDS=(
  "external-cli"
  "host-subtask"
  "pi -p --no-session --tools read,grep,find,ls"
  "wf_validate_readonly_cmd"
  "pi-subagents"
  "wf_pi_mcp_available"
  "WORKFLOW_PI_MCP_AVAILABLE"
  ".pi/agent/mcp.json"
  "settings.json"
  "tw_adapter.py"
  "agent-context workflow"
  "--text"
  "--report"
  "尚未於真實 Pi 環境驗證"
)

TROUBLESHOOTING_PI_KEYWORDS=(
  "wf_pi_mcp_available"
  "~/.pi/agent/settings.json"
  "agent-context-sync.ts"
  "// managed-by: agent-context"
  "hooks=unchanged"
  "WORKFLOW_READONLY=1"
  "--no-session"
  "rag-harness-router"
  "~/.pi/agent/mcp.json"
  "pi-subagents"
  "尚未於真實 Pi 環境驗證"
)

assert_contains() {
  local file_path="$1"
  local pattern="$2"
  local label="$3"

  if grep -Fq -- "$pattern" "$file_path"; then
    printf '[PASS] %s (%s)\n' "$label" "$(basename "$file_path")"
  else
    printf '[FAIL] missing "%s" in %s (%s)\n' "$pattern" "$file_path" "$label" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
  fi
}

assert_not_contains() {
  local file_path="$1"
  local pattern="$2"
  local label="$3"

  if grep -Fq -- "$pattern" "$file_path"; then
    printf '[FAIL] forbidden literal "%s" found in %s (%s)\n' "$pattern" "$file_path" "$label" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
  else
    printf '[PASS] %s (%s)\n' "$label" "$(basename "$file_path")"
  fi
}

assert_not_matches() {
  local file_path="$1"
  local regex="$2"
  local label="$3"

  if grep -Eq -- "$regex" "$file_path"; then
    printf '[FAIL] forbidden pattern "%s" matched in %s (%s)\n' "$regex" "$file_path" "$label" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
  else
    printf '[PASS] %s (%s)\n' "$label" "$(basename "$file_path")"
  fi
}

extract_section() {
  local file_path="$1"
  local heading="$2"

  awk -v h="$heading" '
    $0 == h { in_sec=1; next }
    in_sec && /^##+ / { exit }
    in_sec { print }
  ' "$file_path"
}

assert_section_contains() {
  local file_path="$1"
  local heading="$2"
  local pattern="$3"
  local label="$4"
  local section_body

  section_body="$(extract_section "$file_path" "$heading")"

  if printf '%s\n' "$section_body" | grep -Fq -- "$pattern"; then
    printf '[PASS] %s (%s)\n' "$label" "$(basename "$file_path")"
  else
    printf '[FAIL] missing "%s" in section "%s" of %s (%s)\n' "$pattern" "$heading" "$file_path" "$label" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
  fi
}

assert_section_not_contains() {
  local file_path="$1"
  local heading="$2"
  local pattern="$3"
  local label="$4"
  local section_body

  section_body="$(extract_section "$file_path" "$heading")"
  if [ -z "$section_body" ]; then
    printf '[FAIL] section "%s" not found or empty in %s (%s)\n' "$heading" "$file_path" "$label" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
    return
  fi

  if printf '%s\n' "$section_body" | grep -Fq -- "$pattern"; then
    printf '[FAIL] forbidden literal "%s" found in section "%s" of %s (%s)\n' "$pattern" "$heading" "$file_path" "$label" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
  else
    printf '[PASS] %s (%s)\n' "$label" "$(basename "$file_path")"
  fi
}

assert_status_table_row() {
  local file_path="$1"
  local project="$2"
  local expected_terms="$3"
  local forbidden_terms="$4"
  local label="$5"
  local section_body
  local matched_rows
  local row_count
  local status_col
  local term

  section_body="$(extract_section "$file_path" '### As-Is vs To-Be 實況狀態表')"
  if [ -z "$section_body" ]; then
    printf '[FAIL] section "### As-Is vs To-Be 實況狀態表" not found or empty in %s (%s)\n' "$file_path" "$label" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
    return
  fi

  matched_rows="$(printf '%s\n' "$section_body" | awk -F'|' -v p="\`${project}\`" '
    NF >= 4 {
      c = $2
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", c)
      if (c == p) print $0
    }
  ')"
  if [ -z "$matched_rows" ]; then
    printf '[FAIL] missing table row for "%s" in section "### As-Is vs To-Be 實況狀態表" (%s)\n' "$project" "$label" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
    return
  fi

  row_count="$(printf '%s\n' "$matched_rows" | wc -l | tr -d ' ')"
  if [ "$row_count" -ne 1 ]; then
    printf '[FAIL] expected 1 row for "%s", got %s (%s)\n' "$project" "$row_count" "$label" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
    return
  fi

  status_col="$(printf '%s\n' "$matched_rows" | awk -F'|' '{ print $3 }')"
  for term in $expected_terms; do
    if ! printf '%s\n' "$status_col" | grep -Fq -- "$term"; then
      printf '[FAIL] row "%s" status column missing expected "%s" (%s)\n' "$project" "$term" "$label" >&2
      FAIL_COUNT=$((FAIL_COUNT + 1))
      return
    fi
  done

  for term in $forbidden_terms; do
    if printf '%s\n' "$matched_rows" | grep -Fq -- "$term"; then
      printf '[FAIL] row "%s" contains forbidden "%s" (%s)\n' "$project" "$term" "$label" >&2
      FAIL_COUNT=$((FAIL_COUNT + 1))
      return
    fi
  done

  printf '[PASS] %s (%s)\n' "$label" "$(basename "$file_path")"
}

check_file_exists() {
  local file_path="$1"
  if [ ! -f "$file_path" ]; then
    printf '[FAIL] file not found: %s\n' "$file_path" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
    return 1
  fi
  return 0
}

if check_file_exists "$ARCH_DOC"; then
  # @bdd-scenario: ARCH-01
  for kw in "${ARCH_01_KEYWORDS[@]}"; do
    assert_contains "$ARCH_DOC" "$kw" "ARCH-01 keyword: ${kw}"
  done

  # @bdd-scenario: ARCH-02
  for kw in "${ARCH_02_KEYWORDS[@]}"; do
    assert_contains "$ARCH_DOC" "$kw" "ARCH-02 keyword: ${kw}"
  done
  assert_status_table_row "$ARCH_DOC" "workflow" "As-Is" "To-Be" "ARCH-02 row status: workflow (As-Is)"
  assert_status_table_row "$ARCH_DOC" "agent-context-mcp-server" "As-Is" "To-Be" "ARCH-02 row status: agent-context-mcp-server (As-Is)"
  assert_status_table_row "$ARCH_DOC" "rag-harness" "As-Is" "To-Be" "ARCH-02 row status: rag-harness (As-Is)"
  assert_status_table_row "$ARCH_DOC" "kev-harness" "To-Be Shadow" "As-Is" "ARCH-02 row status: kev-harness (To-Be/Shadow)"
  assert_status_table_row "$ARCH_DOC" "mcts-dual-system" "To-Be Shadow" "As-Is" "ARCH-02 row status: mcts-dual-system (To-Be/Shadow)"
  mermaid_count="$(grep -Fc -- '```mermaid' "$ARCH_DOC" || true)"
  if [ "$mermaid_count" -ge 4 ]; then
    printf '[PASS] ARCH-02 mermaid diagram count >= 4 (actual: %s) (%s)\n' "$mermaid_count" "$(basename "$ARCH_DOC")"
  else
    printf '[FAIL] ARCH-02 expected >= 4 mermaid diagrams, got %s in %s\n' "$mermaid_count" "$ARCH_DOC" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
  fi

  # @bdd-scenario: ARCH-03
  for kw in "${ARCH_03_KEYWORDS[@]}"; do
    assert_contains "$ARCH_DOC" "$kw" "ARCH-03 keyword: ${kw}"
  done
  assert_section_contains "$ARCH_DOC" '### L0／L1／L2 紅線分層契約' 'L0 確定性閘門永不下放 MCTS 或 System 1' "ARCH-03 L0 never delegated"
  assert_section_not_contains "$ARCH_DOC" '### L0／L1／L2 紅線分層契約' '允許下放' "ARCH-03 forbid allow delegation"
  assert_section_contains "$ARCH_DOC" '### L0／L1／L2 紅線分層契約' '由外層 MCTS 承接' "ARCH-03 L2 outer MCTS"
  assert_section_contains "$ARCH_DOC" '### L0／L1／L2 紅線分層契約' '僅內層 System 1 子呼叫受 `assert_l1()`／`KevhRedlineGuard` 管制' "ARCH-03 L2 inner System 1 guard scope"
  assert_section_not_contains "$ARCH_DOC" '### L0／L1／L2 紅線分層契約' '外層 MCTS 搜尋亦受' "ARCH-03 forbid outer MCTS guarded"
  assert_section_contains "$ARCH_DOC" '### L0／L1／L2 紅線分層契約' '`Choice` → `Noul` → `Score`' "ARCH-03 evaluation order Choice -> Noul -> Score"
  assert_section_not_contains "$ARCH_DOC" '### L0／L1／L2 紅線分層契約' '`Score` → `Noul` → `Choice`' "ARCH-03 forbid reversed evaluation order"

  # @bdd-scenario: ARCH-04
  for kw in "${ARCH_04_KEYWORDS[@]}"; do
    assert_section_contains "$ARCH_DOC" '### `State Builder` 雙層記憶唯讀契約' "$kw" "ARCH-04 section keyword: ${kw}"
  done

  # ARCH-04 negative assertions: ensure unset KEV_HARNESS_PRIVATE_DIR is never documented as forced public mode
  assert_not_contains "$ARCH_DOC" "未設定或路徑不可用時採 **fail-closed** 行為退回純公開模式" "ARCH-04 no conflated unset/unavailable fallback"
  assert_not_contains "$ARCH_DOC" "未設定即退回純公開模式" "ARCH-04 no unset-to-public wording"
  assert_not_matches "$ARCH_DOC" '未設定(即|時)?(採[^。\n]*)?退回(純)?公開模式' "ARCH-04 no unset fallback to public mode regex"
  assert_not_matches "$ARCH_DOC" '未設定(即|時)?(強制)?進入(純)?公開模式' "ARCH-04 no unset forced public mode regex"

  # @bdd-scenario: PI-ARCH-01
  for kw in "${ARCH_PI_KEYWORDS[@]}"; do
    assert_section_contains "$ARCH_DOC" '### Pi（`pi`）雙隔離模式、MCP 判定與降級預取契約' "$kw" "PI-ARCH-01 section keyword: ${kw}"
  done
  assert_contains "$ARCH_DOC" "agent-context-sync.ts" "PI-ARCH-01 extension hook in architecture"
fi

if check_file_exists "$README_FILE"; then
  # @bdd-scenario: ARCH-05
  for kw in "${README_05_KEYWORDS[@]}"; do
    assert_contains "$README_FILE" "$kw" "ARCH-05 keyword: ${kw}"
  done
  assert_not_contains "$README_FILE" "三者如何互補與防漂移" "ARCH-05 updated five-project table description"
fi

if check_file_exists "$DAILY_LOOP_DOC"; then
  DAILY_LOOP_STAGE5_HEADING='## 階段 5：外圈回饋 — 專案正式知識閉環（`rag-harness`）'

  # @bdd-scenario: DAILY-05
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "required_frontmatter" "DAILY-05 stage 5 profile required_frontmatter precheck"
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "owner" "DAILY-05 stage 5 mentions owner field"
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "不自動推定" "DAILY-05 stage 5 forbids auto-inferring owner"
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "rag_queue.py" "DAILY-05 stage 5 uses rag_queue.py"
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "rag_queue.py list" "DAILY-05 stage 5 uses rag_queue.py list"
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "rag_queue.py show" "DAILY-05 stage 5 uses rag_queue.py show"
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "rag_queue.py approve" "DAILY-05 stage 5 uses rag_queue.py approve"
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "--confirm" "DAILY-05 stage 5 requires --confirm"
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "repair-index" "DAILY-05 stage 5 documents repair-index"
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "rag_queue.py repair-index" "DAILY-05 stage 5 uses rag_queue.py repair-index"
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "--corpora-config" "DAILY-05 stage 5 requires --corpora-config"
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "--allow-drop-projects" "DAILY-05 stage 5 documents --allow-drop-projects guardrail"
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "fail-closed" "DAILY-05 stage 5 documents fail-closed index guard"
  assert_section_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" "exit 2" "DAILY-05 stage 5 documents exit 2 on omitted project"

  # DAILY-05 negative assertions: deprecated manual promotion & single-corpus overwrite flow must be absent
  assert_section_not_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" '將 `status` 改為 `approved`（依專案 Profile 補上簽核欄位）並移入正式 `knowledge_roots`' "DAILY-05 no manual status rewrite"
  assert_section_not_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" '--corpus /path/to/my-project.profile.json:/path/to/my-knowledge-base' "DAILY-05 no deprecated single-corpus index command"
  assert_section_not_contains "$DAILY_LOOP_DOC" "$DAILY_LOOP_STAGE5_HEADING" 'rag.py index \' "DAILY-05 no direct rag.py index overwrite command in stage 5"
fi

if check_file_exists "$TROUBLESHOOTING_DOC"; then
  # @bdd-scenario: PI-TROUBLE-01
  for kw in "${TROUBLESHOOTING_PI_KEYWORDS[@]}"; do
    assert_contains "$TROUBLESHOOTING_DOC" "$kw" "PI-TROUBLE-01 keyword: ${kw}"
  done
fi

# @bdd-scenario: ARCH-06
for doc_file in "$ARCH_DOC" "$README_FILE" "$DAILY_LOOP_DOC" "$TROUBLESHOOTING_DOC"; do
  if [ -f "$doc_file" ]; then
    assert_not_contains "$doc_file" "/Users/" "ARCH-06 no macOS home path"
    assert_not_contains "$doc_file" "/home/" "ARCH-06 no Linux home path"
    assert_not_contains "$doc_file" "api_key=" "ARCH-06 no lowercase api_key assignment"
    assert_not_matches "$doc_file" 'sk-[A-Za-z0-9]{8,}' "ARCH-06 no API key literal"
    assert_not_matches "$doc_file" 'MCTS_SYSTEM2_API_KEY[[:space:]]*=[[:space:]]*["'\'']?[A-Za-z0-9_-]{8,}' "ARCH-06 no MCTS_SYSTEM2_API_KEY literal value"
  fi
done

if [ "$FAIL_COUNT" -ne 0 ]; then
  printf '[FAIL] %d assertion(s) failed.\n' "$FAIL_COUNT" >&2
  exit 1
fi

printf '[OK] All architecture contract documentation checks passed.\n'
