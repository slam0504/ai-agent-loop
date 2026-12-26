#!/usr/bin/env bash
# Automated verification test for ai-agent-loop 5-project architecture & contract docs.
# Compatible with macOS built-in /bin/bash 3.2+.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd -P)"

ARCH_DOC="${REPO_ROOT}/docs/architecture.md"
README_FILE="${REPO_ROOT}/README.md"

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
  "python -m mcts_engine"
  "不提供互動式"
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

  # @bdd-scenario: ARCH-04
  for kw in "${ARCH_04_KEYWORDS[@]}"; do
    assert_contains "$ARCH_DOC" "$kw" "ARCH-04 keyword: ${kw}"
  done
fi

if check_file_exists "$README_FILE"; then
  # @bdd-scenario: ARCH-05
  for kw in "${README_05_KEYWORDS[@]}"; do
    assert_contains "$README_FILE" "$kw" "ARCH-05 keyword: ${kw}"
  done
fi

# @bdd-scenario: ARCH-06
for doc_file in "$ARCH_DOC" "$README_FILE"; do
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
