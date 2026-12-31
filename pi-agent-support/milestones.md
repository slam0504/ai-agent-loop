# Milestones: pi-agent-support

> 基準：已唯讀核對 `wf-dispatch.sh`（`wf_validate_readonly_cmd` L109、isolation L748-1001、exit 5 L1001）、`workflow/tests/run-all.sh` 明列清單（L73-95）、`agents.d/codex.sh` 介面、`installer-steps.sh` L227/238 的 `claude` 硬編碼、`rag-harness/setup/install.sh` L1106-1107/1219-1220/1376-1377/1456-1457 的 skills 路徑。其餘行號沿用 context-map，標為「未重驗」，施工前由 Builder 先 Grep 定位。未發現需退回補問的缺漏（Need-Clarification 不適用）。

## 規劃總覽

**一句話**：以 `workflow`（M1–M4）為核心，另三倉各自獨立里程碑，最後文件收尾，讓 `pi` 成為第四個一等 Agent，且 `agy`/`claude`/`codex` 零退化。

| 里程碑 | 倉庫 | 主題 | Tier | 對應 AC |
|---|---|---|---|---|
| M1 | workflow | `agents.d/pi.sh` + tier/family 解析（純函式） | default | AC-1 |
| M2 | workflow | `wf-dispatch.sh` 唯讀白名單 + isolation + MCP 判定 + 預取降級 | high | AC-1 |
| M3 | workflow | `install.sh`/`uninstall.sh`/`roles.conf` + 互動/非互動 + `--link` | default | AC-1 |
| M4 | workflow | neutrality、shellcheck、run-all 清單整合 | fast | AC-1 |
| M5 | agent-context-mcp-server | `agents.d/pi.sh` + `mcp.json` 註冊 + registry 測試更新 | default | AC-2 |
| M6 | agent-context-mcp-server | Extension hooks 安裝/卸載/status/rollback + 離線執行驗證 | high | AC-2 |
| M7 | rag-harness | `rag-harness-router` 連結/碰撞/卸載 + `mcp.json` 偵測 | default | AC-3 |
| M8 | ai-agent-loop | 四份文件 + 契約測試 | fast | AC-4 |

**架構決策**
- 沿用既有 Adapter 模式：新增 `agents.d/pi.sh`，核心 lib 只依賴 adapter 函式介面，不寫死 `pi`（Clean Architecture 單向依賴：lib → adapter 介面；adapter 為外層）。
- Domain 邊界（DDD）：
  - **Agent Adapter Context**：每個 agent 的 argv、skills 路徑、模型映射。
  - **Dispatch Guardrail Context**：唯讀白名單、isolation、降級策略；Use Case = 「以唯讀方式派工並取得輸出」。
  - **Installer Lifecycle Context**：安裝/卸載/回滾（事務性）。
  - 各 Context 的不變條件：唯讀期零寫回、不覆寫使用者自有檔、冪等。
- 高風險獨立切片：M6（hooks 寫入使用者家目錄、rollback、不可逆覆寫風險）與 M2（唯讀護欄，放寬即安全退化）各自獨立，不與一般功能混切；卸載（刪除檔案）的行為在 M3、M6、M7 各自測試且不混入功能里程碑的驗收。
- **BDD 先行**：每個里程碑第一個子任務是先寫 `.feature` 風格的行為規格註解/測試名稱（Bash 測試以 `# Scenario:` 標註，pytest 以 `@bdd-scenario` 標記對照），再寫實作。

**Git 流程**：四倉各自分支與 worktree；合併前由獨立唯讀審查者把關。M1→M2→M3→M4 同倉序列；M5→M6 同倉序列；M7、M8 可並行（見「平行工作軌」）。

**驗證策略總則**：全程離線，以 mock `pi` 可執行檔（置於 `./.scratch/` 或測試 fixture）、假 `HOME`、fixture 驗證；不裝真實 `pi`、不呼叫 LLM。無法在本機驗證的項目列於「風險控管」。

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

## 里程碑清單

### M1: workflow — `pi` Adapter 與模型/Tier 解析
- **目標**：新增 `agents.d/pi.sh` 與模型解析純函式，使 `pi` 能被 `wf_load_agent` 載入，並滿足 C1、C2。
- **前置依賴**：無。
- **子任務**：
  1. 先寫行為規格（`# Scenario:` 註解）：載入 pi、tier 解析優先序六層、非法 `--model` 拒絕、`custom` 家族缺值 fail-loud。
  2. 新增 `workflow/agents.d/pi.sh`（C1 全部函式）。
  3. 在 `workflow-common.sh` 補 `pi_family`／`pi_tier_*` 的讀取與解析（僅新增函式，不改既有 agent 路徑）。
  4. 新增 `tests/test-pi-adapter.sh`：逐項斷言 6 必填函式、`agent_pi_readonly_argv` 精確輸出、優先序 6 層各一案例、`roles.conf` 寫入後重新解析 argv 一致。
  5. 驗證既有 `agy`/`claude`/`codex` adapter 載入與輸出不變（跑既有 `test-adapter.sh`）。
