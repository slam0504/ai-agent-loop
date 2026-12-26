# Milestone Slice: M1

- 來源里程碑：/Users/eason/.gemini/antigravity-cli/brain/27f467ff-f42f-4792-a026-f86822104730/scratch/tw-five-project-brain-arch/milestones.md (168 行)
- 來源需求規格：/Users/eason/.gemini/antigravity-cli/brain/27f467ff-f42f-4792-a026-f86822104730/scratch/tw-five-project-brain-arch/request.md (39 行)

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


## 目標里程碑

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
- **允許修改檔案**：
  - `docs/architecture.md`
  - `README.md`
  - `tests/test_docs_architecture_contract.sh`（新增）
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


## 邊界條件與限制
- 僅修改 `ai-agent-loop` 儲存庫內的 `docs/architecture.md`、`README.md` 與 `tests/test_docs_architecture_contract.sh`。
- `tests/test_docs_install_flow.sh` 所有既有斷言必須維持 100% 通過，不得刪改或放寬既有測試。
- 嚴守公開邊界：不得在任何追蹤檔案寫入本機絕對路徑、憑證字面量或私密業務資料；實機軌跡統一規範為 `.private/`（`KEV_HARNESS_PRIVATE_DIR`）fail-closed 邊界。
- 腳本必須相容 macOS 內建 `/bin/bash` 3.2+。


## 可驗證驗收標準
- [ ] AC-1：`docs/architecture.md` 完整包含五專案分工表（含人腦認知分工對照）、As-Is vs To-Be 實況狀態表、五專案 Mermaid 架構與睡眠蒸餾閉環圖（驗證方式：`bash tests/test_docs_architecture_contract.sh`）
- [ ] AC-2：`docs/architecture.md` 明訂 L0／L1／L2 紅線分層契約（L0 確定性閘門永不下放 MCTS；外層 MCTS 可承接 L2 複雜規劃如 `WF-09`；僅內層 System 1 子呼叫受 `assert_l1()` 管制；`Choice` → `Noul` → `Score` 順序與 `ECE <= 0.05` / `shadow_only: true`）（驗證方式：`bash tests/test_docs_architecture_contract.sh`）
- [ ] AC-3：`docs/architecture.md` 明訂 `State Builder` 雙層記憶唯讀契約（沿用先 RAG 深層規範、後 AC 表層記憶順序、唯讀快照禁寫回、`.private/` fail-closed 與 `KEVH_L1_ENABLED=0` 秒級回滾）（驗證方式：`bash tests/test_docs_architecture_contract.sh`）
- [ ] AC-4：`README.md` 同步升級為五專案總覽並納入 `mcts-dual-system` 定位、環境變數／CLI 摘要與架構連結，且既有四套安裝腳本契約檢查全數通過（驗證方式：`bash tests/test_docs_install_flow.sh && bash tests/test_docs_architecture_contract.sh`）
- [ ] AC-5：新增的 `tests/test_docs_architecture_contract.sh` 符合 `/bin/bash` 3.2+ 語法且實測退出碼為 `0`，同時既有 `tests/test_docs_install_flow.sh` 實測退出碼為 `0`（驗證方式：`bash -n tests/test_docs_architecture_contract.sh && bash tests/test_docs_install_flow.sh && bash tests/test_docs_architecture_contract.sh`）

<<<切片結束>>>
