# Milestones: five-project-brain-arch（五專案人腦分工架構文件擴充）

## 規劃總覽

**目標**：將 `ai-agent-loop` 的架構文件從三層／四專案擴充為五專案人腦分工架構，納入 `mcts-dual-system`。同時同步 `README.md`，並新增 `tests/test_docs_architecture_contract.sh` 作為契約防漂移測試。

**已確認事實**（來自本次唯讀查閱）：
- `docs/architecture.md` 共 125 行，現有章節為 `## 1.` 三層分工、`## 2.` `wf-dispatch.sh`、`## 3.` 五角色對照、`## 4.` L0 閘門、`## 5.` 內外雙層回饋閉環。
- `README.md` 共 236 行，章節為 `## 功能`、`## 使用技術`、`## 安裝與執行`、`## 使用方式`、`## 環境變數`、`## 資料夾結構` 等。
- `tests/test_docs_install_flow.sh` 共 80 行，用 `grep -Fq` 對 `README.md` 與 `docs/installation.md` 各驗證 20 項固定字串。本次只改 `README.md`，所以只有 `README.md` 的既有字串受影響。

**切分決策**：request 的任務級別為「中等」，且 3 個檔案低耦合，建議合併為單一里程碑 `M1` 批次實作並一次送審。這個決定的風險在於 `M1` 內有三個產出物。對策是 `M1` 內部以子任務順序分層（先寫測試的 RED，再寫文件的 GREEN），並用同一批驗收指令一次檢查。

**不屬於高風險切片**：本任務只改文件與測試，不涉及金流、權限控管或批次刪除／不可逆資料異動，因此不需要額外的高風險獨立里程碑。

**待驗證假設**：
1. `mcts-dual-system` 的 CLI 與環境變數以 request 所列為準（`python -m mcts_engine {run|export|calibrate}`、`KEV_HARNESS_PRIVATE_DIR`、`KEVH_L1_ENABLED`、`MCTS_SYSTEM2_API_KEY`）。本計畫不開啟外部儲存庫驗證，已列入剩餘風險。
2. `kev-harness` 的 L1／L0／L2 節點數量（5／9／1）與 `WF-01/03/08/12/15`、`WF-09` 取自 context-map，文件須與之一致。

## 介面契約與共用規範

### 領域邊界（DDD）與 Use Case

本任務的「領域」是**架構契約文件**。Bounded Context 為「五專案分工與紅線契約」，核心不變條件（Invariants）如下：

| 不變條件 | 內容 |
|---|---|
| INV-1 | 五專案與人腦對應固定：`workflow`＝邏輯與執行控制／規則護欄；`agent-context-mcp-server`＝表層工作與情節記憶／海馬迴；`rag-harness`＝深層語意長期記憶／大腦皮質；`kev-harness`＝快思考直覺反射／System 1；`mcts-dual-system`＝多步沙盤推演與睡眠蒸餾／前額葉 System 2 × System 1 |
| INV-2 | L0 確定性閘門永不交給 MCTS 或 System 1 |
| INV-3 | 外層 MCTS 可承接 L2 複雜規劃（如 `WF-09`），僅內層 System 1 子呼叫受 `assert_l1()` 管制 |
| INV-4 | 評估順序為 `Choice` → `Noul` → `Score`；標示 `ECE <= 0.05` 與 `shadow_only: true` |
| INV-5 | `State Builder` 唯讀：先 RAG 深層規範、後 AC 表層記憶，禁止寫回；`.private/`（`KEV_HARNESS_PRIVATE_DIR`）fail-closed；`KEVH_L1_ENABLED=0` 秒級回滾 |
| INV-6 | As-Is（已上線）：`workflow`、`agent-context-mcp-server`、`rag-harness`；To-Be（整合中／Shadow）：`kev-harness`、`mcts-dual-system` |
| INV-7 | 公開邊界：追蹤檔案不得出現本機絕對路徑、憑證字面量或私密業務資料 |

