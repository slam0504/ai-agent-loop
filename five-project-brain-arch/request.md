# Request: five-project-brain-arch

## 目標
- 將 `ai-agent-loop` 架構文件從四專案（`workflow`、`rag-harness`、`agent-context-mcp-server`、`kev-harness`）擴充為**五專案人腦分工架構**，正式納入 `mcts-dual-system`（Dual-System MCTS 決策與軌跡蒸餾引擎）。
- 於 `docs/architecture.md` 完整定義五專案與人腦認知分工對照、Mermaid 五專案架構與資料流圖、L1／L2 紅線分層契約、`State Builder` 雙層記憶唯讀契約、As-Is（已上線）vs To-Be（整合中／Shadow）實況標示，以及「慢思考推演 → `.private/` 軌跡 → DPO / Expert Iteration → LoRA 回流快直覺」的睡眠蒸餾閉環。
- 同步更新 `README.md` 專案總覽與五專案角色分工（保留既有四套安裝腳本串接契約章節，不破壞既有安裝測試）。
- 新增自動化架構契約驗收腳本 `tests/test_docs_architecture_contract.sh`，確保五專案分工、人腦對應、L0／L1／L2 紅線邊界、As-Is／To-Be 標示與 `State Builder` 唯讀回滾契約不會漂移。

## 非目標（Out of Scope）
- 不修改 `workflow`、`rag-harness`、`agent-context-mcp-server`、`kev-harness` 或 `mcts-dual-system` 等外部儲存庫的程式碼。
- 不重新繪製二進位圖片 `assets/architecture.png`（架構圖以 `docs/architecture.md` 的 Mermaid 圖表為單一真實來源）。
- 不新增 `mcts-dual-system` 的互動式 `install.sh`（維持既有四套安裝腳本的安裝測試契約不變）。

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

## 執行環境與流程備註
- 目標路徑：`/Users/eason/playground/ai-agent-loop`
- 是否套用 git-branch-workflow：是
- 任務類型：架構
- 任務級別：中等（3 個相關檔案、低耦合文件與契約測試，建議合併為單一里程碑 `M1` 批次實作並一次送審；各里程碑欄位務必使用 `- **目標**：`、`- **子任務**：`、`- **自動化驗收指令**：` 標準項目符號格式）
- 五專案人腦認知對應採用：`workflow`（邏輯與執行控制／規則護欄）、`agent-context-mcp-server`（表層工作與情節記憶／海馬迴）、`rag-harness`（深層語意長期記憶／大腦皮質）、`kev-harness`（快思考直覺反射／System 1）、`mcts-dual-system`（多步沙盤推演與睡眠蒸餾／前額葉 System 2 × System 1）
- `mcts-dual-system` 已確認之實際環境變數為 `KEV_HARNESS_PRIVATE_DIR`、`KEVH_L1_ENABLED` 與 `MCTS_SYSTEM2_API_KEY`（CLI 入口為 `python -m mcts_engine {run|export|calibrate}`）

## 領域隱性前提與盲點確認
- [納入] **L1／L2 紅線分層契約**：明訂外層 MCTS 推演可承接 L2 複雜規劃（如 `WF-09`），僅內層 System 1 子呼叫受 `assert_l1()` 管制；L0 確定性閘門永不交給 MCTS。
- [納入] **同步更新範圍與自動化驗收**：除 `docs/architecture.md` 外，一併將 `README.md` 升為五專案並新增 `tests/test_docs_architecture_contract.sh` 確保契約不漂移。
- [納入] **As-Is vs To-Be 現況標示**：明確區分目前線上已運作（`workflow`、`agent-context-mcp-server`、`rag-harness`）與整合中／Shadow 階段（`kev-harness`、`mcts-dual-system`），並標示 `.private/` fail-closed 邊界。
- [納入] **`State Builder` 雙層記憶唯讀契約**：規定 `mcts-dual-system` L1 `State Builder` 沿用「先 RAG 深層規範、後 AC 表層記憶」唯讀順序、禁寫回，並共用 `KEVH_L1_ENABLED=0` 秒級回滾開關。
