# Request: pi-agent-support

## 目標
- 在四個儲存庫（`workflow`、`agent-context-mcp-server`、`rag-harness`、`ai-agent-loop`）新增 `pi`（Pi Coding Agent）完整適配，解決企業環境停用 Claude Hooks 時，改用 Pi + `pi-subagents` 跑完完整 `ai-agent-loop` 流程的需求。
- 支援 `pi` 底層模型家族與 tier 映射配置（內建 `claude`／`openai`／`gemini`／`custom` 預設，可於 `workflow/install.sh`、`roles.conf` 與 `WORKFLOW_PI_*` 環境變數覆寫），並以非互動模式 `--model <provider>/<model>`（如 `anthropic/claude-sonnet-5-5`）傳遞給 `pi -p`。
- 支援 `pi` 雙隔離模式：`external-cli` 嚴格唯讀無頭模式（`pi -p --no-session --tools read,grep,find,ls`，受 `wf_validate_readonly_cmd` 白名單驗證，禁止 `bash`／`write`／`edit` 與續接旗標）與 `host-subtask`（exit `5`，搭配 `pi-subagents` 開啟獨立唯讀子任務）。
- 支援 `agent-context-mcp-server` 為 `pi` 安裝與卸載 `~/.pi/agent/extensions/` 生命週期掛鉤（觸發背景 `agent-context reconcile`），取代公司環境停用的 Claude Hooks。
- 支援 `~/.pi/agent/mcp.json`（`{"mcpServers": {...}}`）註冊與跨工具探測，並於未裝 MCP 插件時由 `wf-dispatch.sh` 自動降級走唯讀 CLI 檢索（`tw_adapter.py` + `agent-context workflow`）。
- 同步更新 `rag-harness` 的 `~/.pi/agent/skills/rag-harness-router` 連結／碰撞檢查／卸載，以及 `ai-agent-loop` 文件與契約測試。

## 非目標（Out of Scope）
- 不在本機安裝真實 `pi` CLI 或呼叫任何線上 LLM API（全面以 mock CLI、fixture 與離線自動化測試驗證）。
- 不修改 `kev-harness` 或 `mcts-dual-system` 的推論管線，亦不開放線上 L1 流量。
- 不為 `pi` 新增自訂個人記憶來源格式 adapter（`agent_pi_source_kinds` 維持空值，專注於 MCP + Extension Hooks + 工作流整合）。

## 邊界條件與限制
- 所有 Bash 腳本須相容 macOS `/bin/bash` 3.2+ 與 Linux Bash；`workflow` 須通過 `shellcheck -S warning`、`tests/scan-quiet.sh` 與 `workflow-qa/check-agent-neutrality.sh`。
- 既有 `agy`、`claude`、`codex` 的安裝、卸載、`--link`/`--no-link` 冪等性與既有測試不得退化。
- 四個 repo 的修改均遵守 `git-branch-workflow`（各 repo 獨立分支與 worktree 隔離施工，合併前經獨立唯讀審查者把關與實測驗收）。
- `ai-agent-loop` 與各子倉的唯讀安全護欄、去識別化與 L0 確定性閘門不得放寬。

## 可驗證驗收標準
- [ ] AC-1: `workflow` 新增 `agents.d/pi.sh`、`roles.conf` 的 `pi` 模型／tier 設定（含 `install.sh` 互動與非互動旗標）與 `wf-dispatch.sh` 嚴格唯讀白名單（支援 `external-cli` 與 `host-subtask` 及無 MCP 降級），且全套測試通過（驗證方式：`/bin/bash /Users/eason/playground/workflow/tests/run-all.sh`）
- [ ] AC-2: `agent-context-mcp-server` 新增 `agents.d/pi.sh`、`~/.pi/agent/mcp.json` 註冊與 `~/.pi/agent/extensions/` 生命週期掛鉤安裝／卸載（含 `--with-hooks`、`--status`、rollback 與既有註冊表測試更新），且全套測試通過（驗證方式：`/Users/eason/playground/project/agent-context-mcp-server/.venv/bin/pytest /Users/eason/playground/project/agent-context-mcp-server/tests`）
- [ ] AC-3: `rag-harness/setup/install.sh` 支援 `~/.pi/agent/skills/rag-harness-router` 建立／DB 碰撞檢查／卸載與 `.pi/agent/mcp.json` 偵測，且全套測試通過（驗證方式：`bash /Users/eason/playground/rag-harness/setup/rag-lib/tests/run_rag_all.sh`）
- [ ] AC-4: `ai-agent-loop` 文件（`README.md`、`docs/installation.md`、`docs/architecture.md`、`docs/troubleshooting.md`）同步記載 `pi` 適配、模型選取、`pi-subagents`、`~/.pi/agent/mcp.json` 與 Extension Hooks，且契約與控制面測試全數通過（驗證方式：`bash /Users/eason/playground/ai-agent-loop/tests/test_docs_architecture_contract.sh && bash /Users/eason/playground/ai-agent-loop/tests/test_docs_install_flow.sh && bash /Users/eason/playground/ai-agent-loop/tests/test_loop_ctl.sh`）

## 執行環境與流程備註
- 目標路徑：`/Users/eason/playground`
- 是否套用 git-branch-workflow：是
- 任務類型：架構
- 任務級別：複雜

## 領域隱性前提與盲點確認
- [納入] **模型與 Tier 映射設定**：於 `workflow/install.sh` 與 `roles.conf` 新增 `pi` 底層模型家族預設（`claude`／`openai`／`gemini`／`custom`）與 `pi_tier_{high,fast,lite}`／`WORKFLOW_PI_*` 覆寫，以 `--model <provider>/<model>` 傳遞，不寫死單一廠商模型。
- [納入] **唯讀隔離策略（防自我審查）**：`pi` 無頭唯讀 CLI（`pi -p --no-session --tools read,grep,find,ls`）納入 `wf_validate_readonly_cmd` 嚴格白名單驗證，同時支援 `--isolation host-subtask`（exit `5`）搭配 `pi-subagents` 開啟獨立唯讀子任務。
- [納入] **Hooks 替代方案（內圈記憶同步）**：於 `agent-context-mcp-server` 支援為 `pi` 產生與卸載 `~/.pi/agent/extensions/` 生命週期掛鉤（觸發背景 `agent-context reconcile`），取代公司停用的 Claude Hooks。
- [納入] **無 MCP 插件時的降級路徑**：支援註冊 `~/.pi/agent/mcp.json`，並於未裝 MCP 插件或停用 MCP 時由 `wf-dispatch.sh` 自動降級走唯讀 CLI 檢索（`tw_adapter.py` + `agent-context workflow`）。
