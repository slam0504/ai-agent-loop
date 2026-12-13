# ai-agent-loop

整合三個開源專案，建立**「團隊知識庫 × 個人工作記憶 × 多 Agent 開發工作流」**的離線可驗證開發循環體系。

| 專案 | 角色定位 | 核心職責 | 執行環境 |
|---|---|---|---|
| **[workflow](https://github.com/slam0504/workflow)** | 編排與護欄層 | 多 Agent 協作（`teamwork-workflow`）、Worktree 平行開發與獨立審查（`git-branch-workflow`）、BDD 規格驗收（`bdd-acceptance`）與唯讀調度（`wf-dispatch.sh`） | Bash 3.2+、Git 2、Python 3 |
| **[rag-harness](https://github.com/slam0504/rag-harness)** | 專案共享知識層（外圈） | 零依賴 SQLite FTS5 離線 RAG、來源 SHA-256 出處核對（`rag_verify`）、草稿回寫守門（`W001`–`W008`）與五角色轉接（`tw_adapter.py`） | Python 3.9+（純標準函式庫） |
| **[agent-context-mcp-server](https://github.com/slam0504/agent-context-mcp-server)** | 本機記憶檢索層（內圈） | 本機可重建 FTS5 索引，整合個人記憶、Plans／Specs 與 `.remember/` 日誌，提供唯讀 MCP（`search_context`、`get_context`）與工作流查詢 CLI | Python 3.13+（獨立 `.venv`） |

> 內建支援 **Antigravity (AGY)**、**Claude Code** 與 **Codex** 三種 AI Agent（支援 3-Agent、2-Agent、1-Agent 防自我審查隔離配置），且 `workflow` 與 `agent-context-mcp-server` 皆可透過 `agents.d/` 擴充自訂 Agent。

---

## 為什麼要串成一個循環？

單獨使用 AI Coding Agent 常見三個斷點：每次開新對話就忘記專案規矩、寫完程式同一個對話自己審自己、踩過的坑沒有回流到下一輪任務。

將三個專案串接後，會形成**「單次開發驗證主循環」＋「內外雙層回饋閉環」**：

```mermaid
flowchart TB
    subgraph KB["專案共享知識層 (rag-harness)"]
        R_IDX["SQLite FTS5 正式索引：approved 裁示 + SHA-256 雜湊"]
        R_DRAFT["草稿暫存 + Sentinel 守門 (rag_draft.py / W001-W008)"]
    end

    subgraph MEM["個人本機記憶層 (agent-context-mcp-server)"]
        AC_IDX["本機可重建索引 (index.db)：記憶 / Plans / Specs / .remember"]
        AC_SYNC["Hooks 自動增量同步 / reconcile"]
    end

    subgraph WF["多 Agent 開發工作流 (workflow)"]
        EXP["1. Explorer / Swarm：單點萃取 constraints.md 與 context-map.md"]
        PLN["2. Planner (獨立唯讀)：篩選有效約束產出 milestones.md"]
        BLD["3. Builder + BDD + Worktree：紅燈驗收 → 預檢引用 → 隔離實作"]
        AUD["4. Auditor / Reviewer (獨立唯讀)：L0 閘門與雜湊核對 → Reviewed-SHA"]
    end

    R_IDX -- "唯讀: rag_query / tw_adapter" --> EXP
    AC_IDX -- "唯讀: search_context / workflow CLI" --> EXP
    EXP --> PLN
    R_IDX -- "唯讀約束篩選" --> PLN
    AC_IDX -- "唯讀脈絡補充" --> PLN
    PLN --> BLD
    BLD --> AUD
    R_IDX -- "rag_verify 核對雜湊" --> AUD
    AC_IDX -- "比對 context-map 登記" --> AUD

    AUD -- "新決策寫成 status: draft" --> R_DRAFT
    R_DRAFT -- "人工核准後 rag.py index" --> R_IDX
    AUD -- "產出 Plans / Specs / .remember/" --> AC_SYNC
    AC_SYNC -- "背景 worker 更新索引" --> AC_IDX
```

1. **做之前先查（唯讀）**：Explorer 與獨立 Planner 同時查詢 `rag-harness`（團隊正式裁示）與 `agent-context`（個人跨專案記憶），單點萃取成 `constraints.md` 與 `context-map.md`。
2. **做的時候受控（隔離＋驗收）**：`bdd-acceptance` 先釘住規格與紅燈 commit，`git-branch-workflow` 用獨立 worktree 施工，Builder 開工前預檢引用文件沒有過期或被竄改。
3. **做完獨立把關（唯讀＋L0 閘門）**：`wf-dispatch.sh` 強制隔離獨立 Auditor／Reviewer，同時注入 RAG（先）與 AC（後）唯讀指引，由 `l0-audit-gates.py` 確認 `[ac:...]` 皆已登記、無 `SOURCE_HASH_MISMATCH`、無未授權寫回。
4. **結案雙層回流（複利循環）**：
   - **外圈（團隊正式知識）**：新決策寫入隔離暫存區 → `sentinel` 檢查 `W001`–`W008` → 人工核准 → `rag.py index` 重建索引。
   - **內圈（個人工作記憶）**：新產出的 plans／specs／`.remember/` 與 Agent 記憶由 Claude hooks 或 `agent-context reconcile` 更新本機 `index.db`。

---

## 快速開始（4 步驟完成三方串接）

假設將三個專案 clone 到同一個工作目錄（例如 `~/dev`），並以同時使用 `agy,claude,codex` 為例（若只用 1 或 2 個 Agent，請調整 `--agents`）：

### 前置需求

- macOS `/bin/bash` 3.2+ 或 Linux Bash
- Git 2（支援 `git switch` 與 `worktree`）
- Python 3.9+（供 `rag-harness` 與 `workflow` 使用）
- Python 3.13+（供 `agent-context-mcp-server` 建立獨立 `.venv`）

### 步驟 1：取得三個專案

```bash
mkdir -p ~/dev && cd ~/dev
git clone https://github.com/slam0504/rag-harness.git
git clone https://github.com/slam0504/agent-context-mcp-server.git
git clone https://github.com/slam0504/workflow.git
```

### 步驟 2：安裝與初始化 `rag-harness`（團隊知識層）

```bash
cd ~/dev/rag-harness

# 1. 以內建 starter 範例初始化 FTS5 索引（預設寫入 ~/.local/share/rag-harness/rag.sqlite）
bash setup/install.sh --init --example

# 2. 安裝通用 Router Skill symlink（~/.claude/skills 與 ~/.agents/skills）
bash setup/install.sh --install

# 3. 驗證結構、衛生稽核與 MCP/adapter 入口
bash setup/install.sh --check
```

### 步驟 3：安裝與初始化 `agent-context-mcp-server`（本機記憶層）

```bash
cd ~/dev/agent-context-mcp-server

# 建立 Python 3.13+ .venv、產生 ~/.config/agent-context/sources.local.yaml、初次重建索引並註冊 MCP
# 若使用 Claude Code 建議加上 --with-hooks 啟用背景增量同步
/bin/bash install.sh --non-interactive \
  --agents agy,claude,codex \
  --python "$(command -v python3.13)" \
  --scan-root "$HOME/dev" \
  --with-hooks --backup

# 檢查各 Agent 的 MCP 註冊狀態
/bin/bash install.sh --status
```

### 步驟 4：安裝 `workflow` 並一次串接 RAG 與本機記憶

> [!IMPORTANT]
> 呼叫 `workflow/install.sh` 串接 `agent-context` 時，**務必帶上與步驟 3 相同的 `--ac-local-config`**（預設 `$HOME/.config/agent-context/sources.local.yaml`）。否則兩邊產生的 MCP `args` 不一致，預檢會回報衝突並以 exit `4` 中止。

```bash
cd ~/dev/workflow

/bin/bash install.sh --non-interactive \
  --agents agy,claude,codex \
  --with-rag "$HOME/dev/rag-harness" \
  --rag-db "$HOME/.local/share/rag-harness/rag.sqlite" \
  --ac-root "$HOME/dev/agent-context-mcp-server" \
  --ac-python "$HOME/dev/agent-context-mcp-server/.venv/bin/python" \
  --ac-config-dir "$HOME/dev/agent-context-mcp-server/config" \
  --ac-local-config "$HOME/.config/agent-context/sources.local.yaml" \
  --backup
```

### 驗證全部串接就緒

```bash
# 1. 檢查 workflow roles.conf、skills symlink，並自動連帶執行 agent-context doctor --json
/bin/bash ~/dev/workflow/install.sh --status

# 2. 檢查 rag-harness 索引與入口完整性
bash ~/dev/rag-harness/setup/install.sh --check

# 3. 檢查 agent-context 各 Agent MCP 註冊狀態
/bin/bash ~/dev/agent-context-mcp-server/install.sh --status
```

完成後重啟你的 AI Agent CLI／IDE，即可讓各 Agent 讀取新註冊的 `ai-harness-rag` 與 `agent-context` MCP Server 以及工作流 Skills。

---

## 文件導覽

| 文件 | 內容重點 | 適合何時閱讀 |
|---|---|---|
| **[架構與循環體系詳解](docs/architecture.md)** | 雙層知識邊界、五角色串接契約、`wf-dispatch.sh` 注入順序與 L0 閘門、內外雙閉環設計 | 想完整理解三者如何互補與防漂移 |
| **[完整安裝與多 Agent 配置指南](docs/installation.md)** | 3/2/1-Agent 角色分工表、自訂知識庫 Profile、MCP 冪等避坑、`roles.conf` 與環境變數總表 | 初次安裝、換機器或客製路徑／Profile |
| **[日常開發循環實戰手冊](docs/daily-loop.md)** | 依階段實作一個完整任務：Explorer → Planner → BDD／Worktree／Builder → Auditor／Reviewer → 知識與記憶雙回流 | 裝好之後，準備實際跑第一輪開發循環 |
| **[健康檢查、排錯與安全卸載](docs/troubleshooting.md)** | 統一退出碼對照（`0/1/2/3/4/5/64`）、常見錯誤與解法、安全卸載 3 步驟與殘留清理 | 遇到報錯、環境異常或需要移除整套工具 |

---

## 三專案快速對照

- **工作流與護欄**：[`slam0504/workflow`](https://github.com/slam0504/workflow)
- **離線專案知識庫 RAG**：[`slam0504/rag-harness`](https://github.com/slam0504/rag-harness)
- **本機跨專案記憶 MCP**：[`slam0504/agent-context-mcp-server`](https://github.com/slam0504/agent-context-mcp-server)

## 授權

本文件專案採用 [MIT License](LICENSE) 授權。
