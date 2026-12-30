# 核准紀錄：ai-agent-loop 總控唯讀彙整路由與熔斷遙測（AALRT） v1

- 版本：v1
- 規格路徑：docs/acceptance/routing-telemetry.md
- 規格 commit：9479ac87d927e2522f734159d9b41c4a40a1cdd9
- 規格雜湊：478554ebfe44220702d7ad1a399b10effc87c129
- 核准日期：2026-12-30
- 使用者原話：「核准 v1 規格（workflow commit 48b808f、ai-agent-loop commit 9479ac8）：同意 workflow/docs/acceptance/routing-telemetry.md 全部 5 個情境與 10 筆案例，及 ai-agent-loop/docs/acceptance/routing-telemetry.md 全部 3 個情境與 6 筆案例，無人工例外。」
- 核准範圍：新增 6、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

## 接受的例外

| 案例 ID | 例外種類 | 剩餘風險 |
|---|---|---|

## 本版差異

- 摘要：新增 6、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

| 異動 | 項目 | 說明 | 來源 |
|---|---|---|---|
| 新增 | AALRT_S01_1 | 以 `--routing-telemetry`／`--routing-telemetry-root` 與環境變數 `LOOP_CTL_ROUTING_TELEMETRY`／`LOOP_CTL_ROUTING_TELEMETRY_ROOT` 讀取有效多事件夾具與合法 0 行空檔，執行 `status --json` 與 `dashboard --out ... --json`  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | AALRT_S01_2 | 測試：(1) 未配置或檔案不存在；(2) 毀損 JSONL、超過 1 MiB、含非白名單鍵、含降級紀錄、`executed_abort=true`、symlink 或越界路徑；(3) `--no-link` 獨立模式  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | AALRT_S02_1 | 以四態夾具執行 `loop-ctl.sh dashboard --out <path> --json`，驗證輸出 JSON（`loop-dashboard/1`）與離線 HTML 檔案內容  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | AALRT_S02_2 | 執行既有總控、HUD、紅線與門檻同步測試套件（`test_loop_ctl.sh`、`test_dashboard_hud_asset.sh`、`test_redline_invariants.sh`、`test_threshold_sync.sh`）  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | AALRT_S03_1 | 透過顯式 `--workflow-root` 呼叫 `workflow` 的 `init-run.sh` → `pre-audit.sh`（帶 `--breaker-input` 與 `--record-outcome`）產生 `routing-telemetry.jsonl` 與 `review-pack.md`，再以 `workflow summarize --json` 與 `loop-ctl.sh status --json`／`dashboard --out ... --json` 讀取同一快照，並對照毀損／降級／`executed_abort=true` 夾具  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 新增 | AALRT_S03_2 | 檢核 `docs/daily-loop.md` 與 `README.md` 同步載明路由遙測旗標、環境變數與四態語意，並執行 `tests/test_docs_architecture_contract.sh` 與 `tests/test_wave1_integration.sh`  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 區段新增 | 區段：開頭 | 不影響案例指紋  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 區段新增 | 區段：案例展開檢查清單 | 不影響案例指紋  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 區段新增 | 區段：人工例外申請 | 不影響案例指紋  | 核定 request.md／milestones.md（Plan Audit R2 通過） |
| 區段新增 | 區段：索取清單 | 不影響案例指紋  | 核定 request.md／milestones.md（Plan Audit R2 通過） |

## 指紋表

| 項目 | 指紋 | 狀態 | 核准於 |
|---|---|---|---|
| AALRT_S01_1 | 9f1b22c48cf3db5419b62d15c072240b58fd9d4be539ed263307fbedf60e2d15 | 有效 | v1 |
| AALRT_S01_2 | 16fe29a9dfa5f890be14af72f076f3eaf20fccd77fad8c6910496a5b1b1780c8 | 有效 | v1 |
| AALRT_S02_1 | 43e830bab57ce839f007411272ad8d7af51dbecfcbbe4d40c31de5028ffa5341 | 有效 | v1 |
| AALRT_S02_2 | 87f5a6764e9a518233357e0518fe1c13b3e41dab381b68e646db8b29afea800f | 有效 | v1 |
| AALRT_S03_1 | c2cbc8086d03f6d49dca234e8f8aa739e581b69d1bfdb9c4f4dc570e648e7a7b | 有效 | v1 |
| AALRT_S03_2 | 0e34b0958ae440e448d8d8d111697115e30963771b3df730b73c574fcf87c411 | 有效 | v1 |
| 區段：開頭 | 4e7916d057b71128e312c226feefa3c6f8dc2513c7297e2f7a1a2071f81d3934 | 有效 | v1 |
| 區段：案例展開檢查清單 | 14f6992ec276dc0bda6863cdd497b3252a4d317e12850befd39265d4b2cb1ba2 | 有效 | v1 |
| 區段：人工例外申請 | ee5a7cd22f00fc36baa7315e1f84824c87342c8698b20e1d7b9b4d66ae417014 | 有效 | v1 |
| 區段：索取清單 | d617a561ef9904d4640e19be0f85f808081d5c9aa0051cac83ef727f4c4fa6f9 | 有效 | v1 |
