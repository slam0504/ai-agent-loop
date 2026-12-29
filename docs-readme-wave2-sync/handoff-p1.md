# 交接紀錄：docs-readme-wave2-sync-p1

- **一句話結論**：已完成 `README.md` 四處 Wave 2 實況與可攜式直譯器說明同步，驗收全數通過並推送至 `feat/docs-readme-wave2-sync-p1`（`c31962a3a368be49036e16b36d5768cfb717f4a6`）。
- **關鍵事實**：
  1. 僅修改 `README.md`（`+5/-3` 行），未更動 `docs/**`、`scripts/**`、`tests/**` 或其他檔案。
  2. 第 15–16 行補齊 `scripts/loop-ctl.sh` 預設 `~/.local/share/rag-harness/staging` 自動探測（`LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1` 隔離）與 Wave 2 唯讀 `calibration_telemetry`（五態、`dir_fd` + `O_NOFOLLOW`、1 MiB 上限），並於第 16 行維持 `- [ ]` 註記 `mcts-dual-system` 已補齊 `active` 模式 `--promotion-report`／`ShadowGate.assert_active_promotion()` 晉升閘門。
  3. 第 188 行 `mcts_engine run` 註解補上 `--config` 設為 `mode="active"` 時 `--promotion-report <path>` 為必填（fail-closed）；第 216 行補上 `loop-ctl.sh status --json` 遙測／staging 探測與跨倉測試 `resolve_ac_python()` 解析優先序及 fail-closed 行為。
  4. 驗收全過：`bash tests/test_docs_architecture_contract.sh`（exit 0）、`bash tests/test_docs_install_flow.sh`（exit 0）、`! grep -n '/Users/' README.md`（exit 0）。
  5. 已以 `Refs: docs-readme-wave2-sync-plan-v1` 與 `Phase: docs-readme-wave2-sync-p1` 提交並推送至 `origin/feat/docs-readme-wave2-sync-p1`（SHA `c31962a3a368be49036e16b36d5768cfb717f4a6`），未更動 `workflow-records` git 狀態。

- **目前狀態**：待審查（分支：`feat/docs-readme-wave2-sync-p1`，最新 SHA：`c31962a3a368be49036e16b36d5768cfb717f4a6`）
- **基準起點**：`docs-readme-wave2-sync-base-v1`（`8e18ef4f9c19759e3c3d3933b0573242cb466606`）
- **相關連結**：規劃書 `docs-readme-wave2-sync-plan-v1`（`/Users/eason/playground/ai-agent-loop-records/docs-readme-wave2-sync/plan.md`）｜ 票單 `docs-readme-wave2-sync-plan-v1` ｜ 審查紀錄 待送審

## 1. 已做的決定
- **精簡同步與契約保留**：依 `plan.md` 僅調整 `README.md` 指定段落，保留 `tests/test_docs_architecture_contract.sh`（`ARCH-05`、`ARCH-06`）與 `tests/test_docs_install_flow.sh` 檢核之既有關鍵字及指令範例，未寫入本機絕對路徑或憑證字面量。

## 2. 已驗證／未驗證
- **已驗證**（受測 SHA：`c31962a3a368be49036e16b36d5768cfb717f4a6`）：
  - `bash tests/test_docs_architecture_contract.sh` → exit 0
  - `bash tests/test_docs_install_flow.sh` → exit 0
  - `! grep -n '/Users/' README.md` → exit 0
  - `git diff --check` → exit 0
  - `git log -1 --format='%(trailers)'` → 確認連續 `Refs: docs-readme-wave2-sync-plan-v1` 與 `Phase: docs-readme-wave2-sync-p1`
- **未驗證**：
  - 整合驗證（其餘 `tests/*.sh` 與 `tests/e2e/run.sh`）→ 僅改動 `README.md`，留待整合者於合併階段分支後視需要執行。

## 3. 下一步
1. 整合者將本交接檔提交並推送至 `workflow-records` 分支。
2. 整合者以 `c31962a3a368be49036e16b36d5768cfb717f4a6` 送交唯讀審查（或依規劃確認後續合併與驗證流程）。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 無額外 `.env` 或機密設定；純 Bash 3.2+ 與標準 UNIX 工具即可執行文件契約驗收。
