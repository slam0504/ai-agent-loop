# ai-agent-loop

整合五個開源專案建立類人腦認知分工與離線可驗證開發循環，讓工程師與 AI Coding Agent 共享團隊長期知識、個人工作記憶、獨立審查工作流、本地快直覺旁路評測與前額葉多步推演／睡眠蒸餾閉環（完整設計見 [架構與循環體系詳解](docs/architecture.md)）。

狀態：維護中

## 功能

- [x] 串接五專案類人腦認知分工（Wave 1：`workflow`、`rag-harness`、`agent-context-mcp-server` 與統一唯讀總控 `scripts/loop-ctl.sh` 已上線；Wave 2：`kev-harness`、`mcts-dual-system` 離線學習與切分管線已落地，線上 L1 流量仍鎖定於 Shadow 階段）
- [x] 提供 Explorer、Planner、Builder、Auditor／Reviewer 與 Sentinel 五角色對齊的唯讀知識檢索契約
- [x] 強制透過獨立唯讀行程或獨立子任務執行規劃與審計，防止同對話自我審查
- [x] 整合 BDD 紅燈規格追溯與 Git Worktree 隔離開發，在合併前執行 L0 確定性閘門檢查（含 `l0-triage.py` 動態分流與 `l0-circuit-breaker.py` 3 次連敗唯讀熔斷建議）
- [x] 支援開發結案後的雙層回饋閉環：外圈經 `rag_queue.py`（`list|show|approve --confirm|reject|repair-index`）人工核准並原子重建多語料索引，內圈經 `memory_lifecycle.cli` 唯讀偵測過期／衝突並萃取 `W001`–`W008` 草稿候選
- [x] 內建 Antigravity（AGY）、Claude Code、Codex 與 Pi（`pi`）四種 Agent 適配，支援 4/3/2/1-Agent 配置並可透過 `agents.d/` 擴充（`pi` 支援 `external-cli` 與 `host-subtask`／`pi-subagents` 雙隔離模式，於 `agent-context` `--with-hooks` 下安裝 `~/.pi/agent/extensions/agent-context-sync.ts`；目前僅以 mock CLI、fixture 與 Node v26 離線驗證，真實 Pi CLI 旗標、`settings.json` schema、真實 Pi 載入器與 `pi-subagents` 實機整合相容性尚未於真實 Pi 環境驗證）
- [x] 整合統一唯讀控制面與離線認知儀表板 [`scripts/loop-ctl.sh`](scripts/loop-ctl.sh)（`status|doctor|pending|dashboard`、`--no-link`、`--json`、`--out .scratch/dash.html`；自動探測 `~/.local/share/rag-harness/staging` 預設暫存目錄並受 `LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1` 隔離，且支援 Wave 2 唯讀校準遙測 `calibration_telemetry`：`available | unavailable | public_forced | unknown | standalone`，採固定 `dir_fd` + `O_NOFOLLOW` 與 1 MiB 上限）與 `pre-audit-pending.sh` 非阻擋四態浮出（`N | 0 | unavailable | unknown (<reason>)`）
- [ ] 線上開放 L1 快直覺正式流量（Wave 2 離線鏈路已於 M11–M14 落地：`--save-shadow-observations` -> `.private/`、`export_kevh.py` 蒸餾橋接與 `bridge_import.py` 零洩漏切分，`mcts-dual-system` 已補齊 `active` 模式執行期強制晉升閘門 `--promotion-report` 與 `ShadowGate.assert_active_promotion()`；線上正式流量仍受 `shadow_only: true`、`assert_l1()`（僅限 `WF-01/03/08/12/15`）、`KevhRedlineGuard` 與 `ECE <= 0.05` 校準門檻鎖定，待真實流量校準與回滾驗證後才開放）

五專案角色分工與人腦認知對照如下（As-Is／To-Be 實況與紅線細節見 [docs/architecture.md](docs/architecture.md)）：

