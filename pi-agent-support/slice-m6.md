# Milestone Slice: M6

- 來源里程碑：/Users/eason/playground/ai-agent-loop-records/pi-agent-support/milestones.md (352 行)
- 來源需求規格：/Users/eason/playground/ai-agent-loop-records/pi-agent-support/request.md (38 行)

## 介面契約與共用規範

### C1. `workflow/agents.d/pi.sh` 函式契約
| 函式 | 值/行為 |
|---|---|
| `agent_pi_label` | `Pi` |
| `agent_pi_skills_subdir` | `.pi/agent/skills` |
| `agent_pi_cli_bin` | `pi` |
| `agent_pi_readonly_cli` | `yes` |
| `agent_pi_readonly_argv` | `pi -p --no-session --tools read,grep,find,ls`（不含 `bash`/`write`/`edit`、不含 `-c`/`--continue`/`-r`/`--resume`/`--session` 等續接旗標） |
| `agent_pi_tier_model <tier>` | 依 C2 解析，輸出 `<provider>/<model>` |
| `agent_pi_model_flag` | `--model` |
| `agent_pi_output_mode` | `stdout` |
| `agent_pi_rag_mode` | `mcp`（實際由 C3 動態判定，不可用時降級） |
| `agent_pi_mcp_config_relpath` / `_format` | `.pi/agent/mcp.json` / `json`（頂層鍵 `mcpServers`） |
| `agent_pi_mcp_isolation_argv` | 唯讀 MCP 隔離參數（僅限 read-only 工具集；不可引入寫入工具） |

### C2. 模型解析優先序（R1-S1）
`--model` CLI > `WORKFLOW_PI_TIER_{HIGH,FAST,LITE}` > `roles.conf` `pi_tier_*` > `WORKFLOW_PI_FAMILY` > `roles.conf` `pi_family` > 內建預設。
- 家族預設：`claude`／`openai`／`gemini`／`custom`；`custom` 無預設值時 fail-loud（要求使用者提供 tier）。
- 具體模型字串**僅**允許出現在 `agents.d/pi.sh` 與 neutrality 白名單文件。
- `roles.conf` 同時持久化 `pi_family` 與 `pi_tier_{high,fast,lite}`；安裝後重新啟動 dispatch 必須能還原相同 argv（M1/M2/M3 各補驗收）。
- `--model` 值格式驗證：`^[A-Za-z0-9._-]+/[A-Za-z0-9._:-]+$`，拒絕空白、`;`、`$` 等。

### C3. MCP 可用性判定 `wf_pi_mcp_available`（R1-B1 + R2-S1）
判定順序（先符合者先決，輸出 `0|1`）：
1. 環境變數 `WORKFLOW_PI_MCP_AVAILABLE=0|1` 覆寫。
2. `~/.pi/agent/mcp.json` 不存在 → `0`。
3. `~/.pi/agent/settings.json` 明確停用 MCP adapter → `0`（**即使 `extensions/` 中檔案仍在**）。
4. `settings.json` 的 `packages` 或 `extensions/` 含 MCP adapter → `1`。
5. 其餘（未知／解析失敗）→ `0`（fail-closed，走 CLI 降級）。

### C4. 降級預取契約（R1-D1 + R2-B1 + R3-S2）
唯讀 `pi` 無 `bash`，故由 `wf-dispatch.sh` 於呼叫 `pi` 前**預先**執行唯讀檢索，結果以只讀上下文區塊注入 prompt。

| dispatch 角色 | 映射 | 參數 |
|---|---|---|
| `explorer` | `explorer` | `--text <query>` |
| `planner` | `planner` | `--text <query>` |
| `swarm` | `explorer` | `--text <query>` |
| `auditor` / `reviewer` | `auditor` | `--report <file>`，**絕不傳 `--text`** |

- `--report` 來源 = 當次呼叫的 prompt／review-pack 暫存檔；無可用檔案 → 跳過預取並注入明確警告區塊。
- `query` 取自 prompt 摘要或主題，需截斷長度並以參數陣列傳遞（禁止字串拼接進 shell）。
- 失敗（非零 exit／逾時）→ 注入「預取失敗」區塊與錯誤摘要，**不中止**派工。
- 預取命令本身即為唯讀（`tw_adapter.py` 的 `--db` 唯讀、`agent-context workflow` 唯讀），不得啟用任何寫回選項。
- 真實契約測試：對真實 `tw_adapter.py`（`rag-harness/setup/rag-lib/teamwork/tw_adapter.py:266` 附近，未重驗）與 `agent_context.workflow_adapter.entry`（`entry.py:107,112`，未重驗）做 parser 層驗證，不得僅以寬鬆 mock 接受錯誤參數。

