# 完整安裝與多 Agent 配置指南

本指南說明如何從零依序安裝四個 repo（三個核心循環層與選用的 `kev-harness` 旁路層），並透過統一的互動式或非互動式契約將它們串接成冪等、無衝突的完整環境（亦支援各工具獨立運作）。

---

## 1. 環境需求與版本對照

| 工具 | 最低版本 | 用途 |
|---|---|---|
| Bash | 3.2+（macOS 內建 `/bin/bash` 3.2 或 Linux Bash） | 執行三個專案的安裝／卸載與 `workflow` 調度腳本 |
| Git | 2.x（支援 `git switch` 與 `worktree`） | `git-branch-workflow` 分支／worktree 與 commit trailer |
| Python（系統） | 3.9+（純標準函式庫） | 執行 `rag-harness`、`tw_adapter.py`、`bdd-acceptance` 與 L0 閘門 |
| Python（獨立 venv） | **3.13+**（含 `pip`、`venv`、SQLite FTS5） | 專供 `agent-context-mcp-server`（不可指向 `/usr/bin/python3`） |
| AI Agent CLI | 至少安裝 1 套（`agy`、`claude`、`codex`、`pi`） | 擔任 `host`、`planner`、`auditor`、`reviewer` 角色 |

> [!NOTE]
> `workflow` 與 `agent-context-mcp-server` 目前內建四個 Agent Adapter：`agy`（Antigravity）、`claude`（Claude Code）、`codex`（Codex）、`pi`（Pi）。如需接入其他 Agent，可在各自的 `agents.d/` 新增 Adapter 腳本。
>
> **Pi（`pi`）實機驗證範圍說明**：本機以 mock CLI、fixture 與 Node v26 完成離線驗證；真實 Pi CLI 旗標、`settings.json` schema、真實 Pi 載入器與 `pi-subagents` 實機整合相容性**尚未於真實 Pi 環境驗證**。

---

## 2. 推薦目錄規劃

建議把工具 repo 放在同一層工作目錄（下方統一以 `~/dev` 為例，可替換為你的實際目錄）：

```text
~/dev/
├── rag-harness/                 # 專案共享知識層（外圈）
├── agent-context-mcp-server/    # 個人本機記憶層（內圈）
├── workflow/                    # 多 Agent 開發工作流與調度層
└── kev-harness/                 # （選用）本地輕量推論與 L1 旁路層
```

```bash
mkdir -p ~/dev && cd ~/dev
git clone https://github.com/slam0504/rag-harness.git
git clone https://github.com/slam0504/agent-context-mcp-server.git
git clone https://github.com/slam0504/workflow.git
git clone https://github.com/slam0504/kev-harness.git
```

---

## 3. 正確安裝順序（Step 1 → Step 2 → Step 3 → Step 4）

請**務必依序**先裝兩個知識層，再裝 `workflow`，最後視需求安裝選用的 `kev-harness`；這樣各工具就能在串接時自動偵測既有設定並收斂為零衝突狀態。

### 統一互動式串接與獨立運作契約

四個儲存庫的安裝腳本（`rag-harness/setup/install.sh`、`agent-context-mcp-server/install.sh`、`workflow/install.sh`、`kev-harness/install.sh`）均實作相同的串接契約：

1. **互動提問與預設選項**：於 TTY 互動執行且未傳入互斥旗標時，固定顯示提問「`是否串接其他工具（是／否）`」，**預設為「否（獨立運作）」**（直接按 `Enter`、`否`、`n`、`no` 皆視為否）：
   - **選「是」**：依優先序（明確 CLI 旗標 ＞ `~/.config/workflow/roles.conf` ＞ 既有 Agent MCP 設定 ＞ 本機候選路徑如 `rag.sqlite`、`sources.local.yaml`）自動偵測既有設定當作預設值，並允許手動覆寫；重跑安裝具冪等性（目標設定檔 SHA-256 不變），不產生衝突。
   - **選「否」**：以**獨立運作**（standalone）模式安裝，**不寫入**任何跨工具串接欄位或跨工具 MCP 設定。