**Use Case**：
- UC-1：讀者查詢五專案分工與人腦對應（`docs/architecture.md`、`README.md`）。
- UC-2：維護者變更文件後，以契約測試偵測漂移（`tests/test_docs_architecture_contract.sh`）。
- UC-3：使用者安裝時，既有四套安裝契約不得被破壞（`tests/test_docs_install_flow.sh`）。

### Clean Architecture 單向依賴

```
規格（本文 INV-1~7 / BDD 場景） → 契約測試（RED） → 文件（GREEN）
```

- 測試只依賴「文件內容的固定字串」，文件不依賴測試。
- 文件之間的連結方向固定為 `README.md` → `docs/architecture.md`，不反向依賴。
- 不修改 `docs/installation.md`、`docs/daily-loop.md`、`docs/troubleshooting.md`。

### BDD 場景與測試對應追蹤

測試腳本每個斷言群組以註解 `# @bdd-scenario: <ID>` 標註，供追蹤：

| 場景 ID | 行為 | 對應 AC |
|---|---|---|
| `ARCH-01` | 五專案分工表與人腦對照完整 | AC-1 |
| `ARCH-02` | As-Is／To-Be 狀態表、Mermaid 五專案圖、睡眠蒸餾閉環圖存在 | AC-1 |
| `ARCH-03` | L0／L1／L2 紅線分層契約 | AC-2 |
| `ARCH-04` | `State Builder` 雙層記憶唯讀契約與回滾 | AC-3 |
| `ARCH-05` | `README.md` 五專案總覽、環境變數／CLI 摘要與架構連結 | AC-4 |
| `ARCH-06` | 公開邊界：無本機絕對路徑與憑證字面量 | AC-1~4（邊界條件） |

### 測試腳本共用規範

- 沿用 `tests/test_docs_install_flow.sh` 的風格：`#!/usr/bin/env bash`、`set -euo pipefail`、`SCRIPT_DIR`／`REPO_ROOT` 解析、`FAIL_COUNT` 累計、`assert_contains` 使用 `grep -Fq --`。
- 必須相容 macOS `/bin/bash` 3.2+：不使用 `mapfile`、關聯陣列（`declare -A`）、`${var,,}`、`&>>`。
- 新增 `assert_not_contains` 與 `assert_not_matches`（用於公開邊界檢查，例如 `/Users/`、`/home/`、`sk-`、`api_key=`）。
- 邊界檢查只掃描 `docs/architecture.md` 與 `README.md`，並對 `MCTS_SYSTEM2_API_KEY` 這類變數名稱放行，只擋字面量格式。
- 斷言使用文件中固定的關鍵字串。`M1` 的子任務須先定稿「契約關鍵字清單」，再讓文件與測試共用同一份，避免兩邊各自表述。
- 失敗時以非零碼結束，成功時輸出 `[OK]`。

### 契約關鍵字清單（文件與測試共用）

