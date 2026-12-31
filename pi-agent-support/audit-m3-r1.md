## 1. 審查範圍與依據

本輪發現 **1 項阻塞**：Pi 安裝沿用的 RAG 註冊流程，可能在未取得 `--backup` 授權時覆寫使用者既有的同名 MCP 條目。

已讀完指定的需求、352 行里程碑規劃、125 行切片、48 行檢查清單與審查包，並核對變更程式、完整新增測試及相關共用函式。

- 工作目錄：`/Users/eason/playground/workflow-pi-m3`
- 基準 SHA：`bc8d473f08f7a11542ce93fab27407b402398ff6`
- 受審 SHA：`26ff897ff7c5984767759fcf95cc616f2200541c`
- HEAD 與分支符合審查包；工作樹乾淨，差異只有允許的四個檔案。
- 以下程式路徑均相對於上述工作目錄。本輪未修改檔案或執行 git 寫入。

## 2. 驗收標準逐項核對

| M3 驗收項目 | 核對結果與證據 |
|---|---|
| `--agents pi`、互動選擇與模型旗標 | 靜態符合。`install.sh:1021`、`install.sh:1259`；stdin 與 PTY 案例位於 `tests/test-pi-installer.sh:130`、`:151`。本輪未重跑互動測試。 |
| 環境變數、旗標優先序 | 靜態符合。`install.sh:1133` 起依旗標、環境變數、既有設定取值；衝突案例位於 `tests/test-pi-installer.sh:185`。 |
| 預設角色分工與 MCP 探測 | 符合已核對路徑。`lib/workflow-common.sh:911`、`:923`、`:1329`。實測單一 Pi、Pi＋Codex、Pi＋Claude＋Codex 的 `wf_default_assignment`，exit 0。 |
| `roles.conf` 持久化與冪等 | 寫入及比較邏輯存在：`lib/workflow-common.sh:823`、`install.sh:1783`、`:1807`。SHA-256 案例位於 `tests/test-pi-installer.sh:255`、`:285`；本輪未實測寫入。 |
| MCP 寫入並保留既有條目 | **未達，見 B1。** 不同名稱條目的保留有測試，但同名衝突缺少保護。 |
| `--status` 顯示 Pi | 靜態符合。`install.sh:439` 起顯示家族、tier 與 MCP adapter 狀態；測試位於 `tests/test-pi-installer.sh:295`。 |
| `--project-dir --copy`、重新啟動 dispatch 還原模型 | 測試涵蓋複製的 adapter、相對連結及新環境下的 `--model`：`tests/test-pi-installer.sh:327`、`:353`、`:378`。本輪未重跑。 |
| 卸載與使用者檔案保護 | 有內容比對、保留修改後條目及非遞迴清理：`uninstall.sh:577`、`:635`、`:683`、`:760`；終點斷言位於 `tests/test-pi-installer.sh:418`、`:454`。本輪未實測刪除。 |
| 反偷懶與修改範圍 | 未修改或刪除既有測試；新增測試呼叫真實 installer／uninstaller，並檢查設定、連結、MCP 內容及卸載結果。RAG／AC fixture 用於建立安裝相依，未取代受測安裝邏輯。未進行變異測試。 |

本輪實測：

- `shellcheck -S warning install.sh uninstall.sh lib/workflow-common.sh tests/test-pi-installer.sh`：exit 0。
- `/bin/bash workflow-qa/check-agent-neutrality.sh`：exit 0，12 targets、1 exempted。
- `/bin/bash -c 'for f in install.sh uninstall.sh lib/workflow-common.sh tests/test-pi-installer.sh; do /bin/bash -n "$f" || exit; done'`：exit 0；本機 `/bin/bash` 為 3.2.57。
- Pi 非互動安裝加 `--no-link --dry-run`：exit 0，輸出正確家族、tier 與三個 skills 連結計畫，未建立目標目錄。

## 3. 問題清單

**[阻塞 B1] 同名 RAG MCP 條目衝突時，未經授權仍會覆寫。**

- **要求**：`slice-m3.md:87` 要求保留既有 server 條目；`docs/link-contract.md:92` 明定設定不同須拒絕靜默寫入，除非使用者明確傳入 `--backup`。
- **觸發條件**：既有 `.pi/agent/mcp.json` 已含 `ai-harness-rag`，而本次指定的直譯器、RAG 路徑或 DB 與既有值不同。
- **程式證據**：
  - [install.sh:2337](/Users/eason/playground/workflow-pi-m3/install.sh:2337) 丟棄狀態文字，只檢查命令結束碼，因此接受成功回傳的 `mismatch`。
  - [lib/rag-mcp-config.sh:181](/Users/eason/playground/workflow-pi-m3/lib/rag-mcp-config.sh:181) 僅對 `unchanged` 提前返回；`mismatch` 即使沒有 `--backup`，仍會到第 196 行執行 `apply`。
  - [lib/rag_mcp_config.py:287](/Users/eason/playground/workflow-pi-m3/lib/rag_mcp_config.py:287) 直接以預期設定取代同名條目。
- **唯讀實測**：`/opt/homebrew/bin/python3 -B -I lib/rag_mcp_config.py json tests/fixtures/pi/mcp.json ai-harness-rag /audit/new-rag/setup/rag-lib/rag_mcp.py /audit/new.sqlite check`，exit 0，輸出 `mismatch`。未執行實際覆寫。
- **對抗查證**：AC 路徑已有衝突拒絕機制（`install.sh:2457`），RAG 路徑沒有對應檢查；現有測試僅驗證其他名稱的使用者 server 被保留（`tests/test-pi-installer.sh:226`、`:245`）。
- **判定**：第一層「規格未達／使用者設定損毀」阻塞，不需套用第二層三條件。
- **修正要求**：在任何寫入前識別同名衝突；未授權時拒絕並保留原檔，取得 `--backup` 授權後才備份及更新。補上同名不同 DB／直譯器的案例。

**[建議 S1] 固定新增套件的預期斷言數。**

`tests/test-pi-installer.sh:481` 呼叫 `wf_test_summary` 時未傳預期筆數；既有 helper 支援筆數核對（`tests/helpers.sh:198`）。建議傳入預期值，降低案例意外漏跑仍顯示成功的風險；目前沒有證據顯示實際漏跑。

**[領域提醒] 無新增項目。**

## 4. 未驗證項目與原因

- 未重跑 `test-pi-installer.sh` 及既有安裝／卸載回歸套件：它們會建立、修改及刪除測試檔案；新增套件另含 `git init`（`tests/test-pi-installer.sh:324`、`:372`），不符合本輪嚴格唯讀限制。審查包所列 95/95 與既有回歸結果屬宿主／Builder 回報，不能視為本輪獨立實測。
- 未重跑 `run-all.sh`、`scan-quiet.sh`；完整整合驗收另屬 M4，本輪也未將 AC-1 整體標為完成。
- 未執行實際 MCP 覆寫、安裝後重啟與卸載；相關判定依程式追蹤及既有測試內容。
- RAG approved 裁示查詢及來源核對未發現雜湊不符；報告引用檢查為零筆。AC 查核亦回傳 `NO_CITATIONS`，不能解讀成已驗證本機記憶內容。
- 真實 Pi CLI、線上 LLM API 與 `pi-subagents` 實機行為屬明列非目標，未執行，也未列為阻塞。

審計結論：需修正