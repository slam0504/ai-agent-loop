# Handoff: routing-telemetry-p1 (Track B / M6, R2 Fix)

- Worktree：`/Users/eason/playground/ai-agent-loop-rt-p1`（分支 `feat/routing-telemetry-p1-loopctl-hud`）
- 測試環境：`/bin/bash`（macOS 3.2）、`/usr/bin/python3`（Python 3.9.6），全程 `PYTHONDONTWRITEBYTECODE=1`
- 未動邊界：`workflow/**`、`docs/acceptance/routing-telemetry.md`、`docs/acceptance/routing-telemetry.tests.md`（R2 未動）、`docs/daily-loop.md`、`README.md`、`config/thresholds.json`、`scripts/loop_dashboard_hud.py`（R2 未動）及既有測試檔

## 一、完整送審差異範圍（`9479ac8..HEAD`，含待整合者提交之 R2 工作樹）

自基準 `9479ac8`（`routing-telemetry-base-v1`）起共涵蓋 11 個檔案（+2,187 / -7 行）：

| 檔案 | 差異（vs `9479ac8`） | 階段來源 |
|---|---:|---|
| `scripts/loop-ctl.sh` | +763 / -6 | R1 + R2 |
| `scripts/loop_dashboard_hud.py` | +205 / -1 | R1（R2 未動） |
| `docs/acceptance/routing-telemetry.tests.md` | +8 / -0 | R1 紅燈 `3061160` |
| `tests/test_routing_telemetry_p1_bdd.py` | +788 / -0 | R1 紅燈 `3061160` + R2 |
| `tests/test_routing_telemetry_loopctl.sh` | +415（新增可執行） | R2 |
| `tests/fixtures/routing-telemetry/valid_multi.jsonl` | +4 / -0 | R1 紅燈 `3061160` + R2 |
| `tests/fixtures/routing-telemetry/downgrade.jsonl` | +1 / -0 | R1 紅燈 `3061160` + R2 |
| `tests/fixtures/routing-telemetry/abort_true.jsonl` | +1 / -0 | R1 紅燈 `3061160` + R2 |
| `tests/fixtures/routing-telemetry/corrupt.jsonl` | +1 / -0 | R1 紅燈 `3061160` |
| `tests/fixtures/routing-telemetry/forbidden_key.jsonl` | +1 / -0 | R1 紅燈 `3061160` |
| `tests/fixtures/routing-telemetry/empty.jsonl` | +0 / -0 | R1 紅燈 `3061160` |

## 二、R2 修正範圍（`c795464..HEAD`，待整合者提交）

R2 修正僅涵蓋 6 個允許檔案（+982 / -96 行）：

- `scripts/loop-ctl.sh`（+295 / -92）
- `tests/test_routing_telemetry_p1_bdd.py`（+268 / -0）
- `tests/test_routing_telemetry_loopctl.sh`（+415，新增可執行檔）
- `tests/fixtures/routing-telemetry/valid_multi.jsonl`（+2 / -2）
- `tests/fixtures/routing-telemetry/downgrade.jsonl`（+1 / -1）
- `tests/fixtures/routing-telemetry/abort_true.jsonl`（+1 / -1）

### R1 審查項目對應修正

1. **B1（`dashboard --out` 禁止覆寫遙測來源）**：
   - `scripts/loop-ctl.sh` 新增 `_resolve_raw_routing_telemetry`、`_path_norm_variants`、`_path_stat_identities`、`_out_overlaps_routing_telemetry`，於 `validate_out_path` 及 `main()` 依序取得 CLI `--routing-telemetry` 與環境變數 `LOOP_CTL_ROUTING_TELEMETRY`。
   - 透過正規化 `abspath`、`realpath`、父目錄 `realpath`、`os.path.samefile` 與 `lstat`/`stat` 的 `(st_dev, st_ino)` 核對重疊，涵蓋絕對路徑、相對路徑、符號連結、父目錄別名與硬連結；命中時直接以 `EXIT_BLOCKED`（2）拒絕且 stderr 不輸出本機路徑，不呼叫 `_atomic_write_html` 或 `os.replace`。
   - 於 `tests/test_routing_telemetry_loopctl.sh` 與 `tests/test_routing_telemetry_p1_bdd.py` 補測 6 種覆寫情境並比對來源檔 SHA-256 逐位元組不變。
