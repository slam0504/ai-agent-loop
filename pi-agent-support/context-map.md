# Context Map

## 相關目錄與關鍵檔案
- `/Users/eason/playground/workflow/agents.d/{agy,claude,codex}.sh`: 現有 Agent Adapter 實作（6 必填函式 + 選填函式）。
- `/Users/eason/playground/workflow/lib/workflow-common.sh` (L214-363, L497-913, L979-1257): Agent 載入、Skills 目錄、`roles.conf` 驗證／寫入、3/2/1-Agent 預設分工、MCP 探測清單（L1069-1074 硬編碼）。
- `/Users/eason/playground/workflow/lib/wf-dispatch.sh` (L97-226, L259-284, L398-441, L902-1116): `wf_validate_readonly_cmd` 唯讀護欄、RAG/AC 唯讀指引注入、isolation 切換（`external-cli` vs `host-subtask` exit 5）、model 旗標組裝（僅允許 `-m`/`--model`）。
- `/Users/eason/playground/workflow/install.sh` & `uninstall.sh`: `--agents` 解析、互動／非互動安裝、MCP 寫入、skills symlink、`roles.conf` 寫入、`--status`、`--project-dir --copy`。
- `/Users/eason/playground/workflow/workflow-qa/check-agent-neutrality.sh`: 掃描 `neutrality-targets.conf` 禁用特定 agent/model 關鍵字。
- `/Users/eason/playground/project/agent-context-mcp-server/agents.d/{agy,claude,codex}.sh`: AC Agent Adapter（6 必填函式）。
- `/Users/eason/playground/project/agent-context-mcp-server/lib/installer-lib.sh` (L69-137): `ac_load_agent` 強制檢查 `mcp_config_relpath` 非空、`format` 為 `json|toml`、`hooks` 為 `yes|no`。
- `/Users/eason/playground/project/agent-context-mcp-server/lib/installer-cli.sh` (L510-600) & `lib/installer-steps.sh` (L165-259): MCP 偵測硬編碼、hooks 分發硬編碼 `agent = "claude"`。
- `/Users/eason/playground/project/agent-context-mcp-server/install.sh` (L505, 546, 583, 677, 1910) & `uninstall.sh` (L943-966): 硬編碼 `claude` hooks 預檢、snapshot、備份與移除。
- `/Users/eason/playground/rag-harness/setup/install.sh` (L112-194, L744-775, L1106-1109, L1219-1227, L1376-1464): 硬編碼 `.claude/skills` 與 `.agents/skills` 的 symlink、DB 碰撞檢查、卸載與 `read_mcp_db` 候選清單。
- `/Users/eason/playground/ai-agent-loop/{README.md,docs/installation.md,docs/architecture.md,docs/troubleshooting.md}`: 多 Agent 支援清單與安裝／架構／排錯文件。
- `/Users/eason/playground/ai-agent-loop/scripts/loop-ctl.sh`: 統一唯讀總控（無硬編碼 agent 清單）。

## 現有介面與契約
- `workflow` (`agents.d/pi.sh`):
  - 必填：`agent_pi_label`, `agent_pi_skills_subdir` (`.pi/agent/skills`), `agent_pi_cli_bin` (`pi`), `agent_pi_readonly_cli` (`yes`), `agent_pi_readonly_argv`, `agent_pi_tier_model`
  - 選填：`agent_pi_model_flag` (`--model`), `agent_pi_output_mode` (`stdout`), `agent_pi_rag_mode` (`mcp` 搭配無 MCP 降級或動態判斷), `agent_pi_mcp_config_relpath` (`.pi/agent/mcp.json`), `agent_pi_mcp_config_format` (`json`), `agent_pi_mcp_isolation_argv`
- `agent-context-mcp-server` (`agents.d/pi.sh`):
  - 必填：`agent_pi_label`, `agent_pi_cli_bin`, `agent_pi_mcp_config_relpath` (`.pi/agent/mcp.json`), `agent_pi_mcp_config_format` (`json`), `agent_pi_hooks_support` (`yes`), `agent_pi_source_kinds` (空)
  - Hooks 需擴充 per-agent dispatch，為 `pi` 產生／移除 `~/.pi/agent/extensions/agent-context-sync.ts`（或對應命名）呼叫背景 `agent-context reconcile`。
