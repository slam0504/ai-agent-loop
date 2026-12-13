# 完整安裝與多 Agent 配置指南

本指南說明如何從零依序安裝三個 repo，並將它們串接成冪等、無衝突的完整環境。

---

## 1. 環境需求與版本對照

| 工具 | 最低版本 | 用途 |
|---|---|---|
| Bash | 3.2+（macOS 內建 `/bin/bash` 3.2 或 Linux Bash） | 執行三個專案的安裝／卸載與 `workflow` 調度腳本 |
| Git | 2.x（支援 `git switch` 與 `worktree`） | `git-branch-workflow` 分支／worktree 與 commit trailer |
| Python（系統） | 3.9+（純標準函式庫） | 執行 `rag-harness`、`tw_adapter.py`、`bdd-acceptance` 與 L0 閘門 |
| Python（獨立 venv） | **3.13+**（含 `pip`、`venv`、SQLite FTS5） | 專供 `agent-context-mcp-server`（不可指向 `/usr/bin/python3`） |
| AI Agent CLI | 至少安裝 1 套（`agy`、`claude`、`codex`） | 擔任 `host`、`planner`、`auditor`、`reviewer` 角色 |

> [!NOTE]
> `workflow` 與 `agent-context-mcp-server` 目前內建三個 Agent Adapter：`agy`（Antigravity）、`claude`（Claude Code）、`codex`（Codex）。如需接入其他 Agent，可在各自的 `agents.d/` 新增 Adapter 腳本。

---

## 2. 推薦目錄規劃

建議把三個工具 repo 放在同一層工作目錄（下方統一以 `~/dev` 為例，可替換為你的實際目錄）：

```text
~/dev/
├── rag-harness/                 # 專案共享知識層（外圈）
├── agent-context-mcp-server/    # 個人本機記憶層（內圈）
└── workflow/                    # 多 Agent 開發工作流與調度層
```

```bash
mkdir -p ~/dev && cd ~/dev
git clone https://github.com/slam0504/rag-harness.git
git clone https://github.com/slam0504/agent-context-mcp-server.git
git clone https://github.com/slam0504/workflow.git
```

---

## 3. 正確安裝順序（Step 1 → Step 2 → Step 3）

請**務必依序**先裝兩個知識層，最後裝 `workflow`；這樣 `workflow/install.sh` 就能一次驗證兩層路徑、寫入 `roles.conf`，並同步為所有已選 Agent 註冊兩個唯讀 MCP Server。

### Step 1：安裝並初始化 `rag-harness`

#### 選項 A：先用內建範例知識庫快速跑通（推薦首次安裝）

```bash
cd ~/dev/rag-harness

# 1. 以 starter Profile + examples/knowledge 建立 SQLite FTS5 索引
#    預設產出 ~/.local/share/rag-harness/rag.sqlite 與 ~/.rag-harness.json
bash setup/install.sh --init --example

# 2. 建立通用 Router Skill symlink：
#    ~/.claude/skills/rag-harness-router 與 ~/.agents/skills/rag-harness-router
bash setup/install.sh --install

# 3. 結構、衛生稽核與 MCP/adapter 入口檢查
bash setup/install.sh --check
```

#### 選項 B：使用自己的專案 Profile 與知識庫

參考 `rag-harness/setup/rag-lib/profiles/starter.profile.json` 與 `profile.schema.json` 建立專案專屬 Profile 後執行：

```bash
cd ~/dev/rag-harness

bash setup/install.sh --init \
  --profile /path/to/my-project.profile.json \
  --kb /path/to/my-knowledge-base \
  --db "$HOME/.local/share/rag-harness/rag.sqlite"

bash setup/install.sh --install
bash setup/install.sh --check
```

> [!TIP]
> 若要將多個專案的知識庫合併到同一個共享索引，可直接呼叫 `rag.py index` 重複傳入 `--corpus <profile>:<kb>`：
> ```bash
> python3 ~/dev/rag-harness/setup/rag-lib/rag.py index \
>   --db "$HOME/.local/share/rag-harness/rag.sqlite" \
>   --corpus starter:~/dev/rag-harness/examples/knowledge \
>   --corpus /path/to/my-project.profile.json:/path/to/my-knowledge-base
> ```

---

### Step 2：安裝並初始化 `agent-context-mcp-server`

先確認本機 Python 3.13+ 路徑（例如 `command -v python3.13`）：