2. **非互動／CI 旗標與向後相容**：
   - `--non-interactive`：絕不阻塞等待標準輸入，預設**嚴格獨立運作**；僅於同時明確傳入 `--link` 或任一串接旗標時才執行串接。
   - `--link`：明確啟用跨工具串接，並依優先序自動補齊偵測到的預設值。
   - `--no-link`：明確強制獨立運作並清除／略過跨工具串接欄位（與 `--link` 或其他串接旗標並用會以 exit `2` 拒絕）。
   - **既有串接旗標 100% 相容**：`--with-rag`、`--rag-db`、`--ac-root`、`--ac-python`、`--ac-config-dir`、`--ac-local-config`（`--ac-*`）皆保留原有語意，且傳入任一即自動視為啟用串接。

---

### Step 1：安裝並初始化 `rag-harness`

#### 選項 A：先用內建範例知識庫快速跑通（推薦首次安裝）

```bash
cd ~/dev/rag-harness

# 1. 以 starter Profile + examples/knowledge 建立 SQLite FTS5 索引
#    預設產出 ~/.local/share/rag-harness/rag.sqlite 與 ~/.rag-harness.json
bash setup/install.sh --init --example

# 2. 建立通用 Router Skill symlink：
#    ~/.claude/skills/rag-harness-router、~/.agents/skills/rag-harness-router 與 ~/.pi/agent/skills/rag-harness-router
#    （會檢查 DB 碰撞、拒絕覆蓋外來／失效連結，並於 read_mcp_db 偵測 .pi/agent/mcp.json；
#      互動執行會提問「是否串接其他工具（是／否）」；非互動串接可加 --link --non-interactive，獨立運作加 --no-link）
bash setup/install.sh --install --link --non-interactive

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

bash setup/install.sh --install --link --non-interactive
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

先確認本機 Python 3.13+ 路徑（例如 `command -v python3.13`）。執行 `agent-context-mcp-server/install.sh` 時，若於互動模式執行會提問 `是否串接其他工具（是／否）`（預設「否（獨立運作）」）；非互動環境請依需求加上 `--link`（啟用跨工具偵測與對齊）或 `--no-link`（嚴格獨立運作）。`--agents` 支援 `agy`、`claude`、`codex`、`pi` 任意混搭（例如 `--agents agy,claude,codex,pi` 或 `--agents pi`）：

```bash
cd ~/dev/agent-context-mcp-server

# 先以 --dry-run 預覽所有將建立的設定與註冊項目
/bin/bash install.sh --non-interactive --link \
  --agents agy,claude,codex \
  --python "$(command -v python3.13)" \
  --scan-root "$HOME/dev" \
  --with-hooks --dry-run

# 確認無誤後正式安裝（建立 .venv、產生 sources.local.yaml、初次 rebuild、註冊 MCP）
/bin/bash install.sh --non-interactive --link \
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
| Claude Hooks | `~/.claude/settings.json` | 寫入 `claude` 的 `PostToolUse` 與 `SessionStart` 兩個 hook（寫檔與開對話時背景更新索引） |
| Pi MCP 與 Extension Hooks | `~/.pi/agent/mcp.json`、`~/.pi/agent/extensions/agent-context-sync.ts` | 註冊 JSON `{"mcpServers": {...}}`；加 `--with-hooks` 時安裝首行帶 `// managed-by: agent-context` 標記之 extension，非阻塞背景啟動 `agent-context reconcile`（遇 `WORKFLOW_READONLY=1` 或 `--no-session` 跳過），納入 per-agent hooks 交易快照與失敗 rollback；無標記之使用者自有檔於安裝與卸載皆拒絕覆寫／刪除 |

---

### Step 3：安裝 `workflow` 並完成三方串接

執行 `workflow/install.sh` 時，若互動選「是」或傳入 `--link`，會自動從既有 `roles.conf`、Agent MCP 設定檔、`~/.local/share/rag-harness/rag.sqlite` 與 `~/.config/agent-context/sources.local.yaml` 讀取預設值並寫入一致設定；若選「否」、傳入 `--no-link` 或僅傳入 `--non-interactive`（不帶 `--link` 與其他串接旗標），則以獨立運作模式安裝，不寫入跨工具欄位與跨工具 MCP 設定。

