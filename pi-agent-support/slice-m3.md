# Milestone Slice: M3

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

### M3: workflow — Installer／Uninstaller、`roles.conf` 與互動/非互動、`--link`
- **目標**：`install.sh`／`uninstall.sh` 支援 `pi`：`--agents` 解析、互動選擇、模型家族/tier 旗標、skills symlink、MCP 寫入、`roles.conf` 持久化、`--status`；既有 agent 零退化。
- **前置依賴**：M1（M2 完成後再合併前整合驗證）。
- **子任務**：
  1. 先寫行為規格：互動輸入、非互動旗標、冪等、卸載乾淨。
  2. `install.sh`：`--agents` 接受 `pi`；新增 `--pi-family`、`--pi-tier-high|fast|lite`（旗標命名由 Builder 沿用既有 `--*-tier` 風格，命名定案後於測試固定）；`WORKFLOW_PI_*` 環境變數讀取。
  3. `workflow-common.sh` 的 3/2/1-Agent 預設分工、MCP 探測清單（原硬編碼處，未重驗 L1069-1074）納入 pi。
  4. 寫入 `~/.pi/agent/mcp.json`（`{"mcpServers": {...}}`），保留使用者既有 server 條目、不覆蓋。
  5. `roles.conf` 同時寫入 `pi_family` 與 `pi_tier_*`；重新安裝冪等。
  6. `uninstall.sh` 只移除本工具建立的 symlink／條目。
  7. `tests/test-pi-installer.sh` 明列案例：
     - 互動：輸入選擇 `pi` + 模型家族 + tier（以 stdin 餵入）。
     - 非互動：旗標與環境變數各一組；優先序衝突案例。
     - `--link` / `--no-link` 冪等（重跑兩次結果相同）。
     - `--status` 顯示 pi。
     - `--project-dir --copy` 行為。
     - 安裝後以 `roles.conf` 重啟 dispatch dry-run，argv 與安裝時一致。
     - 卸載後家目錄無殘留；使用者自有檔未被刪。
  8. 既有安裝/卸載測試回歸。
- **允許修改檔案**：
  - `workflow/install.sh`、`workflow/uninstall.sh`
  - `workflow/lib/workflow-common.sh`（僅 agent 清單、預設分工、MCP 探測清單、`roles.conf` 讀寫相關區段）
  - `workflow/tests/test-pi-installer.sh`（新增）
  - `workflow/tests/test-installer.sh`、`workflow/tests/test-uninstall.sh`、`workflow/tests/test-rag-installer.sh`、`workflow/tests/test-ac-installer.sh`（僅補 pi 案例）
- **禁止修改檔案**：`workflow/lib/wf-dispatch.sh`、`workflow/agents.d/**`、`workflow/tests/run-all.sh`、另三倉。
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  - `/bin/bash /Users/eason/playground/workflow/tests/test-pi-installer.sh`
  - `/bin/bash /Users/eason/playground/workflow/tests/test-installer.sh`
  - `/bin/bash /Users/eason/playground/workflow/tests/test-uninstall.sh`
  - `/bin/bash /Users/eason/playground/workflow/tests/test-rag-installer.sh`
  - `/bin/bash /Users/eason/playground/workflow/tests/test-ac-installer.sh`
- **對應驗收標準**：AC-1


## 邊界條件與限制
- 所有 Bash 腳本須相容 macOS `/bin/bash` 3.2+ 與 Linux Bash；`workflow` 須通過 `shellcheck -S warning`、`tests/scan-quiet.sh` 與 `workflow-qa/check-agent-neutrality.sh`。
- 既有 `agy`、`claude`、`codex` 的安裝、卸載、`--link`/`--no-link` 冪等性與既有測試不得退化。
- 四個 repo 的修改均遵守 `git-branch-workflow`（各 repo 獨立分支與 worktree 隔離施工，合併前經獨立唯讀審查者把關與實測驗收）。
- `ai-agent-loop` 與各子倉的唯讀安全護欄、去識別化與 L0 確定性閘門不得放寬。


## 可驗證驗收標準
- [ ] AC-1: `workflow` 新增 `agents.d/pi.sh`、`roles.conf` 的 `pi` 模型／tier 設定（含 `install.sh` 互動與非互動旗標）與 `wf-dispatch.sh` 嚴格唯讀白名單（支援 `external-cli` 與 `host-subtask` 及無 MCP 降級），且全套測試通過（驗證方式：`/bin/bash /Users/eason/playground/workflow/tests/run-all.sh`）

<<<切片結束>>>