```bash
cd ~/dev/agent-context-mcp-server

# 先以 --dry-run 預覽所有將建立的設定與註冊項目
/bin/bash install.sh --non-interactive \
  --agents agy,claude,codex \
  --python "$(command -v python3.13)" \
  --scan-root "$HOME/dev" \
  --with-hooks --dry-run

# 確認無誤後正式安裝（建立 .venv、產生 sources.local.yaml、初次 rebuild、註冊 MCP）
/bin/bash install.sh --non-interactive \
  --agents agy,claude,codex \
  --python "$(command -v python3.13)" \
  --scan-root "$HOME/dev" \
  --with-hooks --backup

# 檢查各 Agent 的 MCP 註冊狀態與索引健康度
/bin/bash install.sh --status
.venv/bin/agent-context doctor --local-config "$HOME/.config/agent-context/sources.local.yaml"
```

#### 這一步會建立哪些預設路徑與設定？

| 項目 | 預設路徑 | 說明 |
|---|---|---|
| 虛擬環境 | `~/dev/agent-context-mcp-server/.venv` | 獨立 Python 3.13+ 環境（`pip install -e ".[mcp]"`） |
| 本機設定檔 | `~/.config/agent-context/sources.local.yaml` | 預設 `auto_hint.mode: "off"`、`log_prompt_text: false` |
| SQLite 索引 | `~/.local/state/agent-context/index.db` | 可隨時丟棄以 `rebuild` 重建 |
| 中立記憶目錄 | `~/.config/agent-context/memories/{approved,review}` | 可用 `--approved-memory-dir` / `--review-memory-dir` 覆寫 |
| 掃描根目錄 | `--scan-root` 指定值（預設 `~/playground`） | 自動發現各專案的 `docs/superpowers/{plans,specs}/*.md` 與 `.remember/*.md` |
| Claude Hooks | `~/.claude/settings.json` | 僅對 `claude` 寫入 `PostToolUse` 與 `SessionStart` 兩個 hook（寫檔與開對話時背景更新索引） |

---

### Step 3：安裝 `workflow` 並完成三方串接

> [!IMPORTANT]
> **避開 MCP 衝突（exit `4`）的關鍵**：
> `agent-context-mcp-server/install.sh` 寫入 MCP 設定時，參數一律包含 `--config-dir` 與 `--local-config`；而 `workflow/install.sh` **只有在明確傳入 `--ac-local-config` 時**才會把 `--local-config` 寫入 MCP 參數。
> 因此呼叫 `workflow/install.sh` 時，**請務必傳入與 Step 2 完全一致的 `--ac-config-dir` 與 `--ac-local-config`**，兩邊設定就會完全一致、零衝突，也能確保未來卸載時 ownership 檢查正確通過。

