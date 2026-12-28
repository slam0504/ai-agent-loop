基準 SHA：c073ce7ac0417a6f0f2dac2b3621d10f3d1252d0
受審 SHA：fb1d193d1dec7812a96d7bd3c63f5a6b0dc0e894

本輪需修正：三支腳本的 `~/` 路徑展開均有可重現的錯誤。全程未修改檔案，未執行 git 寫入操作。

1. **問題清單**

   - [阻塞] `roles.conf` 的 `ac_python=~/…` 無法正確展開家目錄。位置：`tests/test_redline_invariants.sh:83`、`tests/test_wave1_integration.sh:106`、`tests/e2e/run.sh:86`。
   
     原式 `${cfg_val#~/}` 沒有移除字面上的 `~/`。以 Bash 3.2.57 執行三檔抽出的原始展開敘述，輸入 `~/.cache/agent-context-py314-venv/bin/python`，三者實際皆得到：
   
     ```text
     /Users/eason/~/.cache/agent-context-py314-venv/bin/python
     ```
   
     預期路徑相等斷言均 exit `1`。因此有效的設定可能被忽略而使用其他候選，或最終因無可用直譯器退出。這也與交接紀錄宣稱支援前導 `~/` 不符（`/Users/eason/playground/ai-agent-loop-records/fix-portable-ac-python/handoff-p1.md:17`）。屬實際驗證失敗，依第一層規則判定需修正。建議以字面模式移除前綴，例如 `${cfg_val#\~/}`，並補上能區分設定路徑與候選路徑的回歸案例。

2. **驗證結果**

   - 範圍核對：`git diff --name-only` 僅列出規劃允許的三支腳本；diff 未更動既有測試斷言，僅新增解析函式及替換 `AC_PYTHON` 初始化。允許範圍見交接目錄的 `plan.md:7–11`。
   - 版本核對：HEAD 與本機遠端追蹤分支均符合受審版本；`git diff --exit-code <受審版本> -- <三支腳本>` exit `0`，工作樹狀態輸出為空。
   - `! grep -rn '/Users/eason' tests/`：exit `0`。
   - `/bin/bash -n tests/test_redline_invariants.sh tests/test_wave1_integration.sh tests/e2e/run.sh`：exit `0`。
   - `git diff --check <基準版本> <受審版本>`：exit `0`。
   - 設定 `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground`、`WAVE1_AC_PYTHON=/nonexistent/py` 執行 redline 測試：如預期 exit `1`，輸出直譯器不可執行的 `[FATAL] fail-closed`，在建立暫存目錄前退出（`tests/test_redline_invariants.sh:124–133`）。
   - `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground /bin/bash tests/test_threshold_sync.sh`：exit `0`，`PASS=4 FAIL=0`。
   - 在記憶體抽取三份完整解析函式，以 `/bin/bash` 各驗證六種情境：明確無效覆寫、有效 workflow 覆寫、無效 workflow 回退、實際 roles.conf、家目錄 cache 候選、所有候選不存在。共 **18 項通過**，檢查程式 exit `0`；三份函式內容一致。
   - 另執行上述 `~/` 展開斷言：**三項失敗**，檢查程式 exit `1`。此項僅驗證原始展開敘述，沒有宣稱完成整支腳本的整合驗證。

3. **未驗證項目與原因**

   - 未重跑正常路徑的 `tests/test_redline_invariants.sh`、`tests/e2e/run.sh`、`tests/test_wave1_integration.sh --e2e-only` 或完整版本：這些指令會建立及刪除暫存檔，不符合本輪嚴格唯讀限制。寫入位置分別見 `tests/test_redline_invariants.sh:130–144`、`tests/e2e/run.sh:136–161`、`tests/test_wave1_integration.sh:153–162`。
   - 交接紀錄的 `PASS=37`、`PASS=52`、`PASS=22` 為執行者回報，本輪未獨立重現；完整 Part B 原本也列為未驗證（交接紀錄 `:23–30`）。
   - 未完整驗證所有候選路徑與設定格式組合；本輪 18 項結果不代表完整組合覆蓋。
   - 未連線確認遠端推送狀態，僅核對本機遠端追蹤參照。
   - 規劃提及主工作樹圖片還原；本輪只確認受審工作樹存在 `assets/dashboard-hud.png`，未查核主工作樹的還原操作。

4. **試跑觀察**

   Git 唯讀指令曾輸出 `xcrun` 無法建立 `/tmp/xcrun_db-*` 快取的警告；相關查核仍回傳 exit `0` 並提供結果。本輪未提權、未建立替代快取，也未將該環境警告列為程式缺陷。

審查結論：需修正