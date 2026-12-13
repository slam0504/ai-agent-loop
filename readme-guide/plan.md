# 規劃書：依 readme-guide 重寫 README.md (`readme-guide`)

## 目標與依據

- 依 `https://readme-guide.com/skill.md`（`web-app`、`zh-TW` 範本）重寫 `README.md`，保留既有已核實的三專案串接事實與 Mermaid 雙閉環架構圖，並通過 `readme-guide@latest check --type web-app --lang zh-TW`（0 errors）。
- 使用者確認事項：
  - 專案類型：`web-app`
  - 專案狀態：`維護中`
  - 作者與聯絡：`slam0504`｜GitHub 個人頁面（`https://github.com/slam0504`）與本 repo Issues 頁面（`https://github.com/slam0504/ai-agent-loop/issues`）
  - 線上展示／畫面截圖：先略過（`IMG005` warning 保留並於結案報告列為選填待補）
  - 授權：`MIT License`（對應 repo 既有 `LICENSE`）

## 階段切片（單階段批次）

| 階段 | 範圍（允許修改檔案） | 前置階段 | 共用檔案負責者 | 允許開始條件 | 完成條件 |
|---|---|---|---|---|---|
| `p1` (`feat/readme-guide-p1-rewrite-readme`) | 僅 `README.md` | 無 | `p1` | `readme-guide-base-v1` 已建立 | 符合 `readme-guide` `zh-TW/web-app` 八大區塊與規則、`readme-guide check` `errors == 0`、相對連結與隱私檢查通過、寫妥 `handoff-p1.md` |

## 驗證指令

1. `PATH="/opt/homebrew/bin:$PATH" /opt/homebrew/bin/npx --yes readme-guide@latest check README.md --type web-app --lang zh-TW --json`（須 `summary.errors == 0`）
2. `PATH="/opt/homebrew/bin:$PATH" /opt/homebrew/bin/npx --yes readme-guide@latest check README.md --type web-app --lang zh-TW`
3. 相對連結、Mermaid 無 HTML 標籤、零個人路徑／私有 repo 名稱外洩檢核
