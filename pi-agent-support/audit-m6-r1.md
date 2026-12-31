## 1. 審查範圍與依據

本輪發現 **1 項範圍合規阻塞**；功能實作與測試另有下列驗證限制。

已讀完指定的需求、350 行里程碑規劃、48 行檢查清單、124 行切片及 28 行送審包，並核對九個變更檔案與相關呼叫路徑。以下程式路徑均相對於目標工作目錄；規格路徑相對於 `/Users/eason/playground/ai-agent-loop-records/pi-agent-support/`。

- 基準 SHA：`190c9cb50aff56f1c449a62f4a592b933b47bdc9`
- 受審 SHA：`deedcc9e5d258581090b239f72932bf9fe34f599`
- 分支：`feat/pi-agent-support-m6`
- 本次未修改檔案、未執行 git 寫入；審查前後工作樹均無狀態輸出。

## 2. 驗收標準逐項核對

| M6 驗收項目 | 核對結果與證據 |
|---|---|
| Pi adapter 與 hooks dispatch | 已實作。`agents.d/pi.sh:20` 回傳 `yes`，來源種類維持空值；`lib/installer-steps.sh:207` 分派 Claude／Pi helper。 |
| 安裝、更新、冪等與自有檔保護 | 已實作首行標記檢查、內容比較及原子替換。證據：`scripts/apply_pi_hooks.py:170`、`:178`、`:191`；對應測試：`tests/test_installer_pi_hooks.py:65`、`:203`。生命週期測試未於本次執行。 |
| `--status` | 已串接 Pi 狀態查詢。證據：`install.sh:559`、`:2431`；狀態分類見 `scripts/apply_pi_hooks.py:195`。 |
| 卸載只移除 managed extension | 已檢查標記後才刪除，並納入卸載快照。證據：`scripts/apply_pi_hooks.py:254`、`:271`；`uninstall.sh:1218`；對應測試：`tests/test_installer_pi_hooks.py:262`。 |
| 三類 rollback 案例 | Pi hook 已納入安裝快照，後續失敗會呼叫還原。證據：`install.sh:2024`、`:2843`、`:2876`；新增、更新、自有檔案例分別位於 `tests/test_installer_pi_hooks.py:144`、`:173`、`:203`。僅完成靜態核對。 |
| 背景啟動與唯讀跳過 | `hooks/pi/agent-context-sync.ts:28` 判斷兩種唯讀條件；`:77` 使用 detached、忽略 stdio，`:86` 呼叫 `unref()`。Node 記憶體內載入、事件註冊及唯讀判斷檢查 exit 0；完整背景程序測試未重跑。 |
| Claude hooks 不退化 | diff 中 Claude helper 參數保留；新增共存案例位於 `tests/test_installer_pi_hooks.py:320`。全套回歸仍僅有 `review-pack-m6.md:25` 的 Builder 回報，未獨立確認。 |
| Bash 3.2 與測試數量 | 四檔分別執行 `/bin/bash -n <檔案>`，均 exit 0；宿主 Bash 為 3.2.57。實測：`/Users/eason/.cache/agent-context-py314-venv/bin/python -B -m pytest tests/test_installer_pi_hooks.py tests/test_installer_registry.py tests/test_installer_pi_mcp.py --collect-only -q -s -p no:cacheprovider` exit 0，收集 20 項，其中 M6 新增 7 項。**收集成功不代表測試通過。** |
| 改檔邊界 | 未完全符合，詳見 B1。兩個既有測試檔的最小斷言同步已有送審包明載核准，未將其列為阻塞。 |

另已執行 RAG／本機記憶的唯讀引用查核，均 exit 0，送審包沒有待查引用。RAG 查得的相關 approved 架構裁示經 `rag_verify` 驗證有效，未回報來源雜湊異常。

## 3. 問題清單

- **[阻塞 B1／第一層：改檔越界] 新增 helper 未納入核准的檔案邊界。**  
  `scripts/apply_pi_hooks.py:1` 是本輪新增的 343 行實作，且由 `lib/installer-steps.sh:241` 正式呼叫；但 `slice-m6.md:97` 至 `:105` 與 `milestones.md:253` 至 `:261` 的允許清單均未包含此路徑。對抗查證後，`review-pack-m6.md:11`、`:19`、`:20` 明載的額外核准僅涵蓋兩個既有測試檔；`:14` 列出 helper 是變更事實，未提供其範圍擴充核准。應由 Sentinel 補齊範圍核定並同步切片，或調整至已核准邊界，再送審。依雙層判定規則，此項屬第一層，不需另外滿足重大三條件。

- **[建議 S1] rollback 測試應確認失敗注入確實執行。**  
  `tests/test_installer_pi_hooks.py:166`、`:195` 只要求非零結束；若安裝提前於預檢失敗，原檔未變也可能滿足後續斷言。建議核對注入的 exit 42／43、錯誤訊息，並在注入點確認 extension 已新建或更新。這是測試辨識力不足，尚不足以指控目前測試是假測試。

- **[領域提醒] 背景同步失敗缺乏可觀察資訊。**  
  `hooks/pi/agent-context-sync.ts:79`、`:83` 忽略背景輸出與啟動錯誤，`:87` 也不代表 reconcile 成功；`hooks=unchanged` 僅證明檔案內容符合範本。後續故障排除文件宜明確區分「已安裝」與「同步成功」。未將此提醒升為阻塞。

其餘未發現有證據支持的第二層阻塞、未實作 stub，或為湊通過而刪除既有測試的情形。

## 4. 未驗證項目與原因

- **完整安裝／卸載、rollback、Claude 回歸及 3,116 項全套測試**：需要建立假 HOME、快照及測試檔案，與本次嚴格唯讀限制不相容，未執行。送審包的通過宣告未提升為本次獨立實測結果。
- 首次 pytest 收集因預設輸出擷取需要暫存檔而 exit 1，錯誤為 `No usable temporary directory`；改用 `-s -p no:cacheprovider` 後收集成功。前者是沙盒限制，**不是產品測試失敗**。
- **背景啟動、非阻塞時間與假 reconcile 的最終副作用**：本次未重跑需寫入 marker 的完整 Node 測試；記憶體內檢查不能取代它。
- **真實 Pi 載入與事件相容性、線上模型呼叫**：依 `request.md:13` 的非目標及 `milestones.md:340` 的限制，未驗證，不列為阻塞。
- 未執行檔案變異測試；本輪對測試辨識力的判斷以實際程式與斷言為限。

審計結論：需修正