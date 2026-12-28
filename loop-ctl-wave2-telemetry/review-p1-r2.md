基準 SHA：c073ce7ac0417a6f0f2dac2b3621d10f3d1252d0
受審 SHA：468129a053eb582f4f2ffdb95ad21ebcdb2996b6

本輪需修正：前兩項程式修正已有支持證據，但指定的本機驗收條件仍未在本輪重現。此為驗收缺口，尚無證據顯示是本次程式變更造成的回歸。

**問題清單**

1. **[阻塞] `status --json` 的指定驗收斷言仍失敗。**  
   [plan.md:17](/Users/eason/playground/ai-agent-loop-records/loop-ctl-wave2-telemetry/plan.md:17) 要求 `agent-context.reason == null`。本輪原始指令及指定 `LOOP_CTL_AC_PYTHON` 的版本皆 exit 0，但該欄位均為 `"exit_3"`。另執行移除 `WORKFLOW_RAG_DB` 的版本，結果仍相同，審查輔助驗收斷言 exit 1。依第一層完成條件判定，仍須釐清並補足可核對的成功執行證據；不應因此直接擴大程式修改範圍。交接已有成功 JSON，但本輪無法重現其執行環境（[handoff-p1.md:108](/Users/eason/playground/ai-agent-loop-records/loop-ctl-wave2-telemetry/handoff-p1.md:108)）。

2. **[建議] 修正交接對沙箱差異的原因斷言。**  
   [handoff-p1.md:101](/Users/eason/playground/ai-agent-loop-records/loop-ctl-wave2-telemetry/handoff-p1.md:101) 將原因歸於 symlink 與家目錄存取限制。本輪直接執行 memory lifecycle CLI：未帶資料庫時 exit 0、讀到 8 筆；加入 `--rag-db` 後 exit 3，輸出為 `failed to read rag.sqlite in read-only mode: disk I/O error`。目前證據支持資料庫讀取失敗，尚不足以確認交接所述原因。

**驗證結果**

- `/bin/bash -n scripts/loop-ctl.sh tests/test_loop_ctl.sh`：exit 0。
- `git diff --check <基準> <受審>`：exit 0。完整差異僅涉及允許的兩個檔案；測試新增 345 行、無刪除。範圍依據：[plan.md:10](/Users/eason/playground/ai-agent-loop-records/loop-ctl-wave2-telemetry/plan.md:10)。
- 上輪數值溢位問題：原始探測函式的記憶體隔離檢查中，`10**400` 正確回傳 `unknown`、所有資料欄位為 `None`；正常及巢狀報告回傳 `available`，錯誤型別、損毀 JSON、非有限數值均降級。輔助命令 exit 0；實作見 [loop-ctl.sh:1406](/Users/eason/playground/ai-agent-loop-telemetry-p1/scripts/loop-ctl.sh:1406)、[loop-ctl.sh:1572](/Users/eason/playground/ai-agent-loop-telemetry-p1/scripts/loop-ctl.sh:1572)。此檢查替代檔案輸入，不能視為檔案系統整合驗收。
- 上輪目錄讀取問題：靜態確認已使用固定目錄描述元、逐層 `dir_fd` 開啟及 `O_NOFOLLOW`，並以 `finally` 關閉描述元；不再沿用上輪完整路徑開檔方式。證據：[loop-ctl.sh:1449](/Users/eason/playground/ai-agent-loop-telemetry-p1/scripts/loop-ctl.sh:1449)、[loop-ctl.sh:1506](/Users/eason/playground/ai-agent-loop-telemetry-p1/scripts/loop-ctl.sh:1506)、[loop-ctl.sh:1535](/Users/eason/playground/ai-agent-loop-telemetry-p1/scripts/loop-ctl.sh:1535)。
- `status`、`doctor`、`pending`、`dashboard` 各執行 linked 與 `--no-link` JSON，共八組：全部 exit 0、JSON 可解析、stderr 為空，未見 `/Users/`、`/home/` 或 HOME 路徑外洩；實際出現的遙測狀態分別為 `unavailable`、`standalone`。
- 基準版本唯讀執行也得到 `agent-context.reason == "exit_3"`，故未將此現象判為本次回歸。`git status --porcelain` 審查前後皆無輸出。

**未驗證項目與原因**

- 未執行 `bash tests/test_loop_ctl.sh`，包括帶 `LOOP_CTL_AC_PYTHON` 的版本：會建立、刪除檔案及執行 `chmod`，違反嚴格唯讀要求（[test_loop_ctl.sh:14](/Users/eason/playground/ai-agent-loop-telemetry-p1/tests/test_loop_ctl.sh:14)、[test_loop_ctl.sh:73](/Users/eason/playground/ai-agent-loop-telemetry-p1/tests/test_loop_ctl.sh:73)）。交接的 112／115 passed 為執行者回報，本輪未獨立重現。
- 未動態驗證目錄競態、符號連結及 staging fixture 情境：需要建立或替換檔案。
- 未執行跨倉整合測試；交接明列留待整合階段（[handoff-p1.md:110](/Users/eason/playground/ai-agent-loop-records/loop-ctl-wave2-telemetry/handoff-p1.md:110)）。未連線確認遠端推送狀態。

**試跑觀察**

系統 git 嘗試建立 `/tmp/xcrun_db-*` 快取，遭沙箱拒絕；唯讀命令仍取得結果。未提升權限、修改檔案或執行 git 寫入。

審查結論：需修正