> [!IMPORTANT]
> **避開 MCP 衝突（exit `4`）的關鍵**：
> `agent-context-mcp-server/install.sh` 寫入 MCP 設定時，參數一律包含 `--config-dir` 與 `--local-config`；而 `workflow/install.sh` 透過 `--link` 自動偵測或手動傳入 `--ac-*` 旗標時，會依優先序對齊兩邊的 `--ac-python`、`--ac-config-dir` 與 `--ac-local-config`。
> 若要手動覆寫參數，**請務必傳入與 Step 2 完全一致的 `--ac-config-dir` 與 `--ac-local-config`**，兩邊設定就會完全一致、零衝突，也能確保未來卸載時 ownership 檢查正確通過。

```bash
cd ~/dev/workflow

# 1. 先預覽完整計畫（零寫入；使用 --link 自動對齊或明確傳入 --with-rag / --rag-db / --ac-*）
/bin/bash install.sh --non-interactive --link \
  --agents agy,claude,codex \
  --with-rag "$HOME/dev/rag-harness" \
  --rag-db "$HOME/.local/share/rag-harness/rag.sqlite" \
  --ac-root "$HOME/dev/agent-context-mcp-server" \
  --ac-python "$HOME/dev/agent-context-mcp-server/.venv/bin/python" \
  --ac-config-dir "$HOME/dev/agent-context-mcp-server/config" \
  --ac-local-config "$HOME/.config/agent-context/sources.local.yaml" \
  --dry-run

# 2. 正式安裝並寫入 ~/.config/workflow/roles.conf
/bin/bash install.sh --non-interactive --link \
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
> 若要以獨立運作模式安裝 `workflow`（不寫入 `rag_*` / `ac_*` 與跨工具 MCP），可執行 `/bin/bash install.sh --non-interactive --no-link --agents agy,claude,codex`。
> 若納入 `pi`（支援 `--agents pi` 與任一 Agent 混搭，如 `--agents agy,claude,codex,pi`），`workflow/install.sh` 額外支援互動選取或透過旗標設定模型家族與各層級模型：
> - `--pi-family <claude|openai|gemini|custom>`：指定模型家族預設值（`custom` 無預設值，未指定 tier 時 fail-loud）。
> - `--pi-tier-high <provider/model>`、`--pi-tier-fast <provider/model>`、`--pi-tier-lite <provider/model>`：寫入 `roles.conf` 的 `pi_tier_high`、`pi_tier_fast`、`pi_tier_lite`（與 `pi_family` 一同持久化）。
> - 執行期解析優先序：`--model` CLI > `WORKFLOW_PI_TIER_{HIGH,FAST,LITE}` > `roles.conf` `pi_tier_*` > `WORKFLOW_PI_FAMILY` > `roles.conf` `pi_family` > 內建預設；`--model` 值須符合 `^[A-Za-z0-9._-]+/[A-Za-z0-9._:-]+$`。
> 若已初始化 `rag-harness`，也可先執行 `bash ~/dev/rag-harness/setup/install.sh --print-workflow-cmd` 取得預填好 `--with-rag` 與 `--rag-db` 的指令片段，再加上 `--ac-*` 旗標。

---

### Step 4：安裝 `kev-harness`（選用，macOS Apple Silicon）

若要啟用本地輕量推論評測與 L1 Shadow 旁路，請先於 `~/dev/kev-harness` 根目錄建立 Python 3.13 `.venv` 並安裝相依（根目錄 `.venv` 供 `scripts/run_all.sh` 的 `pytest` 使用，切勿手動執行 `pip install kev`），再執行頂層 `bash ~/dev/kev-harness/install.sh` 負責串接設定與呼叫 `scripts/install_kev.sh`／`scripts/install_laya.sh`：

| 旗標 | 說明 |
|---|---|
| `--link` | 明確啟用跨工具串接，自動偵測並寫入 `config/roots.local.json` |
| `--no-link` | 強制以獨立運作模式安裝，不建立也不修改既有 `config/roots.local.json` |
| `--non-interactive` | 非互動模式（預設獨立運作，搭配 `--link` 或 `--workflow-root`/`--rag-root`/`--ac-root` 時才寫入串接） |
| `--status` | 唯讀檢查安裝、相依工具與 `config/roots.local.json` 狀態 |
| `--skip-deps` | 跳過 `install_kev.sh` 與 `install_laya.sh` 相依安裝，僅執行設定檢查或串接更新 |

```bash
cd ~/dev/kev-harness
uv venv --python python3.13 .venv
uv sync --extra dev

