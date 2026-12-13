# 架構與循環體系詳解

這套體系的核心設計是**「互補雙層知識 × 統一唯讀調度 × 內外雙層閉環」**：三個 repo 各自維持嚴格邊界，不重複造輪子，也不讓單一工具承擔過多寫入權限。

---

## 1. 三層架構分工與嚴格邊界

| 層級 | Repo | 負責範圍 | 主要唯讀介面 | 不負責範圍／安全邊界 |
|---|---|---|---|---|
| **編排與護欄層** | [`workflow`](https://github.com/slam0504/workflow) | 多 Agent 協作（`teamwork-workflow`）、Worktree 分支管理與審查（`git-branch-workflow`）、BDD 規格驗收（`bdd-acceptance`）、本機角色設定（`roles.conf`）與唯讀調度器（`lib/wf-dispatch.sh`） | `invoke-swarm.sh`、`invoke-planner.sh`、`invoke-auditor.sh`、`invoke-reviewer.sh` | 不實作索引或檢索引擎；只負責唯讀上下文注入、隔離執行與 L0 閘門 |
| **專案共享知識層（外圈）** | [`rag-harness`](https://github.com/slam0504/rag-harness) | 團隊／專案共享知識庫、正式裁示（`approved`）、整檔 SHA-256 來源出處核對、草稿暫存與回寫護欄（`W001`–`W008`） | MCP：`rag_query`、`rag_verify`；CLI：`setup/rag-lib/teamwork/tw_adapter.py <role>` | 不負責個人跨專案記憶與 `.remember/` 動態日誌；`sentinel` 僅於隔離暫存區檢查草稿，絕不直接寫入正式知識庫 |
| **個人本機記憶層（內圈）** | [`agent-context-mcp-server`](https://github.com/slam0504/agent-context-mcp-server) | 本機個人／跨專案記憶（`approved_memory`、`review_memory`、Claude auto-memory、Codex rollout／raw memories）、Superpowers Plans／Specs 與 `.remember/` 工作日誌 | MCP：`search_context`、`get_context`；CLI：`agent-context workflow <role>` | 不負責團隊共享裁示簽核與出處雜湊驗證；`agent-context workflow sentinel` 固定回傳 exit `64`（禁止經工作流寫回） |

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
5. **1-Agent 防自我審查**：即使只安裝單一 Agent，也絕不在同一對話內自我規劃／自我審查；具備無頭唯讀 CLI 的 Agent（`claude`、`codex`）採 `external-cli` 另起乾淨行程，尚未驗證無頭唯讀 CLI 的 Agent（`agy`）則走 `host-subtask`（回傳 **exit `5`** 並保留完整 prompt 檔，由 Host 另開獨立唯讀子任務執行）。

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

## 5. 內外雙層回饋閉環（讓系統越用越強）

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
- **內圈是「低摩擦的快記憶」**：日常寫檔與切換對話時由 Claude Hooks 自動排程背景索引（其他 Agent 則可定時或手動執行 `agent-context reconcile`），不中斷開發節奏，卻能在下次跨專案開工時立刻查回上下文。

下一步：前往 [完整安裝與多 Agent 配置指南](installation.md) 完成三方環境建置。
