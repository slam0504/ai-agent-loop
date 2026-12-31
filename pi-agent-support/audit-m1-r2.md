## 1. 審查範圍與依據

本輪未發現阻塞；前輪 B1、B2 均已修正。

已讀完指定的需求、350 行規劃、反偷懶檢查清單、113 行切片、本輪審查包與前輪報告，並核對四個變更檔案、相關共用函式、呼叫端及 CI。

- 工作目錄：`/Users/eason/playground/workflow-pi-m1`；以下程式路徑均相對於此。
- 基準：`9e642aa`
- 受審 SHA：`b9dac182487bb46342e003f898bc2a077247bf59`
- 分支：`feat/pi-agent-support-m1`
- 工作樹：`git --no-optional-locks status --porcelain=v1` exit 0，無變更項目。

本次僅判定 M1，不提前要求 M2–M4 的 dispatch、安裝與整合工作完成。未修改檔案或執行 Git 寫入。

## 2. 驗收標準逐項核對

| 項目 | 結果與證據 |
|---|---|
| C1：Adapter 載入與介面 | 符合。六個必要函式、精確唯讀 argv、模型旗標及 MCP 設定介面均存在。證據：`agents.d/pi.sh:4`、`:20`、`:82`、`:123`、`:135`；載入器檢查見 `lib/workflow-common.sh:240`。 |
| C2：六層解析優先序 | 順序符合契約。證據：`lib/workflow-common.sh:1022`、`:1033`、`:1053`、`:1065`、`:1073`、`:1083`。測試逐層建立衝突並比較明確結果，見 `tests/test-pi-adapter.sh:112`。 |
| 家族預設、custom 缺值與非法模型 | 本次以 `env -i … /bin/bash -c '…'` 執行不寫檔檢查，**41 項斷言通過、exit 0**，Bash `3.2.57`；涵蓋 C1、三個內建家族、custom 拒絕、CLI／環境覆寫、非法值及既有 agent 映射。證據：`agents.d/pi.sh:49`、`lib/workflow-common.sh:980`。 |
| 設定持久化與新程序重讀 | 測試實際呼叫設定 writer，再以 `env -i` 啟動新 Bash 重讀並比較 argv，未以 mock 取代解析核心。證據：`tests/test-pi-adapter.sh:248`、`:257`、`:262`、`:277`。宿主報告 68 passed、exit 0；本次未重跑寫入部分。 |
| B1：ShellCheck | 已解除。實測：`shellcheck -S warning agents.d/pi.sh lib/workflow-common.sh tests/test-pi-adapter.sh tests/test-adapter.sh` exit 0。 |
| B2：共用 writer 越界修改 | 已解除。以程式擷取函式全文比對基準，確認 `wf_cfg_write_full` 完全相同；仍維持 16 參數，見 `lib/workflow-common.sh:739`、`:758`。新增的 pi 專用 writer 位於 `:1087`，驗證成功後才替換設定檔，見 `:1160`、`:1165`。 |
| 既有測試與修改邊界 | 基準差異僅四個允許檔案。既有 adapter 測試保留，新增六項斷言，總數由 243 改為 249；證據：`tests/test-adapter.sh:1015`、`:1035`。共用計數器會拒絕漏跑，見 `tests/helpers.sh:198`。宿主另報 249／144 passed，均 exit 0。 |
| Bash 語法與中立性 | 實測：四個變更腳本逐一 `/bin/bash -n`，均 exit 0；`/bin/bash workflow-qa/check-agent-neutrality.sh` exit 0，12 targets、1 exempted。 |
| 知識庫與本機記憶 | 本次取得 approved、active 的 `ai-agent-loop:aal-004`；`rag_verify` 回報來源有效、無違規。RAG／AC auditor CLI 補齊參數後均 exit 0，但引用清單為空，不能宣稱已查驗本機記憶來源。 |

## 3. 問題清單

- **[阻塞]** 無。第一層檢查未發現驗證失敗、未達 M1 規格、假測試、越界修改或未實作 stub；第二層未發現同時符合重大三條件的新增問題。
- **[建議]** 無。
- **[領域提醒]** 真實 Pi 的旗標接受度、模型可用性與 MCP 擴充隔離效果仍未確認。需求已明列不安裝真實 Pi、不呼叫線上模型，本次不列阻塞；正式採用時仍須注意此限制。

## 4. 未驗證項目與原因

- 未執行 `test-pi-adapter.sh`、`test-adapter.sh`、`test-config-lib.sh`：套件會寫入暫存檔；`test-adapter.sh:42` 另會執行 `git init`，不符合本次嚴格唯讀限制。因此 **68／249／144 passed 是宿主提供的結果，本次未獨立重現**。
- 未執行 `scan-quiet.sh`、完整 `run-all.sh` 或檔案變異測試：涉及寫檔。僅完成測試差異、斷言、計數及目標狀態的靜態核對。
- 本機記憶 MCP 查詢因互動核准不可用而取消；改用允許的唯讀 CLI，回報 `NO_CITATIONS`。RAG CLI 首次缺少 `--report` 回傳 exit 64，補齊後 exit 0。
- Git 唯讀命令另出現 xcrun 暫存快取遭沙盒拒絕的診斷訊息；仍回傳所需 SHA、分支與狀態。
- 未驗證 Linux 執行結果及真實 Pi 環境；後者屬明列非目標。

結論：前輪阻塞已由目前程式碼與獨立唯讀檢查確認解除；依宿主提供的套件實測及本次審查證據，M1 第 2 輪可通過，未涵蓋的驗證如上。

審計結論：通過