2. **B2（Python 3.9 深層 JSON `RecursionError` 安全降級）**：
   - `_probe_routing_telemetry` 內 `json.loads` 的例外捕獲補入 `RecursionError`，回傳 `_empty_routing_telemetry("unknown", "invalid_json")` 且維持 exit 0。
   - 於 Python 3.9.6（`/usr/bin/python3`）對 3,000 bytes 與 8,000 bytes 深層巢狀陣列實測 `status --json` 與 `dashboard --json`，四組皆回 exit 0、`state="unknown"`、10 項數值全 `null`、5 個子系統完整存在。
3. **B3（統一 `dir_fd` 逐層無符號連結開檔）**：
   - 重構 `_rt_open_file_fd`，抽出 `_rt_normalize_darwin_var` 與 `_rt_open_dir_chain_nofollow(abs_dir)`，從 `/` 逐層以 `O_RDONLY | O_DIRECTORY | O_NOFOLLOW` 搭配 `dir_fd` 開啟每段目錄（僅在 macOS 且前兩段為 `("/", "var")` 且 `realpath("/var") == "/private/var"` 時改自 `/private/var` 起算，不豁免使用者目錄或 `.scratch` 內任何 symlink）。
   - 有指定 `raw_root` 時先以 `_rt_open_dir_chain_nofollow(abs_root)` 取得 `root_fd`，確認嚴格位於 `abs_root` 內後自同一 `root_fd` 走完相對路徑並開檔；未指定 `raw_root` 時以 `_rt_open_dir_chain_nofollow(abs_file.parent)` 取得 `parent_fd` 後直接 `os.open(abs_file.name, file_flags, dir_fd=parent_fd)`，消除 TOCTOU 時間差並在全部分支關閉 FD。
   - 補測授權根目錄祖先 symlink、根目錄本身 symlink、無 root 之父目錄與檔案 symlink（皆 `unknown`/`symlink_forbidden`），以及無 root 指向 `.scratch` 合法檔（`available`）。
4. **雙倉封閉列舉白名單與 `task_id` 契約同步（對齊 `workflow` M2 R2）**：
   - `scripts/loop-ctl.sh` 納入與 `l0-triage.py` `HARD_RISK_TAGS` 一致的 35 項 `_RT_VALID_RISK_TAGS`，以及與 `l0-circuit-breaker.py` 一致的 13 項 `_RT_VALID_BREAKER_REASON_CODES`（未觸發允許 `[]`），移除舊的寬鬆規則與未用正則。
   - `_rt_check_safe_string`／`_rt_scan_all_strings` 分離 `task_id` 與路徑穿越檢查：`task_id` 嚴格依 `^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$` 驗證，允許內部 `..`（如 `"a..b"`），拒絕 `".."`、`".a"`、`"../x"`、`"a/../b"`。
   - 同步更新 `valid_multi.jsonl`、`downgrade.jsonl`、`abort_true.jsonl` 採用合法封閉列舉值，使 `downgrade.jsonl` 單獨觸發 `illegal_downgrade`、`abort_true.jsonl` 單獨觸發 `executed_abort_violation`。
5. **B4 & S1（驗收入口與 HUD 可見指標斷言）**：
   - 新增可執行 `tests/test_routing_telemetry_loopctl.sh`（Bash 3.2 相容，優先使用 `/usr/bin/python3` 3.9.6 並以 `trap` 清理 `.scratch`），覆蓋 B1、B2、B3、雙倉契約與 `unittest` 執行 `tests/test_routing_telemetry_p1_bdd.py`。
   - `test_AALRT_S02_1_dashboard_hud_renders_four_states_safely` 補強 `.routing-summary` 可見 HTML 斷言：`available` 核對 `l0(fast=1 standard=1 mcts=0)`、`adopted(fast=1 standard=0 mcts=1)`、`breaker_recommend=1`、`downgrade_violations=0`、`executed_abort_all_false=true`；其餘三態核對 `METRICS: N/A`，保留既有關鍵斷言且無 `self.subTest`。
