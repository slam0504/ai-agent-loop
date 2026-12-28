基準 SHA：c073ce7ac0417a6f0f2dac2b3621d10f3d1252d0
受審 SHA：af305eab370d7849e8933cca1816f83dd0b7e022

本輪未發現阻塞問題；上一輪的 `~/` 展開錯誤已修正。全程未修改檔案，未執行 git 寫入操作。

以下紀錄路徑均位於 `/Users/eason/playground/ai-agent-loop-records/fix-portable-ac-python/`。

1. **審查結果與問題清單**

   - 三支腳本均改用 `${cfg_val#\~/}`：`tests/test_redline_invariants.sh:83`、`tests/test_wave1_integration.sh:106`、`tests/e2e/run.sh:86`。本輪以 Bash 3.2.57 抽取完整解析函式，實測未加引號、單引號及雙引號的 `~/` 設定，均回傳正確展開路徑。
   - 修改符合 `plan.md:7–17` 的範圍與解析優先序。程式化比較確認：僅變更允許的三檔；移除新增函式並還原初始化後，內容與基準完全一致，既有斷言未被刪改。檢查 exit `0`，輸出 `HEAD, clean worktree, allowed file scope, baseline preservation: PASS`。
   - [建議] 將 `~/` 展開與候選優先序案例保存為可重複執行的回歸測試。目前交接僅記載抽取函式實測，未提供測試程式路徑（`handoff-p1.md:20`）；本次 diff 也未新增對應斷言。此項不影響本輪修正的實測結果。

2. **驗證結果**

   - 版本與工作樹：HEAD 符合受審版本、工作樹乾淨、本機遠端追蹤參照相符；程式化核對 exit `0`。
   - `git diff --check c073ce7 af305ea`：exit `0`。
   - `! grep -rn '/Users/eason' tests/`：exit `0`。
   - `/bin/bash -n tests/test_redline_invariants.sh tests/test_wave1_integration.sh tests/e2e/run.sh`：exit `0`。
   - 設定 `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground`、`WAVE1_AC_PYTHON=/nonexistent/py` 執行 redline：如預期 exit `1`，輸出 `[FATAL] fail-closed: agent-context python not executable`，在寫檔前退出（`tests/test_redline_invariants.sh:124–133`）。
   - `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground /bin/bash tests/test_threshold_sync.sh`：exit `0`，`PASS=4 FAIL=0`；包含實際跨倉一致性檢查及三項記憶體變異檢查。
   - 記憶體解析測試：三份函式內容一致，每份九項，共 `PASS=27 FAIL=0`，檢查 exit `0`。涵蓋明確無效覆寫、有效／無效 workflow 覆寫、無候選、設定絕對路徑、三種 `~/` 格式及不可執行設定。為避免寫入設定檔，僅將 stdin 的「一般檔案」判定替換為真；可讀性、解析及可執行性檢查仍使用原程式與實際檔案。這是函式層驗證。
   - 主工作樹 `assets/dashboard-hud.png` 與基準 blob 位元組一致：程式化比較 exit `0`。此結果確認目前內容，不推斷歷史還原操作。

3. **未驗證項目與原因**

   - 未執行正常路徑的 redline、`tests/e2e/run.sh`、wave1 的 `--e2e-only` 或完整 Part B：這些腳本會建立、刪除暫存檔，違反嚴格唯讀限制。寫入位置見 `tests/test_redline_invariants.sh:130–144`、`tests/e2e/run.sh:136–161`、`tests/test_wave1_integration.sh:153–162`。
   - 交接所列 redline `PASS=37`、前輪 E2E `PASS=52`、wave1 `PASS=22`，本輪未獨立重現；完整 Part B 亦未執行（`handoff-p1.md:24–28`）。
   - 未完整覆蓋所有候選路徑、設定格式及真實設定檔組合；27 項函式測試不代表完整整合驗收。
   - 未連線確認遠端推送；僅確認本機追蹤參照。

4. **試跑觀察**

   - 記憶體測試首次因我撰寫的 stdin 轉接器參數計數錯誤而 exit `1`；修正轉接器後全部通過。該失敗屬審查工具問題。
   - Git 查核曾出現 `xcrun` 無法建立 `/tmp/xcrun_db-*` 快取的環境訊息；相關查核仍成功，未提權或建立替代快取。

審查結論：通過