| 專案 | 角色定位／人腦認知對照 | 核心職責 | 執行環境 |
|---|---|---|---|
| **[workflow](https://github.com/slam0504/workflow)** | 編排與護欄層（邏輯與執行控制／規則護欄） | 多 Agent 協作（`teamwork-workflow`）、Worktree 平行開發與獨立審查（`git-branch-workflow`）、BDD 規格驗收（`bdd-acceptance`）與唯讀調度（`wf-dispatch.sh`） | Bash 3.2+、Git 2、Python 3.9+ |
| **[rag-harness](https://github.com/slam0504/rag-harness)** | 專案共享知識層（深層語意長期記憶／大腦皮質） | 零依賴 SQLite FTS5 離線 RAG、來源 SHA-256 出處核對（`rag_verify`）、草稿回寫守門（`W001`–`W008`）與五角色轉接（`tw_adapter.py`） | Python 3.9+（純標準函式庫） |
| **[agent-context-mcp-server](https://github.com/slam0504/agent-context-mcp-server)** | 本機記憶檢索層（表層工作與情節記憶／海馬迴） | 本機可重建 FTS5 索引，整合個人記憶、Plans／Specs 與 `.remember/` 日誌，提供唯讀 MCP（`search_context`、`get_context`）與工作流查詢 CLI | Python 3.13+（獨立 `.venv`） |
| **[kev-harness](https://github.com/slam0504/kev-harness)** | 本地輕量推論與 L1 旁路層（快思考直覺反射／System 1） | 離線推論評測（`kev`／`laya`）、ECE 校準與棄權門檻、`sandbox-exec` + `lsof` 零外聯沙盒、L0／L2 紅線守門（`assert_l1`）、`shadow_only: true` 旁路觀測與公開／私密本地掛載 | macOS Apple Silicon arm64、Python 3.13（`uv` `.venv`）、Node.js 26 |
| **[mcts-dual-system](https://github.com/slam0504/mcts-dual-system)** | 多步沙盤推演與睡眠蒸餾層（前額葉 System 2 × System 1） | 承接 L2 複雜規劃（如 `WF-09`）的外層 MCTS 推演，匯出 `.private/` 軌跡執行 `Expert Iteration`／`DPO` 蒸餾並以 `LoRA` 回流快直覺 | Python 3.11+（獨立執行環境，無互動式 `install.sh`） |

串接後的「單次開發驗證主循環」、「內外雙層回饋閉環」與「選用 L1 本地推論旁路」架構如下：

![ai-agent-loop 四專案開發驗證循環、雙層回饋閉環與 kev-harness Shadow 旁路架構圖](assets/architecture.png)

單次開發驗證主循環與雙閉環的運作流程分為四步：

1. **做之前先查（唯讀）**：Explorer 與獨立 Planner 同時查詢 `rag-harness`（團隊正式裁示）與 `agent-context`（個人跨專案記憶），單點萃取成 `constraints.md` 與 `context-map.md`。
2. **做的時候受控（隔離＋驗收）**：`bdd-acceptance` 先釘住規格與紅燈 commit，`git-branch-workflow` 用獨立 worktree 施工，Builder 開工前預檢引用文件沒有過期或被竄改。
3. **做完獨立把關（唯讀＋L0 閘門）**：`wf-dispatch.sh` 強制隔離獨立 Auditor／Reviewer，同時依序注入 RAG 與 AC 唯讀指引，由 `l0-audit-gates.py` 確認 `[ac:...]` 皆已登記、無 `SOURCE_HASH_MISMATCH`、無未授權寫回。
4. **結案雙層回流（複利循環）**：外圈由 `sentinel` 檢查 `W001`–`W008` 並經人工核准後重建 `rag.py index`；內圈由 Claude Hooks 或 `agent-context reconcile` 更新本機 `index.db`。

此外，選用的 `kev-harness` 旁路層會透過 `assert_l1()` 與 `KevhRedlineGuard`（整合測試帶 `--require-kevh`）鎖定 L0／L2 紅線，將 L1 限制於 `WF-01/03/08/12/15` 且嚴禁下放 L0 確定性閘門；在 `sandbox-exec` + `lsof` 零外聯沙盒下通過 `ECE <= 0.05` 與 `abstain_rate <= 0.35` 門檻後，僅以 `shadow_only: true` 旁路觀測並可透過 `KEVH_L1_ENABLED=0` 即時回滾。當遇到 L2 複雜規劃（如 `WF-09`）時，則交由 `mcts-dual-system`（前額葉 System 2）執行外層 MCTS 多步推演，透過 `--save-shadow-observations`（經 `overlay.require_private_dir(..., strict=True)` 寫入 `.private/`）、`export_kevh.py` 與 `kev-harness` 的 `bridge_import.py` 完成離線蒸餾與零洩漏切分閉環（線上 L1 流量仍維持鎖定，未開放正式流量）。

### Wave 1 / Wave 2 五維度認知能力與 12 項反退化門檻

- **Wave 1（M1–M10，已上線）**：
  - **感受（Sensation / Salience / Pain）**：`l0-triage.py` 動態風險分流（`triage_misroute_rate <= 0.1`、`triage_high_risk_downgrade_max == 0`，非法降級 exit `2`）與 `l0-circuit-breaker.py` 連續 `3` 次失敗痛覺熔斷（exit `1`、寫 trace 至 `.scratch/`、只建議不自動中止、`circuit_breaker_false_positive_rate <= 0.05`）。
  - **經驗（Experience）**：`rag_queue.py list|show|approve --confirm|reject|repair-index`（`approval_queue_surface_rate == 1.0`；核准後進入 `promoted_index_pending`，需經 manifest／`--corpora-config` 原子重建維持 `multi_corpus_rebuild_integrity == 1.0`）與 `pre-audit-pending.sh` 非阻擋四態浮出（`N | 0 | unavailable | unknown (<reason>)`）。
  - **記憶（Memory）**：`agent-context` `memory_lifecycle.cli` 唯讀過期／衝突偵測（`stale_conflict_detection_recall >= 0.9`）與 `W001`–`W008` 草稿候選（`draft_candidate_valid_rate >= 0.9`），唯讀期零寫回且鎖定 `auto_hint.mode: "off"`。
- **Wave 2（M11–M14，離線管線落地、線上 L1 鎖定）**：
  - **反射（Reflex）**：`ece_calibrated <= 0.05`、`abstain_rate <= 0.35`、`system1_calls_after_rollback == 0`（僅限 `WF-01/03/08/12/15`，`shadow_only: true`）。
  - **學習（Learning）**：`shadow_obs_persistence_rate == 1.0`（分母為有效 `Choice` 觀測列）、`distill_bridge_schema_pass_rate == 1.0`、`split_zero_leakage == true`。所有 12 項指標遇空樣本或分母為 `0` 一律 **fail-closed（exit `1`）**，完整定義與退出碼契約（`0/1/2/3/4/64`）見 [docs/architecture.md](docs/architecture.md)。

## 使用技術

- **Shell**：Bash 3.2+（支援 macOS `/bin/bash` 3.2 與 Linux Bash）
- **版本控制**：Git 2（支援 `git switch`、`worktree` 與 commit trailer）
- **系統直譯器**：Python 3.9+（供 `rag-harness`、`tw_adapter.py`、`bdd-acceptance` 與 L0 閘門使用）
- **獨立虛擬環境**：Python 3.13+（含 `pip`、`venv`，供 `agent-context-mcp-server` 建立 `.venv`）
- **本機資料庫與檢索**：SQLite 3（FTS5 全文檢索與 SHA-256 來源核對）
- **協定介面**：MCP（JSON-RPC 2.0 stdio，提供 `ai-harness-rag` 與 `agent-context` 唯讀服務）
- **架構視覺化**：Mermaid（繪製雙層知識閉環、開發循環與旁路架構圖）
- **本地輕量推論與沙盒（選用）**：`uv`（Python 3.13 虛擬環境）、Node.js 26 / `@receptron/laya`（ONNX Runtime）、`jaredpalmer/kev`（MLX），搭配 macOS `sandbox-exec` 與 `lsof` 零外聯沙盒

## 安裝與執行

### 環境需求

- macOS `/bin/bash` 3.2+ 或 Linux Bash 4+
- Git 2.23+（需支援 `git switch` 與 `git worktree`）
- Python 3.9+（純標準函式庫，供 `rag-harness` 與 `workflow` 腳本執行）
- Python 3.13+（供 `agent-context-mcp-server` 與 `kev-harness` 建立獨立 `.venv`）
- 支援 FTS5 模組的 SQLite 3（隨 Python 3.9+／3.13+ 內建）
- 至少安裝 1 套支援的 AI Agent CLI（`agy`、`claude`、`codex` 或 `pi`）
- 選用 `kev-harness` 時：macOS（Apple Silicon arm64，供 MLX 推論與 `sandbox-exec` 網路隔離使用）、Node.js 26、`uv` 與 `npm`

### 安裝步驟

假設將四個專案 clone 到同一個工作目錄（例如 `~/dev`），並以同時啟用 `agy,claude,codex` 為例；若只使用其中一或兩套 Agent（或加入 `pi` 進行混搭，如 `--agents agy,claude,codex,pi` 或單獨 `--agents pi`），請調整 `--agents` 參數。請務必依序安裝兩個知識層，再安裝 `workflow`，最後視需求安裝選用的 `kev-harness`。

> [!NOTE]
> **Pi（`pi`）實機驗證範圍說明**：`pi` 適配的安裝、MCP 註冊（`~/.pi/agent/mcp.json`）、`agent-context-sync.ts` Extension Hooks、Skill 連結（`~/.pi/agent/skills/rag-harness-router`）與 `wf-dispatch.sh` 降級預取目前以 mock CLI、fixture 與 Node v26 完成離線驗證；真實 Pi CLI 旗標、`settings.json` schema、真實 Pi 載入器與 `pi-subagents` 實機整合相容性**尚未於真實 Pi 環境驗證**。

#### 統一互動式與非互動式串接模式

四個專案的安裝腳本（`rag-harness/setup/install.sh`、`agent-context-mcp-server/install.sh`、`workflow/install.sh`、`kev-harness/install.sh`）皆遵循統一的跨工具串接契約：

- **互動模式（TTY）**：安裝時固定提問「`是否串接其他工具（是／否）`」，**預設為「否（獨立運作）」**（直接按 `Enter` 亦視為「否」）：
  - 選「**是**」：依優先序（明確旗標 ＞ `roles.conf` ＞ 既有 MCP 設定 ＞ 候選路徑探測，如 `rag.sqlite`、`sources.local.yaml`）自動偵測本機既有設定檔作為預設值，並允許手動覆寫；重跑安裝具冪等性（目標檔 SHA-256 不變）且不產生 MCP 衝突。
  - 選「**否**」：以**獨立運作**模式完成安裝，不寫入任何跨工具串接欄位或跨工具 MCP 設定。
- **非互動／CI 模式旗標**：
  - `--non-interactive`：絕不阻塞等待輸入，預設嚴格採「獨立運作」模式；僅在同時明確傳入 `--link` 或既有串接旗標時才執行串接。
  - `--link`：明確啟用跨工具串接，並依優先序自動補齊偵測到的本機預設值。
  - `--no-link`：明確強制「獨立運作」模式並清除／不寫入跨工具串接欄位（與 `--link` 及其他串接旗標互斥）。
  - **既有旗標完全相容**：持續支援 `--with-rag`、`--rag-db`、`--ac-root`、`--ac-python`、`--ac-config-dir`、`--ac-local-config`（`--ac-*`）；傳入任一串接旗標即視為啟用串接。

#### 1. 取得四個開源專案

建立共用工具目錄並 clone 四個儲存庫：

```bash
mkdir -p ~/dev && cd ~/dev
git clone https://github.com/slam0504/rag-harness.git
git clone https://github.com/slam0504/agent-context-mcp-server.git
git clone https://github.com/slam0504/workflow.git
git clone https://github.com/slam0504/kev-harness.git
```

#### 2. 安裝與初始化 `rag-harness`

先以內建 starter 範例建立 SQLite FTS5 索引（預設寫入 `~/.local/share/rag-harness/rag.sqlite`），再透過 `rag-harness/setup/install.sh` 建立通用 Router Skill symlink（含 `~/.claude/skills/rag-harness-router`、`~/.agents/skills/rag-harness-router` 與 `~/.pi/agent/skills/rag-harness-router`）並驗證入口完整性（互動執行會提問 `是否串接其他工具（是／否）`；非互動串接請加上 `--link --non-interactive`，獨立運作則可加 `--no-link`）：

```bash
cd ~/dev/rag-harness
bash setup/install.sh --init --example
bash setup/install.sh --install --link --non-interactive
bash setup/install.sh --check
```

#### 3. 安裝與初始化 `agent-context-mcp-server`

透過 `agent-context-mcp-server/install.sh` 建立獨立的 Python 3.13+ `.venv`、產生 `~/.config/agent-context/sources.local.yaml`、執行初次索引重建並註冊 MCP（使用 Claude Code 或 Pi 時建議保留 `--with-hooks`：Claude 寫入 `~/.claude/settings.json`，Pi 安裝 `~/.pi/agent/extensions/agent-context-sync.ts` 與註冊 `~/.pi/agent/mcp.json`）。互動模式可依提示決定是否串接，非互動／CI 環境欲啟用串接請加 `--link`（未加 `--link` 的 `--non-interactive` 預設為獨立運作，也可明確傳入 `--no-link`）：

```bash
cd ~/dev/agent-context-mcp-server
/bin/bash install.sh --non-interactive --link \
  --agents agy,claude,codex \
  --python "$(command -v python3.13)" \
  --scan-root "$HOME/dev" \
  --with-hooks --backup
/bin/bash install.sh --status
```

#### 4. 安裝 `workflow` 並完成三方串接

執行 `workflow/install.sh` 時，若於互動模式選「是」或於非互動模式傳入 `--link`，會自動依序偵測既有 `roles.conf`、MCP 設定、`rag.sqlite` 與 `sources.local.yaml` 填入預設值；若傳入 `--no-link`（或未帶串接旗標的 `--non-interactive`）則以獨立運作模式安裝。若納入 `pi`，可指定 `--pi-family <claude|openai|gemini|custom>` 與 `--pi-tier-high`／`--pi-tier-fast`／`--pi-tier-lite <provider/model>`（或透過互動選取設定）。需手動指定或覆寫路徑時，可搭配 `--with-rag`、`--rag-db` 與一致的 `--ac-*` 旗標（特別是 `--ac-config-dir` 與 `--ac-local-config`，避免兩邊產生的 MCP `args` 不一致而觸發 exit `4` 衝突）：

```bash
cd ~/dev/workflow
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

#### 5. 安裝與初始化 `kev-harness`（選用，macOS Apple Silicon）

若要啟用本地輕量推論評測與 L1 Shadow 旁路，請先在 `~/dev/kev-harness` 根目錄以 `uv` 建立 Python 3.13 `.venv` 並同步相依（根目錄 `.venv` 供 `run_all.sh` 的 `pytest` 使用；切勿執行 `pip install kev`，PyPI 上的 `kev` 為無關的舊版套件），再執行頂層 `bash ~/dev/kev-harness/install.sh` 負責串接設定與呼叫 `install_kev.sh`／`install_laya.sh`（首次建置需聯網下載套件與權重，之後推論與訓練全程離線）：

- 互動模式會提問 `是否串接其他工具（是／否）`（預設「否（獨立運作）」）；選「是」時自動偵測並寫入 `config/roots.local.json`。
- 常用旗標：`--link`（啟用跨工具串接）、`--no-link`（強制獨立運作）、`--non-interactive`（非互動預設獨立）、`--status`（唯讀檢查安裝與 `roots.local.json` 狀態）、`--skip-deps`（跳過相依權重安裝，僅更新串接設定）。

```bash
cd ~/dev/kev-harness
uv venv --python python3.13 .venv
uv sync --extra dev

# 非互動並啟用跨工具串接（獨立運作請改用 --no-link）
bash ~/dev/kev-harness/install.sh --non-interactive --link

# 僅檢查或更新串接狀態而不重裝套件
bash ~/dev/kev-harness/install.sh --status
```

#### 6. 驗證全部串接就緒

依序檢查 `workflow` 設定與 `agent-context doctor`、`rag-harness` 索引入口以及各 Agent 的 MCP 註冊狀態：

```bash
/bin/bash ~/dev/workflow/install.sh --status
bash ~/dev/rag-harness/setup/install.sh --check
/bin/bash ~/dev/agent-context-mcp-server/install.sh --status
```

若已安裝選用的 `kev-harness`，可再執行 `kev-harness/install.sh --status` 與純公開模式一鍵驗收（不需要任何本機私密資料夾或私密基準檔）：

```bash
bash ~/dev/kev-harness/install.sh --status
KEV_HARNESS_PRIVATE_DIR="" bash ~/dev/kev-harness/scripts/run_all.sh --public
```

全部檢查通過後重啟 AI Agent CLI 或 IDE，即可在各 Agent 中載入 `ai-harness-rag`、`agent-context` 兩個唯讀 MCP Server 以及對應的工作流 Skills。

#### 7. `mcts-dual-system` CLI 摘要（選用，L2 推演與睡眠蒸餾）

> **注意**：`mcts-dual-system` 目前**不提供互動式 `install.sh`**，也不納入上方四套安裝腳本串接清單；需要執行 L2 多步推演或離線蒸餾時，請直接以其 Python CLI 啟動（細節見 [docs/architecture.md](docs/architecture.md)，完整參數請見 `mcts-dual-system` README）：

```bash
# 執行 System 2 MCTS 沙盤推演（必填 --goal、--system2-url；可選雙層唯讀記憶 --memory-rag --memory-ac，加 --require-memory 為 fail-closed；當 --config 設為 mode="active" 時 --promotion-report <path> 為必填，fail-closed）
python -m mcts_engine run --goal "<目標描述>" --system2-url http://127.0.0.1:8000 \
  --memory-rag --memory-ac --memory-timeout 10 --require-memory

# 匯出 .private/ 蒸餾資料（必填 --trajectories、--task-map）
python -m mcts_engine export --trajectories .private/trajectory-tree-main.json --task-map .private/task-map.json

# 校準門檻並產出報告（必填 --observations；選填 --labels 指定獨立二元結果真值）
python -m mcts_engine calibrate --observations .private/observations.jsonl --labels .private/labels.json
```

## 使用方式

安裝完成後，日常開發會依「Explorer 單點萃取 → Planner 獨立唯讀規劃 → Builder + BDD + Worktree 隔離實作 → Auditor／Reviewer 獨立唯讀審計與 L0 閘門 → 外圈知識與內圈記憶雙向回流」的節奏運行。進階操作與排錯步驟分別收錄於四份指南文件：

| 文件 | 內容重點 | 適合何時閱讀 |
|---|---|---|
| **[架構與循環體系詳解](docs/architecture.md)** | 雙層知識邊界、五角色串接契約、`wf-dispatch.sh` 注入順序與 L0 閘門、內外雙閉環設計 | 想完整理解五專案如何互補與防漂移 |
| **[完整安裝與多 Agent 配置指南](docs/installation.md)** | 3/2/1-Agent 角色分工表、自訂知識庫 Profile、MCP 冪等避坑、`roles.conf` 與環境變數總表 | 初次安裝、換機器或客製路徑／Profile |
| **[日常開發循環實戰手冊](docs/daily-loop.md)** | 依階段實作一個完整任務：Explorer → Planner → BDD／Worktree／Builder → Auditor／Reviewer → 知識與記憶雙回流 | 裝好之後，準備實際跑第一輪開發循環 |
| **[健康檢查、排錯與安全卸載](docs/troubleshooting.md)** | 統一退出碼對照（`0/1/2/3/4/5/64`）、常見錯誤與解法、安全卸載 3 步驟與殘留清理 | 遇到報錯、環境異常或需要移除整套工具 |

日常懷疑索引過期或想執行唯讀控制面、四態待審浮出、互動式離線認知儀表板或跨倉離線驗收時，可使用 [`scripts/loop-ctl.sh`](scripts/loop-ctl.sh)（搭配純標準庫渲染模組 [`scripts/loop_dashboard_hud.py`](scripts/loop_dashboard_hud.py)）與 `tests/` 自動化測試套件。

執行 `bash scripts/loop-ctl.sh dashboard --out .scratch/dash.html --json` 會產出零外部 CDN、單檔自包含的 **Cyberpunk Neural Cognitive HUD** 離線儀表板（含五維度互動 SVG 神經拓撲、5 組微視覺化、右側診斷抽屜與 150ms 亂碼解碼、`ALL / AS-IS ACTIVE / SHADOW SIM` 切換器、右下唯讀終端機與底部 Pending RAG Approvals 警戒列；支援 `prefers-reduced-motion` 與嚴格 XSS／本機路徑遮蔽）：

![ai-agent-loop 離線賽博龐克神經認知儀表板（Cyberpunk Neural Cognitive HUD）](assets/dashboard-hud.png)

其中 `loop-ctl.sh status --json` 會自動探測預設 staging 目錄 `~/.local/share/rag-harness/staging`（可由 `LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1` 隔離）並於 Wave 2 子系統附帶唯讀 `calibration_telemetry`；跨倉測試腳本則採可攜式 `resolve_ac_python()` 解析直譯器（優先序 `WAVE1_AC_PYTHON > WORKFLOW_AC_PYTHON > roles.conf > .venv`，無可用直譯器時 fail-closed）。

### 路由與熔斷遙測（唯讀總控 × `workflow` 日常入口）

- **唯讀旗標與環境變數**：`scripts/loop-ctl.sh`（`status`／`dashboard`）支援 `--routing-telemetry <file>`、`--routing-telemetry-root <dir>` 與環境變數 `LOOP_CTL_ROUTING_TELEMETRY`、`LOOP_CTL_ROUTING_TELEMETRY_ROOT`（搭配 `O_NOFOLLOW`、1 MiB 檔案上限與路徑遮蔽，且禁止 `--out` 覆寫遙測來源）；未提供 `--routing-telemetry-root` 與 `LOOP_CTL_ROUTING_TELEMETRY_ROOT` 時，讀取邊界預設嚴格限縮於 `<ai-agent-loop-repo>/.scratch/`（欲讀取其他授權 `<run-dir>` 須顯式指定 `--routing-telemetry-root` 或 `LOOP_CTL_ROUTING_TELEMETRY_ROOT`，邊界外路徑回報 `unknown` / `path_escape`）。
- **四態語意與 `null` 契約**：`routing_telemetry.state` 區分為 `available`（合法檔案與 0 行空檔輸出實測或 `0`）、`unavailable`（未配置或缺檔）、`unknown`（毀損、超限、非白名單鍵、違規降級、`executed_abort != false`、symlink 或越界）、`standalone`（`--no-link` 獨立模式）；非 `available` 狀態所有指標欄位皆為 `null`，絕不以 `0` 取代。
- **`workflow` 日常入口與不變量**：透過 `init-run.sh --triage-input`、`pre-audit.sh --telemetry-file --breaker-input --record-outcome` 與 `l0-state-gate.py telemetry`（含 `summarize`／`validate`）產出並核對同一快照，全程維持全等級禁降級、`2A recommend-only`（`executed_abort: false`）與 L1 `kev-harness` shadow-only（不開通正式流量）。

- **`backlog_health` 唯讀堆積健康警示（`status` / `doctor --deep`）**：`status --json` 與 `doctor --deep --json` 附加唯讀 `backlog_health`（`ok | warn | degraded | standalone`；監測 `pending_count` 5/20、`oldest_age_days` 7/14、`stale_count` 5/15、`conflict_count` 2/10、`draft_candidate_count` 5/12；預設 `doctor` 維持輕量 `deep=false` 並將未掃描／不可用欄位列於 `unobservable_fields` 且值為 `null`，全程非阻塞 `exit 0`）。

```bash
# 1. 統一唯讀總控：status / doctor / pending / dashboard（支援 --no-link、--deep、--json、--out）
bash scripts/loop-ctl.sh status --json
bash scripts/loop-ctl.sh doctor --no-link --json
bash scripts/loop-ctl.sh doctor --deep --json
bash scripts/loop-ctl.sh pending --json
bash scripts/loop-ctl.sh dashboard --out .scratch/dash.html --json

# 2. Wave 1 與 Wave 2 離線驗收測試（ai-agent-loop 根目錄）
bash tests/test_docs_architecture_contract.sh && bash tests/test_docs_install_flow.sh
bash tests/test_loop_ctl.sh
bash tests/test_redline_invariants.sh
bash tests/test_wave1_integration.sh
bash tests/e2e/run.sh
bash tests/test_threshold_sync.sh

# 3. 兩層知識唯讀煙霧測試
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
| `WORKFLOW_PI_FAMILY` | 否 | 覆寫 `roles.conf` 的 `pi_family`（`claude`、`openai`、`gemini`、`custom`） | 依 Pi 模型家族偏好指定 |
| `WORKFLOW_PI_TIER_HIGH` / `WORKFLOW_PI_TIER_FAST` / `WORKFLOW_PI_TIER_LITE` | 否 | 覆寫 `roles.conf` 的 `pi_tier_high`／`pi_tier_fast`／`pi_tier_lite`（格式 `<provider>/<model>`） | 依 Pi 各層級模型指定 |
| `WORKFLOW_PI_MCP_AVAILABLE` | 否 | 設為 `0` 或 `1` 時覆寫 `wf_pi_mcp_available` 五段判定結果 | 除錯或強制切換 Pi MCP／預取降級路徑時設定 |
| `WORKFLOW_DISABLE_MCP_ISOLATION` | 否 | 設為 `1` 時停用未啟用 RAG／AC 下的冷啟動 MCP 隔離 | 需保留外部 CLI 自訂 MCP 時手動設為 `1` |
| `PYTHONDONTWRITEBYTECODE` | 條件必填 | 執行 `ac_trace.py` 時設為 `1`，避免產生 `__pycache__` 破壞乾淨工作目錄檢查 | 執行 `bdd-acceptance/tools/ac_trace.py` 前於指令環境設為 `1` |
| `KEV_HARNESS_PRIVATE_DIR` | 否 | 指定 `kev-harness` 本機私密掛載目錄；設為空字串 `""` 時強制純公開模式；未設定時自動偵測 `.private/` | 依公開／私密模式需求設定 |
| `KEVH_L1_ENABLED` | 否 | 設為 `0` 時全域一鍵關閉 `kev-harness` L1 Shadow 旁路，立即退回純 L2 流程 | 依維運回滾需求自行設定 |
| `KEVH_NODE_<ID>_MODE` | 否 | 設為 `l2_only` 時將單一節點（如 `KEVH_NODE_WF_01_MODE`）即時退回純 L2 | 依 `config/nodes.json` 或 `nodes.local.json` 節點 ID 設定 |
| `KEVH_ROOT_<ALIAS>` | 否 | 覆寫 `kev-harness` 的 `config/roots.json` 專案別名路徑（如 `KEVH_ROOT_AI_AGENT_LOOP`） | 依本機目錄規劃自行設定 |
| `MCTS_SYSTEM2_API_KEY` | 條件必填 | 供 `mcts-dual-system` 的 `python -m mcts_engine {run\|export\|calibrate}` 呼叫遠端或本地 System 2 推演端點時讀取憑證（請於執行環境注入，勿寫入版控檔案） | 依實際 System 2 模型供應商或本地推理閘道取得 |
| `LOOP_CTL_ROUTING_TELEMETRY` | 否 | 供 `scripts/loop-ctl.sh`（`status`／`dashboard`）唯讀讀取指定的 `routing-telemetry/1` JSONL 檔案（等效 `--routing-telemetry`） | 各任務 `<run-dir>/routing-telemetry.jsonl` 路徑 |
| `LOOP_CTL_ROUTING_TELEMETRY_ROOT` | 否 | 限定 `LOOP_CTL_ROUTING_TELEMETRY` 允許讀取的授權根目錄邊界（等效 `--routing-telemetry-root`） | 對應任務 `<run-dir>` 目錄路徑 |

## 資料夾結構

```text
ai-agent-loop/
├── assets/
│   ├── architecture.png
│   └── dashboard-hud.png
├── docs/
│   ├── architecture.md
│   ├── daily-loop.md
│   ├── installation.md
│   └── troubleshooting.md
├── scripts/
│   ├── loop-ctl.sh
│   └── loop_dashboard_hud.py
├── tests/
│   ├── e2e/
│   │   └── run.sh
│   ├── fixtures/
│   ├── test_docs_architecture_contract.sh
│   ├── test_docs_install_flow.sh
│   ├── test_loop_ctl.sh
│   ├── test_redline_invariants.sh
│   ├── test_threshold_sync.sh
│   └── test_wave1_integration.sh
├── LICENSE
└── README.md
```

## 作者與聯絡

`slam0504`｜[GitHub 個人頁面（slam0504）](https://github.com/slam0504)｜[GitHub Issues 問題回報](https://github.com/slam0504/ai-agent-loop/issues)

## 授權

本專案採用 [MIT License](LICENSE) 授權。
