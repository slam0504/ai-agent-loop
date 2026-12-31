# 架構與循環體系詳解

這套體系的核心設計是**「類人腦五專案認知分工 × 互補雙層知識 × 統一唯讀調度 × 紅線分層與睡眠蒸餾閉環」**：五個 repo 各自維持嚴格邊界，不重複造輪子，也不讓單一工具承擔過多寫入權限。

---

## 1. 五專案認知分工、實況狀態與嚴格邊界

| 層級／專案 | 人腦認知分工對照 | 負責範圍 | 主要唯讀／執行介面 | 不負責範圍／安全邊界 |
|---|---|---|---|---|
| **[`workflow`](https://github.com/slam0504/workflow)** | 邏輯與執行控制／規則護欄 | 多 Agent 協作（`teamwork-workflow`）、Worktree 分支管理與審查（`git-branch-workflow`）、BDD 規格驗收（`bdd-acceptance`）、本機角色設定（`roles.conf`）與唯讀調度器（`lib/wf-dispatch.sh`） | `invoke-swarm.sh`、`invoke-planner.sh`、`invoke-auditor.sh`、`invoke-reviewer.sh` | 不實作索引或檢索引擎；只負責唯讀上下文注入、隔離執行與 L0 確定性閘門 |
| **[`agent-context-mcp-server`](https://github.com/slam0504/agent-context-mcp-server)** | 表層工作與情節記憶／海馬迴（內圈） | 本機個人／跨專案記憶（`approved_memory`、`review_memory`、Claude auto-memory、Codex rollout／raw memories）、Superpowers Plans／Specs 與 `.remember/` 工作日誌 | MCP：`search_context`、`get_context`；CLI：`agent-context workflow <role>` | 不負責團隊共享裁示簽核與出處雜湊驗證；`agent-context workflow sentinel` 固定回傳 exit `64`（禁止經工作流寫回） |
| **[`rag-harness`](https://github.com/slam0504/rag-harness)** | 深層語意長期記憶／大腦皮質（外圈） | 團隊／專案共享知識庫、正式裁示（`approved`）、整檔 SHA-256 來源出處核對、草稿暫存與回寫護欄（`W001`–`W008`） | MCP：`rag_query`、`rag_verify`；CLI：`setup/rag-lib/teamwork/tw_adapter.py <role>` | 不負責個人跨專案記憶與 `.remember/` 動態日誌；`sentinel` 僅於隔離暫存區檢查草稿，絕不直接寫入正式知識庫 |
| **[`kev-harness`](https://github.com/slam0504/kev-harness)** | 快思考直覺反射／System 1（L1 旁路） | 本地輕量推論評測（`kev`／`laya`）、L1 節點（`WF-01/03/08/12/15`）直覺旁路、`Choice` → `Noul` → `Score` 評估、`ECE <= 0.05` 校準與 `sandbox-exec` + `lsof` 零外聯沙盒 | `scripts/run_all.sh --public`、`assert_l1()`、`KevhRedlineGuard` | 嚴禁承接 L0 確定性閘門；僅於 `shadow_only: true` 觀測，低信心自動棄權退回 L2，可由 `KEVH_L1_ENABLED=0` 秒級回滾 |
| **[`mcts-dual-system`](https://github.com/slam0504/mcts-dual-system)** | 多步沙盤推演與睡眠蒸餾／前額葉 System 2 × System 1（L2 外層） | 承接 L2 複雜規劃（如 `WF-09`）的多步 MCTS 推演，收集 `.private/` 軌跡後執行 `Expert Iteration`／`DPO` 訓練並輸出 `LoRA` 權重回流 System 1 | `python -m mcts_engine {run\|export\|calibrate}`（支援 `MCTS_SYSTEM2_API_KEY`） | 不取代 L0 確定性閘門；只作為外層推演與離線睡眠蒸餾引擎，內層 System 1 子呼叫受 `assert_l1()`／`KevhRedlineGuard` 管制 |

### As-Is vs To-Be 實況狀態表

| 專案 | 實況階段 | 目前狀態說明 | 回滾／邊界機制 |
|---|---|---|---|
| `workflow` | **As-Is（已上線）** | 核心編排、Worktree 隔離、`wf-dispatch.sh` 與 L0 閘門正式運行 | L0 確定性閘門永不下放 |
| `agent-context-mcp-server` | **As-Is（已上線）** | 本機跨專案記憶 FTS5 索引、MCP 與唯讀 `workflow` CLI 正式運行 | SQLite `mode=ro`、`query_only=ON`，`sentinel` exit `64` |
| `rag-harness` | **As-Is（已上線）** | 團隊共享知識庫、SHA-256 核對與 `W001`–`W008` 守門正式運行 | `rag_draft.py stage` 隔離暫存，需人工審核 `approved` |
| `kev-harness` | **To-Be（整合中／Shadow）** | 採 `shadow_only: true` 旁路觀測 L1 節點並驗證 `ECE <= 0.05` | `KEVH_L1_ENABLED=0` 秒級回滾；`.private/` fail-closed |
| `mcts-dual-system` | **To-Be（整合中／Shadow）** | 承接 L2 複雜規劃（如 `WF-09`）並建立睡眠蒸餾至 `LoRA` 閉環 | 僅內層 System 1 子呼叫受 `assert_l1()` 管制；L0 永不下放 |

### 五專案人腦架構與資料流圖

```mermaid
flowchart TB
    SB["State Builder (唯讀快照：先 RAG，後 AC，禁止寫回)"]
    RAG["rag-harness (大腦皮質：深層語意長期記憶 / As-Is)"]
    AC["agent-context-mcp-server (海馬迴：表層工作與情節記憶 / As-Is)"]
    WF["workflow (邏輯與執行控制 / 規則護欄 / As-Is)"]
    L0["L0 確定性閘門 (永不下放 MCTS 或 System 1)"]
    L1["kev-harness System 1 (快思考直覺 / L1 Shadow)"]
    L2["mcts-dual-system 前額葉 System 2 (L2 外層 MCTS：如 WF-09)"]
    PRIV[".private/ 軌跡 (KEV_HARNESS_PRIVATE_DIR fail-closed)"]

    RAG -->|"1. 先讀深層規範"| SB
    AC -->|"2. 後讀表層記憶"| SB
    SB -->|"唯讀注入"| WF
    WF -->|"紅線硬閘門"| L0
    WF -->|"L1 節點 (WF-01/03/08/12/15) / assert_l1()"| L1
    WF -->|"L2 複雜規劃 (WF-09)"| L2
    L2 -->|"內層 System 1 子呼叫 (KevhRedlineGuard)"| L1
    L1 -.->|"Choice -> Noul -> Score (shadow_only: true)"| PRIV
    L2 -.->|"推演軌跡留存"| PRIV
```

### 五維度認知架構與 Wave 1 / Wave 2 分期實作

依各模組落地階段，整個循環明確區分為 **Wave 1（M1–M10：`workflow`、`rag-harness`、`agent-context-mcp-server` 與 `scripts/loop-ctl.sh` 立即可落地）** 與 **Wave 2（M11–M14：`mcts-dual-system` 與 `kev-harness` 離線學習與切分閉環）**：

| 認知維度 | 人腦對應 | 負責模組／實際入口 | 分期狀態與關鍵邊界 |
|---|---|---|---|
| **感受（Sensation / Salience / Pain）** | 突顯與痛覺警訊（規則護欄） | `workflow`：`l0-triage.py`、`l0-circuit-breaker.py` | **Wave 1 已上線**。`l0-triage.py` 依風險動態分流（`low -> fast`、`medium -> standard`、`high -> mcts`），高風險降級容忍上限 `triage_high_risk_downgrade_max == 0`（非法 `--force-route` 降級回傳 exit `2`）；`l0-circuit-breaker.py` 連續失敗 `3` 次即回傳 exit `1`、將 trace 寫至 `.scratch/`，且只建議 `abort_replan` 或 `escalate_mcts`（`executed_abort: false`，不自動中止）。 |
| **學習（Learning）** | 前額葉推演 × 睡眠蒸餾 | `mcts-dual-system`（`--save-shadow-observations`、`export_kevh.py`）× `kev-harness`（`bridge_import.py`） | **Wave 2 離線管線已落地；線上 L1 仍鎖定**。`python -m mcts_engine run --save-shadow-observations` 經 `overlay.require_private_dir(..., strict=True)` 將有效 `Choice` 觀測寫入 `.private/`；`export_kevh.py` 產出 `distill-bridge/1` bundle 並由 `bridge_import.py` 執行四軸零洩漏切分（`train.jsonl`／`eval.jsonl`）。**注意：僅離線管線落地，線上 L1 流量仍受 `shadow_only: true` 與 `ECE <= 0.05` 門檻鎖定，未開放正式流量。** |
| **經驗（Experience）** | 大腦皮質（團隊長期規範） | `rag-harness`：`rag_queue.py`；`workflow`：`pre-audit-pending.sh` | **Wave 1 已上線**。Approval Queue 提供 `rag_queue.py list\|show\|approve --confirm\|reject\|repair-index`；核准後進入 `promoted_index_pending`，須以 SQLite manifest 或 `--corpora-config` 執行原子多語料重建後才轉為 `promoted`（既有 `writeback.py` 與 `rag_draft.py` 契約不變）。`pre-audit-pending.sh` 以非阻擋四態（`N \| 0 \| unavailable \| unknown (<reason>)`）浮出待審數量。 |
| **反射（Reflex）** | 快思考直覺反射（System 1） | `kev-harness`：`assert_l1()`、`KevhRedlineGuard` | **To-Be / Shadow**。L1 僅限 `WF-01/03/08/12/15`；`KevhRedlineGuard` 預設 `allow_unavailable=True` 以保留獨立執行相容性，跨倉整合與蒸餾匯出測試必須傳入 `--require-kevh` 強制驗證。 |
| **記憶（Memory）** | 海馬迴（個人工作與情節記憶） | `agent-context-mcp-server`：`python -m agent_context.memory_lifecycle.cli` | **Wave 1 已上線**。提供唯讀過期（`TTL`）／衝突偵測與 `W001`–`W008` 草稿候選萃取（`--memory-dir`／`--memory-fixture`）；唯讀期零寫回、`auto_hint.mode: "off"` 鎖定，且嚴禁觸碰 `FORBIDDEN_WORKFLOW_MODULES`。 |

### 為什麼必須把知識分成「外圈 RAG」與「內圈本機記憶」？

1. **所有權與生命週期不同**：
   - `rag-harness` 存放**可進入版本控制、需人工核准生效**的團隊規範與決策（例如架構決議、介面約束、禁區清單），每一條都能做 SHA-256 出處雜湊驗證。
   - `agent-context-mcp-server` 存放**個人跨專案經驗、計畫草稿、近期除錯日誌**，索引隨時可丟棄重建（`rebuild`），且預設不把本機絕對路徑外洩到輸出（fail-closed 遮罩、移除 `canonical_path`）。
2. **執行環境完全隔離**：
   - `rag-harness` 零第三方相依，使用系統 Python 3.9+ 標準函式庫。
   - `agent-context-mcp-server` 使用獨立 Python 3.13+ 虛擬環境（`.venv`），透過 `ac_python` 單獨指定，兩邊依賴互不污染。

---

## 2. 調度器如何串接兩層知識（`wf-dispatch.sh`）

當 `workflow` 透過 `invoke-swarm.sh`、`invoke-planner.sh`、`invoke-auditor.sh` 或 `invoke-reviewer.sh` 啟動唯讀角色時，所有請求統一經過 `workflow/lib/wf-dispatch.sh`：

```mermaid
sequenceDiagram
    participant Host as Host Agent (主控)
    participant Disp as wf-dispatch.sh (唯讀調度器)
    participant RAG as rag-harness (tw_adapter / MCP)
    participant AC as agent-context (workflow CLI / MCP)
    participant Iso as 獨立唯讀角色 (Planner / Auditor / Reviewer)

    Host->>Disp: 傳入 role + prompt + roles.conf / 環境變數
    Disp->>Disp: 1. 防自我審查檢查 (禁 --resume / 可寫旗標)
    Disp->>Disp: 2. 參數安全檢核 (禁 rebuild/reconcile/index/worker)
    Disp->>Iso: 3. 依固定順序注入指引：先 RAG，後 AC
    Iso->>RAG: 唯讀查詢 rag_query / rag_verify / tw_adapter
    Iso->>AC: 唯讀查詢 search_context / get_context / workflow CLI
    Iso-->>Host: 回傳結構化規劃或審計報告 (不改寫任何檔案)
```

### 關鍵串接規則

1. **設定優先序**：
   - RAG 根目錄：`--rag-harness-root` > `WORKFLOW_RAG_HARNESS_ROOT` > `roles.conf` 的 `rag_harness_root`
   - RAG 資料庫：`--rag-db` > `WORKFLOW_RAG_DB` > `roles.conf` 的 `rag_db_path`
   - 本機記憶層：`WORKFLOW_AC_*` 環境變數 > `roles.conf` 的 `ac_*` 鍵
2. **固定注入順序**：同時啟用兩層時，調度器固定**先注入** `Read-Only RAG Context Guidance:`，**再注入** `Read-Only Local Memory Context Guidance:`（`reviewer` 角色在兩邊皆對應為 `auditor` 唯讀模式）。
3. **唯讀安全護欄**：
   - 嚴禁任何續接旗標（`--resume`、`--continue`、`-c`、`--session`）或可寫旗標，違規立刻回傳 **exit `4`**。
   - 拒絕任何含 `rebuild`、`reconcile`、`index`、`worker`、`--trust-process-cwd-for`、單引號或 `..` 路徑穿越的設定值。
   - `agent-context workflow` 在 CLI 入口前置分流，嚴格禁止匯入寫入與同步模組（`store.sync`、`store.writer`、`pipeline`、`adapters`、`runtime.coordinator`、`inventory`、`hooks`、`mcp`），僅以 SQLite `mode=ro`、`query_only=ON` 開啟快照。
4. **冷啟動 MCP 隔離**：當 RAG 與本機記憶皆未啟用（且未設 `WORKFLOW_DISABLE_MCP_ISOLATION=1`）時，調度器會自動為 `claude` 加上 `--strict-mcp-config`、為 `codex` 加上 `--ignore-user-config`（`codex` 亦固定帶 `--ephemeral`），避免外部未受控設定干擾唯讀審查。
5. **1-Agent 防自我審查**：即使只安裝單一 Agent，也絕不在同一對話內自我規劃／自我審查；具備無頭唯讀 CLI 的 Agent（`claude`、`codex`、`pi` `external-cli`）另起乾淨唯讀行程，採 `host-subtask` 的 Agent（如 `agy` 或選擇 `host-subtask` 模式的 `pi`）則回傳 **exit `5`** 並保留完整 prompt 檔，由 Host 另開獨立唯讀子任務執行。

### Pi（`pi`）雙隔離模式、MCP 判定與降級預取契約

1. **雙隔離模式與唯讀邊界**：
   - **`external-cli`**：調度器以 `pi -p --no-session --tools read,grep,find,ls [--model <provider>/<model>]` 啟動獨立唯讀行程，並受 `wf_validate_readonly_cmd` 嚴格白名單保護——必須同時帶有 `--no-session` 與 `--tools`（值限 `{read,grep,find,ls}` 非空子集），嚴禁 `bash`、`write`、`edit`、重複 `--tools`、`--tools=` 異形寫法、未知旗標及 `-c`/`--continue`/`-r`/`--resume`/`--session` 等續接旗標。
   - **`host-subtask`**：回傳 **exit `5`** 並保留 prompt 檔，提示宿主搭配 `pi-subagents` 開啟獨立唯讀子任務（嚴禁於同一實作對話自我審查）。
2. **`wf_pi_mcp_available` 五段判定（先符合者先決，輸出 `0|1`）**：
   1. 環境變數 `WORKFLOW_PI_MCP_AVAILABLE=0|1` 覆寫。
   2. `~/.pi/agent/mcp.json`（`.pi/agent/mcp.json`，JSON `{"mcpServers": {...}}`）不存在 → `0`。
   3. `~/.pi/agent/settings.json` 明確停用 MCP adapter → `0`（停用訊號優先於檔案存在，即使 `extensions/` 中檔案仍在亦判 `0`）。
   4. `settings.json` 的 `packages` 或 `extensions/` 含 MCP adapter → `1`。
   5. 其餘（未知／解析失敗）→ `0`（fail-closed 走降級預取）。
3. **無 MCP 降級預取契約**：
   - 因唯讀 Pi 無 `bash` 工具，當 `wf_pi_mcp_available` 判為 `0` 時，由 `wf-dispatch.sh` 於呼叫 `pi` 前預先執行唯讀的 `tw_adapter.py` 與 `agent-context workflow` 檢索，並將結果以只讀上下文區塊注入 prompt（以參數陣列傳遞，禁止字串拼接進 shell）。
   - 角色參數對齊：`explorer`、`planner` 與 `swarm`（映射 `explorer`）傳 `--text <query>`；`auditor` 與 `reviewer`（映射 `auditor`）僅傳 `--report <file>`（絕不傳 `--text`；若無可用 `--report` 檔則跳過預取並注入明確警告區塊）。
   - 預取失敗（非零 exit／逾時）時改注入「預取失敗」區塊與錯誤摘要，不中止派工，且預取命令本身絕不啟用任何寫回選項。
4. **未驗證限制揭露**：
   - 本機僅以 mock CLI、fixture 與 Node v26 完成離線驗證；真實 Pi CLI 旗標、`settings.json` schema、真實 Pi 載入器與 `pi-subagents` 實機整合相容性**尚未於真實 Pi 環境驗證**。

---

## 3. 五角色在兩層知識中的職責對照

`rag-harness` 的 `tw_adapter.py` 與 `agent-context-mcp-server` 的 `agent-context workflow` 刻意對齊同一套 JSON 輸出結構（`{"ok": bool, "payload": {...}, "role": "..."}`）與同一組退出碼（`0 / 1 / 2 / 3 / 4 / 64`），讓上層工作流能用一致邏輯處理兩層回傳：

| 工作流角色 | `rag-harness` (`tw_adapter.py`) | `agent-context` (`workflow` CLI) | 產出與約束交接 |
|---|---|---|---|
| **Explorer** | 預設僅查 `active` 專案知識與出處狀態 | `manual` 模式搜尋本機記憶與工作日誌 | 單點萃取至 `<run-dir>/constraints.md` 與 `context-map.md` |
| **Planner** | 載入含非活躍項目，嚴格篩出 `constraints`（`approved` + `active` + 驗證通過）與 `excluded`（附原因） | 篩分 `constraints`（`approved` + `active` + 未排除）與 `excluded` | 產出帶檔案邊界與自動化驗收指令的 `milestones.md` |
| **Builder** | 開工前逐一預檢計畫引用的 `--doc-id`，阻擋不存在、已取代、停用或雜湊不符（exit `1`） | 預檢 `--doc SRC_ID/REL_PATH` 是否仍存在、未被取代且為代表文件（exit `1`） | 透過 `slice-milestone.sh` 僅載入命中該里程碑路徑的約束，在獨立 worktree 施工 |
| **Auditor / Reviewer** | 自動抽取審查報告中的 `doc_id` 引用並驗證存在性、取代狀態與 SHA-256 雜湊 | 抽取報告中的 `[ac:SRC_ID/REL_PATH]` 標記並核對狀態 | 配合 `pre-audit.sh` 與 `l0-audit-gates.py` 把關，通過後寫入 `Reviewed-SHA` |
| **Sentinel** | 檢查知識草稿是否符合 `W001`–`W008`（限隔離暫存區、`status: draft`、無簽核欄位等） | **刻意拒絕**（固定回傳 exit `64`，不經工作流回寫本機記憶） | 保護正式知識庫不被 Agent 直接污染 |

---

## 4. L0 自動化品質閘門（防偷懶與防漂移）

`workflow` 內建一組確定性 L0 閘門腳本，把規則檢查從「口頭提醒」升級為「非 0 退出碼阻斷」：

| 閘門工具 | 檢查項目 | 如何把三套系統鎖在一起 |
|---|---|---|
| `teamwork-workflow/skill/scripts/l0-audit-gates.py audit-preflight` | `AC_REF_UNREGISTERED`、`RAG_SOURCE_HASH_MISMATCH`、`RAG_DRAFT_CLASS_C_BLOCK`、`READONLY_WRITEBACK_FORBIDDEN` | 強制報告引用的每個 `[ac:...]` 都已登記在 `context-map.md`；阻擋雜湊不符或拿 `draft` 裁決當阻塞依據；封鎖唯讀期間的寫回／提交操作 |
| `teamwork-workflow/skill/scripts/l0-audit-gates.py verify-refs` | 審查報告 `[阻塞]` 區塊的證據真實性 | 驗證 `file:line` 存在且未越界，或具備實際命令與退出碼證據 |
| `teamwork-workflow/skill/scripts/l0-state-gate.py` | 路由規劃、審計路由、升級與交接門檻 | 確保每輪里程碑與審查依狀態機推進，不跳步 |
| `bdd-acceptance/tools/ac_trace.py --red --phase` | 規格指紋核准鏈與紅燈 commit `Phase:` trailer | 確認開發前有可重現紅燈測試與規格追溯 |
| `git-branch-workflow/skill/scripts/verify-trailers.sh` | Commit trailers（`Phase`、`Refs`、`Reviewed-SHA` 或 `Skip-Review`） | 確認所有合併回主線的變更皆有對應獨立審查紀錄 |

---

## 5. 內外雙層回饋閉環與睡眠蒸餾閉環（讓系統越用越強）

每一次功能開發或除錯結案時，成果會分流回到兩層知識庫，成為下一輪任務的輸入：

```mermaid
flowchart LR
    DONE["一輪開發經 Auditor / Reviewer 驗收合併"]

    subgraph OUTER["外圈：團隊正式知識閉環 (rag-harness)"]
        O1["撰寫新裁示草稿 (status: draft)"]
        O2["rag_draft.py stage + tw_adapter.py sentinel (W001-W008)"]
        O3["人工審核改為 approved 並移入 knowledge_roots"]
        O4["rag.py index 重建 SQLite FTS5 + SHA-256"]
        O1 --> O2 --> O3 --> O4
    end

    subgraph INNER["內圈：個人工作記憶閉環 (agent-context-mcp-server)"]
        I1["產出 Plans / Specs / .remember/ / Agent 記憶"]
        I2["Claude Hooks (PostToolUse / SessionStart) 或手動 reconcile"]
        I3["背景 worker 取得 writer.lock 更新 index.db"]
        I1 --> I2 --> I3
    end

    NEXT["下一輪任務：Explorer / Planner / Builder / Auditor 唯讀檢索"]

    DONE -- "長期專案規範與架構決策" --> O1
    DONE -- "跨專案經驗、計畫與工作日誌" --> I1
    O4 --> NEXT
    I3 --> NEXT
```

- **外圈是「嚴格把關的慢知識」**：需要經過 `W001`–`W008` 守門與人工核准，確保進入團隊共享索引的每一條決策都可信、可追蹤、防竄改。
- **內圈是「低摩擦的快記憶」**：日常寫檔與切換對話時由 Claude Hooks 或 Pi Extension（`~/.pi/agent/extensions/agent-context-sync.ts`，首行標記 `// managed-by: agent-context`，背景非阻塞執行 `agent-context reconcile` 並於 `WORKFLOW_READONLY=1` 或 `--no-session` 時跳過）自動排程背景索引（其他 Agent 則可定時或手動執行 `agent-context reconcile`），不中斷開發節奏，卻能在下次跨專案開工時立刻查回上下文。

### 睡眠蒸餾閉環（慢思考推演回流快直覺）

在知識與記憶閉環之外，`mcts-dual-system` 與 `kev-harness` 構成第三條離線學習迴圈：白天由前額葉 System 2（MCTS）承接高難度決策並記錄推演軌跡至 `.private/`，夜間透過離線蒸餾將優質決策路徑內化為 System 1 的 `LoRA` 直覺權重（與上述外圈規範、內圈記憶共同形成三軌複利循環）：

```mermaid
flowchart LR
    S2["前額葉 System 2 (mcts-dual-system 多步沙盤推演)"]
    TR["私密推演軌跡 .private/ (KEV_HARNESS_PRIVATE_DIR)"]
    EX["離線蒸餾：Expert Iteration / DPO"]
    LORA["LoRA 適配權重產出與校準 (ECE <= 0.05)"]
    S1["快思考直覺 System 1 (kev-harness Shadow 旁路)"]

    S2 -->|"記錄成功與對比分支"| TR
    TR -->|"篩選高品質偏好資料"| EX
    EX -->|"權重更新"| LORA
    LORA -->|"離線回流部署"| S1
    S1 -.->|"低信心棄權 / WF-09 複雜問題升級"| S2
```

---

## 6. L0／L1／L2 紅線分層契約與 `State Builder` 唯讀契約

### L0／L1／L2 紅線分層契約

| 層級 | 對應節點與任務範圍 | 負責系統 | 紅線管制與評估契約 |
|---|---|---|---|
| **L0（確定性閘門）** | `l0-audit-gates.py`、`l0-state-gate.py`、`ac_trace.py`、`verify-trailers.sh` 等規則檢查 | `workflow` | **L0 確定性閘門永不下放 MCTS 或 System 1**，一律以確定性腳本與非 0 退出碼阻斷 |
| **L1（快思考直覺旁路）** | 輕量分類與單步判斷節點（`WF-01/03/08/12/15`，即 `WF-01`、`WF-03`、`WF-08`、`WF-12`、`WF-15`） | `kev-harness`（System 1） | 直接受 `assert_l1()` 與 `KevhRedlineGuard` 管制；於零外聯沙盒依 `Choice` → `Noul` → `Score` 順序評測，需達 `ECE <= 0.05` 且僅以 `shadow_only: true` 旁路觀測 |
| **L2（複雜規劃／深度推理）** | 多步長程規劃與高風險決策節點（如 `WF-09`） | `mcts-dual-system`（外層 System 2 MCTS） | 由外層 MCTS 承接；**僅內層 System 1 子呼叫受 `assert_l1()`／`KevhRedlineGuard` 管制**，外層搜尋不取代 L0 閘門 |

### `State Builder` 雙層記憶唯讀契約

1. **固定組裝順序**：`State Builder` 建構推演與評測上下文時，嚴格沿用 `wf-dispatch.sh` 順序——**先 RAG**（`rag-harness` 深層規範）、**後 AC**（`agent-context-mcp-server` 表層記憶）。
2. **唯讀快照、禁止寫回**：上下文注入與 `State Builder` 查詢皆以**唯讀**快照執行，**禁止寫回**任何 RAG 知識庫、SQLite 索引或本機記憶檔案。
3. **`.private/`（`KEV_HARNESS_PRIVATE_DIR`）三態與 fail-closed 邊界**：
   - **未設定**：預設尋找儲存庫內未追蹤之 `.private/`（**並非**強制純公開模式；若 `.private/` 存在且合法即會使用）。
   - **設為空字串 `""` 或純空白**：強制進入純公開模式，忽略本機 `.private/`，且任何需要私密輸出的寫入命令一律 **fail-closed** 拒絕落盤。
   - **指定路徑但目錄不可用**（如目錄不存在、非目錄、符號連結或越界路徑）：一律 **fail-closed** 明確報錯並中止私密寫入，嚴禁降級寫入公開追蹤檔案或 `public_sample`。
   - **命令區分**：**純公開評測命令**（例如以 `KEV_HARNESS_PRIVATE_DIR=""` 執行 `kev-harness` 的 `scripts/run_all.sh --public` 公開驗收）會主動忽略 `.private/` 僅用公開樣本；**需要私密輸出的命令**（如軌跡落盤、蒸餾匯出、校準報告）若處於強制公開模式或私密目錄不可用，皆會 **fail-closed** 拒絕寫入，確保不污染公開追蹤檔案。
4. **秒級回滾**：任一 L1 旁路異常時，設定 `KEVH_L1_ENABLED=0` 即可於秒級內全域關閉 L1 旁路，立即退回純 L2 流程。

---

## 7. 12 項可量測指標與反退化門檻（Wave 1 / Wave 2）

跨倉認知機制採用 `workflow/teamwork-workflow/skill/config/thresholds.json` 與 `benchmark-contract.md` 作為單一基準契約，並由 `runner.py --metric <name> --fixture <path> [--thresholds <path>]` 執行離線驗收：

- **空樣本與類別下限 fail-closed**：預設基準為 `min_samples_per_class = 1`（`domain.py` 允許覆寫為任一 `>= 1` 的正整數）；當輸入 `samples` 為空或任一公式**分母 = 0** 時，一律 **fail-closed 回傳 exit `1`**，禁止回報偽 100% 或偽 `0`。
- **預設門檻與不可放寬紅線**：連續失敗熔斷預設門檻與跨倉同步基準為 `circuit_breaker_consecutive_failures = 3`（`l0-circuit-breaker.py` 允許覆寫為任一 `>= 1` 的正整數）；高風險降級上限 `triage_high_risk_downgrade_max == 0` 則為**強制鎖定紅線**，若試圖透過 `--thresholds` 放寬為非 `0`，立即以 exit `2` 拒絕。
- **跨倉同步驗證**：`tests/test_threshold_sync.sh` 驗證五個兄弟倉（`workflow`、`rag-harness`、`agent-context-mcp-server`、`kev-harness`、`mcts-dual-system`）的設定檔、程式常數與 `workflow` 之 `benchmark-contract.md` 間 12 項門檻與 5 個 L1 節點清單一致（不直接解析本倉 `README.md` 與 `docs/architecture.md`）。

| # | 指標名稱 | 門檻條件 | 量測與分母定義 | 空樣本／違規處理 | 分期 |
|---|---|---|---|---|---|
| 1 | `triage_misroute_rate` | `<= 0.1`（`<= 0.10`）且 `triage_high_risk_downgrade_max == 0` | `predicted_risk != expected_risk` 筆數 / `len(samples)`；任一 `high` 降級為 `medium`/`low` 必敗 | 空樣本或降級 `> 0` → exit `1` | Wave 1 |
| 2 | `circuit_breaker_false_positive_rate` | `<= 0.05` | 應維持不觸發（`expected_should_trip == false`）卻誤觸發比率 | 無負例或空樣本 → exit `1` | Wave 1 |
| 3 | `approval_queue_surface_rate` | `== 1.0` | 待審草稿成功浮出數 / `expected_pending == true` 筆數 | 無待審分母 → exit `1` | Wave 1 |
| 4 | `multi_corpus_rebuild_integrity` | `== 1.0` | 重建後完整保留且文件數相符語料數 / 應保留語料數 | 無應保留語料 → exit `1` | Wave 1 |
| 5 | `stale_conflict_detection_recall` | `>= 0.9`（`>= 0.90`） | 正確檢出過期或衝突記憶數 / 應檢出筆數 | 無正例樣本 → exit `1` | Wave 1 |
| 6 | `draft_candidate_valid_rate` | `>= 0.9`（`>= 0.90`） | 通過 `W001`–`W008` 規則候選數 / `len(samples)` | 空樣本 → exit `1` | Wave 1 |
| 7 | `ece_calibrated` | `<= 0.05` | 非棄權預測之等寬分箱預期校準誤差（預設 10 箱） | 全數棄權或空樣本 → exit `1` | Wave 1–2 |
| 8 | `abstain_rate` | `<= 0.35` | `abstained == true` 筆數 / `len(samples)` | 空樣本 → exit `1` | Wave 1–2 |
| 9 | `system1_calls_after_rollback` | `== 0` | 回滾後觀測事件中 `system1_called == true` 次數（需具 `after_rollback == true` 觀測基數） | 無回滾後觀測事件 → exit `1` | Wave 1–2 |
| 10 | `shadow_obs_persistence_rate` | `== 1.0` | 成功落盤 `.private/` 觀測數 / **有效 `Choice` 觀測列（`expected_persisted == true`）** | 無有效觀測列 → exit `1` | Wave 2 |
| 11 | `distill_bridge_schema_pass_rate` | `== 1.0` | 通過 `distill-bridge/1` Schema 驗證紀錄數 / `len(samples)` | 空樣本 → exit `1` | Wave 2 |
| 12 | `split_zero_leakage` | `== true` | `train` 與 `eval` 皆非空且群組識別碼交集為 `0` | 任一集合為空或重疊 → exit `1` | Wave 2 |

---

## 8. 統一總控 `scripts/loop-ctl.sh`、離線驗收與退出碼契約

### 統一總控 `scripts/loop-ctl.sh`

[`scripts/loop-ctl.sh`](../scripts/loop-ctl.sh) 提供唯讀控制面與零外部 CDN 單頁 HTML 儀表板（支援 macOS `/bin/bash` 3.2+ 與 Python 3.9+ 標準函式庫）：

- `scripts/loop-ctl.sh status [--json] [--no-link]`：唯讀聚合五個專案的認知狀態與健康摘要。
- `scripts/loop-ctl.sh doctor [--json] [--no-link]`：唯讀檢查必要腳本與入口檔案是否存在及可讀。
- `scripts/loop-ctl.sh pending [--json] [--no-link]`：依 `Pending RAG Approvals` 四態契約（`N`、`0`、`unavailable`、`unknown (<reason>)`）非阻擋回報待審數量。
- `scripts/loop-ctl.sh dashboard --out .scratch/dash.html [--json] [--no-link]`：產出零外部 CDN 的離線單頁 HTML 認知儀表板（並自動遮罩本機路徑；`--out` 指向 `/tmp` 或 `.private` 時強制以 exit `2` 阻擋）。
- 支援 `--no-link`（獨立運作，不讀取同層 repo 或 `roles.conf`）、`--as-of <YYYY-MM-DD>` 及 `--workflow-root`／`--rag-root`／`--ac-root`／`--kevh-root`／`--mcts-root`／`--staging-dir`／`--rag-db`／`--ac-python` 等路徑覆寫旗標。

### 離線回歸與跨倉端到端驗收入口

| 驗收套件 | 涵蓋範圍 | 執行指令 |
|---|---|---|
| 文件契約測試 | `docs/architecture.md`、`docs/installation.md`、`README.md` 契約與安裝說明檢查 | `bash tests/test_docs_architecture_contract.sh && bash tests/test_docs_install_flow.sh` |
| 總控與儀表板測試 | `scripts/loop-ctl.sh` 四子命令、四態契約、`--no-link` 與路徑隔離 | `bash tests/test_loop_ctl.sh` |
| 紅線不變量測試 | INV-01～INV-05（L0 永不下放、Approval Queue、唯讀零寫回、`.private/`、`KevhRedlineGuard`） | `bash tests/test_redline_invariants.sh` |
| Wave 1 跨倉整合 | `workflow` + `rag-harness` + `agent-context-mcp-server` Approval Queue 閉環與回歸鏈 | `bash tests/test_wave1_integration.sh` |
| Wave 2 跨六倉 E2E | M14 六階段端到端鏈路（分流熔斷 → 記憶萃取 → 審核重建 → 影子落盤 → 蒸餾橋接與零洩漏切分 → `--no-link`） | `bash tests/e2e/run.sh` |
| 指標與節點防漂移 | 12 項指標門檻、`thresholds.json` 與 5 個 L1 節點跨五個兄弟倉設定／常數與 `benchmark-contract.md` 一致性及反假綠驗證 | `bash tests/test_threshold_sync.sh` |

### 統一退出碼契約（`0/1/2/3/4/64`）

各模組 CLI（如 `loop-ctl.sh`、`rag_queue.py`、`l0-state-gate.py`、`l0-triage.py`、`l0-circuit-breaker.py`）採用共用退出碼契約（完整排錯對照見 [健康檢查、排錯與安全卸載](troubleshooting.md)）：

- `0`：成功通過（含 `loop-ctl.sh` 正常降級與 `pre-audit-pending.sh` 四態非阻擋浮出）。
- `1`：驗證失敗、紅線指標未達門檻、高風險降級 `> 0`、連續失敗熔斷（`l0-circuit-breaker.py`），或空樣本／分母為 `0` 的 **fail-closed** 拒絕。
- `2`：硬安全／邊界阻擋（如 `l0-triage.py --force-route` 非法降級、`--out` 寫入 `/tmp` 或 `.private`、試圖放寬 `triage_high_risk_downgrade_max != 0`）或必要資源不可用。
- `3`：輸入檔案解析失敗（非合法 UTF-8／JSON 格式損毀，適用支援 exit `3` 之模組如 `rag_queue.py`／`l0-state-gate.py`）、Profile 違規或禁用的系統 Python。
- `4`：安全護欄攔截或設定錯誤（MCP 註冊衝突、禁用 `--resume`／可寫旗標、路徑穿越或非法契約參數）。
- `64`：CLI 用法錯誤（未知子命令、互斥參數衝突或對 `agent-context workflow` 呼叫 `sentinel`）。
- 註：
  - `metrics/runner.py` 採用標準 `argparse`，對 JSON 解析錯誤與參數用法錯誤皆回傳 exit `2`（空樣本與指標未達門檻仍回傳 exit `1`）。
  - `wf-dispatch.sh` 切換 `host-subtask` 隔離時（例如 `agy` 或採 `host-subtask` 模式的 `pi` 搭配 `pi-subagents`）額外回傳 `5`。

下一步：前往 [完整安裝與多 Agent 配置指南](installation.md) 完成基礎環境建置。
