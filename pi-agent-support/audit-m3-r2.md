## 1. 審查範圍與依據

本輪未發現阻塞；前輪 B1、S1 已修正。結論僅適用於 M3，不代表 AC-1 整體完成。

已讀完指定的需求、352 行規劃、125 行切片、審查包、前輪報告及反偷懶檢查清單，並核對完整差異、新增測試與相關共用函式。

- 工作目錄：`/Users/eason/playground/workflow-pi-m3`
- 基準 SHA：`bc8d473f08f7a11542ce93fab27407b402398ff6`
- 受審 SHA：`984d140faa6632596831eba8eaad1626edc4c31d`
- 分支符合審查包，工作樹乾淨；僅修改允許的四個檔案。
- 全程未修改檔案或執行 git 寫入。以下程式路徑相對於工作目錄。

## 2. 驗收標準逐項核對

| 項目 | 核對結果與證據 |
|---|---|
| Pi 選擇、模型家族與 tier 旗標 | 符合。解析與互動流程見 `install.sh:703`、`:1021`、`:1259`；stdin、PTY 測試見 `tests/test-pi-installer.sh:130`、`:151`。 |
| 環境變數及旗標優先序 | 符合。`install.sh:1133` 起依旗標、環境變數、既有設定取值；對應測試見 `tests/test-pi-installer.sh:167`、`:185`。 |
| 預設角色分工、MCP 探測 | 符合。`lib/workflow-common.sh:911`、`:923`、`:1329`；本輪實測單一 Pi、Pi＋Codex、Pi＋Claude＋Codex 分工，exit 0。 |
| 設定持久化、安裝冪等 | 符合。寫入與比較見 `lib/workflow-common.sh:823`、`install.sh:1763`、`:1811`；SHA-256 終點斷言見 `tests/test-pi-installer.sh:260`、`:290`。 |
| **B1：同名 RAG MCP 衝突保護** | **已修正。** `install.sh:2411` 辨識同名衝突，`:2536` 在複製、連結與設定寫入前拒絕；後續寫入始於 `:2590`。備份流程見 `lib/rag-mcp-config.sh:186`。測試檢查 exit 4、原檔雜湊不變、無新增設定／連結／備份，以及授權後備份與更新內容：`tests/test-pi-installer.sh:309`、`:323`、`:331`、`:348`。 |
| `--link`／`--no-link`、使用者條目保留 | 符合。實際 JSON 內容及重跑結果斷言見 `tests/test-pi-installer.sh:238`、`:255`、`:281`。 |
| `--status`、專案複製、重新啟動 dispatch | 符合。測試涵蓋顯示、相對連結、自包含 runtime 與新環境模型還原：`tests/test-pi-installer.sh:354`、`:385`、`:405`、`:437`。 |
| 卸載及使用者檔案保護 | 符合已核對路徑。先比對 MCP 內容再決定移除，見 `uninstall.sh:577`；終點斷言見 `tests/test-pi-installer.sh:478`、`:515`、`:532`。 |
| **S1：固定斷言總數** | **已修正。** `tests/test-pi-installer.sh:540` 固定為 108；`tests/helpers.sh:205` 在總數不符時回傳失敗。 |

已讀取[宿主完整驗證紀錄](/Users/eason/playground/ai-agent-loop-records/pi-agent-support/m3-r2-verify.log:1)，並用程式重新計數每組 `[PASS]`，與摘要一致：

| 套件 | 宿主紀錄 |
|---|---|
| Pi installer | 108/108，`:109` |
| 既有 installer | 339/339，`:449` |
| uninstaller | 235/235，`:685` |
| RAG installer | 290/290，`:976` |
| AC installer | 105/105，`:1082` |

上述為宿主執行證據，並非本輪獨立重跑結果。本輪獨立實測：

- `shellcheck -S warning install.sh uninstall.sh lib/workflow-common.sh tests/test-pi-installer.sh`：exit 0。
- `/bin/bash workflow-qa/check-agent-neutrality.sh`：exit 0，12 targets、1 exempted。
- 四個變更腳本逐一執行 `/bin/bash -n`：exit 0；本機 Bash 為 3.2.57。
- Pi 非互動安裝 `--no-link --dry-run`：exit 0；目標目錄仍不存在。
- 從實際程式抽取同名判定函式，以既有 fixture 唯讀執行：存在名稱回傳 0，不存在名稱回傳 1。
- `git diff --check bc8d473 HEAD`：exit 0。

反偷懶核對：未刪改既有測試；新增案例呼叫真實安裝流程，並檢查檔案內容與副作用，未以 mock 取代衝突判定。移除拒絕分支會破壞 S3.14 等斷言；此為程式追蹤判斷，未實施變異測試。

## 3. 問題清單

- **[阻塞] 無。** 未發現第一層硬阻塞，亦無同時符合第二層重大三條件的新發現。
- **[建議]** 可補 TOML 同名衝突及舊版 Python fallback 的專項測試。新增分支位於 `install.sh:2292`，本輪新增衝突案例使用 JSON；目前沒有證據顯示 TOML 路徑失敗。
- **[領域提醒] 無新增項目。**

前輪 B1 已回查原始規範與實作，並非直接採信前輪判定或本輪修正說明。

## 4. 未驗證項目與原因

- 未獨立重跑五套安裝／卸載測試：它們會建立、修改及刪除檔案，Pi 套件另含 `git init`（`tests/test-pi-installer.sh:383`、`:431`），不符合本次嚴格唯讀限制。
- 未執行實際備份、覆寫、卸載及變異測試；動態結果依已核對的宿主紀錄，搭配本輪程式追蹤判定。
- 未重跑 `run-all.sh`、`scan-quiet.sh`；完整整合驗收列於 M4，未將 AC-1 整體標為完成。
- RAG approved 裁示查詢及來源驗證未發現雜湊違規；審查包的 RAG／AC 引用檢查均為零筆，AC 回傳 `NO_CITATIONS`，不代表已驗證所有本機記憶內容。
- 真實 Pi、線上 API 與 `pi-subagents` 實機行為依需求列為非目標，未執行、未列阻塞。

審計結論：通過