`mcts-dual-system`、`kev-harness`、`workflow`、`rag-harness`、`agent-context-mcp-server`、`System 1`、`System 2`、`海馬迴`、`大腦皮質`、`前額葉`、`As-Is`、`To-Be`、`Shadow`、` ```mermaid `、`L0`、`L1`、`L2`、`WF-09`、`assert_l1()`、`KevhRedlineGuard`、`Choice`、`Noul`、`Score`、`ECE <= 0.05`、`shadow_only: true`、`State Builder`、`先 RAG`、`後 AC`、`唯讀`、`禁止寫回`、`.private/`、`KEV_HARNESS_PRIVATE_DIR`、`fail-closed`、`KEVH_L1_ENABLED=0`、`MCTS_SYSTEM2_API_KEY`、`python -m mcts_engine`、`Expert Iteration`、`DPO`、`LoRA`、`docs/architecture.md`。

## 里程碑清單

### M1: 五專案架構文件、README 同步與契約測試

- **目標**：一次完成 `docs/architecture.md` 五專案擴充、`README.md` 五專案總覽，以及 `tests/test_docs_architecture_contract.sh`。三者共用同一份契約關鍵字清單，並讓既有 `tests/test_docs_install_flow.sh` 維持 100% 通過。
- **前置依賴**：無。
- **子任務**：
  - [ ] **S1 定稿契約關鍵字清單**：以本文「契約關鍵字清單」為準，確認文件與測試使用相同字串，並把清單寫成測試腳本內的常數區塊。
  - [ ] **S2 先寫測試（RED）**：新增 `tests/test_docs_architecture_contract.sh`。
    - 內含 `assert_contains`、`assert_not_contains`、`assert_not_matches`。
    - 依 `ARCH-01`~`ARCH-06` 分群，並以 `# @bdd-scenario:` 註解標註。
    - 此時對尚未更新的文件執行應為非零碼，用以證明測試能偵測漂移。
  - [ ] **S3 擴充 `docs/architecture.md`（GREEN，AC-1）**：在既有 1–5 節基礎上擴充，不刪除既有細節。
    - 將第 1 節升級為「五專案分工表」，含人腦認知對照欄。
    - 新增 As-Is vs To-Be 實況狀態表。
    - 新增 Mermaid 五專案架構與資料流圖。
    - 新增 Mermaid 睡眠蒸餾閉環圖：慢思考推演 → `.private/` 軌跡 → `Expert Iteration`／`DPO` → `LoRA` 回流快直覺。
    - 既有第 5 節「內外雙層回饋閉環」與新閉環圖做銜接說明。
  - [ ] **S4 補 L0／L1／L2 紅線分層契約（AC-2）**：
    - 以表格呈現分層：L0 確定性閘門永不下放 MCTS；L1 節點（`WF-01/03/08/12/15`）受 `assert_l1()` 管制；L2 節點（`WF-09`）由外層 MCTS 承接。
    - 說明僅內層 System 1 子呼叫受 `assert_l1()`／`KevhRedlineGuard` 管制。
    - 寫明 `Choice` → `Noul` → `Score` 順序、`ECE <= 0.05`、`shadow_only: true`。
  - [ ] **S5 補 `State Builder` 雙層記憶唯讀契約（AC-3）**：
    - 寫明先 RAG 深層規範、後 AC 表層記憶的順序。
    - 唯讀快照、禁止寫回。
    - `.private/`（`KEV_HARNESS_PRIVATE_DIR`）fail-closed。
    - `KEVH_L1_ENABLED=0` 秒級回滾。
  - [ ] **S6 同步 `README.md`（AC-4）**：
    - 專案總覽與角色分工表由四專案升級為五專案，納入 `mcts-dual-system` 定位。
    - 新增環境變數／CLI 摘要：`KEV_HARNESS_PRIVATE_DIR`、`KEVH_L1_ENABLED`、`MCTS_SYSTEM2_API_KEY`、`python -m mcts_engine {run|export|calibrate}`。
    - 新增指向 `docs/architecture.md` 的連結。
    - 保留既有四套安裝腳本串接章節，不刪改 `tests/test_docs_install_flow.sh` 驗證的 20 項字串。
    - 只標註「`mcts-dual-system` 不提供互動式 `install.sh`」，不新增第五個安裝腳本路徑。
  - [ ] **S7 公開邊界自查**：確認兩份文件不含本機絕對路徑、憑證字面量或私密資料。變數名稱可出現，值不可。
  - [ ] **S8 整合驗收**：依「自動化驗收指令」執行；腳本 RED 到 GREEN 的過程記入交付說明。
- **允許修改檔案**：`docs/architecture.md`、`README.md`、`tests/test_docs_architecture_contract.sh`
- **禁止修改檔案**：
  - `tests/test_docs_install_flow.sh`（不得刪改或放寬任何斷言）
  - `docs/installation.md`、`docs/daily-loop.md`、`docs/troubleshooting.md`
  - `assets/architecture.png`（不重繪二進位圖）
  - 所有外部儲存庫（`workflow`、`rag-harness`、`agent-context-mcp-server`、`kev-harness`、`mcts-dual-system`）
  - `.agent/`（未追蹤的 session 檔案，不納入提交）