- `rag-harness` (`setup/install.sh`):
  - 需加入 `.pi/agent/skills/rag-harness-router` 連結、碰撞檢查、卸載與 `.pi/agent/mcp.json` 偵測。

## 測試與驗證指令
- `workflow`: `/bin/bash /Users/eason/playground/workflow/tests/run-all.sh`
- `agent-context-mcp-server`: `/Users/eason/playground/project/agent-context-mcp-server/.venv/bin/pytest /Users/eason/playground/project/agent-context-mcp-server/tests`
- `rag-harness`: `bash /Users/eason/playground/rag-harness/setup/rag-lib/tests/run_rag_all.sh`
- `ai-agent-loop`: `bash /Users/eason/playground/ai-agent-loop/tests/test_docs_architecture_contract.sh && bash /Users/eason/playground/ai-agent-loop/tests/test_docs_install_flow.sh && bash /Users/eason/playground/ai-agent-loop/tests/test_loop_ctl.sh`

## 潛在衝突點與風險
- `workflow/lib/wf-dispatch.sh` 的 `wf_validate_readonly_cmd` 目前只認 `--permission-mode plan` / `-s read-only` / `--sandbox read-only` / `--read-only` / `--readonly`，需新增對 `pi` 的 `--no-session` + `--tools` 嚴格唯讀白名單（僅允許 `read,grep,find,ls` 子集，禁用 `bash`/`write`/`edit`）驗證。
- `workflow-qa/check-agent-neutrality.sh` 會掃描中立規範檔是否含 `claude`/`sonnet`/`opus`/`gemini`/`pro` 等字樣，具體模型預設須限於 `agents.d/pi.sh` 與白名單文件。
- `agent-context-mcp-server/tests/test_installer_registry.py` (L71) 硬斷言 `LIST:agy,claude,codex,`，新增 `agents.d/pi.sh` 後須同步更新。
- `agent-context-mcp-server` 的 hooks 預檢、snapshot、rollback、install、uninstall、status 多處硬編碼 `claude`，需小心抽成 per-agent hooks dispatch，確保既有 Claude 行為零退化。
- 四倉 Bash 腳本皆須維持 macOS `/bin/bash` 3.2 相容性。

## Plan Audit R1 審查修正要求（必納入修訂版 milestones.md）
1. **[阻塞 B1] MCP 可用性判定與自動降級契約**：
   - `mcp.json` 存在但 MCP 插件未安裝或已停用時，必須自動降級走唯讀 CLI 檢索。
   - 明訂 MCP 可用性判定依據（例如檢查 `~/.pi/agent/settings.json` 的 `packages` 或 `~/.pi/agent/extensions/` 是否含 MCP adapter，並支援 `WORKFLOW_PI_MCP_AVAILABLE=0|1` 覆寫；未知／無法確認狀態採 fail-closed 降級走唯讀 CLI）。
   - M2 測試必覆蓋「`mcp.json` 存在但 MCP 插件未裝／已停用」的離線案例。
2. **[建議 S1] 模型設定持久化與優先序契約**：
   - `roles.conf` 同時持久化 `pi_family` 與 `pi_tier_{high,fast,lite}`，並明訂解析優先序：`--model` CLI > `WORKFLOW_PI_TIER_*` > `roles.conf` `pi_tier_*` > `WORKFLOW_PI_FAMILY` > `roles.conf` `pi_family` > 預設；於 M1/M2/M3 補「安裝後重新啟動 dispatch」的 argv 驗收案例。
3. **[領域提醒 D1] CLI 降級由 dispatch 預取（因唯讀 Pi 無 bash）**：
   - `pi` 唯讀工具集（`read,grep,find,ls`）不含 `bash`，無法自行執行 `tw_adapter.py` 或 `agent-context workflow`。
   - 明訂降級時由 `wf-dispatch.sh` 在呼叫 `pi` 前預先執行唯讀檢索（`tw_adapter.py` / `agent-context workflow`）並將唯讀摘要／引用／錯誤結果以只讀上下文區塊注入 prompt（加上既有指引），並於 M2 離線驗證注入內容與失敗降級行為。