- **允許修改檔案**：
  - `workflow/agents.d/pi.sh`（新增）
  - `workflow/lib/workflow-common.sh`（僅新增 pi 相關函式與 agent 清單註冊處）
  - `workflow/tests/test-pi-adapter.sh`（新增）
  - `workflow/tests/test-adapter.sh`（僅補 pi 案例）
- **禁止修改檔案**：`workflow/lib/wf-dispatch.sh`、`workflow/install.sh`、`workflow/uninstall.sh`、`workflow/tests/run-all.sh`、`agents.d/{agy,claude,codex}.sh`、其他三倉。
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  - `/bin/bash /Users/eason/playground/workflow/tests/test-pi-adapter.sh`
  - `/bin/bash /Users/eason/playground/workflow/tests/test-adapter.sh`
  - `shellcheck -S warning /Users/eason/playground/workflow/agents.d/pi.sh`
- **對應驗收標準**：AC-1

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

### M4: workflow — 中立性、shellcheck 與 run-all 整合
- **目標**：把新測試納入 `run-all.sh` 明列清單，確保 neutrality、shellcheck、scan-quiet 全綠；整合驗證 M1–M3。
- **前置依賴**：M1、M2、M3。
- **子任務**：
  1. `run-all.sh` suites 陣列新增 `tests/test-pi-adapter.sh`、`tests/test-pi-dispatch.sh`、`tests/test-pi-prefetch-contract.sh`、`tests/test-pi-installer.sh`（確認為明列清單，非 glob）。
  2. 檢視 `neutrality-targets.conf`：模型字串僅限 `agents.d/pi.sh` 與白名單文件；必要時僅調整白名單，並在 `workflow-qa/tests/test-agent-neutrality.sh` 補一則「pi 模型字串於中立檔出現會被抓到」的負向案例。
  3. 對所有新增/修改腳本跑 shellcheck 與 Bash 3.2 檢查。
  4. 全套 `run-all.sh` 與 `scan-quiet.sh`。
- **允許修改檔案**：
  - `workflow/tests/run-all.sh`
  - `workflow/workflow-qa/neutrality-targets.conf`（若需要）
  - `workflow/workflow-qa/tests/test-agent-neutrality.sh`
  - 前述里程碑中發現的 shellcheck/中立性違規之最小修補（限 M1–M3 已列檔案）
- **禁止修改檔案**：另三倉；`agents.d/{agy,claude,codex}.sh`。
- **建議 Builder Tier**：`fast`
- **自動化驗收指令**：
  - `/bin/bash /Users/eason/playground/workflow/tests/run-all.sh`
  - `/bin/bash /Users/eason/playground/workflow/tests/scan-quiet.sh`
  - `/bin/bash /Users/eason/playground/workflow/workflow-qa/check-agent-neutrality.sh`
- **對應驗收標準**：AC-1

### M5: agent-context-mcp-server — `pi` Adapter 與 MCP 註冊
- **目標**：新增 `agents.d/pi.sh`，`~/.pi/agent/mcp.json` 註冊/探測/移除，更新 registry 測試。**本里程碑不含 hooks。**
- **前置依賴**：無（與 workflow 倉並行）。
- **子任務**：
  1. 先寫行為規格：載入 pi adapter、註冊保留使用者既有 server、探測、移除。
  2. 新增 `agents.d/pi.sh`（C6，`hooks_support` 在此里程碑可先為 `yes` 但 hooks 實作在 M6；若 `ac_load_agent` 要求 hooks 實作存在，則 M5 暫以 `no` 並於 M6 改為 `yes`，Builder 以載入驗證決定並記錄）。
  3. `installer-cli.sh`（約 L510-600，未重驗）MCP 偵測硬編碼改為由 adapter 清單驅動或補 pi。
  4. 更新 `tests/test_installer_registry.py:71`：`LIST:agy,claude,codex,` → 含 `pi` 的新排序字串（排序規則依 `ac_list_agents` 實際輸出，Builder 先 Grep 確認）。
  5. 新增 `tests/test_installer_pi_mcp.py`：假 HOME 下註冊、冪等、保留使用者條目、移除只刪本工具條目、`--status` 顯示。
  6. 回歸既有 agy/claude/codex MCP 測試。