### C5. Isolation 契約
- `external-cli`：`pi -p --no-session --tools read,grep,find,ls [--model X]`，通過 `wf_validate_readonly_cmd`。
- `host-subtask`：沿用既有 exit `5` 路徑，輸出提示需由 host 透過 `pi-subagents` 開獨立唯讀子任務（不得於同一實作對話自我審查）。
- `wf_validate_readonly_cmd` 的 pi 分支規則：必須同時有 `--no-session` 與 `--tools`；`--tools` 值為 `{read,grep,find,ls}` 的非空子集；出現 `bash`/`write`/`edit`、重複 `--tools`、`--tools=` 異形寫法繞過、續接旗標、未知旗標 → 拒絕。既有 claude/codex/agy 分支不得改變行為。

### C6. `agent-context-mcp-server` Adapter 與 Hooks 契約
- `agents.d/pi.sh` 必填：label、cli_bin、`mcp_config_relpath=.pi/agent/mcp.json`、`mcp_config_format=json`、`hooks_support=yes`、`source_kinds=`（空）。
- Hooks 抽成 per-agent dispatch（`claude` 行為零退化；`pi` 管理 `~/.pi/agent/extensions/agent-context-sync.ts`）。
- Extension 檔首行須有 `managed-by: agent-context` 標記；無標記的同名檔 → 拒絕覆寫。
- 唯讀邊界：`WORKFLOW_READONLY=1` 或 `--no-session` 環境時，extension 必跳過 `reconcile`。
- 觸發 `agent-context reconcile` 必須非阻塞背景啟動（detached、不等待、stdio 不繼承）。
- 事務性：per-agent hooks snapshot／rollback（取代僅處理 Claude settings 的 `install.sh:1909` 邏輯，未重驗）。

### C7. `rag-harness` 契約
- `~/.pi/agent/skills/rag-harness-router` 的 symlink 建立／DB 碰撞檢查／卸載；`read_mcp_db` 候選清單加入 `.pi/agent/mcp.json`（其格式為 `{"mcpServers": {...}}`）。
- 沿用現有「碰撞即拒絕、不覆蓋非本工具建立之連結」語意。

### C8. 共用規範
- Bash 3.2 相容：禁用 `declare -A`、`mapfile`、`${var,,}`、`&>>`、`[[ -v ]]`。
- 暫存目錄一律 `./.scratch/<任務名>/`，並確認已被 `.gitignore` 或 `.git/info/exclude` 涵蓋。
- 去識別化：測試 fixture 不含真實使用者名稱、金鑰、路徑；使用假 `HOME`。
- 唯讀護欄不得放寬；不新增任何寫入工具到 pi 的唯讀 argv。


## 目標里程碑