4. **[領域提醒 D2] Extension 執行驗證與唯讀角色禁寫回邊界**：
   - M5 新增離線事件 fixture + 假 `reconcile` 腳本測試，驗證 extension 觸發事件後確實非阻塞啟動背景 `reconcile`。
   - 明確實作並驗證唯讀角色邊界：當執行環境為唯讀模式（如 `WORKFLOW_READONLY=1` 或 `--no-session`）時，extension 必跳過 `reconcile` 寫回，維持唯讀期零寫回紅線。
5. **已查證事實更新**：
   - `workflow/tests/run-all.sh:73-95` 為明列測試清單（非 glob）。
   - `project/agent-context-mcp-server/tests/test_installer_registry.py:71` 已確認存在。

## Plan Audit R2 審查修正要求（必納入修訂版 milestones.md）
1. **[阻塞 B1] 降級預取命令必須依角色遵守真實 CLI 介面契約**：
   - `agent-context workflow`（`src/agent_context/workflow_adapter/entry.py:107,112`）與 `rag-harness`（`tw_adapter.py:266`）對不同角色有不同必填參數：
     - `explorer` / `planner` / `swarm`（映射為 `planner` 或 `explorer`）：傳 `--text <query>`（查詢字串來自 prompt 摘要或主題）。
     - `auditor` / `reviewer`（兩者皆映射為 `auditor`）：必傳 `--report <file>`（引用查核，輸入檔為當前 prompt／review-pack 檔路徑，**絕不可傳 `--text`**）。
   - M2 測試必須包含「離線真實 parser 契約測試」（針對真實 `tw_adapter.py` 與 `agent_context.workflow_adapter.entry` 的參數解析或 fixture 驗證合法 argv，不可僅以寬鬆 mock 接受錯誤參數）。
2. **[建議 S1] MCP「停用訊號」優先於「檔案存在」**：
   - `wf_pi_mcp_available` 判定順序：覆寫環境變數 > `mcp.json` 不存在 > 檢查 `settings.json` 是否明確停用 MCP adapter（停用即判不可用，即使 `extensions/` 檔案仍存在）> 檢查 `settings.json` `packages` 或 `extensions/` 是否含 MCP adapter > 其餘 fail-closed 不可用。
   - M2 的「插件已停用」fixture 須保留 adapter 檔案，僅於 `settings.json` 切換為停用狀態。
3. **[領域提醒 D1] M5 離線執行驗證**：
   - 優先以本機 Node 執行 harness 實際載入產出的 extension 並驗證事件觸發、非阻塞背景啟動與唯讀跳過；若環境缺 Node/TS 執行器無法跑真實事件行為，必須將「背景啟動、非阻塞、唯讀跳過」三項行為明確列為未驗證，不可只標記「未在真實 Pi 載入」。

## Plan Audit R3 審查修正要求（僅針對 R3 發現做最小修補，保留既有已通過契約）
1. **[阻塞 B1] M6 必納入 Pi extension 交易快照與失敗復原（rollback）**：
   - `project/agent-context-mcp-server/install.sh:1909` 的 hooks snapshot 目前僅處理 Claude settings，必須同步擴充為 per-agent hooks snapshot／rollback，納入 `~/.pi/agent/extensions/agent-context-sync.ts`。
   - M6 測試（`test_installer_pi_hooks.py`）必新增離線失敗注入案例：
     - (a) 新建 extension 後安裝失敗 → rollback 移除新建檔；
     - (b) 更新既有 managed extension 後安裝失敗 → rollback 恢復原內容；
     - (c) 使用者自有（無 `managed-by` 標記）同名檔 → 拒絕覆寫且失敗後保持完整無損。
2. **[建議 S1] M3 補齊互動安裝與 `--link`/`--no-link` 驗收案例**：
   - 在 M3 `test-pi-installer.sh` 明列互動輸入（選擇 `pi` 與模型家族／tier）、非互動旗標、以及 `--link`／`--no-link` 冪等性案例。
3. **[建議 S2] M2 補齊 `swarm` 角色映射與 `--report` 檔案來源**：
   - `swarm` 預取映射為 `explorer`（使用 `--text <query>`）；`explorer`/`planner` 各自對應 `explorer`/`planner`（使用 `--text <query>`）。
   - `auditor`/`reviewer`（皆映射為 `auditor`）的 `--report <file>` 輸入來源為 `wf-dispatch.sh` 當次呼叫的 prompt／review-pack 暫存檔路徑；若無可用報告檔則跳過預取並注入明確警告區塊。



