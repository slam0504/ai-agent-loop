# 日常開發循環實戰手冊

完成 [安裝與三方串接](installation.md) 後，本手冊帶你用一個實際任務走完一整個開發循環：從探索規劃、BDD 紅綠燈與 Worktree 隔離施工、獨立唯讀審計，到結案回流外圈知識庫與內圈本機記憶。

---

## 一輪循環的 6 個階段

```mermaid
flowchart LR
    P1["階段 1：探索與單點萃取 (Explorer / Swarm)"]
    P2["階段 2：獨立唯讀規劃 (Planner)"]
    P3["階段 3：BDD 紅燈與隔離施工 (BDD + Worktree + Builder)"]
    P4["階段 4：獨立唯讀審計與合併 (Auditor / Reviewer + L0 閘門)"]
    P5["階段 5：外圈知識回寫 (rag-harness Sentinel → 核准 → index)"]
    P6["階段 6：內圈記憶同步 (agent-context Hooks / reconcile)"]

    P1 --> P2 --> P3 --> P4
    P4 --> P5
    P4 --> P6
    P5 -. "下一輪更準確的正式約束" .-> P1
    P6 -. "下一輪更完整的跨專案脈絡" .-> P1
```

---

## 階段 1：探索與單點萃取（Explorer / Swarm）

**目標**：在動手寫任何程式碼前，一次性把「專案正式裁示（`rag-harness`）」與「個人歷史脈絡（`agent-context`）」萃取到當次執行的 `constraints.md` 與 `context-map.md`，避免下游 Builder 與 Auditor 重複全庫檢索。

### 1.1 同時查詢兩層唯讀知識

Agent 可直接透過 MCP（`rag_query` + `search_context`／`get_context`）查詢，或由腳本呼叫對齊的唯讀 CLI：

```bash
# 查專案共享知識庫（預設僅回傳 active 項目與來源雜湊狀態）
python3 ~/dev/rag-harness/setup/rag-lib/teamwork/tw_adapter.py explorer \
  --db "$HOME/.local/share/rag-harness/rag.sqlite" \
  --text "認證 權限 契約"

# 查個人跨專案記憶、歷史 Plans/Specs 與 .remember/ 工作日誌
~/dev/agent-context-mcp-server/.venv/bin/python -B -m agent_context.cli workflow explorer \
  --text "認證 權限 契約" \
  --cwd /path/to/your-project \
  --config-dir "$HOME/dev/agent-context-mcp-server/config" \
  --local-config "$HOME/.config/agent-context/sources.local.yaml"
```

### 1.2 建立 `constraints.md` 快取與 `context-map.md`

使用 `workflow` 骨架工具生成 `constraints.md`：

```bash
bash ~/dev/workflow/teamwork-workflow/skill/scripts/scaffold-artifact.sh \
  --type constraints \
  --topic auth-refactor \
  --output <run-dir>/constraints.md
```

每條萃取規則標記 `(paths: ...)` 與來源標記（`*` 代表全域生效）：

