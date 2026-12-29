## 1. 審查範圍與依據

本輪未發現阻塞；前輪兩項問題已修正，並經唯讀對抗查證。

已讀完指定需求、381 行里程碑規劃、反偷懶清單、125 行切片、178 行審查包及內嵌前輪報告；另完整讀取 1750 行測試腳本、第 8 輪差異、README 對應段落與驗收 log。

- 里程碑基準：`d0c80fe4793d4d2b1da22293af279e91241805da`
- 前輪版本：`7b0be40227047647d73a399972e3dafe6563a149`
- 本輪受審版本：`e6b1003a45b774059f12f2666b7f4b7d3a712840`

範圍限 M11 對應 AC-4 的圖片資產、格式檢查與 README 引用，不代表整份 AC-4 或跨倉驗收。以下程式路徑相對於目標工作目錄；審查文件相對於指定的 `tw-loop-hardening` 目錄。

唯讀 `rag_query`／`rag_verify` 確認 `aal-001`、`aal-004` 為 approved／active／verified，無來源雜湊警告。本次未修改檔案，未執行 git 寫入。

## 2. 驗收標準逐項核對

| 項目 | 判定與證據 |
|---|---|
| 正式圖片存在、非空且通過 PNG 驗證 | 通過。原樣擷取 `display_rel_path`／`validate_target`，排除主程式與清理程序後執行，exit 0；回報 1440×1260、1,269,813 bytes。檢查位於 `tests/test_dashboard_hud_asset.sh:53–101`、`:307–862`。 |
| README 相對路徑指向正式圖片 | 通過。`README.md:214` 引用 `assets/dashboard-hud.png`；上述實測包含 `tests/test_dashboard_hud_asset.sh:864–899` 的引用驗證。錯誤路徑與缺少圖片語法的記憶體反例均 exit 1。 |
| 缺少資產時拒絕 | 通過。同一 shell 函式檢查不存在路徑，exit 1，回報資產不存在。對應 `tests/test_dashboard_hud_asset.sh:58–60`。 |
| 前輪 B1：合法 fdAT／tEXt 交錯被誤拒 | 已修正。`tests/test_dashboard_hud_asset.sh:785–805` 保留序號與資料收集，移除錯誤連續性限制；`:1605–1636` 改為正向案例。原樣 fixture 交給現行驗證器 exit 0，交給前輪驗證器 exit 1。修正符合 [W3C PNG §4.9.2](https://www.w3.org/TR/png-3/#apng-sequence-numbers)、[§11.3.6.3](https://www.w3.org/TR/png-3/#fdAT-chunk)。 |
| 前輪 B2：mDCV 缺少 cICP 仍被接受 | 已修正。`tests/test_dashboard_hud_asset.sh:835–837` 新增相依檢查，`:1427–1449` 新增負向案例。原樣 fixture 實測 exit 1；僅在記憶體停用相依檢查後變為 exit 0。符合 [W3C PNG §11.3.2.7](https://www.w3.org/TR/png-3/#mDCV-chunk)。 |
| README 一致時不修改、遵守檔案邊界 | 通過。實測 `git diff --name-status d0c80fe4793d4d2b1da22293af279e91241805da HEAD` exit 0，僅新增測試腳本；README、圖片及禁止修改檔案均無差異。符合 `milestones.md:314–317`。 |
| 已知語意限制揭露 | 通過。`tests/test_dashboard_hud_asset.sh:5–6`、`:1748` 已揭露，符合 `milestones.md:315`、`:374`。 |
| 語法、差異與工作樹 | 實測：`bash -n tests/test_dashboard_hud_asset.sh`、`git diff --check d0c80fe4793d4d2b1da22293af279e91241805da HEAD` 均 exit 0；`git --no-optional-locks status --porcelain=v1 --untracked-files=all` exit 0，無變更輸出。 |

反偷懶核對：

- 腳本有 **33 個負向、3 個正向**案例呼叫，與 `logs/m11-r8-verify.log:2–37` 一致；未發現 skip、未實作佔位符或刪除既有其他測試。
- 本次以 `python3 -B -c` 原樣擷取 31 個內嵌 fixture 產生器，將寫入收集至記憶體，再執行現行驗證邏輯：28 個 exit 1、3 個 exit 0，全部符合預期；查證程序 exit 0。
- 前輪兩項修正均有實際行為差異，並非只新增通過訊息。PNG 解壓、掃描列與 APNG 資料完整性檢查仍保留。
- 既存完整驗收結果記錄於 `review-pack-m11-r8.md:21–55`、`logs/m11-r8-verify.log:1–39`；未將其冒稱為本次完整重跑。

## 3. 問題清單

**[阻塞]** 無。未發現第一層硬阻塞，亦未發現同時符合第二層重大三條件的問題。

**[建議]** 無。

**[領域提醒]** 圖片視覺內容與現行 UI 的語意一致性仍屬已揭露限制，應依 `milestones.md:374` 於 Final Success Audit 保留說明。

## 4. 未驗證項目與原因

- 未完整執行 `bash tests/test_dashboard_hud_asset.sh`：`:954–1741` 會建立及寫入 fixture，`:24–31` 會執行清理，違反本次嚴格唯讀要求。
- 記憶體補充查證未涵蓋完整 shell 案例調度、實體符號連結案例與清理程序；其完整執行證據為既存驗收 log。
- 兩次唯讀 `get_context` 均因 exec 模式無法取得互動核准而取消；相關引用已登錄於 `context-map.md:124–126`，但本次未完成來源有效性查驗。
- 首次 heredoc 查證因沙盒禁止建立暫存檔而失敗；後改用不需暫存檔的 `python3 -B -c` 成功完成。Git 查詢亦出現系統快取建立遭拒警告，查詢本身 exit 0。
- 未驗證 BDD／TDD 歷史先後、其他里程碑、跨倉回歸、後續整合與使用者驗收。

審計結論：通過