### M6: agent-context-mcp-server — Pi Extension Hooks 與事務性回滾（高風險：家目錄寫入／rollback）
- **目標**：為 `pi` 安裝/卸載 `~/.pi/agent/extensions/agent-context-sync.ts`，支援 `--with-hooks`、`--status`、rollback；Claude hooks 零退化。
- **前置依賴**：M5。
- **子任務**：
  1. 先寫行為規格：安裝、更新、卸載、使用者自有檔保護、唯讀跳過、非阻塞背景。
  2. 將 `installer-steps.sh`（L165-259，`agent = "claude"` 於 L227 已核對）與 `install.sh`（L505/546/583/677/1910）、`uninstall.sh`（L943-966）的 claude 硬編碼抽成 per-agent hooks dispatch（claude 分支內容不動）。
  3. 產出 extension 範本（含 `managed-by: agent-context` 標記）：事件觸發時以 detached、不等待方式啟動 `agent-context reconcile`；`WORKFLOW_READONLY=1` 或 `--no-session` 環境下直接跳過。
  4. per-agent hooks snapshot／rollback（R3-B1）：快照納入 pi extension 檔。
  5. `tests/test_installer_pi_hooks.py` 失敗注入案例：
     - (a) 新建 extension 後安裝失敗 → rollback 移除新建檔。
     - (b) 更新既有 managed extension 後失敗 → rollback 還原原內容。
     - (c) 使用者自有（無 `managed-by`）同名檔 → 拒絕覆寫，失敗後仍完整無損。
     - 另：`--with-hooks` 旗標、`--status` 顯示、卸載只刪 managed 檔、冪等重裝。
  6. Extension 離線執行驗證（R2-D1）：
     - 優先以本機 Node（偵測 `node`，及 TS 執行方式如 `--experimental-strip-types` 或預編譯 JS fixture）實際載入產出的 extension，餵入事件 fixture，搭配假 `agent-context` 腳本，斷言：(1) 背景啟動、(2) 非阻塞（事件 handler 回傳時間遠小於假 reconcile 的 sleep）、(3) 唯讀模式零啟動（假腳本未被呼叫）。
     - 若環境缺 Node/TS 執行器：測試以 `skip` 標示，並在驗收報告明確列出「背景啟動、非阻塞、唯讀跳過」三項為**未驗證**，不得僅寫「未在真實 Pi 載入」。
  7. Claude hooks 既有測試全數回歸。
- **允許修改檔案**：
  - `agent-context-mcp-server/lib/installer-steps.sh`
  - `agent-context-mcp-server/install.sh`
  - `agent-context-mcp-server/uninstall.sh`
  - `agent-context-mcp-server/agents.d/pi.sh`（僅 hooks 相關欄位）
  - `agent-context-mcp-server/scripts/apply_pi_hooks.py`（新增，對齊既有 `scripts/apply_claude_hooks.py` 慣例）
  - `agent-context-mcp-server/hooks/pi/**` 或 `templates/pi/**`（新增 extension 範本，路徑由 Builder 沿用既有範本目錄慣例）
  - `agent-context-mcp-server/tests/test_installer_pi_hooks.py`（新增）
  - `agent-context-mcp-server/tests/fixtures/pi/**`（新增）
  - `agent-context-mcp-server/tests/test_installer_registry.py`、`agent-context-mcp-server/tests/test_installer_pi_mcp.py`（僅同步 M5 遺留之 `hooks_support=no -> yes` 最小斷言）
  - 既有 hooks 相關測試（僅補 pi 回歸案例）
- **禁止修改檔案**：`src/**`（`reconcile` 本體）、`lib/installer-cli.sh`、其他三倉。
- **建議 Builder Tier**：`high`
- **自動化驗收指令**：
  - `/Users/eason/playground/project/agent-context-mcp-server/.venv/bin/pytest /Users/eason/playground/project/agent-context-mcp-server/tests/test_installer_pi_hooks.py -v`
  - `/Users/eason/playground/project/agent-context-mcp-server/.venv/bin/pytest /Users/eason/playground/project/agent-context-mcp-server/tests`
- **對應驗收標準**：AC-2


## 邊界條件與限制
- 所有 Bash 腳本須相容 macOS `/bin/bash` 3.2+ 與 Linux Bash；`workflow` 須通過 `shellcheck -S warning`、`tests/scan-quiet.sh` 與 `workflow-qa/check-agent-neutrality.sh`。
- 既有 `agy`、`claude`、`codex` 的安裝、卸載、`--link`/`--no-link` 冪等性與既有測試不得退化。
- 四個 repo 的修改均遵守 `git-branch-workflow`（各 repo 獨立分支與 worktree 隔離施工，合併前經獨立唯讀審查者把關與實測驗收）。
- `ai-agent-loop` 與各子倉的唯讀安全護欄、去識別化與 L0 確定性閘門不得放寬。


## 可驗證驗收標準
- [ ] AC-2: `agent-context-mcp-server` 新增 `agents.d/pi.sh`、`~/.pi/agent/mcp.json` 註冊與 `~/.pi/agent/extensions/` 生命週期掛鉤安裝／卸載（含 `--with-hooks`、`--status`、rollback 與既有註冊表測試更新），且全套測試通過（驗證方式：`/Users/eason/playground/project/agent-context-mcp-server/.venv/bin/pytest /Users/eason/playground/project/agent-context-mcp-server/tests`）

<<<切片結束>>>