# 互動式安裝（依「是否串接其他工具（是／否）」提示決定是否寫入 roots.local.json）
bash ~/dev/kev-harness/install.sh

# 非互動式安裝並啟用跨工具串接（獨立模式請改用 --no-link）
bash ~/dev/kev-harness/install.sh --non-interactive --link

# 僅更新跨工具串接設定而不重跑相依下載
bash ~/dev/kev-harness/install.sh --non-interactive --link --skip-deps

# 唯讀檢查安裝與串接狀態
bash ~/dev/kev-harness/install.sh --status
```

---

## 4. 多 Agent 配置模式（4-Agent / 3-Agent / 2-Agent / 1-Agent）

`workflow/install.sh` 會依 `--agents` 自動決定預設角色分工（也可用 `--host`、`--planner`、`--auditor`、`--reviewer` 手動覆寫，並支援加入 `pi` 混搭或單獨使用 `--agents pi`）：

| 模式 | `--agents` | `host` | `planner` | `auditor`（兼 `reviewer`） | 隔離模式說明 |
|---|---|---|---|---|---|
| **3-Agent（推薦）** | `agy,claude,codex` | `agy` | `claude` | `codex` | 三角分工，Planner 與 Auditor 皆為獨立唯讀 CLI |
| **4-Agent / Pi 混搭** | `agy,claude,codex,pi`（或含 `pi` 混搭） | 依預設或 `--host` | 依預設或 `--planner` | 依預設或 `--auditor` | Pi 角色依設定採 `external-cli`（`pi -p --no-session --tools read,grep,find,ls`）或 `host-subtask`（exit `5`，搭配 `pi-subagents`） |
| **2-Agent** | `claude,codex` | `claude` | `claude`（fresh） | `codex` | Planner 另起全新唯讀行程，Auditor 跨 Agent 獨立把關 |
| **2-Agent** | `agy,codex` | `agy` | `agy`（host-subtask） | `codex` | Planner 採獨立唯讀子任務，Auditor 走 Codex 唯讀 CLI |
| **2-Agent** | `agy,claude` | `agy` | `agy`（host-subtask） | `claude` | Planner 採獨立唯讀子任務，Auditor 走 Claude 唯讀 CLI |
| **1-Agent** | 僅 `claude`、`codex` 或 `pi`（`external-cli`） | 同一 Agent | 同一 Agent（fresh） | 同一 Agent（fresh） | 強制獨立唯讀行程，禁止 `--resume` 自我審查；`pi` 設為 `host-subtask` 時改走 exit `5` + `pi-subagents` 獨立唯讀子任務 |
| **1-Agent** | 僅 `agy` | `agy` | `agy`（host-subtask） | `agy`（host-subtask） | `wf-dispatch.sh` 保留 prompt 檔並回傳 exit `5`，由 Host 開獨立唯讀子任務 |

### 各 Agent 的設定檔與 Skills 目錄對照

| Agent ID | Skills 目錄（相對 `$HOME`） | MCP 設定檔（相對 `$HOME`） | 格式 | 串接模式下註冊的 MCP Server 名稱 |
|---|---|---|---|---|
| `agy` | `.agents/skills` | `.gemini/config/mcp_config.json` | JSON | `ai-harness-rag`、`agent-context` |
| `claude` | `.claude/skills` | `.claude.json` | JSON | `ai-harness-rag`、`agent-context` |
| `codex` | `.agents/skills` | `.codex/config.toml` | TOML | `ai-harness-rag`、`agent-context` |
| `pi` | `.pi/agent/skills` | `.pi/agent/mcp.json` | JSON（`mcpServers`） | `ai-harness-rag`、`agent-context` |

> [!NOTE]
> - 選擇**獨立運作**（互動回答「否」、`--no-link`，或未帶串接旗標的 `--non-interactive`）時，各工具僅安裝自身 Skills／本地設定，**不寫入**跨工具 `ai-harness-rag` / `agent-context` MCP 條目。
> - 選擇**串接**（互動回答「是」、`--link`，或傳入 `--with-rag` / `--rag-db` / `--ac-*`）時，各安裝腳本會依既有設定自動對齊參數，確保重複執行時各 Agent 的 MCP 設定檔 SHA-256 保持一致、零衝突。
> - `rag-harness/setup/install.sh --install` 會將 `rag-harness-router` 連結至 `~/.claude/skills`、`~/.agents/skills` 與 `~/.pi/agent/skills`（並檢查 DB 碰撞、拒絕覆蓋外來／失效連結，以及於 `read_mcp_db` 偵測 `.pi/agent/mcp.json`）。因為 `agy` 與 `codex` 共用 `~/.agents/skills`，四種 Agent 都能直接載入。

---

## 5. `roles.conf` 與常用環境變數總表

安裝完成後，`~/.config/workflow/roles.conf` 會保存所有串接鍵（僅於選擇串接、`--link` 或傳入 `--with-rag`／`--rag-db`／`--ac-*` 時寫入；若為獨立運作模式或傳入 `--no-link`，則保留純工作流角色設定並清除跨工具欄位）。也可透過環境變數臨時覆寫：

| `roles.conf` 鍵 | 對應環境變數（優先度高於 `roles.conf`） | 說明 |
|---|---|---|
| `rag_harness_root` | `WORKFLOW_RAG_HARNESS_ROOT` | `rag-harness` repo 絕對路徑 |
| `rag_db_path` | `WORKFLOW_RAG_DB` | `rag-harness` SQLite 索引檔絕對路徑 |
| `ac_root` | `WORKFLOW_AC_ROOT` | `agent-context-mcp-server` repo 絕對路徑 |
| `ac_python` | `WORKFLOW_AC_PYTHON` | Python 3.13+ `.venv` 直譯器絕對路徑（禁用系統 Python） |
| `ac_config_dir` | `WORKFLOW_AC_CONFIG_DIR` | 共用 `config/` 目錄路徑 |
| `ac_local_config` | `WORKFLOW_AC_LOCAL_CONFIG` | 本機 `sources.local.yaml` 路徑 |
| `pi_family` | `WORKFLOW_PI_FAMILY` | Pi 模型家族預設（`claude`、`openai`、`gemini`、`custom`） |
| `pi_tier_high` | `WORKFLOW_PI_TIER_HIGH` | Pi `high` 層級模型（`<provider>/<model>`） |
| `pi_tier_fast` | `WORKFLOW_PI_TIER_FAST` | Pi `fast` 層級模型（`<provider>/<model>`） |
| `pi_tier_lite` | `WORKFLOW_PI_TIER_LITE` | Pi `lite` 層級模型（`<provider>/<model>`） |
| — | `WORKFLOW_PI_MCP_AVAILABLE` | 設為 `0` 或 `1` 時覆寫 `wf_pi_mcp_available` 五段 MCP 可用性判定 |
| — | `WORKFLOW_CONFIG` / `WORKFLOW_HOME` | 覆寫 `roles.conf` 路徑或 home 基準 |
| — | `WORKFLOW_LANG` | 覆寫 CLI 顯示語系（`zh-TW` 或 `en`） |
| — | `WORKFLOW_DISABLE_MCP_ISOLATION` | 設為 `1` 時停用未啟用 RAG/AC 下的冷啟動 MCP 隔離 |
| — | `WORKFLOW_AC_DOCTOR_TIMEOUT` | `workflow/install.sh --status` 呼叫 `agent-context doctor` 的逾時秒數（預設 `20`） |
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

# 4. （若已安裝 kev-harness）檢查跨工具串接與相依狀態
bash ~/dev/kev-harness/install.sh --status

# 5. 煙霧實測兩層唯讀查詢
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
> - `kev-harness`：`KEV_HARNESS_PRIVATE_DIR="" bash ~/dev/kev-harness/scripts/run_all.sh --public`
> - `ai-agent-loop`（安裝文件檢核）：`bash tests/test_docs_install_flow.sh`

下一步：前往 [日常開發循環實戰手冊](daily-loop.md)，跟著跑完第一輪完整循環。
