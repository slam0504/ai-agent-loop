## 1. 審查範圍與依據

本輪未發現 M8 阻塞問題，通過範圍限於文件與契約測試同步。

已讀完指定的需求、352 行里程碑規劃、反偷懶清單、M8 切片與審查包，並核對實際 diff、測試及宿主驗證紀錄。

- 工作目錄：`/Users/eason/playground/ai-agent-loop-pi-m8`
- 基準 SHA：`4eddf667236fc5a119e26a9874fa39a37d858604`
- 受審 SHA：`68c6e5321dab4e3829eaf764d386e99b0579f79d`
- HEAD 與指定版本一致；六個變更檔案均在允許範圍，未修改 `scripts/**`。
- 全程未修改檔案或執行 git 寫入。以下相對路徑均以目標工作目錄為準。

## 2. 驗收標準逐項核對

| 核對項目 | 結果與證據 |
|---|---|
| README 納入 Pi | 符合。`README.md:14`、`README.md:80` 記載適配、雙隔離模式及實機驗證限制。 |
| 安裝、模型與設定 | 符合。`docs/installation.md:149` 記載 MCP／Extension Hooks；`:190`–`:193` 記載模型家族、tier 與解析優先序；`:251`、`:272`–`:276` 記載 Pi 路徑與環境變數。 |
| 隔離與降級契約 | 符合。`docs/architecture.md:112`–`:125` 記載唯讀白名單、exit 5、五段 MCP 判定、角色參數與預取失敗處理。已對照 `workflow-pi-m4` 相應實作查證。 |
| 排錯與使用者檔案保護 | 符合。`docs/troubleshooting.md:94`–`:110` 涵蓋 MCP 降級、extension 未觸發、屬主保護及 custom 模型錯誤。 |
| 文件契約測試 | 實測：`bash tests/test_docs_architecture_contract.sh` exit 0；`bash tests/test_docs_install_flow.sh` exit 0。新增斷言確實讀取文件，既有斷言未刪除或停用；關鍵字／章節檢查符合本里程碑指定方式。 |
| 控制面回歸 | 宿主紀錄 `../ai-agent-loop-records/pi-agent-support/m8-verify.log:372` 為 `125 passed, 0 failed`。本次另實測 `/bin/bash scripts/loop-ctl.sh status --no-link --json`、`doctor --no-link --json`、`pending --no-link --json`，均 exit 0；完整套件未獨立重跑，原因見第 4 節。 |
| 範圍、語法與工作樹 | 實測：`git diff --check 4eddf66 HEAD` exit 0；`git --no-optional-locks status --porcelain=v1` exit 0、無變更輸出。兩份文件測試、控制面測試與控制面腳本各自執行 `/bin/bash -n <檔案>`，均 exit 0。 |

另已查詢生效的 approved 工作流裁示並執行 `rag_verify`，結果為 `verified`、無違規。審查包經 RAG／本機記憶唯讀 auditor 介面檢查，無引用失效項目；包內沒有待核對引用。

## 3. 問題清單

- **[阻塞] 無。** 未發現第一層硬阻塞，亦未發現同時符合重大三條件的第二層問題。
- **[建議]** `docs/architecture.md:175` 的內圈流程圖仍只列 Claude Hooks／手動同步；可補上 Pi Extension，與 `:189` 的文字保持一致。不影響本輪契約。
- **[領域提醒]** 離線驗證不能證明企業環境中的 Pi 載入器、MCP adapter 與 `pi-subagents` 整體相容性。文件已揭露此限制，且真實 Pi 測試屬明定非目標，因此不列阻塞。

## 4. 未驗證項目與原因

- 未獨立重跑 `bash tests/test_loop_ctl.sh`：`tests/test_loop_ctl.sh:13`–`:22` 會建立及刪除暫存目錄，`:73`–`:77` 會執行 `chmod`，不符合本次嚴格唯讀限制。125 項通過屬已讀取的宿主紀錄。
- 未執行寫檔式變異測試；本輪以實際斷言、呼叫位置及 diff 檢查假測試與漏跑風險。
- 未安裝真實 Pi、呼叫線上模型或驗證實機整合，遵守需求非目標。
- 未重跑 AC-1～AC-3 全套測試；相依程式僅供 M8 文件介面查證。
- git 指令出現沙盒拒絕建立 `xcrun` 暫存快取的訊息，但上述查詢仍回傳 exit 0 並取得結果；未提升權限。

審計結論：通過