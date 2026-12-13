# 健康檢查、排錯與安全卸載

本文件彙整三套工具的日常健康檢查指令、統一退出碼對照、常見串接陷阱與零殘留的安全卸載順序。

---

## 1. 一鍵健康檢查指令

懷疑環境漂移、升級任一 repo 或更換 Python／資料庫路徑後，依序執行這 4 條唯讀檢查：

```bash
# 1. workflow 總覽：檢查 roles.conf、skills symlink，並自動呼叫 agent-context doctor --json
/bin/bash ~/dev/workflow/install.sh --status

# 2. rag-harness：檢查 skills 必備檔、frontmatter、衛生稽核與 rag_mcp.py / tw_adapter.py 入口
bash ~/dev/rag-harness/setup/install.sh --check

# 3. agent-context：檢查各 Agent 的 MCP 註冊狀態
/bin/bash ~/dev/agent-context-mcp-server/install.sh --status

# 4. agent-context 索引健康與新鮮度詳細報告
~/dev/agent-context-mcp-server/.venv/bin/agent-context doctor \
  --config-dir "$HOME/dev/agent-context-mcp-server/config" \
  --local-config "$HOME/.config/agent-context/sources.local.yaml"
```

---

## 2. 統一退出碼速查表

`tw_adapter.py`、`agent-context workflow` 與 `wf-dispatch.sh` 採用一致的退出碼語意，方便腳本與 AI Agent 快速判讀：

| Exit Code | 來源 | 意義與常見原因 | 建議處置 |
|---|---|---|---|
| `0` | 全部 | 成功（含查詢無命中 `NO_HITS`／報告無引用 `NO_CITATIONS`） | 正常繼續；若有 `INDEX_STALE` warning 可事後執行 `reconcile` |
| `1` | `tw_adapter` / `agent-context workflow` / L0 閘門 | 驗證失敗：`DOC_NOT_FOUND`、`DOC_SUPERSEDED`、`DOC_INACTIVE`、`SOURCE_HASH_MISMATCH`、`W001`–`W008` 違規或 `verify-refs`／`audit-preflight` 不通過 | 檢視 stdout JSON 的 `failures`／`violations`，修正引用或重新建立索引後重跑 |
| `2` | `tw_adapter` / `agent-context workflow` / `install.sh` | 資源不可用：`INDEX_UNAVAILABLE`（DB 缺失／損毀）、`DEADLINE_EXCEEDED`、`SOURCE_UNAVAILABLE`（報告檔不可讀）、或安裝參數缺失 | 重建對應 SQLite 索引（`rag.py index` 或 `agent-context rebuild`）或確認檔案路徑 |
| `3` | `tw_adapter` / `agent-context workflow` / `ac_mcp_config.py` | 檔案解析失敗（`CORPUS_PARSE_ERROR`，非合法 UTF-8）、Profile 違規，或 `ac_python` 指向遭禁用的系統 Python | 修正檔案編碼／Profile，或將 `--ac-python` 改為 `.venv/bin/python` |
| `4` | `wf-dispatch.sh` / `workflow/install.sh` / 兩層 CLI | 安全護欄攔截或設定錯誤：MCP 註冊衝突、禁止旗標（`--resume`／可寫參數）、路徑含 `rebuild`/`index`/`..`、或 `CONFIG_ERROR` | 核對 `--ac-local-config` 是否兩邊一致、移除禁用旗標並檢查設定檔 |
| `5` | `wf-dispatch.sh` | 目標 Agent 的 `readonly_cli=unverified`（例如 `agy`），需切換為 `host-subtask` 隔離模式 | 依 stderr 提示讀取保留的 prompt 檔，由 Host 另開獨立唯讀子任務執行後跑 `check-artifacts.sh` |
| `64` | `tw_adapter` / `agent-context workflow` | `USAGE_ERROR`：CLI 參數錯誤、`--project` 與 `--cwd` 同時傳入、未知角色、或對 `agent-context workflow` 呼叫 `sentinel` | 檢查命令參數；草稿守門請改呼叫 `rag-harness` 的 `tw_adapter.py sentinel` |

---

## 3. 常見問題與排錯解法

### 問題 1：執行 `workflow/install.sh --ac-root ...` 出現衝突並回傳 exit `4`

- **位置**：`workflow/install.sh` 預檢 MCP 設定階段。
- **原因**：先前已透過 `agent-context-mcp-server/install.sh` 註冊過 `agent-context` MCP（其參數必含 `--config-dir` 與 `--local-config`），但呼叫 `workflow/install.sh` 時漏傳 `--ac-local-config`，導致兩邊算出的 MCP `args` 不一致。
- **解法**：在 `workflow/install.sh` 補上與 `agent-context-mcp-server` 相同的 `--ac-config-dir` 與 `--ac-local-config`（必要時加 `--backup`）：
  ```bash
  /bin/bash ~/dev/workflow/install.sh --non-interactive \
    --agents agy,claude,codex \
    --with-rag "$HOME/dev/rag-harness" \
    --rag-db "$HOME/.local/share/rag-harness/rag.sqlite" \
    --ac-root "$HOME/dev/agent-context-mcp-server" \
    --ac-python "$HOME/dev/agent-context-mcp-server/.venv/bin/python" \
    --ac-config-dir "$HOME/dev/agent-context-mcp-server/config" \
    --ac-local-config "$HOME/.config/agent-context/sources.local.yaml" \
    --backup
  ```

