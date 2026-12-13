# ai-agent-loop

整合三個開源專案建立離線可驗證開發循環，讓工程師與 AI Coding Agent 共享團隊知識、個人記憶與獨立審查工作流。

狀態：維護中

## 功能

- [x] 串接團隊共享知識庫、本機跨專案記憶與多 Agent 工作流，形成可離線驗證的開發循環
- [x] 提供 Explorer、Planner、Builder、Auditor／Reviewer 與 Sentinel 五角色對齊的唯讀知識檢索契約
- [x] 強制透過獨立唯讀行程或獨立子任務執行規劃與審計，防止同對話自我審查
- [x] 整合 BDD 紅燈規格追溯與 Git Worktree 隔離開發，在合併前執行 L0 確定性閘門檢查
- [x] 支援開發結案後的雙層回饋閉環，將正式規範回流至團隊知識庫並將工作脈絡同步至本機索引
- [x] 內建 Antigravity（AGY）、Claude Code 與 Codex 三種 Agent 適配，支援 3-Agent、2-Agent 與 1-Agent 配置並可透過 `agents.d/` 擴充

三專案角色分工如下：

| 專案 | 角色定位 | 核心職責 | 執行環境 |
|---|---|---|---|
| **[workflow](https://github.com/slam0504/workflow)** | 編排與護欄層 | 多 Agent 協作（`teamwork-workflow`）、Worktree 平行開發與獨立審查（`git-branch-workflow`）、BDD 規格驗收（`bdd-acceptance`）與唯讀調度（`wf-dispatch.sh`） | Bash 3.2+、Git 2、Python 3.9+ |
| **[rag-harness](https://github.com/slam0504/rag-harness)** | 專案共享知識層（外圈） | 零依賴 SQLite FTS5 離線 RAG、來源 SHA-256 出處核對（`rag_verify`）、草稿回寫守門（`W001`–`W008`）與五角色轉接（`tw_adapter.py`） | Python 3.9+（純標準函式庫） |
| **[agent-context-mcp-server](https://github.com/slam0504/agent-context-mcp-server)** | 本機記憶檢索層（內圈） | 本機可重建 FTS5 索引，整合個人記憶、Plans／Specs 與 `.remember/` 日誌，提供唯讀 MCP（`search_context`、`get_context`）與工作流查詢 CLI | Python 3.13+（獨立 `.venv`） |

串接後的「單次開發驗證主循環」與「內外雙層回饋閉環」架構如下：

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

單次開發驗證主循環與雙閉環的運作流程分為四步：

1. **做之前先查（唯讀）**：Explorer 與獨立 Planner 同時查詢 `rag-harness`（團隊正式裁示）與 `agent-context`（個人跨專案記憶），單點萃取成 `constraints.md` 與 `context-map.md`。
2. **做的時候受控（隔離＋驗收）**：`bdd-acceptance` 先釘住規格與紅燈 commit，`git-branch-workflow` 用獨立 worktree 施工，Builder 開工前預檢引用文件沒有過期或被竄改。
3. **做完獨立把關（唯讀＋L0 閘門）**：`wf-dispatch.sh` 強制隔離獨立 Auditor／Reviewer，同時依序注入 RAG 與 AC 唯讀指引，由 `l0-audit-gates.py` 確認 `[ac:...]` 皆已登記、無 `SOURCE_HASH_MISMATCH`、無未授權寫回。
4. **結案雙層回流（複利循環）**：外圈由 `sentinel` 檢查 `W001`–`W008` 並經人工核准後重建 `rag.py index`；內圈由 Claude Hooks 或 `agent-context reconcile` 更新本機 `index.db`。

## 使用技術

- **Shell**：Bash 3.2+（支援 macOS `/bin/bash` 3.2 與 Linux Bash）
- **版本控制**：Git 2（支援 `git switch`、`worktree` 與 commit trailer）
- **系統直譯器**：Python 3.9+（供 `rag-harness`、`tw_adapter.py`、`bdd-acceptance` 與 L0 閘門使用）
- **獨立虛擬環境**：Python 3.13+（含 `pip`、`venv`，供 `agent-context-mcp-server` 建立 `.venv`）
- **本機資料庫與檢索**：SQLite 3（FTS5 全文檢索與 SHA-256 來源核對）
- **協定介面**：MCP（JSON-RPC 2.0 stdio，提供 `ai-harness-rag` 與 `agent-context` 唯讀服務）
- **架構視覺化**：Mermaid（繪製雙層知識閉環與開發循環流程圖）

## 安裝與執行

### 環境需求

- macOS `/bin/bash` 3.2+ 或 Linux Bash 4+
- Git 2.23+（需支援 `git switch` 與 `git worktree`）
- Python 3.9+（純標準函式庫，供 `rag-harness` 與 `workflow` 腳本執行）
- Python 3.13+（供 `agent-context-mcp-server` 建立獨立 `.venv`）
- 支援 FTS5 模組的 SQLite 3（隨 Python 3.9+／3.13+ 內建）
- 至少安裝 1 套支援的 AI Agent CLI（`agy`、`claude` 或 `codex`）

### 安裝步驟

假設將三個專案 clone 到同一個工作目錄（例如 `~/dev`），並以同時啟用 `agy,claude,codex` 為例；若只使用其中一或兩套 Agent，請調整 `--agents` 參數。請務必依序安裝兩個知識層，再安裝 `workflow`。

#### 1. 取得三個開源專案

建立共用工具目錄並 clone 三個儲存庫：

```bash
mkdir -p ~/dev && cd ~/dev
git clone https://github.com/slam0504/rag-harness.git
git clone https://github.com/slam0504/agent-context-mcp-server.git
git clone https://github.com/slam0504/workflow.git
```

#### 2. 安裝與初始化 `rag-harness`

先以內建 starter 範例建立 SQLite FTS5 索引（預設寫入 `~/.local/share/rag-harness/rag.sqlite`），再建立通用 Router Skill symlink 並驗證入口完整性：

```bash
cd ~/dev/rag-harness
bash setup/install.sh --init --example
bash setup/install.sh --install
bash setup/install.sh --check
```

#### 3. 安裝與初始化 `agent-context-mcp-server`

建立獨立的 Python 3.13+ `.venv`、產生 `~/.config/agent-context/sources.local.yaml`、執行初次索引重建並註冊 MCP（使用 Claude Code 時建議保留 `--with-hooks` 以啟用背景增量同步），完成後檢查各 Agent 的 MCP 註冊狀態：

```bash
cd ~/dev/agent-context-mcp-server
/bin/bash install.sh --non-interactive \
  --agents agy,claude,codex \
  --python "$(command -v python3.13)" \
  --scan-root "$HOME/dev" \
  --with-hooks --backup
/bin/bash install.sh --status
```

#### 4. 安裝 `workflow` 並完成三方串接

呼叫 `workflow/install.sh` 串接 `agent-context` 時，務必帶上與步驟 3 一致的 `--ac-config-dir` 與 `--ac-local-config`（預設 `$HOME/.config/agent-context/sources.local.yaml`），否則兩邊產生的 MCP `args` 不一致，預檢會回報衝突並以 exit `4` 中止：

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

#### 5. 驗證全部串接就緒

依序檢查 `workflow` 設定與 `agent-context doctor`、`rag-harness` 索引入口以及各 Agent 的 MCP 註冊狀態：

```bash
/bin/bash ~/dev/workflow/install.sh --status
bash ~/dev/rag-harness/setup/install.sh --check
/bin/bash ~/dev/agent-context-mcp-server/install.sh --status
```

全部檢查通過後重啟 AI Agent CLI 或 IDE，即可在各 Agent 中載入 `ai-harness-rag`、`agent-context` 兩個唯讀 MCP Server 以及對應的工作流 Skills。

## 使用方式

安裝完成後，日常開發會依「Explorer 單點萃取 → Planner 獨立唯讀規劃 → Builder + BDD + Worktree 隔離實作 → Auditor／Reviewer 獨立唯讀審計與 L0 閘門 → 外圈知識與內圈記憶雙向回流」的節奏運行。進階操作與排錯步驟分別收錄於四份指南文件：

| 文件 | 內容重點 | 適合何時閱讀 |
|---|---|---|
| **[架構與循環體系詳解](docs/architecture.md)** | 雙層知識邊界、五角色串接契約、`wf-dispatch.sh` 注入順序與 L0 閘門、內外雙閉環設計 | 想完整理解三者如何互補與防漂移 |
| **[完整安裝與多 Agent 配置指南](docs/installation.md)** | 3/2/1-Agent 角色分工表、自訂知識庫 Profile、MCP 冪等避坑、`roles.conf` 與環境變數總表 | 初次安裝、換機器或客製路徑／Profile |
| **[日常開發循環實戰手冊](docs/daily-loop.md)** | 依階段實作一個完整任務：Explorer → Planner → BDD／Worktree／Builder → Auditor／Reviewer → 知識與記憶雙回流 | 裝好之後，準備實際跑第一輪開發循環 |
| **[健康檢查、排錯與安全卸載](docs/troubleshooting.md)** | 統一退出碼對照（`0/1/2/3/4/5/64`）、常見錯誤與解法、安全卸載 3 步驟與殘留清理 | 遇到報錯、環境異常或需要移除整套工具 |

日常懷疑索引過期或想執行唯讀煙霧測試時，可執行以下健康檢查與兩層唯讀查詢指令：

```bash
/bin/bash ~/dev/workflow/install.sh --status
python3 ~/dev/rag-harness/setup/rag-lib/teamwork/tw_adapter.py explorer \
  --db "$HOME/.local/share/rag-harness/rag.sqlite" \
  --text "FTS5"
~/dev/agent-context-mcp-server/.venv/bin/python -B -m agent_context.cli workflow explorer \
  --text "workflow" \
  --config-dir "$HOME/dev/agent-context-mcp-server/config" \
  --local-config "$HOME/.config/agent-context/sources.local.yaml"
```

## 環境變數

`ai-agent-loop` 本指南專案本身不需要 `.env` 檔；完成三方串接後，`workflow` 會將路徑寫入 `~/.config/workflow/roles.conf`。下方環境變數供執行期臨時覆寫 `roles.conf` 設定、調整隔離策略，或執行 `bdd-acceptance/tools/ac_trace.py` 時使用：

| 名稱 | 必填 | 用途 | 去哪裡拿 |
|---|---|---|---|
| `WORKFLOW_RAG_HARNESS_ROOT` | 否 | 覆寫 `roles.conf` 的 `rag_harness_root` 路徑 | 本機 clone 的 `rag-harness` repo 根目錄絕對路徑 |
| `WORKFLOW_RAG_DB` | 否 | 覆寫 `roles.conf` 的 `rag_db_path` 索引路徑 | `rag-harness` 初始化產生的 SQLite 索引檔路徑（預設 `~/.local/share/rag-harness/rag.sqlite`） |
| `WORKFLOW_AC_ROOT` | 否 | 覆寫 `roles.conf` 的 `ac_root` 路徑 | 本機 clone 的 `agent-context-mcp-server` repo 根目錄絕對路徑 |
| `WORKFLOW_AC_PYTHON` | 否 | 覆寫 `roles.conf` 的 `ac_python` 直譯器路徑（禁用系統 Python） | `agent-context-mcp-server/.venv/bin/python` 絕對路徑（Python 3.13+） |
| `WORKFLOW_AC_CONFIG_DIR` | 否 | 覆寫 `roles.conf` 的 `ac_config_dir` 目錄路徑 | `agent-context-mcp-server/config` 目錄絕對路徑 |
| `WORKFLOW_AC_LOCAL_CONFIG` | 否 | 覆寫 `roles.conf` 的 `ac_local_config` 設定檔路徑 | 安裝時產生的本機設定檔（預設 `~/.config/agent-context/sources.local.yaml`） |
| `WORKFLOW_LANG` | 否 | 覆寫 `workflow` CLI 顯示語系（`zh-TW` 或 `en`） | 依執行環境或使用者偏好指定 |
| `WORKFLOW_DISABLE_MCP_ISOLATION` | 否 | 設為 `1` 時停用未啟用 RAG／AC 下的冷啟動 MCP 隔離 | 需保留外部 CLI 自訂 MCP 時手動設為 `1` |
| `PYTHONDONTWRITEBYTECODE` | 條件必填 | 執行 `ac_trace.py` 時設為 `1`，避免產生 `__pycache__` 破壞乾淨工作目錄檢查 | 執行 `bdd-acceptance/tools/ac_trace.py` 前於指令環境設為 `1` |

## 資料夾結構

```text
ai-agent-loop/
├── docs/
│   ├── architecture.md
│   ├── daily-loop.md
│   ├── installation.md
│   └── troubleshooting.md
├── LICENSE
└── README.md
```

## 作者與聯絡

`slam0504`｜[GitHub 個人頁面（slam0504）](https://github.com/slam0504)｜[GitHub Issues 問題回報](https://github.com/slam0504/ai-agent-loop/issues)

## 授權

本專案採用 [MIT License](LICENSE) 授權。
