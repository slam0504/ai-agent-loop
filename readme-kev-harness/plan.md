# 規劃書：於 README 與架構圖納入 kev-harness (`readme-kev-harness`)

## 目標與依據

- 將 `slam0504/kev-harness`（本地輕量推論評測、校準、LoRA 複測與 `shadow_only: true` L1 旁路層）正式納入 `ai-agent-loop` 體系說明。
- 更新 `README.md`：包含專案簡介、功能清單、四專案角色分工表、架構圖說明與運作流程、使用技術、環境需求與安裝步驟（含 `kev-harness` 安裝與公開模式驗證）、使用方式、以及關鍵環境變數（`KEV_HARNESS_PRIVATE_DIR`、`KEVH_L1_ENABLED`、`KEVH_NODE_<ID>_MODE`、`KEVH_ROOT_<ALIAS>`）。
- 重繪並更新 `assets/architecture.png`：在原有 `rag-harness`（外圈）、`workflow`（編排主循環）與 `agent-context-mcp-server`（內圈）架構上，補上 `kev-harness`（本地輕量推論與 Shadow 旁路層）之邊界與互動連線（唯讀對齊 `workflow` L1 節點與 `rag-harness`、零外聯沙盒與 `assert_l1` 紅線守門、ECE 校準／GO/NO-GO 閘門、`shadow_only: true` 旁路觀測與低信心退回 L2／`KEVH_L1_ENABLED=0` 回滾）。
- 確保 `README.md` 通過 `readme-guide@latest check README.md --type web-app --lang zh-TW` 且達 `0 errors, 0 warnings`，所有 bash 區塊通過 `bash -n`，相對連結完整且無任何個人路徑或私有業務資訊外洩。

## 階段切片（單階段批次）

| 階段 | 範圍（允許修改檔案） | 前置階段 | 共用檔案負責者 | 允許開始條件 | 完成條件 |
|---|---|---|---|---|---|
| `p1` (`feat/readme-kev-harness-p1-update-readme`) | 僅 `assets/architecture.png`、`README.md` | 無 | `p1` | `readme-kev-harness-base-v1` 已建立 | `assets/architecture.png` 為有效高解析度 PNG（寬度 >= 1200px）且清晰完整呈現四專案架構與繁體中文標籤（無裁切／重疊）；`README.md` 完整納入 `kev-harness` 且 `readme-guide check` `errors == 0`、`warnings == 0`；全部 bash 區塊 `bash -n` 通過；相對連結與隱私檢查通過；寫妥 `handoff-p1.md` |

## 驗證指令

1. `file assets/architecture.png` 與 Python PNG header 驗證（確認為有效 PNG、非空白且寬度 >= 1200px）及 `read_file` 目視檢查無文字裁切／重疊
2. `PATH="/opt/homebrew/bin:$PATH" /opt/homebrew/bin/npx --yes readme-guide@latest check README.md --type web-app --lang zh-TW --json`（須 `summary.errors == 0` 且 `summary.warnings == 0`）
3. `PATH="/opt/homebrew/bin:$PATH" /opt/homebrew/bin/npx --yes readme-guide@latest check README.md --type web-app --lang zh-TW`
4. Python 腳本檢查：全部 bash 程式碼區塊通過 `bash -n`、所有相對連結（`assets/architecture.png`、`docs/*.md`、`LICENSE`）存在、零本機絕對路徑（`/Users/`）或私有業務／私有倉庫詞彙外洩
