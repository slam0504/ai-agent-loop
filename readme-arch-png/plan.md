# 規劃書：將 README 架構圖生成 PNG 並嵌入 (`readme-arch-png`)

## 目標與依據

- 將 `README.md` 既有的 Mermaid 架構圖（「單次開發驗證主循環」與「內外雙層回饋閉環」）渲染為高解析度、繁體中文清晰無裁切的 PNG 圖檔，存放在 `assets/architecture.png`。
- 在 `README.md` 以 Markdown 圖片語法嵌入 `assets/architecture.png` 取代原 Mermaid 區塊，並同步更新 `## 資料夾結構` 納入 `assets/architecture.png`。
- 確保 `README.md` 通過 `readme-guide@latest check README.md --type web-app --lang zh-TW` 且達 `0 errors, 0 warnings`（同時消除既有 `IMG005` 警告）。

## 階段切片（單階段批次）

| 階段 | 範圍（允許修改檔案） | 前置階段 | 共用檔案負責者 | 允許開始條件 | 完成條件 |
|---|---|---|---|---|---|
| `p1` (`feat/readme-arch-png-p1-embed-png`) | 僅 `assets/architecture.png`、`README.md` | 無 | `p1` | `readme-arch-png-base-v1` 已建立 | `assets/architecture.png` 為有效高解析度 PNG 且完整呈現原架構圖節點與繁體中文標籤；`README.md` 正確嵌入該圖片並更新資料夾結構；`readme-guide check` `errors == 0` 且 `warnings == 0`；相對連結與隱私檢查通過；寫妥 `handoff-p1.md` |

## 驗證指令

1. `file assets/architecture.png` 與 Python PNG header 驗證（確認為有效 PNG、非空白且解析度充足，例如寬度 >= 1200px）
2. `PATH="/opt/homebrew/bin:$PATH" /opt/homebrew/bin/npx --yes readme-guide@latest check README.md --type web-app --lang zh-TW --json`（須 `summary.errors == 0` 且 `summary.warnings == 0`）
3. `PATH="/opt/homebrew/bin:$PATH" /opt/homebrew/bin/npx --yes readme-guide@latest check README.md --type web-app --lang zh-TW`
4. 相對連結（含 `assets/architecture.png`、`docs/*.md`、`LICENSE`）存在性與零個人路徑／私有 repo 名稱外洩檢核
