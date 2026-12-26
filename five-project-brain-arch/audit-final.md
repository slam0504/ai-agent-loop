## 1. 審查範圍與依據

本次發現 **2 項阻塞：架構測試無法攔截紅線契約與實況狀態的關鍵漂移**。原始文件內容已涵蓋主要需求，既有測試亦實跑通過。

已讀完指定的 `request.md`、`milestones.md`、`slice-m1.md`、`review-pack.md`、反偷懶檢查清單，以及目標目錄的兩份文件、兩套測試與第 3 輪完整驗收 log。

- 受審目錄：`/Users/eason/playground/ai-agent-loop`
- 受審 HEAD：`9fb1610846140205b7d32540a7cf2bcacd4f9d08`
- 任務前基準：`d32ba2ed9c1027a294866a511a85b58f235d3b87`
- 審查包雖指向 `ai-agent-loop-p1-v2`，已逐一比對三個受審檔案，內容與目標目錄完全一致。
- 全程未修改檔案或執行 git 寫入。以下相對路徑均以受審目錄為根目錄。

## 2. 驗收標準逐項核對

| 項目 | 核對結果與證據 |
|---|---|
| AC-1：五專案分工、認知對照、狀態表與圖 | **文件符合，防漂移驗證不足。** `docs/architecture.md:9–49` 包含分工表、狀態表及五專案圖；`:161–178` 包含睡眠蒸餾圖。狀態歸屬變異仍通過，見阻塞 B2。 |
| AC-2：紅線分層契約 | **文件符合，防漂移驗證不足。** `docs/architecture.md:188–190` 明訂 L0 禁止下放、L2 外層 MCTS、內層 System 1 管制範圍及評估順序。測試未有效保護這些關係，見阻塞 B1。 |
| AC-3：State Builder 唯讀與回退契約 | **文件符合，指定測試通過。** `docs/architecture.md:194–201` 明訂先 RAG 後 AC、唯讀禁寫回、私密目錄三態與 fail-closed、`KEVH_L1_ENABLED=0`。 |
| AC-4：README 同步與既有安裝契約 | **符合。** `README.md:17–25` 為五專案分工，`:172–184` 為 CLI 摘要，`:226–230` 為環境變數。實測：`/bin/bash tests/test_docs_install_flow.sh` exit 0，40 項斷言通過。 |
| AC-5：Bash 3.2 相容及實跑成功 | **符合。** 實際直譯器為 Bash 3.2.57。實測：`/bin/bash -n tests/test_docs_architecture_contract.sh` exit 0；`/bin/bash tests/test_docs_architecture_contract.sh` exit 0，98 項斷言通過。 |

另確認：

- 實測：`git diff --name-only d32ba2e HEAD` exit 0，只列出三個允許修改的檔案。
- 實測：`git diff --quiet d32ba2e HEAD -- tests/test_docs_install_flow.sh docs/installation.md docs/daily-loop.md docs/troubleshooting.md assets` exit 0。
- 實測：`git status --porcelain` exit 0，只有規劃已排除的 `?? .agent/`；兩套測試均不讀取該目錄。

## 3. 問題清單

### [阻塞] B1：紅線契約測試只驗證關鍵字，核心規則改壞仍通過

證據：[`tests/test_docs_architecture_contract.sh:45`](/Users/eason/playground/ai-agent-loop/tests/test_docs_architecture_contract.sh:45) 與 [`tests/test_docs_architecture_contract.sh:201`](/Users/eason/playground/ai-agent-loop/tests/test_docs_architecture_contract.sh:201)。

`ARCH-03` 逐一搜尋 `L0`、`assert_l1()`、`Choice` 等字串，沒有驗證禁止下放、管制範圍及評估順序。這不符合 `milestones.md:153` 明訂的兩項紅線斷言要求。

已用唯讀的記憶體輸入替換，執行現有測試的全部斷言：

| 文件變異 | 測試結果 |
|---|---|
| 將「永不下放」改成「允許下放」等允許措辭 | exit 0，98 PASS |
| 將「僅內層 System 1 子呼叫受管制」改成外層 MCTS 搜尋亦受管制 | exit 0，98 PASS |
| 將評估順序反轉為 `Score → Noul → Choice` | exit 0，98 PASS |

對照實驗：原始輸入 exit 0；將所有 `ECE <= 0.05` 改為 `ECE <= 0.50`，exit 1，正確出現目標斷言失敗。因此上述通過並非測試未執行。

**判定：第一層硬阻塞。** 已證實核心契約漂移仍呈現通過。需增加限定契約區段、驗證完整規則與順序的斷言。

### [阻塞] B2：As-Is／To-Be 測試未驗證專案歸屬

證據：[`tests/test_docs_architecture_contract.sh:34`](/Users/eason/playground/ai-agent-loop/tests/test_docs_architecture_contract.sh:34) 與 [`tests/test_docs_architecture_contract.sh:189`](/Users/eason/playground/ai-agent-loop/tests/test_docs_architecture_contract.sh:189)。

`ARCH-02` 只確認文件出現 `As-Is`、`To-Be`、`Shadow` 及 Mermaid 區塊數量，未驗證五個專案各自的狀態；未達 `milestones.md:154` 要求的兩組專案歸屬獨立斷言。

實測將 `docs/architecture.md:24–25` 的兩個專案都改成 **As-Is（已上線）**，測試仍 exit 0、98 PASS。

**判定：第一層硬阻塞。** 需逐列驗證三個 As-Is 專案與兩個 To-Be 專案的歸屬。

### [建議]

無。

### [領域提醒]

`README.md:9`、`:15` 使用完成勾選描述五專案串接與蒸餾能力，而架構文件明列兩個專案仍在 To-Be／Shadow 階段。建議首頁直接標示整合狀態，降低讀者誤認為已完成上線串接的機會；未達重大三條件，不列阻塞。

## 4. 未驗證項目與原因

- **外部專案執行行為**：未執行模型推論、軌跡匯出、訓練、回退或安裝流程。本次需求是文件與契約測試；`milestones.md:160` 亦明列外部實況須另行驗收。
- **Mermaid 實際渲染**：未執行；`milestones.md:161` 已列為非目標。
- **歷史 TDD 紅燈順序**：已讀驗收 log 與提交說明，但所讀資料未提供可核實的初始 RED 執行紀錄。本次變異實驗僅證明目前測試的敏感度。
- **RAG 來源有效性**：查詢未取得本專案 approved 裁示，`rag_verify` 無文件可核對，不能據此宣稱已驗證來源雜湊。指定 auditor CLI 對審查包執行 exit 1，將測試標籤 `ARCH-05`／`ARCH-06` 誤認為文件引用；核對 `review-pack.md:30–58` 後，確認它們是測試輸出，未列為產品阻塞。
- **AC 記憶引用**：指定唯讀 CLI 對規劃執行 exit 0，結果為 `NO_CITATIONS`；無引用可進一步驗證。
- **沙盒限制**：初次記憶體實驗因 here-document／here-string 嘗試建立暫存檔而被拒絕；改用不落盤的程序替代後完成。正式驗收指令均已成功執行。

結論：文件主體與既有安裝契約符合要求，但新增測試未能保護已明訂的關鍵不變條件。依反偷懶檢查清單，兩項均屬第一層硬阻塞。

審計結論：需修正