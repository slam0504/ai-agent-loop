# 階段交接紀錄：backlog-health-p1

- 分支：`feat/backlog-health-p1`
- Base tag：`backlog-health-base-v1`（`8627e1f7c021582572e8caa5d65e337b3a1506da`）
- 紅燈 commit SHA：`0db935f9aff3fe8f8b1ed15eec55b95e4647b75f`
- 最新頂端 40 碼 SHA：`a30d5a55c3f8ea244b883c22cf4f57b5d542af6c`
- 紅燈證據：`/Users/eason/playground/ai-agent-loop-records/backlog-health/red-evidence-p1.md`
- 綠燈驗收報告：`/Users/eason/playground/ai-agent-loop-records/backlog-health/run-report-p1.md`

## 第 4 輪修正摘要（對照 `review-p1-r3.md`）

- **B1**：於 `scripts/loop-ctl.sh` 抽出共用安全解析 helper `_safe_json_loads()`，統一捕捉 `(ValueError, TypeError, RecursionError)` 並套用於全部外部探測 JSON 解析入口（`probe_pending` 的 `pre-audit-pending.sh` 與 `rag_queue.py`、`_probe_oldest_age_days` 的 `rag_queue.py`、`probe_agent_context`），並同步於 calibration JSON 解析補上 `RecursionError`；確保 Python 3.9.6 遇過深 JSON（如 `"[" * 1200 + "0" + "]" * 1200`）時安全降級為解析失敗、保留其他可用指標並維持非阻塞 `exit 0`。於 `tests/test_backlog_health_bdd.py` 的 `AALBH_S01_3` 補入真實子程序輸出過深 JSON 的回歸測試，同時驗證 `status --json` 與 `doctor --deep --json` 皆維持 `exit 0`、保留其他可用指標，且無可用備援時 `oldest_age_days` 列入 `unobservable_fields`（值為 `null`）。修正 commit（`a30d5a55c3f8ea244b883c22cf4f57b5d542af6c`）subject 標明 `(r3)` 並附 `Refs: backlog-health-base-v1` 與 `Phase: backlog-health-p1` trailer。

## 第 3 輪修正摘要（對照 `review-p1-r2.md`）

- **B1**：修正 `scripts/loop-ctl.sh` 的 `_run_ro_cmd()`，改以 bytes 讀取子程序 `stdout`/`stderr` 並以 UTF-8 解碼，遇到 `UnicodeDecodeError` 時捕捉回傳 `(None, "", "", "decode_error")`，避免外部探測輸出無效位元組導致 `loop-ctl.sh` 中斷；維持非阻塞 `exit 0` 並將異常指標歸入 `unobservable_fields`。於 `tests/test_backlog_health_bdd.py` 的 `AALBH_S01_3` 補入真實子程序於 `stdout` 與 `stderr` 輸出 `b"\xff"` 的回歸測試。
- **B2**：修正 `scripts/loop-ctl.sh` 的 `_scan_staging_oldest_age_days()`；遇到符號連結（`stat.S_ISLNK(st.st_mode)`）或非一般檔案候選草稿時，不跟隨連結、不讀取連結目標內容，直接 fail-closed 回傳 `None`，使 `oldest_age_days` 列入 `unobservable_fields`（不以剩餘一般檔案誤報 `0`）。於 `tests/test_backlog_health_bdd.py` 的 `AALBH_S01_3` 補入一般草稿與符號連結草稿混合情境的回歸測試。
- **S1**：本次修正 commit（`74f9a92d5269fe9d0f92e3402c85b89914c16d51`）subject 標明 `(r2)`，末尾連續 trailer 段附上 `Refs: backlog-health-base-v1` 與 `Phase: backlog-health-p1`（未改寫既有歷史）。

## 第 2 輪修正摘要（對照 `review-p1-r1.md`）

- **B1**：修正 `scripts/loop-ctl.sh` 的 `_scan_staging_oldest_age_days`；只要 `os.walk` 觸發 `onerror`（`walk_failed`）或任一檔案 `os.lstat()` 拋出 `OSError`，一律回傳 `None` 並將 `oldest_age_days` 列入 `unobservable_fields`（不以部分掃描結果誤報 `0`），維持其餘指標與 `exit 0`。於 `tests/test_backlog_health_bdd.py` 的 `AALBH_S01_3` 補入 `chmod 000` 目錄遍歷失敗與 `chmod 444` 檔案 `lstat()` 失敗回歸斷言（清理前還原 `chmod 700`）。
- **B2**：修正 `tests/test_backlog_health_bdd.py` `setUp()`，將 `tempfile.TemporaryDirectory(prefix="aalbh_", dir=...)` 明確建於 `<REPO_ROOT>/.scratch`，並於測試結束清理暫存目錄（若 `.scratch` 為測試新建且已空則一併移除）。
- **S1**：於 `tests/test_backlog_health_bdd.py` 的 `AALBH_S01_1` 補入 5 項指標單項 `(0, warn-1, warn, degraded-1, degraded)` 25 組邊界、端對端 `warn-1 / warn / degraded-1 / degraded` 及混合 `warn+degraded` / `ok+warn` 檢查（未更動 `docs/acceptance/backlog-health.md` 與 `backlog-health.tests.md`）。
- **S2**：於 `scripts/loop-ctl.sh` 的 `dashboard` 分支略過 `_probe_oldest_age_days(..., deep=True)` 與 `evaluate_backlog_health`，並新增 `test_dashboard_skips_oldest_age_days_probe` 驗證。

## 修改與新增檔案清單

- `tests/test_backlog_health_bdd.py`（新增與第 2 輪補強：涵蓋 `AALBH_S01_1`、`AALBH_S01_2`、`AALBH_S01_3`、`AALBH_S02_1` 及 `test_dashboard_skips_oldest_age_days_probe`）
- `docs/acceptance/backlog-health.tests.md`（新增：AALBH 測試清單）
- `scripts/loop-ctl.sh`（修改：新增 `--deep` 支援 `doctor --deep`、純函式 `evaluate_backlog_health` 與唯讀 `oldest_age_days` 探測、於 `status` 與 `doctor` 輸出 `backlog_health`，維持 `exit 0` 非阻塞、零本機路徑洩漏、`null` 與 `0` 嚴格區分、`--no-link` 回報 `standalone` 及既有頂層鍵向後相容）
- `README.md`（修改：最小補充 `--deep` 與 `backlog_health` 說明）

## 驗證指令與結果

- `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -p 'test_backlog_health_bdd.py' -v` -> exit `0`（5 tests OK）
- `PYTHONDONTWRITEBYTECODE=1 ac_trace.py --run --red-evidence ... --report .../run-report-p1.md` -> exit `0`（結論：通過，4/4 案例通過，HEAD `a30d5a55c3f8ea244b883c22cf4f57b5d542af6c`）
- `tests/test_loop_ctl.sh` -> exit `0`
- `tests/test_redline_invariants.sh` -> exit `0`
- `tests/test_threshold_sync.sh` -> exit `0`
- `tests/test_docs_architecture_contract.sh` -> exit `0`（All architecture contract documentation checks passed.）
