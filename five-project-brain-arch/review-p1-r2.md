本輪需修正：文件測試全部通過，前輪私密目錄說明與交接來源問題已修正；但首筆階段 commit 仍不符合草案第 5.1 節，後續 squash 的承諾不能視為目前已達標。

基準 SHA：d32ba2ed9c1027a294866a511a85b58f235d3b87
受審 SHA：2708acd9533ba8ebbc2368066bf844891e4d22c6

**問題清單**

1. **[阻塞] 首筆階段 commit 仍缺少必要 trailers。**  
   實測讀取 `3b7ecd0` 的完整訊息，再交給 `git interpret-trailers --parse`，兩項命令皆 exit `0`，但 trailer 輸出為空；最新修正 commit 則正確輸出 `Refs`、`Phase`。草案[第 5.1 節:478](/Users/eason/playground/workflow/git-branch-workflow/git-branch-workflow-draft.md:478)要求一般階段 commit 包含這兩項欄位。[交接紀錄:19](/Users/eason/playground/ai-agent-loop-records/five-project-brain-arch/handoff-p1.md:19)已明確保留原 commit，僅承諾之後 squash，因此這項交付規格尚未滿足，依第一層判定需修正。流程同時禁止重寫歷史，應由整合者取得明確的處置或例外核定，不能由審查者自行豁免。

2. **[建議] `--labels` 被誤標為必填。**  
   [README.md:183](/Users/eason/playground/ai-agent-loop-p1/README.md:183)寫「必填 `--observations`、`--labels`」，但實際 CLI 的 [`__main__.py:277`](/Users/eason/playground/mcts-dual-system/src/mcts_engine/__main__.py:277)將 `--labels` 定義為 `default=None`，並明列為 optional。建議改成必填 `--observations`，另說明 `--labels` 用途。範例本身仍可成立，未符合第二層重大三條件，不阻塞。

3. **[建議] 區段檢查仍是關鍵字檢查，避免稱為完整語意驗證。**  
   [測試:159](/Users/eason/playground/ai-agent-loop-p1/tests/test_docs_architecture_contract.sh:159)擷取區段後，仍以字串是否存在判定；[測試:189](/Users/eason/playground/ai-agent-loop-p1/tests/test_docs_architecture_contract.sh:189)的狀態檢查也未綁定各專案所屬表列。因此不能完整保證狀態歸屬、先後順序或否定關係正確。這符合本案既定的字串契約測試範圍，但[交接紀錄:22](/Users/eason/playground/ai-agent-loop-records/five-project-brain-arch/handoff-p1.md:22)的「區段語意斷言」宜改為「區段關鍵字斷言」。

**完成條件與前輪問題查核**

- 五專案分工、認知對照與 As-Is／To-Be 表已具備，見 [architecture.md:9](/Users/eason/playground/ai-agent-loop-p1/docs/architecture.md:9)、[architecture.md:19](/Users/eason/playground/ai-agent-loop-p1/docs/architecture.md:19)；五專案資料流與睡眠蒸餾圖分別見第 29、165 行。
- L0／L1／L2 分層、評估順序、ECE 與 Shadow 限制已寫明，見 [architecture.md:188](/Users/eason/playground/ai-agent-loop-p1/docs/architecture.md:188)。
- 前輪私密目錄問題已修正：[architecture.md:196](/Users/eason/playground/ai-agent-loop-p1/docs/architecture.md:196)區分未設定、空值與不可用路徑，並區分公開評測和私密輸出；與本機相依程式的 [overlay.py:139](/Users/eason/playground/mcts-dual-system/src/mcts_engine/overlay.py:139)、[overlay.py:263](/Users/eason/playground/mcts-dual-system/src/mcts_engine/overlay.py:263)、[overlay.py:302](/Users/eason/playground/mcts-dual-system/src/mcts_engine/overlay.py:302)一致。
- 前輪交接來源問題已修正：[handoff-p1.md:4](/Users/eason/playground/ai-agent-loop-records/five-project-brain-arch/handoff-p1.md:4)起已提供分支、版本、狀態及可讀的 request、milestones、slice；未驗證項目見第 37 行。

**驗證結果**

於目標工作目錄執行。下表 `git` 使用 `/Library/Developer/CommandLineTools/usr/bin/git`；版本範圍均為上述指定範圍。

| 檢查 | 實測結果 |
|---|---|
| `/bin/bash --version` | exit `0`，Bash `3.2.57` |
| `/bin/bash -n tests/test_docs_architecture_contract.sh` | exit `0` |
| `/bin/bash tests/test_docs_install_flow.sh` | exit `0`，40 項 PASS |
| `/bin/bash tests/test_docs_architecture_contract.sh` | exit `0`，98 項 PASS，Mermaid 區塊數為 4 |
| `git diff --check <基準> <受審>` | exit `0`，無輸出 |
| `git diff --name-status <基準> <受審>` | exit `0`，僅修改兩份文件、新增架構測試，共三個允許檔案 |
| 指定版本範圍對既有測試、其他三份指南及 `assets` 執行 `git diff --quiet` | exit `0`，均未修改 |
| `git status --porcelain=v1` | exit `0`，無輸出 |
| `git diff --quiet <受審> --`、`git diff --cached --quiet` | 各 exit `0` |
| `git rev-parse HEAD` | exit `0`，符合指定受審版本 |
| `git merge-base --is-ancestor <基準> <受審>` | exit `0` |

公開邊界檢查已包含於上述架構測試；通過範圍為[測試:226](/Users/eason/playground/ai-agent-loop-p1/tests/test_docs_architecture_contract.sh:226)列出的路徑及憑證格式，不能據此推定所有可能的敏感資料格式皆已排除。

**未驗證項目與原因**

- 歷史 RED 執行過程：僅取得 [handoff-p1.md:30](/Users/eason/playground/ai-agent-loop-records/five-project-brain-arch/handoff-p1.md:30)摘要，未取得原始輸出與對應測試版本，不能確認歷史執行。
- 遠端即時推送狀態：僅確認本機 `origin/feat/five-project-brain-arch-p1-docs` 參照與受審版本相符，未連線查核遠端。
- Mermaid 渲染：未執行；本案規劃排除渲染驗證，本次只查原始內容及區塊數。
- `python -m mcts_engine run/export/calibrate` 真實執行、LoRA 訓練部署及秒級回退：未執行，涉及外部服務或檔案寫入，超出本次唯讀文件審查；本次僅靜態核對相依程式。
- 未執行任何 commit、squash、推送或其他 git 寫入。

**試跑觀察**

初次系統 Git 啟動器嘗試建立 `/tmp/xcrun_db-*`，遭沙盒拒絕；改用實際 Git 執行檔後完成檢查。另一次以 here-document 啟動驗證彙整時，shell 因無法建立暫存檔而 exit `1`；改用不需暫存檔的 `python3 -B -c` 後成功。兩者屬審查工具啟動限制，未列為產品測試失敗；審查未修改任何檔案。

審查結論：需修正