```markdown
# Constraints Cache: auth-refactor

- [C-GLOBAL] (paths: `*`) 錯誤訊息禁止外洩本機絕對路徑 [source: starter-001]
- [C-AUTH] (paths: `src/auth/*`, `tests/test_auth*.py`) Token 驗證失敗一律回傳 401 [ac:approved-memory/auth-policy.md]
```

> [!IMPORTANT]
> 所有引用到的 `[ac:SRC_ID/REL_PATH]` 都必須同步登記在 `<run-dir>/context-map.md` 中；階段 4 的 L0 閘門會核對是否漏登（`AC_REF_UNREGISTERED`）。

---

## 階段 2：獨立唯讀規劃（Planner）

**目標**：透過 `invoke-planner.sh` 交由獨立唯讀 Planner 審視 `request.md` 與 `context-map.md`，產出具備檔案邊界、介面契約與自動化驗收指令的 `milestones.md`。

- `wf-dispatch.sh` 會自動依 `roles.conf`（或 `WORKFLOW_*` 環境變數）**先注入 RAG 唯讀指引、再注入 AC 唯讀指引**。
- Planner 呼叫兩層的 `planner` 模式，將搜尋結果嚴格區分為可用約束 `constraints` 與被排除項目 `excluded`（過濾 `draft`、`superseded` 或驗證失敗的過時文件）：

```bash
# RAG 層：自動排除 draft / superseded / 雜湊不符項目
python3 ~/dev/rag-harness/setup/rag-lib/teamwork/tw_adapter.py planner \
  --db "$HOME/.local/share/rag-harness/rag.sqlite" \
  --text "認證 權限"

# 本機記憶層：自動篩選 approved + active 項目
~/dev/agent-context-mcp-server/.venv/bin/python -B -m agent_context.cli workflow planner \
  --text "認證 權限" \
  --cwd /path/to/your-project \
  --config-dir "$HOME/dev/agent-context-mcp-server/config" \
  --local-config "$HOME/.config/agent-context/sources.local.yaml"
```

若任務橫跨多個陌生模組，可先透過 `invoke-swarm.sh` 並行派發多個唯讀探勘任務彙整 `research-synthesis.md`，再交給 `invoke-planner.sh --research` 裁定計畫。

---

## 階段 3：BDD 紅燈、Worktree 隔離與 Builder 實作

**目標**：規格先行、分支隔離、開工前預檢引用文件沒有過期。

### 3.1 切出單一里程碑最小上下文（按路徑過濾約束）

```bash
bash ~/dev/workflow/teamwork-workflow/skill/scripts/slice-milestone.sh \
  --milestones <run-dir>/milestones.md \
  --milestone M1 \
  --constraints <run-dir>/constraints.md \
  --output <run-dir>/slice-m1.md
```

`slice-milestone.sh` 只會保留 `*` 全域規則與命中 `M1` 允許修改檔案路徑的約束，不把無關文件塞進 Builder 上下文。

### 3.2 Builder 開工前預檢引用文件

實作前先核對本次計畫引用的 `doc_id` 與 `[ac:...]`，只要有任一文件不存在、已被取代或來源雜湊不符，立即回傳 **exit `1`** 阻斷開工：

```bash
# 預檢專案知識庫 doc_id
python3 ~/dev/rag-harness/setup/rag-lib/teamwork/tw_adapter.py builder \
  --db "$HOME/.local/share/rag-harness/rag.sqlite" \
  --doc-id starter-001

# 預檢本機記憶引用
~/dev/agent-context-mcp-server/.venv/bin/python -B -m agent_context.cli workflow builder \
  --doc approved-memory/auth-policy.md \
  --cwd /path/to/your-project \
  --config-dir "$HOME/dev/agent-context-mcp-server/config" \
  --local-config "$HOME/.config/agent-context/sources.local.yaml"
```

### 3.3 BDD 紅燈與 Git Worktree 隔離施工

1. **BDD 規格核准與紅燈證據**（`bdd-acceptance`）：先核對規格指紋並提交可重現紅燈測試；執行 `ac_trace.py` 時**務必設定 `PYTHONDONTWRITEBYTECODE=1`**，避免產生 `__pycache__` 破壞乾淨工作目錄檢查：
   ```bash
   PYTHONDONTWRITEBYTECODE=1 python3 ~/dev/workflow/bdd-acceptance/tools/ac_trace.py --red --phase M1
   ```
2. **獨立 Worktree 施工**（`git-branch-workflow`）：由主 session（Host）建立階段 worktree 與分支，交給 Builder 在該 worktree 實作直到紅燈轉綠燈並跑完自動化驗收；所有 git 合併與寫入維持由主 session 統一掌控。

---

## 階段 4：獨立唯讀審計、L0 閘門與合併（Auditor / Reviewer）

**目標**：由獨立唯讀行程（絕不同對話自我審查）驗證程式碼、引用真實性與來源雜湊，取得 `Reviewed-SHA` 後合併。

### 4.1 產出前置審查包（依實際 diff 過濾命中約束）

```bash
bash ~/dev/workflow/teamwork-workflow/skill/scripts/pre-audit.sh \
  --workdir /path/to/worktree \
  --milestones <run-dir>/milestones.md \
  --milestone M1 \
  --round 1 \
  --constraints <run-dir>/constraints.md \
  --output <run-dir>/review-pack.md
```

### 4.2 呼叫獨立 Auditor／Reviewer 並核對報告引用

由 `invoke-auditor.sh`（里程碑／最終審計）或 `invoke-reviewer.sh`（分支審查）派發獨立唯讀審查，並針對審查報告執行雙層引用核對與 L0 閘門：

```bash
# 1. 核對報告內 RAG doc_id 引用與 SHA-256 雜湊
python3 ~/dev/rag-harness/setup/rag-lib/teamwork/tw_adapter.py auditor \
  --db "$HOME/.local/share/rag-harness/rag.sqlite" \
  --report <run-dir>/audit-report.md

# 2. 核對報告內 [ac:SRC_ID/REL_PATH] 引用狀態
~/dev/agent-context-mcp-server/.venv/bin/python -B -m agent_context.cli workflow auditor \
  --report <run-dir>/audit-report.md \
  --cwd /path/to/your-project \
  --config-dir "$HOME/dev/agent-context-mcp-server/config" \
  --local-config "$HOME/.config/agent-context/sources.local.yaml"

# 3. 執行確定性 L0 閘門（檢查 AC 登記、RAG 雜湊、禁止 draft 阻塞、禁止唯讀期寫回）
python3 ~/dev/workflow/teamwork-workflow/skill/scripts/l0-audit-gates.py audit-preflight \
  --workdir /path/to/worktree \
  --context-map <run-dir>/context-map.md \
  --report <run-dir>/audit-report.md

# 4. 驗證 [阻塞] 區塊引用的 file:line 或命令證據真實存在
python3 ~/dev/workflow/teamwork-workflow/skill/scripts/l0-audit-gates.py verify-refs \
  --workdir /path/to/worktree \
  --report <run-dir>/audit-report.md
```

### 4.3 驗證 Trailer 後合併回整合分支

```bash
bash ~/dev/workflow/git-branch-workflow/skill/scripts/verify-trailers.sh \
  --msg-file <commit-msg-file> \
  --phase M1 \
  --refs <issue-or-spec-ref> \
  --reviewed-sha <40-char-sha>
```

---

## 階段 5：外圈回饋 — 專案正式知識閉環（`rag-harness`）

當本輪任務產出了**值得整個專案長期遵守的新決策、介面規範或避坑守則**，透過草稿護欄與審核佇列回流至 `rag-harness`：

> [!IMPORTANT]
> **目標 Profile 必填欄位預檢**：`rag_draft.py check`、`rag_draft.py stage` 與 `tw_adapter.py sentinel` 會在驗證與寫入暫存區前，依目標 Profile 的 `required_frontmatter`（例如 `title`、`doc_id`、`document_type`、`status`、`owner`）進行預檢；只要缺少任一必填欄位（例如未填 `owner`）或格式不符，即立即拒絕並回報缺漏欄位，**絕不自動推定預設 `owner`**。

```bash
# 1. 先以 rag_draft.py 檢查草稿是否符合 W001-W008 與目標 Profile required_frontmatter（必須為 status: draft、不得含簽核欄位、不得直接寫入 knowledge_roots）
python3 ~/dev/rag-harness/setup/rag-lib/rag_draft.py check \
  --profile starter \
  --file .scratch/drafts/new-decision.md \
  --staging-dir .scratch/drafts \
  --corpus-root /path/to/my-knowledge-base

# 2. 或透過 teamwork sentinel 介面檢核（合規 exit 0，違規 exit 1 並列出 W00x／PROFILE_VIOLATION）
python3 ~/dev/rag-harness/setup/rag-lib/teamwork/tw_adapter.py sentinel \
  --profile starter \
  --file .scratch/drafts/new-decision.md \
  --staging-dir .scratch/drafts \
  --corpus-root /path/to/my-knowledge-base

# 3. 通過預檢與護欄後，原子寫入隔離暫存區（若缺 owner 等必填欄位會直接拒絕，不自動推定）
python3 ~/dev/rag-harness/setup/rag-lib/rag_draft.py stage \
  --profile starter \
  --staging-dir .scratch/drafts \
  --doc-id my-proj-012 \
  --input .scratch/drafts/new-decision.md \
  --corpus-root /path/to/my-knowledge-base
```

**人工核准與生效（透過 `rag_queue.py`）**：
1. 先以唯讀子命令 `list` 與 `show` 檢視待審佇列與草稿內容、建議目標路徑及潛在 `doc_id` 衝突：
   ```bash
   python3 ~/dev/rag-harness/setup/rag-lib/rag_queue.py list \
     --profile starter \
     --staging-dir .scratch/drafts \
     --corpus-root /path/to/my-knowledge-base \
     --db "$HOME/.local/share/rag-harness/rag.sqlite"

   python3 ~/dev/rag-harness/setup/rag-lib/rag_queue.py show my-proj-012 \
     --profile starter \
     --staging-dir .scratch/drafts \
     --corpus-root /path/to/my-knowledge-base \
     --db "$HOME/.local/share/rag-harness/rag.sqlite"
   ```
2. 人工審閱確認後，透過 `rag_queue.py approve` 帶 `--confirm` 進行正式核准升版（可先加 `--dry-run` 做無寫入預檢；搭配 `--rebuild` 與 `--corpora-config` 可在升版後安全重建多語料共用索引）：
   ```bash
   python3 ~/dev/rag-harness/setup/rag-lib/rag_queue.py approve my-proj-012 \
     --profile starter \
     --staging-dir .scratch/drafts \
     --corpus-root /path/to/my-knowledge-base \
     --dest /path/to/my-knowledge-base/docs/decisions/my-proj-012.md \
     --approved-by maintainer \
     --approval-ref PR-42 \
     --confirm \
     --rebuild \
     --db "$HOME/.local/share/rag-harness/rag.sqlite" \
     --corpora-config /path/to/corpora.json
   ```
3. 若升版時未同步重建索引或重建中斷導致狀態停在 `promoted_index_pending`，請執行 `rag_queue.py repair-index --corpora-config` 安全補建多語料共用索引，讓下一輪 Explorer／Planner／Builder／Auditor 立即查得到並通過 SHA-256 雜湊驗證：
   ```bash
   python3 ~/dev/rag-harness/setup/rag-lib/rag_queue.py repair-index \
     --db "$HOME/.local/share/rag-harness/rag.sqlite" \
     --corpora-config /path/to/corpora.json \
     --profile starter \
     --staging-dir .scratch/drafts \
     --corpus-root /path/to/my-knowledge-base
   ```

> [!CAUTION]
> **索引防刪護欄邊界**：日常多語料維護一律使用 `rag_queue.py repair-index --corpora-config`。若直接呼叫 `rag.py index` 重建既有 SQLite 索引且語料清單遺漏了原本已索引的專案，預設會觸發 **fail-closed** 保護（回傳 **exit 2** 且原索引零變動）；唯有在明確要移除既有專案時，才應額外傳入 `--allow-drop-projects`。

---

## 階段 6：內圈回饋 — 個人本機記憶閉環（`agent-context-mcp-server`）

本輪產出的以下檔案都屬於個人跨專案工作脈絡：
- 專案內的 `docs/superpowers/plans/*.md`、`docs/superpowers/specs/*.md`
- 專案內的 `.remember/` 工作日誌
- `~/.config/agent-context/memories/{approved,review}/` 的個人沉澱筆記
- Claude Code 自動記憶與 Codex rollout／raw memories

**索引自動與手動更新方式**：
- **Claude Code（有裝 `--with-hooks`）**：在 `PostToolUse`（寫檔／改檔命中監控路徑）與 `SessionStart`（開啟或續接對話）時自動喚醒背景 `worker` 執行增量索引與 `reconcile`，無需手動介入。
- **AGY／Codex 或跨工具批次更新**：結案後執行一次 `reconcile`（或需要時全量 `rebuild`），並以 `doctor` 確認索引新鮮度：
  ```bash
  ~/dev/agent-context-mcp-server/.venv/bin/agent-context reconcile \
    --config-dir "$HOME/dev/agent-context-mcp-server/config" \
    --local-config "$HOME/.config/agent-context/sources.local.yaml"

  ~/dev/agent-context-mcp-server/.venv/bin/agent-context doctor \
    --config-dir "$HOME/dev/agent-context-mcp-server/config" \
    --local-config "$HOME/.config/agent-context/sources.local.yaml"
  ```

至此，外圈團隊知識與內圈個人記憶全部完成更新——下一輪任務從階段 1 啟動時，整個體系就會帶著本輪累積的規範與脈絡繼續滾動。

---

## 路由與熔斷遙測閉環（`workflow` × `loop-ctl.sh`）

日常循環可選用確定性路由與熔斷遙測（`routing-telemetry/1`）記錄分流決策、熔斷建議與任務結果，並由總控唯讀彙整至狀態 JSON 與離線 HUD；全流程遵守**全等級禁降級**、`2A recommend-only`（`executed_abort: false`，絕不自動中止）與 **L1 `kev-harness` shadow-only（不開通線上正式流量）**。

### `workflow` 日常寫入與彙整入口

每輪任務獨立使用各自的 `<run-dir>`，由日常腳本依序追加唯讀可核對的事件紀錄（`triage` → `breaker` → `outcome`）：

```bash
# 1. 初始化任務時記錄 L0 分流與採用路由（嚴禁降級：adopted_route 低於 l0_route 即以 exit 2 阻斷且不寫入）
bash ~/dev/workflow/teamwork-workflow/skill/scripts/init-run.sh \
  --triage-input <triage.json> \
  --adopted-route standard \
  <run-dir> <topic-slug> /path/to/repo

# 2. 前置審計時寫入熔斷與任務結果，並在 review-pack.md 輸出「### 路由遙測」摘要
bash ~/dev/workflow/teamwork-workflow/skill/scripts/pre-audit.sh \
  --workdir /path/to/worktree \
  --milestones <run-dir>/milestones.md \
  --milestone M1 \
  --round 1 \
  --verify-cmd "<verify-cmd>" \
  --output <run-dir>/review-pack.md \
  --telemetry-file <run-dir>/routing-telemetry.jsonl \
  --telemetry-allowed-root <run-dir> \
  --breaker-input <breaker.json> \
  --task-id <task-id> \
  --record-outcome passed

# 3. 驗證或彙整單一遙測檔（l0-state-gate.py telemetry）
python3 ~/dev/workflow/teamwork-workflow/skill/scripts/l0-state-gate.py telemetry summarize \
  --json --allowed-root <run-dir> --file <run-dir>/routing-telemetry.jsonl
```

### `loop-ctl.sh` 唯讀彙整與四態 `null` 語意

`scripts/loop-ctl.sh`（`status` 與 `dashboard`）支援以 CLI 旗標或環境變數唯讀掛載上述遙測檔案（受固定 `dir_fd` + `O_NOFOLLOW`、1 MiB 檔案上限、單行 8 KiB 上限、封閉白名單與本機路徑遮蔽保護）：

- **CLI 旗標**：`--routing-telemetry <file>`、`--routing-telemetry-root <dir>`
- **環境變數**：`LOOP_CTL_ROUTING_TELEMETRY`、`LOOP_CTL_ROUTING_TELEMETRY_ROOT`
- **預設授權邊界**：未提供 `--routing-telemetry-root` 與 `LOOP_CTL_ROUTING_TELEMETRY_ROOT` 時，讀取邊界預設嚴格限縮於 `<ai-agent-loop-repo>/.scratch/`；欲讀取其他授權 `<run-dir>` 須顯式指定 `--routing-telemetry-root` 或 `LOOP_CTL_ROUTING_TELEMETRY_ROOT`，邊界外路徑回報 `unknown` / `path_escape`。
- **四態語意（嚴格區分 `null` 與 `0`）**：
  - `available`：遙測檔案合法且通過邊界／白名單／不變量驗證，輸出實測統計（合法 0 行空檔各項計數為 `0`）。
  - `unavailable`：未配置遙測路徑或目標檔案不存在。
  - `unknown`：JSONL 毀損、超限、含非白名單鍵、違規降級、`executed_abort != false`、symlink 或越界路徑（不阻擋其餘子系統）。
  - `standalone`：搭配 `--no-link` 獨立運作模式，不讀取任何外部遙測檔。
  - **強制契約**：非 `available` 狀態（`unavailable`、`unknown`、`standalone`）所有指標欄位皆為 `null`，絕不以 `0` 取代。

```bash
bash scripts/loop-ctl.sh status --json \
  --routing-telemetry <run-dir>/routing-telemetry.jsonl \
  --routing-telemetry-root <run-dir>

bash scripts/loop-ctl.sh dashboard --out .scratch/dash.html --json \
  --routing-telemetry <run-dir>/routing-telemetry.jsonl \
  --routing-telemetry-root <run-dir>
```

遇到異常或需要卸載？請參閱 [健康檢查、排錯與安全卸載](troubleshooting.md)。
