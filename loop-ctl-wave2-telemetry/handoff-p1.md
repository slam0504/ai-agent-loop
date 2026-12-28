# 交接紀錄：loop-ctl-wave2-telemetry-p1

- **一句話結論**：已完成 `loop-ctl-wave2-telemetry-p1` 全部實作與驗證並推送遠端，最新 SHA 為 `292f493429819c3894fe7cb7889a9f95efde7910`（待整合者送審）。
- **關鍵事實（最多 5 行）**：
  1. 僅修改 `scripts/loop-ctl.sh`（+246/-3 行）與 `tests/test_loop_ctl.sh`（+288 行），維持 Bash 3.2+ 與零 heredoc 約束。
  2. `_resolve_roots` 補上 `~/.local/share/rag-harness/staging` 自動探測（受 `LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1` 隔離，且以 `os.lstat` 拒追隨 symlink）。
  3. 新增 `_probe_calibration_telemetry(repo_root, private_mode)` 並掛載至 `probe_kev_harness()` 與 `probe_mcts()`，支援 top-level 與巢狀 `report` 格式，嚴守 `public_forced` 不讀 `.private/`、1MB 上限與 `O_NOFOLLOW` 防越界、異常降級 `unknown`/`null`。
  4. 新增 `SC-10` 回歸測試組（涵蓋有效遙測、`KEV_HARNESS_PRIVATE_DIR=""`、`unknown` 降級、`--no-link`、`unavailable`、`KEV_HARNESS_PRIVATE_DIR` 指定路徑與預設 staging 自動探測）。
  5. 實測驗收全過：`bash -n`（exit 0）、`bash tests/test_loop_ctl.sh`（109 passed, 0 failed；帶 `LOOP_CTL_AC_PYTHON` 時 112 passed, 0 failed）、`bash scripts/loop-ctl.sh status --json`（exit 0、`pending_state: "zero"`、零 `/Users/` 外洩）。

- **目前狀態**：待審查（分支：`feat/loop-ctl-wave2-telemetry-p1`，最新 SHA：`292f493429819c3894fe7cb7889a9f95efde7910`）
- **基準起點**：`loop-ctl-wave2-telemetry-base-v1`（`c073ce7ac0417a6f0f2dac2b3621d10f3d1252d0`）
- **相關連結**：規劃書 `loop-ctl-wave2-telemetry-plan-v1` ｜ 票單 `loop-ctl-wave2-telemetry-plan-v1` ｜ 交接檔 `/Users/eason/playground/ai-agent-loop-records/loop-ctl-wave2-telemetry/handoff-p1.md`

## 1. 已做的決定
- **校準檔案讀取安全界線**：以 `os.lstat` 逐層檢查目錄與目標檔案，並以 `O_RDONLY | O_NOFOLLOW` 搭配 `os.fstat` 讀取（上限 1 MiB、拒絕非有限浮點常數與全空欄位），避免 TOCTOU 或符號連結越界；除規範要求的 4 條候選路徑外，亦兼容 `calibration/calibration-report.json`（`mcts_engine` 預設輸出路徑）。
- **staging 自動探測隔離**：僅於 `no_link=False`、未傳 `--staging-dir`、未設 `WORKFLOW_RAG_STAGING_DIR` 且未設 `LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1` 時探測 `~/.local/share/rag-harness/staging`，以 `stat.S_ISDIR(os.lstat(...).st_mode)` 確保為實體目錄。

## 2. 已驗證／未驗證
- **已驗證**：
  - `/bin/bash -n scripts/loop-ctl.sh tests/test_loop_ctl.sh` → exit 0（受測 SHA：`292f493429819c3894fe7cb7889a9f95efde7910`）
  - `bash tests/test_loop_ctl.sh` → exit 0，109 passed, 0 failed（含 `SC-10`，`SC-09` 因未傳 `LOOP_CTL_AC_PYTHON` 略過）
  - `LOOP_CTL_AC_PYTHON=/Users/eason/.cache/agent-context-py314-venv/bin/python bash tests/test_loop_ctl.sh` → exit 0，112 passed, 0 failed
  - `bash scripts/loop-ctl.sh status --json` → exit 0，`pending_approvals.state == "zero"`、`rag-harness.pending_state == "zero"`、`kev-harness` 與 `mcts-dual-system` 均帶 `calibration_telemetry` 欄位，零 `/Users/` 外洩
  - `bash scripts/loop-ctl.sh doctor --json` 與 `bash scripts/loop-ctl.sh dashboard --json` → exit 0，零 `/Users/` 外洩
- **未驗證**：
  - 跨倉整合驗收（`tests/test_wave1_integration.sh`、`tests/e2e/run.sh`）→ 依工作流留待整合者於合併階段分支後執行。

## 3. 下一步
1. 整合者針對受審 SHA `292f493429819c3894fe7cb7889a9f95efde7910` 呼叫唯讀審查者執行審查（基準為 `c073ce7ac0417a6f0f2dac2b3621d10f3d1252d0`）。
2. 審查通過後依規劃書合併至整合分支並執行整合驗證。