```bash
cd ~/dev/workflow

# 1. 先預覽完整計畫（零寫入）
/bin/bash install.sh --non-interactive \
  --agents agy,claude,codex \
  --with-rag "$HOME/dev/rag-harness" \
  --rag-db "$HOME/.local/share/rag-harness/rag.sqlite" \
  --ac-root "$HOME/dev/agent-context-mcp-server" \
  --ac-python "$HOME/dev/agent-context-mcp-server/.venv/bin/python" \
  --ac-config-dir "$HOME/dev/agent-context-mcp-server/config" \
  --ac-local-config "$HOME/.config/agent-context/sources.local.yaml" \
  --dry-run

# 2. 正式安裝並寫入 ~/.config/workflow/roles.conf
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

> [!TIP]
> 也可以先執行 `bash ~/dev/rag-harness/setup/install.sh --print-workflow-cmd` 取得預填好 `--with-rag` 與 `--rag-db` 的指令片段，再加上 `--ac-*` 旗標。

---

## 4. 多 Agent 配置模式（3-Agent / 2-Agent / 1-Agent）

`workflow/install.sh` 會依 `--agents` 自動決定預設角色分工（也可用 `--host`、`--planner`、`--auditor`、`--reviewer` 手動覆寫）：

| 模式 | `--agents` | `host` | `planner` | `auditor`（兼 `reviewer`） | 隔離模式說明 |
|---|---|---|---|---|---|
| **3-Agent（推薦）** | `agy,claude,codex` | `agy` | `claude` | `codex` | 三角分工，Planner 與 Auditor 皆為獨立唯讀 CLI |
| **2-Agent** | `claude,codex` | `claude` | `claude`（fresh） | `codex` | Planner 另起全新唯讀行程，Auditor 跨 Agent 獨立把關 |
| **2-Agent** | `agy,codex` | `agy` | `agy`（host-subtask） | `codex` | Planner 採獨立唯讀子任務，Auditor 走 Codex 唯讀 CLI |
| **2-Agent** | `agy,claude` | `agy` | `agy`（host-subtask） | `claude` | Planner 採獨立唯讀子任務，Auditor 走 Claude 唯讀 CLI |
| **1-Agent** | 僅 `claude` 或僅 `codex` | 同一 Agent | 同一 Agent（fresh） | 同一 Agent（fresh） | 強制獨立唯讀行程，禁止 `--resume` 自我審查 |
| **1-Agent** | 僅 `agy` | `agy` | `agy`（host-subtask） | `agy`（host-subtask） | `wf-dispatch.sh` 保留 prompt 檔並回傳 exit `5`，由 Host 開獨立唯讀子任務 |

### 各 Agent 的設定檔與 Skills 目錄對照

| Agent ID | Skills 目錄（相對 `$HOME`） | MCP 設定檔（相對 `$HOME`） | 格式 | 註冊的兩個 MCP Server 名稱 |
|---|---|---|---|---|
| `agy` | `.agents/skills` | `.gemini/config/mcp_config.json` | JSON | `ai-harness-rag`、`agent-context` |
| `claude` | `.claude/skills` | `.claude.json` | JSON | `ai-harness-rag`、`agent-context` |
| `codex` | `.agents/skills` | `.codex/config.toml` | TOML | `ai-harness-rag`、`agent-context` |

> [!NOTE]
> `rag-harness` 的 `--install` 會將 `rag-harness-router` 連結至 `~/.claude/skills` 與 `~/.agents/skills`；因為 `agy` 與 `codex` 共用 `~/.agents/skills`，三種 Agent 都能直接載入。

---

## 5. `roles.conf` 與常用環境變數總表

安裝完成後，`~/.config/workflow/roles.conf` 會保存所有串接鍵（也可透過環境變數臨時覆寫）：

| `roles.conf` 鍵 | 對應環境變數（優先度高於 `roles.conf`） | 說明 |
|---|---|---|
| `rag_harness_root` | `WORKFLOW_RAG_HARNESS_ROOT` | `rag-harness` repo 絕對路徑 |
| `rag_db_path` | `WORKFLOW_RAG_DB` | `rag-harness` SQLite 索引檔絕對路徑 |
| `ac_root` | `WORKFLOW_AC_ROOT` | `agent-context-mcp-server` repo 絕對路徑 |
| `ac_python` | `WORKFLOW_AC_PYTHON` | Python 3.13+ `.venv` 直譯器絕對路徑（禁用系統 Python） |
| `ac_config_dir` | `WORKFLOW_AC_CONFIG_DIR` | 共用 `config/` 目錄路徑 |
| `ac_local_config` | `WORKFLOW_AC_LOCAL_CONFIG` | 本機 `sources.local.yaml` 路徑 |
| — | `WORKFLOW_CONFIG` / `WORKFLOW_HOME` | 覆寫 `roles.conf` 路徑或 home 基準 |
| — | `WORKFLOW_LANG` | 覆寫 CLI 顯示語系（`zh-TW` 或 `en`） |
| — | `WORKFLOW_DISABLE_MCP_ISOLATION` | 設為 `1` 時停用未啟用 RAG/AC 下的冷啟動 MCP 隔離 |
| — | `WORKFLOW_AC_DOCTOR_TIMEOUT` | `workflow/install.sh --status` 呼叫 `agent-context doctor` 的逾時秒數（預設 `5`） |
| — | `PYTHONDONTWRITEBYTECODE` | 執行 `bdd-acceptance/tools/ac_trace.py` 時必填設為 `1`，避免 `__pycache__` 破壞乾淨工作目錄檢查 |

---

## 6. 安裝後總驗收

依序執行以下指令，全部顯示正常即完成三方串接：

```bash
# 1. workflow 狀態 + 自動執行 agent-context doctor --json
/bin/bash ~/dev/workflow/install.sh --status

# 2. rag-harness 結構、衛生稽核與入口驗證
bash ~/dev/rag-harness/setup/install.sh --check

# 3. agent-context MCP 註冊狀態
/bin/bash ~/dev/agent-context-mcp-server/install.sh --status

# 4. 煙霧實測兩層唯讀查詢
python3 ~/dev/rag-harness/setup/rag-lib/teamwork/tw_adapter.py explorer \
  --db "$HOME/.local/share/rag-harness/rag.sqlite" \
  --text "FTS5"

~/dev/agent-context-mcp-server/.venv/bin/python -B -m agent_context.cli workflow explorer \
  --text "workflow" \
  --config-dir "$HOME/dev/agent-context-mcp-server/config" \
  --local-config "$HOME/.config/agent-context/sources.local.yaml"
```

> [!TIP]
> 若要驗證各 repo 內建完整測試套件，可分別執行：
> - `workflow`：`/bin/bash ~/dev/workflow/tests/run-all.sh`
> - `rag-harness`：`bash ~/dev/rag-harness/setup/rag-lib/tests/run_rag_all.sh`
> - `agent-context-mcp-server`：`~/dev/agent-context-mcp-server/.venv/bin/python ~/dev/agent-context-mcp-server/scripts/verify_mvp.py`

下一步：前往 [日常開發循環實戰手冊](daily-loop.md)，跟著跑完第一輪完整循環。
