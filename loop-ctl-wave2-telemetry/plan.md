# Plan: loop-ctl-wave2-telemetry

- **Topic**: `loop-ctl-wave2-telemetry`
- **Base**: `origin/main` (`c073ce7`)
- **目標**：
  1. 在 `scripts/loop-ctl.sh` 接通 Wave 2 唯讀校準遙測探測（從 `.private/` 或指定路徑讀取最新校準報告 JSON 的 `ece`、`ece_max`、`sample_count`、`human_approved`、`can_promote`、`recommendation`，以及 `abstain_rate`／`system1_calls_after_rollback` 若存在，不洩漏本機路徑，找不到或強制純公開模式時安全回傳 `null` 與明確 `telemetry_state`）。
  2. 在 `scripts/loop-ctl.sh` 補上預設 staging 目錄自動探測（當未傳 `--staging-dir` 且未設 `WORKFLOW_RAG_STAGING_DIR` 時，若 `~/.local/share/rag-harness/staging` 存在且為目錄則自動採用；維持 `--no-link` 隔離與四態契約不變）。
  3. 補齊 `tests/test_loop_ctl.sh` 回歸測試（含有效校準遙測、強制公開模式、`--no-link`、損毀 JSON 降級、無路徑外洩）。
- **範圍（單一階段 `p1`）**：
  - 允許修改檔案：
    - `scripts/loop-ctl.sh`
    - `tests/test_loop_ctl.sh`
  - 禁止修改檔案：`README.md`、`docs/**`、`scripts/loop_dashboard_hud.py`、`tests/test_redline_invariants.sh`、`tests/test_wave1_integration.sh`、`tests/e2e/run.sh` 及其他兄弟倉。
- **自動化驗收指令**：
  - `bash -n scripts/loop-ctl.sh tests/test_loop_ctl.sh`
  - `bash tests/test_loop_ctl.sh`
  - `bash scripts/loop-ctl.sh status --json`（本機非唯讀沙盒環境實測 `pending_state: "zero"`、`agent-context.reason: null`、`mcts-dual-system`／`kev-harness` 含 `calibration_telemetry` 欄位且無 `/Users/` 外洩；註：嚴格唯讀沙盒中 SQLite 讀取 `rag.sqlite` 會因 `disk I/O error` 使 `agent-context` 回報 `exit_3`，屬基準版本既有沙盒限制，非本次回歸，唯讀審查時可以 `pending_state: "zero"`、8 組 JSON 無路徑外洩及基準對照核驗）
