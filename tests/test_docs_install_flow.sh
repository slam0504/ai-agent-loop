#!/usr/bin/env bash
# Automated verification test for ai-agent-loop installation documentation.
# Compatible with macOS built-in /bin/bash 3.2+.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd -P)"

README_FILE="${REPO_ROOT}/README.md"
INSTALL_DOC="${REPO_ROOT}/docs/installation.md"

FAIL_COUNT=0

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

check_doc_file() {
  local file_path="$1"

  if [ ! -f "$file_path" ]; then
    printf '[FAIL] file not found: %s\n' "$file_path" >&2
    FAIL_COUNT=$((FAIL_COUNT + 1))
    return
  fi

  # 1. Fixed interactive prompt
  assert_contains "$file_path" "是否串接其他工具（是／否）" "fixed interactive prompt"

  # 2. Default standalone mode explanation
  assert_contains "$file_path" "否（獨立運作）" "default standalone explanation"
  assert_contains "$file_path" "獨立運作" "standalone keyword"

  # 3. Link / no-link / non-interactive flags
  assert_contains "$file_path" "--link" "--link flag"
  assert_contains "$file_path" "--no-link" "--no-link flag"
  assert_contains "$file_path" "--non-interactive" "--non-interactive flag"

  # 4. Legacy compatibility flags
  assert_contains "$file_path" "--with-rag" "--with-rag compatibility"
  assert_contains "$file_path" "--rag-db" "--rag-db compatibility"
  assert_contains "$file_path" "--ac-root" "--ac-root compatibility"
  assert_contains "$file_path" "--ac-python" "--ac-python compatibility"
  assert_contains "$file_path" "--ac-config-dir" "--ac-config-dir compatibility"
  assert_contains "$file_path" "--ac-local-config" "--ac-local-config compatibility"

  # 5. Four installer script paths
  assert_contains "$file_path" "rag-harness/setup/install.sh" "rag-harness installer path"
  assert_contains "$file_path" "agent-context-mcp-server/install.sh" "agent-context installer path"
  assert_contains "$file_path" "workflow/install.sh" "workflow installer path"
  assert_contains "$file_path" "kev-harness/install.sh" "kev-harness installer path"

  # 6. kev-harness specific flags documented
  assert_contains "$file_path" "--status" "kev-harness --status flag"
  assert_contains "$file_path" "--skip-deps" "kev-harness --skip-deps flag"

  # 7. kev-harness root .venv initialization steps
  assert_contains "$file_path" "uv venv --python python3.13 .venv" "kev-harness root uv venv init"
  assert_contains "$file_path" "uv sync --extra dev" "kev-harness root uv sync dev"

  # 8. Pi (pi) shared adapter & unverified limits contract
  assert_contains "$file_path" "--agents" "--agents flag"
  assert_contains "$file_path" "--pi-family" "--pi-family flag"
  assert_contains "$file_path" "--pi-tier-high" "--pi-tier-high flag"
  assert_contains "$file_path" "--pi-tier-fast" "--pi-tier-fast flag"
  assert_contains "$file_path" "--pi-tier-lite" "--pi-tier-lite flag"
  assert_contains "$file_path" "WORKFLOW_PI_FAMILY" "WORKFLOW_PI_FAMILY env"
  assert_contains "$file_path" "WORKFLOW_PI_MCP_AVAILABLE" "WORKFLOW_PI_MCP_AVAILABLE env"
  assert_contains "$file_path" ".pi/agent/mcp.json" "Pi MCP config path"
  assert_contains "$file_path" "rag-harness-router" "Pi skill symlink name"
  assert_contains "$file_path" "agent-context-sync.ts" "Pi extension filename"
  assert_contains "$file_path" "pi-subagents" "Pi host-subtask pi-subagents"
  assert_contains "$file_path" "尚未於真實 Pi 環境驗證" "Pi unverified real environment disclosure"
}

check_pi_install_doc() {
  local file_path="$1"

  assert_contains "$file_path" "pi_family" "roles.conf pi_family"
  assert_contains "$file_path" "pi_tier_high" "roles.conf pi_tier_high"
  assert_contains "$file_path" "pi_tier_fast" "roles.conf pi_tier_fast"
  assert_contains "$file_path" "pi_tier_lite" "roles.conf pi_tier_lite"
  assert_contains "$file_path" "WORKFLOW_PI_TIER_HIGH" "WORKFLOW_PI_TIER_HIGH env"
  assert_contains "$file_path" "WORKFLOW_PI_TIER_FAST" "WORKFLOW_PI_TIER_FAST env"
  assert_contains "$file_path" "WORKFLOW_PI_TIER_LITE" "WORKFLOW_PI_TIER_LITE env"
  assert_contains "$file_path" ".pi/agent/skills" "Pi skills subdir"
  assert_contains "$file_path" "mcpServers" "Pi MCP JSON root key"
  assert_contains "$file_path" "// managed-by: agent-context" "Pi extension managed marker"
  assert_contains "$file_path" "WORKFLOW_READONLY=1" "Pi extension readonly guard"
  assert_contains "$file_path" "--no-session" "Pi no-session guard"
  assert_contains "$file_path" "external-cli" "Pi external-cli isolation mode"
  assert_contains "$file_path" "host-subtask" "Pi host-subtask isolation mode"
  assert_contains "$file_path" "read_mcp_db" "rag-harness read_mcp_db Pi detection"
}

check_doc_file "$README_FILE"
check_doc_file "$INSTALL_DOC"
check_pi_install_doc "$INSTALL_DOC"

if [ "$FAIL_COUNT" -ne 0 ]; then
  printf '[FAIL] %d assertion(s) failed.\n' "$FAIL_COUNT" >&2
  exit 1
fi

printf '[OK] All installation documentation checks passed.\n'
