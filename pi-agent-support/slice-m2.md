# Milestone Slice: M2

- 來源里程碑：/Users/eason/playground/ai-agent-loop-records/pi-agent-support/milestones.md (350 行)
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

### M2: workflow — Dispatch 唯讀白名單、Isolation、MCP 判定與預取降級（高風險：護欄）
- **目標**：`wf-dispatch.sh` 支援 `pi` 的 `external-cli`／`host-subtask`，嚴格唯讀白名單，並實作 C3、C4。
- **前置依賴**：M1。
- **子任務**：
  1. 先寫行為規格：白名單通過／拒絕矩陣、isolation 兩模式、MCP 判定五段順序、預取四角色映射。
  2. 在 `wf_validate_readonly_cmd` 新增 pi 分支（C5）；負向案例至少含：缺 `--no-session`、缺 `--tools`、`--tools read,bash`、`--tools write`、`--tools=read,edit`、重複 `--tools`、`-c`/`--continue`/`--resume`/`--session`、空 tools 值、未知旗標。
  3. model 旗標組裝：`pi` 使用 `--model`；沿用既有「僅允許 `-m`/`--model`」規則並套用 C2 格式驗證。
  4. 實作 `wf_pi_mcp_available`（C3）；fixture 覆蓋：覆寫 0/1、`mcp.json` 不存在、**`mcp.json` 存在但 settings 明確停用且 `extensions/` adapter 檔仍在**、`mcp.json` 存在但未裝插件、`settings.json` 損毀（fail-closed）、`packages` 含 adapter（可用）。
  5. 實作預取（C4）：依角色映射組 argv；`auditor`/`reviewer` 絕不帶 `--text`；無報告檔 → 警告區塊；預取失敗 → 失敗區塊並繼續派工；注入區塊標示為「只讀上下文」並附既有 RAG/AC 唯讀指引。
  6. 離線「真實 parser 契約測試」：以真實 `tw_adapter.py` 與 `agent_context.workflow_adapter.entry` 的參數解析驗證預取 argv 合法，並驗證故意錯誤組合（auditor + `--text`）被真實 parser 拒絕。
  7. dry-run 與 mock `pi` 可執行檔驗證實際 argv（含 `--model` 值與 `roles.conf` 還原案例）。
  8. 回歸：確認 claude/codex/agy 的白名單行為與既有測試不變。
- **允許修改檔案**：
  - `workflow/lib/wf-dispatch.sh`
  - `workflow/lib/workflow-common.sh`（僅新增 `wf_pi_mcp_available` 與預取輔助函式）
  - `workflow/tests/test-pi-dispatch.sh`（新增）
  - `workflow/tests/test-pi-prefetch-contract.sh`（新增）
  - `workflow/tests/fixtures/pi/**`（新增）
  - `workflow/tests/test-rag-dispatch.sh`、`workflow/tests/test-ac-dispatch.sh`（僅補 pi 回歸案例）
- **禁止修改檔案**：`workflow/install.sh`、`workflow/uninstall.sh`、`workflow/agents.d/**`、`workflow/tests/run-all.sh`、另三倉（包含真實 `tw_adapter.py` 與 `entry.py`，僅可呼叫不可改）。
- **建議 Builder Tier**：`high`
- **自動化驗收指令**：
  - `/bin/bash /Users/eason/playground/workflow/tests/test-pi-dispatch.sh`
  - `/bin/bash /Users/eason/playground/workflow/tests/test-pi-prefetch-contract.sh`
  - `/bin/bash /Users/eason/playground/workflow/tests/test-rag-dispatch.sh`
  - `/bin/bash /Users/eason/playground/workflow/tests/test-ac-dispatch.sh`
  - `shellcheck -S warning /Users/eason/playground/workflow/lib/wf-dispatch.sh /Users/eason/playground/workflow/lib/workflow-common.sh`
- **對應驗收標準**：AC-1


## 邊界條件與限制
- 所有 Bash 腳本須相容 macOS `/bin/bash` 3.2+ 與 Linux Bash；`workflow` 須通過 `shellcheck -S warning`、`tests/scan-quiet.sh` 與 `workflow-qa/check-agent-neutrality.sh`。
- 既有 `agy`、`claude`、`codex` 的安裝、卸載、`--link`/`--no-link` 冪等性與既有測試不得退化。
- 四個 repo 的修改均遵守 `git-branch-workflow`（各 repo 獨立分支與 worktree 隔離施工，合併前經獨立唯讀審查者把關與實測驗收）。
- `ai-agent-loop` 與各子倉的唯讀安全護欄、去識別化與 L0 確定性閘門不得放寬。


## 可驗證驗收標準
- [ ] AC-1: `workflow` 新增 `agents.d/pi.sh`、`roles.conf` 的 `pi` 模型／tier 設定（含 `install.sh` 互動與非互動旗標）與 `wf-dispatch.sh` 嚴格唯讀白名單（支援 `external-cli` 與 `host-subtask` 及無 MCP 降級），且全套測試通過（驗證方式：`/bin/bash /Users/eason/playground/workflow/tests/run-all.sh`）

<<<切片結束>>>
