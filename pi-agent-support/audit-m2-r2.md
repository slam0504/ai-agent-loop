## 1. 審查範圍與依據

**前輪阻塞 B1 已修正，本輪未發現阻塞項。** 完整測試套件未於本輪重跑，以下明確區分獨立實測與宿主回報。

已讀完指定的需求、350 行里程碑規劃、檢查清單、M2 切片、第 2 輪審查包與前輪報告；核對程式差異、兩支新增測試全文、六份 fixture、既有測試變更及真實 CLI parser。

- 工作目錄：`/Users/eason/playground/workflow-pi-m2`
- 分支：`feat/pi-agent-support-m2`
- 基準 SHA：`d5d7f410305fcabd04f2123925e23d9097a335e9`
- 受審 SHA：`855f8cb972d221f13265b80779da57cd57a6fb75`
- HEAD 與審查包相符；審查前後工作樹乾淨，12 個變更檔案均在 M2 允許範圍內。
- 全程未修改檔案、未執行 git 寫入。本結論僅涵蓋 AC-1 的 M2 切片。

以下相對路徑均以目標工作目錄為根目錄。

## 2. 驗收標準逐項核對

| 核對項目 | 結果與證據 |
|---|---|
| C5 嚴格唯讀白名單 | 必要旗標、工具集合、重複／未知／續接旗標及模型驗證見 `lib/wf-dispatch.sh:109–244`。本輪抽取原文函式執行 14 項正反向案例，全部符合預期，驗證程序 exit 0。 |
| C2 模型與設定還原 | 模型解析、格式檢查及 argv 組裝見 `lib/wf-dispatch.sh:1242–1288`；設定還原與 custom 缺值測試見 `tests/test-pi-dispatch.sh:178–202`。完整 dispatch 案例本輪未重跑。 |
| 雙隔離模式 | 分流見 `lib/wf-dispatch.sh:1054–1075`，Pi 子任務提示見 `:1140–1145`；兩模式及缺 CLI 降級測試見 `tests/test-pi-dispatch.sh:163–221`。本輪為讀檔核對。 |
| C3 MCP 五段判定 | 覆寫、設定解析、停用優先及預設降級見 `lib/workflow-common.sh:1498–1661`。本輪實測覆寫 0／1，並以原文 Python 判定程式讀取五組實際 fixture，全部符合預期，驗證程序 exit 0。 |
| C4 角色與真實參數契約 | 映射及命令組裝見 `lib/workflow-common.sh:1664–1683`、`:1740–1824`。本輪將五種角色產生的 argv 交給兩個真實 parser，10 項正向案例通過；4 項錯誤組合均回傳 exit 64，驗證程序 exit 0。 |
| 預取注入與失敗降級 | 注入順序見 `lib/wf-dispatch.sh:1326–1346`；警告、結果區塊與執行器見 `lib/workflow-common.sh:1827–2091`。本輪直接實測執行器成功、失敗 exit 17、逾時 exit 124；完整 prompt 注入未重跑。 |
| B1：C8 暫存位置 | 預設位置已改為呼叫端 `.scratch/pi-prefetch`，見 `lib/workflow-common.sh:1935–1941`；兩次配置失敗及正常結束的清理見 `:1955–1994`。`git check-ignore -v .scratch/pi-prefetch/probe` exit 0，確認由本機 exclude 涵蓋；審查結束無 `.scratch` 殘留。 |
| Python 禁止 bytecode 寫入 | RAG 兩個角色分支皆有 `-B`，見 `lib/workflow-common.sh:1762`、`:1770`；本輪對五種角色產生的 argv 均實測確認。新增執行旗標與清理測試見 `tests/test-pi-dispatch.sh:436–499`。 |
| 反偷懶與回歸檢查 | 既有 RAG／AC 測試僅追加案例及調整總數，見 `tests/test-rag-dispatch.sh:548–566`、`tests/test-ac-dispatch.sh:916–936`。核心 dispatch／預取流程未被 mock；mock 外部服務另有真實 parser 契約補強。測試核對 prompt、呼叫紀錄及副作用，總數檢查見 `tests/helpers.sh:188–210`。未進行變異測試。 |

本輪另有下列獨立實測：

- `shellcheck -S warning lib/wf-dispatch.sh lib/workflow-common.sh tests/test-pi-dispatch.sh tests/test-pi-prefetch-contract.sh tests/test-rag-dispatch.sh tests/test-ac-dispatch.sh`：exit 0。
- 上述六檔逐檔執行 `/bin/bash -n "$p"`：exit 0；本機 Bash 為 3.2.57。
- `/bin/bash workflow-qa/check-agent-neutrality.sh`：exit 0，12 targets checked、1 exempted。
- `git diff --check d5d7f41 HEAD`：exit 0。
- 唯讀 `rag_query` 反查生效裁示 `aal-004`，再以 `rag_verify` 核對：`verified`、`has_violation=false`。
- RAG／AC 的 auditor CLI 讀取 M2 切片均 exit 0，但引用清單為空；此結果不代表所有來源均已驗證。

## 3. 問題清單

**[阻塞] 無。**

已回到現行程式核實前輪批評：新增預取暫存檔不再依賴 `${TMPDIR:-/tmp}`，B1 可解除。未發現第一層硬阻塞，亦未發現同時符合第二層重大三條件的新問題。

**[建議] 契約測試的兩個負向 RAG 命令也補上 `-B`。**

`tests/test-pi-prefetch-contract.sh:118`、`:122` 直接執行真實 `tw_adapter.py`，尚未帶 `-B`；其匯入模組時可能產生 bytecode。本輪未以寫入方式重現，不宣稱已觀察到檔案產生。正式預取命令已修正，此項不影響本輪阻塞解除。

**[領域提醒] 保留真實 Pi 相容性的未驗證狀態。**

真實 CLI 旗標、`settings.json` schema 與 `pi-subagents` 行為仍屬規劃已揭露的假設（`milestones.md:338–346`）。依 `request.md:11–14` 的非目標，不列阻塞；離線測試通過不能表述為真實 Pi 已驗證。

## 4. 未驗證項目與原因

- **四支完整驗收測試未重跑**：皆使用 `wf_test_init_home` 建立暫存目錄與假 HOME（`tests/helpers.sh:15–21`），與本輪嚴格唯讀限制不相容；這是驗證限制，不是測試失敗。
- **宿主回報與獨立實測分開認定**：本輪審查包記載 Pi dispatch **115 passed**、契約測試 **18 passed**（`review-pack-m2-r2.md:17–18`）；RAG **128 passed**、AC **224 passed** 為前輪宿主結果（`review-pack-m2.md:23–24`），不是本輪重跑結果。
- **暫存檔實際配置與清理、完整 mock Pi 端到端及變異測試**未獨立重跑，因涉及寫檔；本輪核對實作與測試斷言。
- **Linux runtime、`scan-quiet.sh`、`run-all.sh`**未執行；後兩者涉及寫入，全套整合另屬 M4。
- **真實 Pi、線上模型 API、實際 `pi-subagents`**依非目標未驗證。
- Git 唯讀命令成功取得結果，但出現 xcrun 快取寫入遭沙盒拒絕的警告；未提升權限。

審計結論：通過