- **允許修改檔案**：
  - `agent-context-mcp-server/agents.d/pi.sh`（新增）
  - `agent-context-mcp-server/lib/installer-lib.sh`（僅必要之 adapter 驗證相容）
  - `agent-context-mcp-server/lib/installer-cli.sh`（MCP 偵測區段）
  - `agent-context-mcp-server/tests/test_installer_registry.py`
  - `agent-context-mcp-server/tests/test_installer_pi_mcp.py`（新增）
- **禁止修改檔案**：`install.sh`、`uninstall.sh`、`lib/installer-steps.sh`（hooks 屬 M6）、`src/**`、其他三倉。
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  - `/Users/eason/playground/project/agent-context-mcp-server/.venv/bin/pytest /Users/eason/playground/project/agent-context-mcp-server/tests/test_installer_registry.py /Users/eason/playground/project/agent-context-mcp-server/tests/test_installer_pi_mcp.py`
  - `/Users/eason/playground/project/agent-context-mcp-server/.venv/bin/pytest /Users/eason/playground/project/agent-context-mcp-server/tests -k "installer"`
- **對應驗收標準**：AC-2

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

### M7: rag-harness — `rag-harness-router` 連結、碰撞檢查、卸載與 mcp.json 偵測
- **目標**：`setup/install.sh` 支援 `~/.pi/agent/skills/rag-harness-router`，並偵測 `.pi/agent/mcp.json`。
- **前置依賴**：無（可與 M1–M6 並行）。
- **子任務**：
  1. 先寫行為規格：建立、冪等、DB 碰撞拒絕、卸載只移除本工具連結、`read_mcp_db` 讀取 pi 的 `mcpServers`。
  2. 於 `install.sh` 四處（L1106-1107、L1219-1220、L1376-1377、L1456-1457，已核對）加入 `pi_dest` / `pi_parent`；另 L112-194、L744-775 的 DB 碰撞與候選清單（未重驗）補 pi。
  3. 新增/擴充 `setup/rag-lib/tests/` 內 pi 測試，納入 `run_rag_all.sh`（先確認其為明列或 glob 並依實況處理）。
  4. 回歸既有 claude/codex 測試。
- **允許修改檔案**：
  - `rag-harness/setup/install.sh`
  - `rag-harness/setup/rag-lib/tests/test_pi_router.sh`（新增，名稱可依既有命名調整）
  - `rag-harness/setup/rag-lib/tests/run_rag_all.sh`（僅註冊新測試）
- **禁止修改檔案**：`rag-harness/setup/rag-lib/teamwork/tw_adapter.py` 及其他 `rag-lib` 核心、其他三倉。
- **建議 Builder Tier**：`default`
- **自動化驗收指令**：
  - `bash /Users/eason/playground/rag-harness/setup/rag-lib/tests/test_pi_router.sh`
  - `bash /Users/eason/playground/rag-harness/setup/rag-lib/tests/run_rag_all.sh`
- **對應驗收標準**：AC-3

### M8: ai-agent-loop — 文件與契約測試
- **目標**：四份文件同步記載 `pi` 適配；契約/控制面測試全綠。
- **前置依賴**：M1–M7 的對外行為定案（旗標名稱、降級語意、hooks 路徑）。
- **子任務**：
  1. 先檢視 `tests/test_docs_architecture_contract.sh`、`test_docs_install_flow.sh` 的斷言方式，決定新增斷言或擴充既有清單。
  2. `README.md`：多 Agent 支援清單加入 `pi`。
  3. `docs/installation.md`：`pi` 安裝流程、模型家族/tier、`WORKFLOW_PI_*`、`pi-subagents`、`~/.pi/agent/mcp.json`、Extension Hooks 與 `--with-hooks`。
  4. `docs/architecture.md`：isolation 兩模式、MCP 判定與預取降級、唯讀邊界。
  5. `docs/troubleshooting.md`：MCP 插件未裝/停用、降級症狀、extension 未觸發、使用者自有檔拒絕覆寫。
  6. 契約測試新增對應斷言（關鍵字與章節存在），文件需如實標示「未在真實 Pi 驗證」之項目（如 M6 Node 不可用時的未驗證三項）。
  7. 確認 `loop-ctl.sh` 無硬編碼 agent 清單，`test_loop_ctl.sh` 不需改或僅補案例。
- **允許修改檔案**：
  - `ai-agent-loop/README.md`
  - `ai-agent-loop/docs/installation.md`、`architecture.md`、`troubleshooting.md`
  - `ai-agent-loop/tests/test_docs_architecture_contract.sh`、`test_docs_install_flow.sh`
  - `ai-agent-loop/tests/test_loop_ctl.sh`（僅必要時補案例）