6. **S2（交接紀錄修正）**：
   - 本檔已分列完整送審差異範圍（`9479ac8..HEAD`）與 R2 修正範圍（`c795464..HEAD`），並修正實際行數與實測明細。

## 三、R2 實測結果（`/usr/bin/python3` 3.9.6）

| 檢查指令 | Exit | 結果 |
|---|---:|---|
| `/bin/bash -n scripts/loop-ctl.sh` | 0 | 通過 |
| `/bin/bash -n tests/test_routing_telemetry_loopctl.sh` | 0 | 通過 |
| `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B -c "import ast; ..."`（HUD 與 BDD 測試） | 0 | 通過 |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_routing_telemetry_loopctl.sh` | 0 | `PASS=24 FAIL=0`（含 Python 3.9.6 實測 B1×6、B2×4、B3×5、Contract×8 與 BDD 4/4） |
| `PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B .../junit_runner.py --out .scratch/test-r2-aal --pattern "test_routing_telemetry_p1_bdd.py" tests` | 0 | `Ran 4 tests: 0 failure(s), 0 error(s), 0 skipped`（驗證後已刪除 `.scratch/test-r2-aal`） |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_loop_ctl.sh` | 0 | `Summary: 125 passed, 0 failed` |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_dashboard_hud_asset.sh` | 0 | 通過（PNG 格式與 README 一致性檢查全過） |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_redline_invariants.sh` | 0 | `PASS=37 FAIL=0` |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_threshold_sync.sh` | 0 | `PASS=4 FAIL=0`（12/12 指標、5/5 節點、6 倉對齊） |
| `git status --porcelain --untracked-files=all` 與 `git diff --check` | 0 | 僅含 6 個允許檔案，無 `__pycache__`，無本次測試暫存殘留（保留既有 `.scratch/ac-runs/`） |

## 下一步

由整合者檢視工作樹差異並於階段分支 `feat/routing-telemetry-p1-loopctl-hud` 建立 R2 commit、推送遠端，再更新下方受審 SHA 與重跑 `ac_trace.py` 後送第 2 輪唯讀審查。

## 整合者補充（送審前固定資訊）
- 基準 SHA（origin/feat/routing-telemetry）：`9479ac87d927e2522f734159d9b41c4a40a1cdd9`
- 受審 SHA（origin/feat/routing-telemetry-p1-loopctl-hud）：`a18bbbe15bab33fa0fa63ed1137b6cb22338a8f3`（R1 受審 SHA：`c7954641c2fc06157d67e927a23fbd6e162d71cf`）
- 紅燈證據：`/Users/eason/playground/ai-agent-loop-records/routing-telemetry/red-p1.md`（紅燈 commit `3061160c5267442c1e3e0cadc0ff691ec85acc04`）
- 核准紀錄：`/Users/eason/playground/ai-agent-loop-records/routing-telemetry/acceptance-approval-v1.md`（v1，已通過 `--verify-chain`）
- 本階段驗收報告：`/Users/eason/playground/ai-agent-loop-records/routing-telemetry/acceptance-run-p1.md`（`--run --cases AALRT_S01_1 AALRT_S01_2 AALRT_S02_1 AALRT_S02_2` 4/4 通過，Python 3.9.6，exit 3）
- 審查要求：請依 `git-branch-workflow` §4.4 與 `bdd-acceptance` §9 嚴格審查 B1–B4、S1–S2 與雙倉白名單／`task_id` 契約同步，以及唯讀安全（O_NOFOLLOW、symlink、根目錄邊界、1 MiB／8 KiB 上限）、四態與 null 語意、零本機路徑洩漏、HUD 無 innerHTML／無外部 URL、--no-link 與既有契約相容性。