- **建議 Builder Tier**：`default`（3 個低耦合檔案，需遵守既有 README 字串與 bash 3.2 相容性，不需 `high`）。
- **自動化驗收指令**：
  ```bash
  cd <repo-root>
  bash -n tests/test_docs_architecture_contract.sh
  bash tests/test_docs_install_flow.sh
  bash tests/test_docs_architecture_contract.sh
  # 一次檢查，退出碼必須為 0：
  bash -n tests/test_docs_architecture_contract.sh && bash tests/test_docs_install_flow.sh && bash tests/test_docs_architecture_contract.sh
  # 禁止檔案未被改動：
  git diff --quiet -- tests/test_docs_install_flow.sh docs/installation.md docs/daily-loop.md docs/troubleshooting.md assets
  # 公開邊界（無輸出為通過）：
  ! grep -nE '/Users/|/home/|sk-[A-Za-z0-9]{8,}' docs/architecture.md README.md
  # 變更範圍僅限三個允許檔案（輸出須只含這三個路徑）：
  git status --porcelain | grep -v '^?? \.agent/'
  ```
- **對應驗收標準**：AC-1、AC-2、AC-3、AC-4、AC-5。

## 平行工作軌與風險控管

### 平行工作軌

- **不建議平行**。三個檔案共用同一份契約關鍵字清單，平行實作會讓字串各自漂移。依 request 建議採單一里程碑、單一 Builder 批次實作。
- 若 Builder 要內部分工，唯一合理的切點是「文件（S3–S6）」與「測試（S2）」。但必須先完成 S1，並以測試作為文件的驗收依據。

### 風險控管

| 風險 | 影響 | 對策 |
|---|---|---|
| `README.md` 改寫誤刪既有字串（如 `是否串接其他工具（是／否）`、`uv venv --python python3.13 .venv`） | AC-4、AC-5 失敗 | 只新增與擴充；每次修改後先跑 `bash tests/test_docs_install_flow.sh` |
| 文件與測試字串不一致 | 契約測試誤判 | S1 先定稿共用清單 |
| 測試斷言過於寬鬆，改了商業規則仍通過 | 失去防漂移價值 | 對 `ECE <= 0.05`、`shadow_only: true`、`KEVH_L1_ENABLED=0`、`先 RAG`／`後 AC` 等關鍵不變條件各自獨立斷言；RED 階段須證明未更新文件時測試會失敗 |
| `assert_not_matches` 誤擋合法內容（例如變數名稱含 `KEY`） | 測試誤報 | 只擋字面量格式（`/Users/`、`/home/`、`sk-` 加長字串），不擋變數名稱 |
| bash 3.2 不相容語法 | AC-5 失敗 | 避免 `mapfile`、`declare -A`、`${var,,}`；以 `bash -n` 加實跑雙重檢查 |
| 把 L2（`WF-09`）寫成受 `assert_l1()` 管制，或把 L0 寫成可交給 MCTS | 契約錯誤，影響使用者可見行為 | 以 INV-2、INV-3 為準，測試需同時斷言「L0 永不下放」與「僅內層 System 1 子呼叫受管制」 |
| 文件把 To-Be 專案寫成已上線 | 誤導讀者 | As-Is／To-Be 表獨立斷言兩組專案歸屬 |
| 外部儲存庫事實（CLI、環境變數、節點數量）無法在本機驗證 | 文件與外部實況可能不一致 | 以 request 與 context-map 為準；列為「待使用者驗收」，本計畫不開啟外部儲存庫 |
| 未追蹤的 `.agent/` 被誤提交 | 污染提交 | 驗收指令的 `git status` 已排除；提交時不要 `git add -A` |

### 剩餘風險與待驗證項

- 外部專案實況（CLI 子命令、環境變數、L1／L0／L2 節點數量）屬使用者驗收項目，不由自動化測試證明。
- Mermaid 圖是否能被渲染，本計畫只做字串層級檢查（` ```mermaid ` 區塊存在），未驗證渲染結果。若需要語法檢查，須另行決定是否納入 `mmdc`，目前列為**非目標**。

### Git 流程備註

依 request 套用 `git-branch-workflow`：建議分支 `feat/five-project-brain-arch`，由整合者負責所有 git 寫入；Builder 在自己的 worktree 實作，審查走 Codex（`codex exec -s read-only`）。