### 問題 2：`--ac-python` 遭到拒絕（exit `3` 或 `4`）

- **原因**：`workflow/lib/ac_mcp_config.py` 明確禁止將 `ac_python` 指向系統 Python（`/usr/bin/python`、`/usr/bin/python3`、`/bin/python`、`/bin/python3`），且要求 Python 3.13+ 獨立虛擬環境。
- **解法**：傳入 `agent-context-mcp-server` 建立的虛擬環境絕對路徑，例如 `"$HOME/dev/agent-context-mcp-server/.venv/bin/python"`。

### 問題 3：執行 `wf-dispatch.sh` 時印出 `Warning: agent-context runtime missing or invalid` 或 RAG 缺失警告

- **原因**：`roles.conf`（或 `WORKFLOW_*` 環境變數）指向的 `rag_harness_root` 或 `ac_root`／`ac_python` 在磁碟上不存在或已搬移。`wf-dispatch.sh` 會自動降級（停用該層上下文並繼續執行），不會直接崩潰。
- **解法**：執行 `/bin/bash ~/dev/workflow/install.sh --status` 定位失效路徑，修正後重新執行 `workflow/install.sh`。

### 問題 4：執行 `bdd-acceptance/tools/ac_trace.py` 失敗，提示工作目錄不乾淨（`__pycache__`）

- **原因**：Python 預設會寫入 `.pyc` 與 `__pycache__` 目錄。
- **解法**：呼叫 `ac_trace.py` 與受測 Python 測試前一律加上環境變數：
  ```bash
  PYTHONDONTWRITEBYTECODE=1 python3 ~/dev/workflow/bdd-acceptance/tools/ac_trace.py ...
  ```

### 問題 5：未啟用 RAG／AC 時，外部唯讀 CLI 吃不到我原本的自訂 MCP 或設定

- **原因**：當 `RAG_ACTIVE=0` 且 `AC_ACTIVE=0` 時，`wf-dispatch.sh` 預設啟用冷啟動 MCP 隔離（對 `claude` 加 `--strict-mcp-config`、對 `codex` 加 `--ignore-user-config`）。
- **解法**：若刻意要保留使用者外部 CLI 的其他 MCP 設定，在執行環境設定 `WORKFLOW_DISABLE_MCP_ISOLATION=1`。

### 問題 6：`agent-context` 的自動提示（auto-hint）沒有反應，或 `user-prompt-submit` 沒觸發

- **原因**：出貨安全預設為 `auto_hint.mode: "off"` 與 `log_prompt_text: false`；且 `agent-context-mcp-server/install.sh --with-hooks` 僅自動註冊 Claude Code 的 `PostToolUse` 與 `SessionStart` 兩個背景同步 hook，刻意不自動啟用 `UserPromptSubmit`。
- **解法**：這是正常的安全預設；日常請由 Agent 主動透過 `search_context`／`get_context` MCP 工具或 `agent-context workflow` CLI 查詢。

---

## 4. 安全卸載順序（零破壞、無孤兒設定）

三套卸載工具皆遵守**屬主核實原則**（只刪自己建立的 symlink／設定，不碰使用者自訂項目與索引資料庫）。建議依「先上層、後下層」順序卸載，避免留下失效的 `roles.conf` 指向：

### 步驟 1：先卸載 `workflow`（清除 `roles.conf` 與工作流 Skills）

```bash
# 先預覽（零寫入）
/bin/bash ~/dev/workflow/uninstall.sh

# 確認移除 skills symlink 並一併清除 roles.conf
/bin/bash ~/dev/workflow/uninstall.sh --yes --purge-config
```

### 步驟 2：卸載 `agent-context-mcp-server`（清除 `agent-context` MCP 與 Claude Hooks）

```bash
# 先預覽（零寫入）
/bin/bash ~/dev/agent-context-mcp-server/uninstall.sh

# 確認移除 MCP 項目與 PostToolUse/SessionStart hooks（加 --purge-config 會一併刪除 sources.local.yaml）
/bin/bash ~/dev/agent-context-mcp-server/uninstall.sh --yes --backup --purge-config
```

> [!NOTE]
> `agent-context-mcp-server/uninstall.sh` 會保留 `.venv`、`~/.config/agent-context/memories/` 與 `~/.local/state/agent-context/index.db`。若當初曾由 `workflow/install.sh` **未帶 `--ac-local-config`** 寫入過 `agent-context` MCP，ownership 比對會因參數不一致而跳過該條目，請再檢查步驟 3 列出的設定檔。

### 步驟 3：卸載 `rag-harness` 並手動清理 `ai-harness-rag` MCP 條目

```bash
# 移除 rag-harness-router symlinks 與 ~/.rag-harness.json（保留 .sqlite 資料庫）
bash ~/dev/rag-harness/setup/install.sh --uninstall
```

> [!WARNING]
> 目前三套卸載腳本皆**不會**自動移除各 Agent 設定檔中的 `ai-harness-rag` MCP 項目。如需徹底清空，請手動從你使用過的設定檔中刪除 `ai-harness-rag` 區段：
> - Antigravity (AGY)：`~/.gemini/config/mcp_config.json`
> - Claude Code：`~/.claude.json`
> - Codex：`~/.codex/config.toml`
>
> 如不再需要離線索引檔，也可手動刪除 `~/.local/share/rag-harness/rag.sqlite` 與 `~/.local/state/agent-context/index.db`。
