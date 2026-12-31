## 1. 審查範圍與依據

**R1 阻塞 B1 的修正符合契約，本輪未發現新增阻塞。**完整功能測試結果採審查包的宿主實測回報，未在本次唯讀審計中重跑。

已讀完指定六份依據，核對基準至受審版本的完整差異、R2 修正差異、相關共用函式與測試斷言。

- 工作目錄：`/Users/eason/playground/rag-harness-pi-m7`
- 基準 SHA：`c6e9c385b454348c1531a6402c0318f7e892ebfc`
- 受審 SHA：`23ad8f9bcaa11e4bffcdc0e0cb5f1035fcaa312c`
- 分支：`feat/pi-agent-support-m7`；工作樹乾淨。
- 差異僅涉及 M7 允許的三個檔案；既有安裝測試未被修改。

以下相對路徑均以工作目錄為準。全程未修改檔案或執行 git 寫入。

## 2. 驗收標準逐項核對

本輪核對 M7／AC-3；AC-1、AC-2、AC-4 不在本輪範圍。

| 核對項目 | 證據與判定 |
|---|---|
| Pi router 建立、冪等性 | `setup/install.sh:1432、1485` 接入 Pi；`setup/rag-lib/tests/test_pi_router.sh:111–144` 驗證三種連結目標與重裝後設定雜湊。靜態符合。 |
| DB 碰撞拒絕 | `setup/install.sh:223–225` 檢查 Pi 路徑；`:1162、1281、1448、1473` 接入各入口。測試 `test_pi_router.sh:146–177、374–396` 核對退出碼、診斷及副作用。靜態符合。 |
| 不覆蓋外來或失效連結 | `setup/install.sh:114–137` 預檢拒絕不符目標的連結，`:1446` 在寫入前呼叫；`:247–268` 在鎖定區段再次檢查。S4d／S4e（`test_pi_router.sh:212–240`）驗證 exit 1、原連結保留、未建立其他連結或設定。**R1 B1 已修正。** |
| 卸載僅移除本工具連結 | `setup/install.sh:337–356` 檢查類型及解析後目標，`:1525` 接入 Pi。測試 `test_pi_router.sh:243–307` 檢查外來連結、失效連結、一般檔案、鄰近資料及 DB 保留。靜態符合。 |
| Pi MCP 設定偵測 | `setup/install.sh:795–817` 加入 `.pi/agent/mcp.json` 並讀取 `mcpServers`；`test_pi_router.sh:309–397` 涵蓋兩種 DB 參數形式、損壞 JSON 降級與碰撞拒絕。靜態符合。 |
| 測試註冊與既有回歸 | `setup/rag-lib/tests/run_rag_all.sh:71–79` 保留既有安裝測試並註冊 Pi 測試。宿主回報全部通過，見 `review-pack-m7-r2.md:14–18`。 |

反偷懶核對：新測試直接呼叫實際安裝腳本，未替換核心實作；斷言涵蓋連結、內容、設定與副作用。S0–S6 加上 HOME 保護共八組，與回報數量一致。未發現藉由刪除、跳過既有測試取得通過的變更；未實際執行變異測試。

本次獨立實測：

- `/bin/bash -n setup/install.sh`：exit 0。
- `/bin/bash -n setup/rag-lib/tests/test_pi_router.sh`：exit 0。
- `/bin/bash -n setup/rag-lib/tests/run_rag_all.sh`：exit 0。
- `python3 -B setup/rag-lib/tests/audit_hygiene.py --root .`：exit 0，檢查 122 個檔案。
- `git diff --check c6e9c38 23ad8f9bcaa11e4bffcdc0e0cb5f1035fcaa312c`：exit 0。

另已查詢 approved RAG 裁示；`aal-004` 來源驗證為 `verified`、`has_violation=false`。本機記憶 auditor 查驗 exit 0，回傳 `NO_CITATIONS`。

## 3. 問題清單

- **[阻塞]：無。**R1 批評經重新查證，原缺陷成立，本輪已補上安裝預檢、鎖定區段檢查與對應測試。
- **[建議]：無。**
- **[領域提醒]：無新增項目。**

依雙層判定，未發現第一層硬阻塞，亦未發現同時符合重大三條件的第二層問題。真實 Pi CLI 與線上模型屬明定非目標，不列阻塞。

## 4. 未驗證項目與原因

- 未重跑 `test_pi_router.sh`、`run_rag_all.sh`、`test_install.sh`、`test_link_prompt.sh`：會建立、修改或刪除測試檔案及索引，不符合嚴格唯讀要求。宿主回報的 8/8、282 unittest、20/20、8/8 屬外部執行證據，本次未取得原始完整紀錄或獨立重現。
- 未實際執行安裝、卸載、競態或變異測試；相關判定依程式路徑、測試斷言與宿主回報。
- 未驗證 Linux runtime；本機 Bash 為 3.2.57。
- `NO_CITATIONS` 僅表示審查包沒有可查驗的本機記憶引用，不代表驗證全部記憶來源。
- git 唯讀查詢出現系統快取寫入遭沙盒拒絕的警告；指令仍 exit 0，並取得版本、差異與狀態。

本結論限於上述受審 SHA 的 M7，不代表跨倉整合或使用者最終驗收。

審計結論：通過