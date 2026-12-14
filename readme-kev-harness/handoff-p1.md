# 交接紀錄：readme-kev-harness-p1-update-readme

- **一句話結論**：已完成重繪四專案架構圖 `assets/architecture.png`（`3290 x 3570`）並更新 `README.md` 納入 `kev-harness`，全部檢查通過（`readme-guide` `0 errors, 0 warnings`），分支已推送至 `origin/feat/readme-kev-harness-p1-update-readme`（最新 SHA：`5c305b2a3b8a6a4256024ef2ae892470f6746097`），可送審。
- **關鍵事實（最多 5 行）**：
  1. 僅修改 `/Users/eason/playground/ai-agent-loop-p1/assets/architecture.png` 與 `/Users/eason/playground/ai-agent-loop-p1/README.md`，未更動 `docs/`、`LICENSE`、`.gitignore`，且已清除 `/tmp/kevh_arch` 暫存檔。
  2. `assets/architecture.png` 以 `@mermaid-js/mermaid-cli`（Chrome + `PingFang TC`、`wrappingWidth: 560`）輸出 SVG 後，將四個 subgraph 標題加上底色塊並移至連線層上方，以 2.5x DPI 輸出 PNG（`3290 x 3570`），並經 `read_file` 目視確認四層（`KB`、`WF`、`MEM`、`KEV`）與所有節點／連線標籤皆清晰無裁切或重疊。
  3. `README.md` 已更新簡介、新增 `kev-harness` 功能勾選項、擴充四專案角色分工表與圖片說明／運作補充、補齊使用技術／環境需求／安裝步驟（步驟 1 補 clone、新增步驟 5 `kev-harness` 安裝與禁用 `pip install kev` 提醒、原步驟 5 順延為步驟 6 並補 `--public` 驗收）與四個環境變數（`KEV_HARNESS_PRIVATE_DIR`、`KEVH_L1_ENABLED`、`KEVH_NODE_<ID>_MODE`、`KEVH_ROOT_<ALIAS>`）。
  4. `readme-guide@latest check README.md --type web-app --lang zh-TW`（`--json` 與純文字）皆回傳 `0 errors, 0 warnings`；Python 檢核全部 8 個 `bash` 區塊皆通過 `bash -n` 且無 `#` 註解或全形字元、6 個相對連結皆存在、零 `/Users/` 或 `/home/` 路徑外洩。
  5. 分支頂端 SHA `5c305b2a3b8a6a4256024ef2ae892470f6746097` 已含 `Refs: readme-kev-harness-plan-v1` 與 `Phase: readme-kev-harness-p1` trailer 並推送遠端。

- **目前狀態**：待審查（分支：`feat/readme-kev-harness-p1-update-readme`，最新 SHA：`5c305b2a3b8a6a4256024ef2ae892470f6746097`）
- **基準起點**：`readme-kev-harness-base-v1`（`d3d0bdfb10853ac8aa7b790d3a536c0a0e121608`）
- **相關連結**：規劃書 `readme-kev-harness-plan-v1`（`/Users/eason/playground/ai-agent-loop-records/readme-kev-harness/plan.md`） ｜ 票單 `readme-kev-harness-plan-v1` ｜ 審查／免審紀錄 待審查

## 1. 已做的決定
- **Mermaid 四層架構與標題防穿透**：保留原 `KB`、`WF`、`MEM` 三層與全部節點連線，於左下方新增虛線框 `KEV`（`K_RL` → `K_EVAL` → `K_SH`）及三條唯讀／旁路虛線；以 Python 後處理將四個 `.cluster-label` 加上圓角底色框並移至 `<g class="cluster-labels-top">` 最上層，避免連線穿越 subgraph 標題，並用 Puppeteer 2.5x DPI 截圖產出 `3290 x 3570` PNG。
- **README 公開邊界與選用定位**：所有 `kev-harness` 敘述皆依據 `kev-harness/README.md` 公開內容，明確標示為選用（Sidecar）層、鎖定 L0／L2 紅線與 `shadow_only: true`，嚴格維持公開邊界且未出現本機絕對路徑或私有倉庫詞彙。

## 2. 已驗證／未驗證
- **已驗證**：
  - `read_file` 目視檢查 `/Users/eason/playground/ai-agent-loop-p1/assets/architecture.png` → 通過（四個 subgraph、所有節點與繁體中文連線標籤皆清晰完整無截斷、無重疊）
  - `file assets/architecture.png` 與 Python PNG header 驗證 → 通過（`PNG image data, 3290 x 3570, 8-bit/color RGB, non-interlaced`；寬度 >= 1200px）
  - `PATH="/opt/homebrew/bin:$PATH" /opt/homebrew/bin/npx --yes readme-guide@latest check README.md --type web-app --lang zh-TW --json` → 通過（`summary.errors: 0, summary.warnings: 0`，`problems: []`）
  - `PATH="/opt/homebrew/bin:$PATH" /opt/homebrew/bin/npx --yes readme-guide@latest check README.md --type web-app --lang zh-TW` → 通過（`✔ 沒有發現問題（0 個錯誤、0 個警告）`）
  - Python 檢查（`bash -n`、相對連結與隱私檢查）→ 通過（8 個 `bash` 區塊皆通過 `bash -n` 且無 `#` 註解／全形字元；6 個相對連結 `assets/architecture.png`、`docs/*.md`、`LICENSE` 皆存在；零 `/Users/` 或 `/home/` 外洩）
  - `git status --porcelain` → 通過（提交後工作目錄乾淨無殘留檔；推送 SHA：`5c305b2a3b8a6a4256024ef2ae892470f6746097`）
- **未驗證**：
  - 無

## 3. 下一步
1. 整合者呼叫獨立唯讀審查者審查受審 SHA `5c305b2a3b8a6a4256024ef2ae892470f6746097`（基準：`d3d0bdfb10853ac8aa7b790d3a536c0a0e121608`）。
2. 審查通過後依草案 4.5–4.7 合併至 `feat/readme-kev-harness` 與 `main`。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 本階段不需額外 `.env`；圖片重製使用 `/Applications/Google Chrome.app/Contents/MacOS/Google Chrome` 與 `@mermaid-js/mermaid-cli`，檢查使用 `readme-guide@latest`。
