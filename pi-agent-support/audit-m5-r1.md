## 1. 審查範圍與依據

本輪未發現 M5 阻塞問題；結論僅涵蓋 Adapter 與 MCP 註冊，不代表完整 AC-2 已完成。

已讀完指定五份依據，核對程式碼、測試及直接呼叫路徑。版本確認如下：

- 基準 SHA：`d188993081ad70a4c7adca9059c0c03deb70f092`
- 受審 SHA：`5944ab537bc1efc2b56810e39be172c0666f6307`
- 分支：`feat/pi-agent-support-m5`
- `git status --porcelain` 無輸出；差異僅四個允許檔案，未修改禁止檔案。

以下程式碼路徑均相對於 `/Users/eason/playground/project/agent-context-mcp-server-pi-m5`。全程未修改檔案或執行 git 寫入。

## 2. 驗收標準逐項核對

| 項目 | 核對結果與證據 |
|---|---|
| Pi Adapter 契約 | 符合。label、CLI、JSON 路徑及空 `source_kinds` 均正確，見 `agents.d/pi.sh:4–26`。另以 `/bin/bash -c` 執行 registry 與 Pi 欄位斷言，exit 0。 |
| MCP 註冊與保留既有內容 | 沿用共用 JSON 實作，保留其他頂層資料及 server，見 `lib/ac_mcp_config.py:705–737`；新測試檢查實際產出與安全 argv，見 `tests/test_installer_pi_mcp.py:120–167`。 |
| 安裝冪等 | 測試經真實 `install.sh` 安裝兩次，比對 HOME 檔案雜湊及備份殘留，見 `tests/test_installer_pi_mcp.py:170–207`。 |
| MCP 偵測 | 清單由 Adapter 驅動，保留 legacy AGY 候補，見 `lib/installer-cli.sh:562–611`。Pi 單獨設定的測試核對四個偵測值及唯讀性，見 `tests/test_installer_pi_mcp.py:210–248`。 |
| 卸載 | 測試經真實 `uninstall.sh`，涵蓋預覽不寫入、保留其他 server、重複卸載，見 `tests/test_installer_pi_mcp.py:251–313`。 |
| `--status` | 涵蓋 absent、unchanged、conflict、invalid；損毀 JSON 預期 exit 3，各階段檢查檔案雜湊，見 `tests/test_installer_pi_mcp.py:316–378`。 |
| Registry 與既有測試 | 原三個 Adapter 的契約斷言保留，新增 Pi，見 `tests/test_installer_registry.py:34–77`。實測測試收集 exit 0：指定兩檔共 13 案；installer 範圍共 193 案、2916 案未選取，與審查包數量一致。 |
| Bash 3.2 | 本機 `/bin/bash` 為 3.2.57。實測：`/bin/bash -n agents.d/pi.sh lib/installer-cli.sh` exit 0；四個 Adapter 的格式與路徑查詢亦 exit 0。 |
| Hooks 階段邊界 | `hooks_support=no` 與本輪範圍一致；`milestones.md:214–218` 明確排除 M5 hooks，故不列缺失。 |

反偷懶檢查：六個新測試均有具體終點斷言，未見刪除、skip 或放寬既有斷言，也未見 mock 取代受測核心邏輯。未執行變異測試，相關判斷限於讀檔查核。

宿主回報的完整執行證據為指定兩檔 **13 passed**、installer 範圍 **193 passed**，見 [review-pack-m5.md:17](/Users/eason/playground/ai-agent-loop-records/pi-agent-support/review-pack-m5.md:17)；這些不是本次獨立重跑結果。

RAG 已查詢生效的 approved 裁示，來源驗證未發現雜湊違規。RAG 與 AC 的唯讀 auditor CLI 均 exit 0；審查包沒有可核對的引用，兩者 `checked` 均為空，AC 回報 `NO_CITATIONS`。

## 3. 問題清單

- **[阻塞] 無。** 未發現第一層硬阻塞；亦無已證實同時符合重大三條件的第二層問題。
- **[建議] 補多份 MCP 設定並存的偵測測試。** 新清單依 Adapter 排序，legacy AGY 則排在最後；欄位採先取得者優先，見 `lib/installer-cli.sh:562–611、624–641`。目前 Pi 測試刻意只有單一設定檔（`tests/test_installer_pi_mcp.py:215`），尚未固定並存時的選取行為。此為覆蓋建議，未據此認定功能失敗。
- **[領域提醒] 無新增項目。**

## 4. 未驗證項目與原因

- **未獨立重跑 13 案及 193 案的測試本體。** pytest 初次收集因擷取輸出需要暫存檔而 exit 1，錯誤為 `No usable temporary directory`；改用 `-s -p no:cacheprovider` 後收集成功。測試本體仍須建立隔離 HOME，因此未在嚴格唯讀限制下執行。此為環境限制，不列為產品測試失敗。
- 未執行 Linux 環境測試及變異測試。
- 未驗證真實 Pi CLI／MCP 插件；需求已列為非目標。
- Extension Hooks、rollback 與完整 AC-2 全套驗收留待 M6，本輪不宣告完成。

本輪 M5 可通過，完整測試結果採宿主審查包證據，獨立實測範圍如上。

審計結論：通過