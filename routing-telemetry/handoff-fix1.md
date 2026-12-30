# Handoff: routing-telemetry-fix1 (Final Audit R2 阻塞項 B1 修復 + E2E TMPDIR 隔離)

- Worktree：`/Users/eason/playground/ai-agent-loop-rt-fix1`（分支 `fix/routing-telemetry-integ-1`）
- 基準 SHA：`d7f64652dbcdf452508cea300a0a0ef7755be9d2`
- 受審 SHA：`67ffb8164e3b6d0d9e8e0c44bc969cdeffa098e8`
- 測試環境：`/bin/bash`（macOS 3.2）、`/usr/bin/python3`（Python 3.9.6）、`shellcheck -S warning`、同機唯讀 `workflow-rt`（`914b650ea0ae26c668d58fdba67ecde4a22f3506`），全程 `PYTHONDONTWRITEBYTECODE=1`
- 未動邊界：`docs/acceptance/*`、`tests/test_routing_telemetry_p*.py`、`scripts/loop_dashboard_hud.py`、`config/thresholds.json`、`docs/architecture.md`、`workflow/**`

## 一、修復動機

Final Success Audit R2 指出一項第一層硬阻塞（B1）：`scripts/loop-ctl.sh` 在未提供 `--routing-telemetry-root` 與 `LOOP_CTL_ROUTING_TELEMETRY_ROOT` 時，直接開啟目標檔父目錄並讀取檔案，未驗證路徑是否位於授權邊界內。本輪同步落實兩項修正：

1. 未指定遙測根目錄時，預設強制將授權讀取邊界鎖定於 `<repo_root>/.scratch`。
2. 跨倉 E2E 測試 `tests/test_routing_telemetry_e2e.sh` 補上子程序 `TMPDIR` 隔離，避免繼承系統 `/tmp`。

## 二、允許檔案變更範圍（5 檔，+132 / -43 行）

| 檔案 | 差異（vs `d7f6465`） | 變更摘要 |
|---|---:|---|
| `scripts/loop-ctl.sh` | +69 / -41 | `_probe_routing_telemetry` 傳入 `default_root = str(Path(cfg["repo_root"]) / ".scratch")`；抽出 `_normalize_rt_root` 與 `_open_rel_from_root_fd`；`raw_root is None` 時先檢查 `abs_file.relative_to(abs_default_root)`，邊界外立即回 `("unknown", None, "path_escape")` 不做檔案系統探測，目錄本體回 `not_regular_file`，再以 `_rt_open_dir_chain_nofollow(abs_default_root)` 逐層 `O_NOFOLLOW` 開啟並於 `finally` 關閉 FD |
| `tests/test_routing_telemetry_loopctl.sh` | +58 / -0 | 於 B3 區塊後新增 `B4a`–`B4e`（共 5 項，不含 `AALRT_S\d{2}_\d+`）：未指定根目錄讀取 repo 夾具、`/etc/hosts`、env 指向 `.scratch` 外、`dashboard --out --json` 指向 `.scratch` 外皆回 `unknown`/`path_escape` 且零本機路徑洩漏；`.scratch` 內不存在檔案回 `unavailable`/`file_not_found`；既有 `B3e` 持續驗證 `.scratch` 內合法檔 `available` |
| `tests/test_routing_telemetry_e2e.sh` | +3 / -1 | 建立 `ISO_TMP="${WORK_TMP}/tmp"` 並於 `run_isolated` 注入 `TMPDIR="$ISO_TMP"`，維持 `shellcheck -S warning` 零警告與 `/bin/bash -n` 通過 |
| `docs/daily-loop.md` | +1 / -0 | 補充「預設授權邊界」說明：未指定根目錄時鎖定 `<ai-agent-loop-repo>/.scratch/`，邊界外路徑回報 `unknown` / `path_escape`，既有契約與關鍵字維持不變 |
| `README.md` | +1 / -1 | 於「路由與熔斷遙測」小節加性補充預設 `.scratch/` 邊界與 `unknown` / `path_escape` 說明，保留既有欄位與關鍵字 |

## 三、實測指令與結果（`/usr/bin/python3` 3.9.6）

| 檢查指令 | Exit | 結果 |
|---|---:|---|
| `/bin/bash -n scripts/loop-ctl.sh tests/test_routing_telemetry_loopctl.sh tests/test_routing_telemetry_e2e.sh` | 0 | 通過 |
| `PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning scripts/loop-ctl.sh tests/test_routing_telemetry_loopctl.sh tests/test_routing_telemetry_e2e.sh` | 0 | 通過（零警告） |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_routing_telemetry_loopctl.sh` | 0 | `SUMMARY: PASS=29 FAIL=0`（含 B4a–B4e 與 `test_routing_telemetry_p1_bdd.py` 4/4 OK） |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_routing_telemetry_e2e.sh --workflow-root /Users/eason/playground/workflow-rt` | 0 | `SUMMARY: PASS=13 FAIL=0` |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_loop_ctl.sh` | 0 | `Summary: 125 passed, 0 failed`（環境無 `agent_context` 依賴，`SC-09` 按既定條件 skip） |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_dashboard_hud_asset.sh` | 0 | 通過（PNG 格式與 `README.md` 參照檢查全過） |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_redline_invariants.sh` | 0 | `Redline Invariants Summary: PASS=37 FAIL=0` |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_threshold_sync.sh` | 0 | `M14 Threshold Sync Summary: PASS=4 FAIL=0` |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_docs_architecture_contract.sh` | 0 | `[OK] All architecture contract documentation checks passed.` |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/e2e/run.sh` | 0 | `M14 Cross-Repo E2E Summary: PASS=52 FAIL=0` |
| `git status --porcelain --untracked-files=all` 與 `git diff --check` | 0 | 僅見允許修改之 5 檔，無空白錯誤或未預期未追蹤檔案 |

## 下一步

請整合者檢視 `/Users/eason/playground/ai-agent-loop-rt-fix1` 工作樹差異、提交至 `fix/routing-telemetry-integ-1` 並推送遠端，更新本檔受審 SHA（替換 `67ffb8164e3b6d0d9e8e0c44bc969cdeffa098e8`）後接續執行完整 `test_wave1_integration.sh` 與 6/6 `ac_trace.py --run`。

## 整合者提交後實測證據（受審 SHA `67ffb8164e3b6d0d9e8e0c44bc969cdeffa098e8`）
- 提交後全套 10 項驗證日誌（含 `test_routing_telemetry_loopctl.sh` 29/29 含 B4a–B4e、`test_routing_telemetry_e2e.sh` 13/13、`test_loop_ctl.sh`、`test_dashboard_hud_asset.sh`、`test_redline_invariants.sh` 37/37、`test_threshold_sync.sh` 4/4、`test_docs_architecture_contract.sh`、M14 `tests/e2e/run.sh` 52/52）：`/Users/eason/playground/ai-agent-loop-records/routing-telemetry/verify-fix1.log`
- 完整 6/6 `ac_trace.py --run` 驗收報告（無 `--cases`/`--regression`，0 skipped，含 `test_wave1_integration.sh` 全過）：`/Users/eason/playground/ai-agent-loop-records/routing-telemetry/acceptance-run-fix1.md`