- **禁止修改檔案**：`ai-agent-loop/scripts/**`（唯讀總控與護欄）、其他三倉。
- **建議 Builder Tier**：`fast`
- **自動化驗收指令**：
  - `bash /Users/eason/playground/ai-agent-loop/tests/test_docs_architecture_contract.sh && bash /Users/eason/playground/ai-agent-loop/tests/test_docs_install_flow.sh && bash /Users/eason/playground/ai-agent-loop/tests/test_loop_ctl.sh`
- **對應驗收標準**：AC-4

## 平行工作軌與風險控管

### 平行工作軌
| 軌 | 倉庫 | 序列 | 可與誰並行 |
|---|---|---|---|
| A | workflow | M1 → M2 → M3 → M4 | B、C、D 並行 |
| B | agent-context-mcp-server | M5 → M6 | A、C 並行 |
| C | rag-harness | M7 | A、B 並行 |
| D | ai-agent-loop | M8 | 待 A、B、C 的對外行為定案後 |

- 檔案邊界在各倉內互不重疊；同倉的 `workflow-common.sh` 由 M1→M2→M3 序列修改，各里程碑僅限新增各自區段，避免合併衝突。
- 跨倉整合點僅三個：C3/C4 的 CLI 介面（M2 依賴 `tw_adapter.py` 與 `agent_context.workflow_adapter.entry` 的現有參數）、`mcp.json` 格式（M3/M5/M7 共用 `{"mcpServers": {...}}`）、extension 路徑（M6 與 M8 文件）。這三處於 M1 完成時以契約文件鎖定。
- 合併順序建議：M7、M5 → M6 → M1 → M2 → M3 → M4 → M8；每次合併前由獨立唯讀審查者審查並實跑該倉驗收指令。

### 風險與對策
| # | 風險 | 對策 | 驗證 |
|---|---|---|---|
| R-1 | 唯讀白名單被異形旗標繞過（`--tools=…`、重複 `--tools`、大小寫） | M2 負向矩陣 + 白名單改為「全比對允許集合」而非黑名單 | `test-pi-dispatch.sh` |
| R-2 | 預取使用錯誤角色參數（auditor 誤帶 `--text`） | C4 映射表 + 真實 parser 契約測試 | `test-pi-prefetch-contract.sh` |
| R-3 | MCP 停用訊號被「檔案存在」覆蓋 | C3 判定順序；fixture 保留 adapter 檔、僅切換 settings | M2 fixture |
| R-4 | hooks 失敗留下半成品或覆寫使用者檔 | `managed-by` 標記、snapshot/rollback、失敗注入三案例 | `test_installer_pi_hooks.py` |
| R-5 | Claude hooks 重構退化 | claude 分支內容不動，僅抽 dispatch；全套 pytest 回歸 | AC-2 全套 |
| R-6 | 唯讀期 extension 寫回 | 環境判斷跳過；Node 實測 | M6 子任務 6 |
| R-7 | neutrality 掃描誤報／模型字串外洩到中立檔 | 模型字串限 `agents.d/pi.sh`；M4 負向案例 | `check-agent-neutrality.sh` |
| R-8 | Bash 3.2 不相容 | 禁用清單（C8）+ `scan-quiet.sh` | `run-all.sh` |
| R-9 | `custom` 家族無預設導致靜默錯誤 | fail-loud，要求明確 tier | M1 測試 |
| R-10 | 預取 query 注入 shell | 一律 argv 陣列傳遞、長度截斷 | M2 測試（含特殊字元 query） |

### 無法在本機完整驗證的項目（交付時須逐項回報為「未驗證」）
- 真實 `pi` CLI 對 `--tools`、`--no-session`、`--model` 旗標的實際接受度（無真實 `pi`；僅以 mock 驗 argv）。
- 真實 Pi 對 `~/.pi/agent/extensions/*.ts` 的載入與事件名稱；M6 僅以 Node harness 模擬，若 Node/TS 執行器不可用則三項行為列為未驗證。
- `pi-subagents` 開啟獨立子任務的實際行為（僅驗 exit `5` 與提示文案）。
- Pi 的 `settings.json` 實際 schema（C3 的「停用」判定依 context-map 假設；Builder 以 fixture 固定，並於文件標註為待真實環境確認的假設）。

### 待驗證假設
1. Pi 的 `settings.json` 以 `packages` 欄位與某種停用旗標表達 MCP adapter 狀態；若實際 schema 不同，C3 第 3、4 步需調整，但 fail-closed 預設不變。
2. `pi` 的 `--tools` 接受逗號分隔清單且 `-p` 為非互動旗標。
3. `run_rag_all.sh` 是明列或 glob 清單（M7 施工前先確認）。

### 需使用者決策
- 無阻塞項。`install.sh` 的 pi 專屬旗標名稱（`--pi-family`、`--pi-tier-*`）為建議命名，Builder 若發現與既有旗標風格不一致，沿用既有風格並於 M3 測試固定。
