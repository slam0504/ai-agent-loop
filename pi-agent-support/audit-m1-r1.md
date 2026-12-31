## 1. 審查範圍與依據

已讀完指定的需求、350 行規劃、113 行切片、審計檢查清單與審查包，並核對四個變更檔案、相關共用函式、呼叫端及 CI 設定。以下程式路徑均相對於 `/Users/eason/playground/workflow-pi-m1`。

- 基準 SHA：`9e642aaf3230f20c0ca2bdfe086a44d6f5c847c2`
- 受審 SHA：`a5f155e2c40aaff989b17d065a462738e8721f96`
- 分支：`feat/pi-agent-support-m1`
- 工作樹：`git --no-optional-locks status --porcelain=v1` exit 0，無變更項目；另有沙盒拒絕 xcrun 暫存快取的診斷訊息。

本次僅判定 M1；M2–M4 的 dispatch、安裝與完整整合驗收不提前要求完成。未修改檔案或執行 Git 寫入。

## 2. 驗收標準逐項核對

| 項目 | 核對結果與證據 |
|---|---|
| C1 Adapter 載入與介面 | 已核對必填函式、skills 路徑、唯讀 argv、模型旗標與 MCP 設定位置。證據：`agents.d/pi.sh:4`、`:20`、`:82`、`:123`、`:135`。本次 Bash 3.2 不寫檔斷言亦涵蓋這些輸出。 |
| C2 六層解析優先序 | 實作順序符合切片：CLI、環境 tier、設定 tier、環境 family、設定 family、內建值。證據：`lib/workflow-common.sh:1038`、`:1049`、`:1069`、`:1081`、`:1089`、`:1099`。設定檔相關層級僅完成靜態核對。 |
| 家族預設、custom 缺值與非法模型 | 本次不寫檔檢查共 **39 項斷言通過**，程序 exit 0，使用 Bash `3.2.57`；涵蓋三個內建家族、custom 缺值拒絕、CLI／環境覆寫及非法值拒絕。實作定位：`agents.d/pi.sh:49`、`lib/workflow-common.sh:996`。 |
| 持久化與重新啟動還原 | 測試包含實際寫入設定及新 Bash 程序重讀；並非只比較 mock 回傳。證據：`tests/test-pi-adapter.sh:249`、`:262`、`:278`。本次未執行，原因見第 4 節。 |
| 既有測試與假測試檢查 | diff 保留原測試，新增六項斷言，預期總數由 243 增為 249；新套件要求 68 項。共用 summary 會拒絕總數不符。證據：`tests/test-adapter.sh:1015`、`:1035`、`tests/test-pi-adapter.sh:293`、`tests/helpers.sh:198`。未發現核心解析邏輯被 mock 掉。 |
| Bash 語法 | 實測：逐檔執行 `/bin/bash -n` 檢查四個變更腳本，exit 0。 |
| ShellCheck | 實測：`shellcheck -S warning agents.d/pi.sh` exit 0；`shellcheck -S warning lib/workflow-common.sh tests/test-adapter.sh` exit 0；新測試檔失敗，見阻塞 B1。 |
| 中立性 | 實測：`/bin/bash workflow-qa/check-agent-neutrality.sh` exit 0，12 targets、1 exempted。 |
| 修改邊界 | 檔案名稱均在允許清單內，但共用 writer 的修改超出 M1 限定區段，見阻塞 B2。 |
| 知識庫與本機記憶 | 查得 approved、active 的 `ai-agent-loop:aal-004`；`rag_verify` 回報來源有效、無違規。審查包的 RAG／AC auditor CLI 均 exit 0，但引用清單為空，不能據此宣稱查驗過任何本機記憶來源。 |

## 3. 問題清單

- **[阻塞 B1／第一層：自動化驗證失敗] 新測試無法通過必要的 ShellCheck。**  
  `tests/test-pi-adapter.sh:8` 宣告未使用的 `PI_ADAPTER`，觸發 SC2034。  
  **證據：`shellcheck -S warning tests/test-pi-adapter.sh` exit 1。**  
  已單獨重跑確認；這不是暫存檔或沙盒造成的失敗。需求 `request.md:17` 要求 warning 等級通過，CI 也會掃描所有已追蹤腳本（`.github/workflows/ci.yml:39`、`:46`）。移除無用變數即可修正。

- **[阻塞 B2／第一層：超出階段修改範圍] M1 修改了既有共用設定 writer。**  
  `lib/workflow-common.sh:756`、`:762`、`:772`、`:823` 擴充 `wf_cfg_write_full` 的參數介面與輸出內容。切片 `slice-m1.md:86`、`:91` 限定為新增 pi 相關函式與 agent 清單註冊處；共用設定讀寫區段則列於 M3（`milestones.md:179`）。  
  對抗核對後，M1 確實要求持久化驗收，但可透過本次新增的 pi 專用函式完成；該要求不能直接視為擴充既有共用 writer 的授權。應將這部分移至 M3，或先明確修訂階段邊界再送審。

- **[建議]** 無。
- **[領域提醒]** 真實 Pi 旗標接受度、模型識別字及 MCP 擴充隔離效果仍未經真實環境確認；屬規劃已揭露的限制，本次不列阻塞。

以上兩項均屬第一層判定；未另以第二層重大三條件新增阻塞。

## 4. 未驗證項目與原因

- 未執行 `test-pi-adapter.sh`、`test-adapter.sh`、`test-config-lib.sh`：套件會建立及修改暫存檔；其中 `test-adapter.sh:42` 還會執行 `git init`，不符合本次嚴格唯讀限制。
- 因此，審查包所列 **68／249／144 passed** 僅是宿主提供的結果，本次未獨立重現；設定持久化、重啟還原及完整回歸仍待重跑。
- 未執行 `scan-quiet.sh` 與完整 `run-all.sh`：涉及暫存寫入及上述測試套件。
- 未實作或執行檔案變異測試；僅靜態檢查斷言、計數與實際受測函式。
- 未安裝真實 Pi 或呼叫線上模型，遵守需求明列的非目標。

結論：本次發現一項可重現的靜態驗證失敗，以及一項階段範圍不符，M1 尚未達通過條件。

審計結論：需修正