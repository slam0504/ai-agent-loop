## 1. 審查範圍與依據

本輪 M4 未發現阻塞問題；完整測試結果採宿主紀錄，本次獨立重跑可保持唯讀的檢查。

- 工作目錄：`/Users/eason/playground/workflow-pi-m4`
- 分支：`feat/pi-agent-support-m4`
- 基準：`c89ecd7`
- 受審 SHA：`bafb468cf92200c401d9e50736d536f6d7baa9de`，與 HEAD 相符。
- 已讀完需求、352 行里程碑規劃、審計檢查清單、M4 切片及審查包，並核對三個變更檔全文、直接依賴與驗收紀錄。
- 本輪核對 AC-1 的 M4 整合範圍，不代表 AC-2～AC-4 或整體專案驗收。

全程未修改檔案，未執行 git 寫入。

## 2. 驗收標準逐項核對

| 項目 | 結果與證據 |
|---|---|
| 四支 Pi suite 明列註冊 | 符合。[tests/run-all.sh:89](/Users/eason/playground/workflow-pi-m4/tests/run-all.sh:89) 明列四支測試；第 111 行逐支經 `scan-quiet.sh` 執行，失敗即停止。 |
| 中立性負向案例 | 符合。[test-agent-neutrality.sh:145](/Users/eason/playground/workflow-pi-m4/workflow-qa/tests/test-agent-neutrality.sh:145) 的 T3m 呼叫真實檢查器，要求 exit 1 且定位第 2 行；第 292 行檢查總數 29，未降低既有斷言。另以原始 `scan_file` 函式在記憶體中實測：模型輸入 exit 1、乾淨輸入 exit 0；停用偵測條件後模型輸入 exit 0，確認該案例能辨識目標行為遭破壞。 |
| Bash 3.2 與 ShellCheck | 通過。本機 `/bin/bash` 為 3.2.57；對 `git ls-files -z '*.sh'` 列出的 77 支腳本逐支執行 `/bin/bash -n`，exit 0；逐支執行 `shellcheck -S warning`，exit 0。 |
| 中立性品質檢查 | 實測：`/bin/bash workflow-qa/check-agent-neutrality.sh --ci` exit 0，檢查 12 個目標、整檔豁免 1 個，未擴大白名單。 |
| 全套整合與 quiet-error 掃描 | 宿主紀錄支持通過：四支 Pi suite 分別為 68／115／18／108 項，皆零失敗；[m4-run-all.log:3760](/Users/eason/playground/ai-agent-loop-records/pi-agent-support/m4-run-all.log:3760) 記載 25 支 shell suite 全數通過掃描，第 3792 行記載六階段完成。Python 有一項 skip，詳見第 4 節。 |
| 真實 parser 與唯讀修補 | [test-pi-prefetch-contract.sh:118](/Users/eason/playground/workflow-pi-m4/tests/test-pi-prefetch-contract.sh:118) 僅補 `-B`，未替換真實 parser 或放寬斷言。獨立重跑兩個錯誤參數組合，均為 exit 64、`USAGE_ERROR`，不是 import 或 fixture 失敗。 |
| 修改範圍與工作樹 | 差異僅三個申報檔，未修改禁止的 adapter。實測：`git diff --check c89ecd7..HEAD` exit 0；`git status --porcelain --untracked-files=all` exit 0、無變更輸出。 |

另已透過唯讀 RAG 查驗相關 approved 裁示 `aal-001`、`aal-004`，來源驗證皆通過，無 `SOURCE_HASH_MISMATCH`。本機記憶 auditor CLI 回傳 exit 0、`NO_CITATIONS`；審查包沒有需查驗的本機記憶引用。

## 3. 問題清單

- **[阻塞] 無。** 未發現第一層硬阻塞；亦無同時符合重大三條件的第二層問題。
- **[建議]** [test-pi-prefetch-contract.sh:119](/Users/eason/playground/workflow-pi-m4/tests/test-pi-prefetch-contract.sh:119) 與第 123 行僅要求非零 exit。可比照 AC 負向案例，要求 exit 64 與 `USAGE_ERROR`，避免未來其他執行錯誤造成假綠。本次已獨立確認實際失敗來自參數驗證，因此不列阻塞。
- **[領域提醒] 無新增項目。** 真實 Pi 相容性依既定非目標與待驗證假設處理。

## 4. 未驗證項目與原因

- 未獨立重跑完整 `run-all.sh`、fixture suites 與 `scan-quiet.sh` 包裝測試：它們會建立暫存檔，與嚴格唯讀要求衝突。本輪以實際程式與宿主執行紀錄交叉核對。
- 宿主紀錄 [m4-run-all.log:3785](/Users/eason/playground/ai-agent-loop-records/pi-agent-support/m4-run-all.log:3785) 明列 `OK (skipped=1)`；非 verbose 輸出不足以確認被略過的案例及原因，不宣稱所有 Python 案例均已執行。
- 未實測 Linux、真實 Pi CLI、線上模型 API、`pi-subagents` 與真實 Pi settings schema；後四項屬已宣告的非目標或待驗證假設。
- Git 指令曾輸出系統快取建立遭拒訊息，但相關唯讀命令均 exit 0 並取得結果；未提升權限或繞過限制。

審計結論：通過