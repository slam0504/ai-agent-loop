基準 SHA：c073ce7ac0417a6f0f2dac2b3621d10f3d1252d0
受審 SHA：292f493429819c3894fe7cb7889a9f95efde7910

本輪需修正。依草案第 4.4 節，以下屬異常降級契約、安全保證及完成條件問題，適用第一層阻塞判定。

**問題清單**

1. **[阻塞] 數值溢位未安全降級，會中斷整體輸出。**  
   `scripts/loop-ctl.sh:1412` 的 `float(val)` 可能拋出 `OverflowError`，但呼叫端 `scripts/loop-ctl.sh:1552` 僅捕捉 `ValueError`。本輪以記憶體檔案替代檔案輸入，直接執行原始 `_probe_calibration_telemetry()`：正常數值回傳 `available`、錯誤型別回傳 `unknown`，但合法 JSON 整數 `10**400` 得到 `UNCAUGHT OverflowError int too large to convert to float`。這不符合交接承諾的異常降級 `unknown`／`null`。應補齊例外處理及回歸測試。證據：`scripts/loop-ctl.sh:1406`、`scripts/loop-ctl.sh:1543`；交接紀錄 `handoff-p1.md:7`。

2. **[阻塞] 目前讀檔方式不足以支持交接宣稱的目錄競態防護。**  
   目錄檢查與實際開檔分開執行，最後仍以完整路徑開檔；`O_NOFOLLOW` 對最後一個路徑元件的限制，不能固定先前檢查過的目錄身分。因此不能保證交接所稱「避免 TOCTOU 或符號連結越界」。應以固定的目錄檔案描述元及相對開檔方式維持讀取邊界，並補相應驗證。這是靜態判定，本輪未執行競態重現。證據：`scripts/loop-ctl.sh:1462`、`scripts/loop-ctl.sh:1486`、`scripts/loop-ctl.sh:1511`；[交接紀錄:16](/Users/eason/playground/ai-agent-loop-records/loop-ctl-wave2-telemetry/handoff-p1.md:16)。

3. **[阻塞] 本機驗收條件尚未重現。**  
   規劃要求 `status --json` 的 `agent-context.reason == null`，本輪實測卻為 `"exit_3"`；指定交接使用的 `LOOP_CTL_AC_PYTHON` 後結果相同。兩次指令皆 exit 0，但未符合該欄位條件。唯讀執行基準版本也得到 `"exit_3"`，故**不是本次變更新增的回歸**；仍須釐清環境並補驗收證據，不能據此擴大修改範圍。證據：[規劃書:17](/Users/eason/playground/ai-agent-loop-records/loop-ctl-wave2-telemetry/plan.md:17)；本輪 `bash scripts/loop-ctl.sh status --json` 輸出。

**驗證結果**

- `/bin/bash -n scripts/loop-ctl.sh tests/test_loop_ctl.sh`：exit 0；本機 Bash 為 3.2.57。
- `git diff --check <基準> <受審>`：exit 0。變更僅限規劃允許的兩個檔案；既有測試未刪改，新增 288 行測試。
- `status`、`doctor`、`pending`、`dashboard` 各執行 linked 與 `--no-link` 的 `--json`，共八組：全部 exit 0、JSON 可解析、stderr 為空，未發現 `/Users/`、`/home/` 或 HOME 路徑外洩。linked 遙測為 `unavailable`；`--no-link` 遙測為 `standalone`。
- 原始探測函式的記憶體隔離檢查：正常與巢狀報告可讀、錯誤型別降級正常；數值溢位失敗，詳問題 1。此項不替代檔案系統整合驗收。
- `git status --porcelain` 前後均無輸出；未修改檔案或執行 git 寫入。

**未驗證項目與原因**

- 未執行 `bash tests/test_loop_ctl.sh`，包括帶 `LOOP_CTL_AC_PYTHON` 的版本：套件會建立／刪除暫存檔、執行 `chmod`，違反嚴格唯讀限制（`tests/test_loop_ctl.sh:14`、`:19`、`:73`）。交接記載的 109／112 passed 僅為執行者回報，本輪未獨立重現。
- 未執行 `tests/test_wave1_integration.sh`、`tests/e2e/run.sh`：交接明列留待整合階段，本輪亦未取得可唯讀執行的證據（`handoff-p1.md:27`）。
- 未動態驗證目錄競態、實體校準檔讀取及 staging fixture 情境：建立／替換相關檔案會違反唯讀限制。
- 遠端推送狀態僅核對本機追蹤參照一致，未連線重新查證。

**試跑觀察**

唯讀 git 指令均取得結果，但系統 git 額外嘗試建立 `/tmp/xcrun_db-*` 快取，被沙箱拒絕；未提升權限或建立快取。另，初次抽取內嵌 Python 的審查輔助指令有語法錯誤，修正抽取方式後才執行上述函式檢查，未將輔助指令錯誤計為產品缺陷。

審查結論：需修正