## 1. 審查範圍與依據

**前輪 B1 已解除，S1 已修正；目前仍缺 AC-2 全套回歸的可查核執行證據，尚不能判定通過。**

已讀完指定六份依據，核對九個變更檔案、相關安裝／卸載／rollback 呼叫路徑及測試。

- 工作目錄：`/Users/eason/playground/project/agent-context-mcp-server-pi-m6`
- 分支：`feat/pi-agent-support-m6`
- 基準 SHA：`190c9cb50aff56f1c449a62f4a592b933b47bdc9`
- 受審 SHA：`972372d36fe9e82ae79491691b22ce59905b01a1`

以下程式路徑相對於工作目錄；規格與報告路徑相對於 `/Users/eason/playground/ai-agent-loop-records/pi-agent-support/`。

本次未修改檔案、未執行 git 寫入。審查前後 `git status --short` 均無工作樹變更輸出。相關 approved RAG 裁示經 `rag_verify` 查核有效，未回報來源雜湊異常；審查包的 RAG／本機記憶引用查核均 exit 0，無待查引用。

## 2. 驗收標準逐項核對

| 項目 | 核對結果與證據 |
|---|---|
| 改檔邊界／前輪 B1 | **解除。** `milestones.md:258`、`:262` 與 `slice-m6.md:102`、`:106` 已明列 helper 及兩個既有測試檔。九個變更檔案符合修訂後範圍。 |
| Pi adapter 與 hooks dispatch | 靜態符合。`agents.d/pi.sh:20` 啟用 hooks，`:24` 保持來源種類空值；`lib/installer-steps.sh:207` 分派 Claude／Pi helper。 |
| 安裝、更新、冪等、自有檔保護 | 靜態符合。`scripts/apply_pi_hooks.py:170` 檢查既有檔，`:172` 拒絕覆寫自有檔，`:178` 比較內容，`:191` 原子替換。對應測試見 `tests/test_installer_pi_hooks.py:65`、`:240`。審查包 `review-pack-m6-r2.md:16` 回報相關測試通過，本次未重跑。 |
| `--status` | 已串接，見 `install.sh:559`、`:2431`；狀態分類見 `scripts/apply_pi_hooks.py:195`。測試包含 absent、unchanged、outdated、conflict 及狀態查詢前後檔案雜湊比較。 |
| 卸載只移除 managed extension | 靜態符合。`scripts/apply_pi_hooks.py:254` 讀取並核對標記，`:271` 刪除；`uninstall.sh:1218` 納入快照。對應測試見 `tests/test_installer_pi_hooks.py:299`，包含其他 extension 保留與重複卸載。 |
| rollback／前輪 S1 | **修正符合建議。** `install.sh:2024` 納入 Pi 快照，`:2876` 在後續失敗時還原。測試 `tests/test_installer_pi_hooks.py:199`、`:230` 明確核對 exit 42／43；`:201`、`:232` 檢查注入當下已建立／更新的內容，再驗證最終還原結果。核心安裝與還原邏輯未被 mock 掉。 |
| 背景啟動、非阻塞、唯讀跳過 | 實作見 `hooks/pi/agent-context-sync.ts:28`、`:77`、`:86`。完整 Node 測試見 `tests/test_installer_pi_hooks.py:391`，涵蓋父程序退出時間、背景 marker 及兩種唯讀條件。審查包回報通過；本次另以 Node 記憶體內載入實測型別移除、事件註冊及唯讀判斷，exit 0，未執行背景副作用。 |
| Claude hooks 不退化／全套回歸 | Claude helper 參數保留，見 `lib/installer-steps.sh:220`；共存測試見 `tests/test_installer_pi_hooks.py:357`。**全套回歸仍僅見 `review-pack-m6.md:25` 的 Builder 摘要，詳 B2。** |
| Bash 3.2 與測試數量 | 宿主 Bash 為 3.2.57。分別實測 `/bin/bash -n install.sh`、`/bin/bash -n uninstall.sh`、`/bin/bash -n lib/installer-steps.sh`、`/bin/bash -n agents.d/pi.sh`，均 exit 0。測試收集命令如下，exit 0，共 20 項；收集成功不代表測試通過。 |

實測：

```text
/Users/eason/.cache/agent-context-py314-venv/bin/python -B -m pytest tests/test_installer_pi_hooks.py tests/test_installer_registry.py tests/test_installer_pi_mcp.py --collect-only -q -s -p no:cacheprovider
```

另實測 `git diff --check 190c9cb HEAD`，exit 0。

## 3. 問題清單

- **[阻塞 B2／第一層：AC-2 完成條件尚缺可查核證據] 全套回歸尚無足夠執行紀錄。**  
  依據：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/request.md:24` 明定全套測試通過；`milestones.md:252` 要求 Claude hooks 既有測試全數回歸，`:268` 列出全套驗收命令。  
  對抗查證：`review-pack-m6-r2.md:16` 僅提供三個檔案的 20 項測試結果；前輪 `review-pack-m6.md:25` 僅記載「Builder 回報 3,116 項全數通過」，沒有可核對的完整命令、退出碼或結果檔定位。  
  此項屬驗收證據缺口，完整測試是否失敗仍未知。請補上可追溯至受審程式版本的全套執行紀錄；若沿用前輪結果，可交代程式碼未變及本輪增量驗證。無須為此要求唯讀 Auditor 寫入或執行測試。

- **[建議] 無新增項目。** 前輪 S1 已按原建議補強。

- **[領域提醒] 背景同步失敗仍缺乏可觀察資訊。**  
  `hooks/pi/agent-context-sync.ts:79`、`:83` 忽略背景輸出與啟動錯誤；`:87` 的回傳值不代表 reconcile 成功。後續 M8 故障排除文件宜區分「extension 已安裝」與「同步成功」。未達重大三條件，不列阻塞。

未發現其他有證據支持的第一層程式缺陷、假測試、未實作 stub，或符合重大三條件的第二層阻塞。

## 4. 未驗證項目與原因

- **完整安裝／卸載、rollback、Claude 回歸與全套 pytest**：需要建立假 HOME、快照及測試檔案，與本次嚴格唯讀限制不相容，未執行。審查包的執行回報未提升為本次獨立實測結果。
- **背景程序啟動、非阻塞時間及 marker 最終副作用**：本次未重跑完整 Node 測試；記憶體內檢查僅驗證載入、註冊與唯讀判斷。
- **真實 Pi 載入與事件相容性、線上模型呼叫**：依 `request.md:12` 及 `milestones.md:340` 的既定界線未驗證，不列阻塞。
- **變異測試與 BDD 先行的歷史時序**：未執行變異，也未以現有測試註解推定歷史開發順序。
- RAG CLI 首次漏傳 `--report`，exit 64；補正後 exit 0。Git 唯讀命令出現系統快取建立遭拒訊息，但命令 exit 0 並取得所需結果。

審計結論：需修正