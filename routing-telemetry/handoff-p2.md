# Handoff: routing-telemetry-p2 (Track C / M7(a), Cross-Repo E2E & Docs Sync)

- Worktree：`/Users/eason/playground/ai-agent-loop-rt-p2`（分支 `feat/routing-telemetry-p2-e2e-docs`）
- 測試環境：`/bin/bash`（macOS 3.2）、`/usr/bin/python3`（Python 3.9.6）、`shellcheck -S warning`、同機唯讀 `workflow-rt` 倉庫，全程 `PYTHONDONTWRITEBYTECODE=1`
- 未動邊界：`scripts/*`、`docs/acceptance/*`、`tests/test_routing_telemetry_p*.py`、`tests/test_routing_telemetry_loopctl.sh`、`tests/fixtures/*`、`config/thresholds.json`、`workflow/**`

## 一、完整送審範圍（`96db21e..HEAD`，含紅燈 `e394096` 與待整合者提交之工作樹）

自基準 `96db21e`（`routing-telemetry-base-v2`）起共涵蓋 5 個檔案（+1,158 / -0 行）：

| 檔案 | 差異（vs `96db21e`） | 階段來源 |
|---|---:|---|
| `docs/acceptance/routing-telemetry.tests.md` | +2 / -0 | 紅燈 `e394096` |
| `tests/test_routing_telemetry_p2_bdd.py` | +610 / -0 | 紅燈 `e394096` |
| `tests/test_routing_telemetry_e2e.sh` | +479（新增可執行 `0755`） | M7(a) 實作 `7361fe6` |
| `docs/daily-loop.md` | +59 / -0 | M7(a) 實作 `7361fe6` |
| `README.md` | +8 / -0 | M7(a) 實作 `7361fe6` |

## 二、M7(a) 實作變更（`e394096..7361fe6`）

自紅燈基線 `e394096` 起僅涵蓋 3 個允許檔案（+546 / -0 行）：

1. **`tests/test_routing_telemetry_e2e.sh`（+479，新增 `0755` 可執行）**：
   - 相容 macOS `/bin/bash` 3.2 與 `/usr/bin/python3`（3.9.6），通過 `shellcheck -S warning`；不含 `AALRT_S\d{2}_\d+`、不硬寫 `/Users/` 或 `/home/` 路徑。
   - 支援 `--workflow-root <dir>`／`--workflow-root=<dir>`，未指定時依序取 `LOOP_CTL_WORKFLOW_ROOT`、`WORKFLOW_HOME`，否則探測同層 `../workflow-rt`、`../workflow`（含 `teamwork-workflow/skill/scripts/l0-routing-telemetry.py`）；找不到時回 exit 1 且不洩漏本機路徑。
   - 於 `./.scratch/` 建立隔離合成 git repo、`milestones.md` 與 `run-dir`（`trap` 自動清理），執行真實跨倉鏈路：`init-run.sh --triage-input --adopted-route standard` → `pre-audit.sh --breaker-input --task-id e2e-cross-1 --record-outcome escalated`（`2A recommend-only`，exit 0 不中止）→ `l0-state-gate.py telemetry summarize --json` → `loop-ctl.sh status --json` → `loop-ctl.sh dashboard --out ... --json`。
   - 以 Python 3.9.6 嚴格核對五處同快照一致（`routing-telemetry.jsonl`、`review-pack.md` 之 `### 路由遙測`、`workflow summarize --json`、`loop-ctl status --json`、`loop-ctl dashboard --json`），並驗證 `status`/`dashboard` 輸出與 `hud.html` 零本機路徑洩漏。
   - 跨倉防漂移（drift）測試覆蓋 6 組夾具：`valid_multi.jsonl` 雙倉統計逐欄完全一致；`empty.jsonl` 兩倉計數一致皆為 `0`（`workflow` 回 `state="zero"`、`loop-ctl` 回 `state="available"`）；`corrupt.jsonl`／`downgrade.jsonl`／`abort_true.jsonl`／`forbidden_key.jsonl` 雙倉一致判定 `state="unknown"` 且 10 項指標全為 `null`（`workflow` exit 2、`loop-ctl` exit 0）。
2. **`docs/daily-loop.md`（+59 / -0，加性更新）**：
   - 未改動階段 5 既有關鍵句，完整保留既有文件契約與 `~/dev/` 範例慣例；新增「路由與熔斷遙測閉環（`workflow` × `loop-ctl.sh`）」章節，載明 `workflow` 日常入口（`init-run.sh --triage-input`、`pre-audit.sh --telemetry-file --breaker-input --record-outcome`、`l0-state-gate.py telemetry`）、`loop-ctl.sh` 旗標（`--routing-telemetry`、`--routing-telemetry-root`）與環境變數（`LOOP_CTL_ROUTING_TELEMETRY`、`LOOP_CTL_ROUTING_TELEMETRY_ROOT`）、四態（`available`／`unavailable`／`unknown`／`standalone`）與非 `available` 狀態全指標皆為 `null` 絕不以 `0` 取代，並重申全等級禁降級、`2A recommend-only`（`executed_abort: false`）與 L1 `kev-harness` shadow-only。
3. **`README.md`（+8 / -0，加性更新）**：
   - 於「使用方式」新增「路由與熔斷遙測（唯讀總控 × `workflow` 日常入口）」小節並於「環境變數」表補入 `LOOP_CTL_ROUTING_TELEMETRY` 與 `LOOP_CTL_ROUTING_TELEMETRY_ROOT`；保留既有全部關鍵字與 `assets/dashboard-hud.png` 圖檔參照。

## 三、實測指令與結果（`/usr/bin/python3` 3.9.6）

| 檢查指令 | Exit | 結果 |
|---|---:|---|
| `/bin/bash -n tests/test_routing_telemetry_e2e.sh` | 0 | 通過 |
| `PATH="/opt/homebrew/bin:$PATH" shellcheck -S warning tests/test_routing_telemetry_e2e.sh` | 0 | 通過（零警告） |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_routing_telemetry_e2e.sh --workflow-root /Users/eason/playground/workflow-rt` | 0 | `SUMMARY: PASS=13 FAIL=0`（五處同快照一致＋6 組跨倉 drift 測試全過） |
| `PYTHONDONTWRITEBYTECODE=1 LOOP_CTL_WORKFLOW_ROOT=/Users/eason/playground/workflow-rt /usr/bin/python3 -B /Users/eason/playground/workflow/bdd-acceptance/tools/junit_runner.py --out .scratch/test-green-p2 --pattern 'test_routing_telemetry_p*.py' tests`（測後已刪除 `.scratch/test-green-p2`） | 0 | `Ran 6 tests: 0 failure(s), 0 error(s), 0 skipped`（AALRT 6/6 全過） |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_docs_architecture_contract.sh` | 0 | `All architecture contract documentation checks passed.` |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_wave1_integration.sh` | 0 | `Wave 1 Integration Summary: PASS=42 FAIL=0`（註：初跑時因外部程式同步寫入真實 `~/.claude.json` 觸發 `test-rag-installer.sh` T12a 雜訊重試，復測全數通過） |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_dashboard_hud_asset.sh` | 0 | `All dashboard-hud.png asset and README consistency checks passed.` |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_routing_telemetry_loopctl.sh` | 0 | `SUMMARY: PASS=24 FAIL=0`（含 `test_routing_telemetry_p1_bdd.py` 4/4 OK） |
| `git status --porcelain --untracked-files=all` 與 `git diff --check` | 0 | 僅含允許之 3 檔：`M README.md`、`M docs/daily-loop.md`、`?? tests/test_routing_telemetry_e2e.sh`；無空白／換行錯誤 |

## 下一步

由整合者檢視工作樹差異並於階段分支 `feat/routing-telemetry-p2-e2e-docs` 建立 M7(a) 實作 commit、推送遠端，再回填下方受審 SHA 與執行 `ac_trace.py --run` 後送交唯讀審查。

## 整合者補充（送審前固定資訊）
- 基準 SHA（`origin/feat/routing-telemetry`）：`96db21e51bd0033b43fef00230cbae1b3d2f32c5`
- 受審 SHA（`origin/feat/routing-telemetry-p2-e2e-docs`）：`7361fe627154bcc4089f357beb917eac6ba6d5ef`
- 紅燈證據：`/Users/eason/playground/ai-agent-loop-records/routing-telemetry/red-p2.md`（紅燈 commit `e394096924a341c34f8c6a081a6f0d49b6ac6cb2`）
- 核准紀錄：`/Users/eason/playground/ai-agent-loop-records/routing-telemetry/acceptance-approval-v1.md`（v1）
- 本階段驗收報告：`/Users/eason/playground/ai-agent-loop-records/routing-telemetry/acceptance-run-p2.md`
- 審查要求：請依 `git-branch-workflow` §4.4 與 `bdd-acceptance` §9 嚴格審查 `tests/test_routing_telemetry_e2e.sh`（跨倉五處同快照一致、6 組 drift 測試、無 `AALRT_S\d{2}_\d+`、無本機路徑硬寫／洩漏、Bash 3.2＋`shellcheck -S warning`）、`docs/daily-loop.md` 與 `README.md` 加性更新之四態 `null` 語意與既有契約相容性，並確認未越界修改產品碼與既有測試。

- 提交後完整 10 項驗證持久日誌（於 `7361fe627154bcc4089f357beb917eac6ba6d5ef` 實測，含 `test_routing_telemetry_e2e.sh`、`test_routing_telemetry_loopctl.sh`、`test_loop_ctl.sh`、`test_dashboard_hud_asset.sh`、`test_redline_invariants.sh`、`test_threshold_sync.sh`、`test_docs_architecture_contract.sh` 與 `tests/e2e/run.sh`）：`/Users/eason/playground/ai-agent-loop-records/routing-telemetry/verify-p2.log`
- 提交後完整 6/6 BDD 驗收報告（無 `--cases`/`--regression`，於 `7361fe627154bcc4089f357beb917eac6ba6d5ef` 實測 exit 0，含 `AALRT_S03_2` 內嵌之 `test_docs_architecture_contract.sh` 與 `test_wave1_integration.sh`）：`/Users/eason/playground/ai-agent-loop-records/routing-telemetry/acceptance-run-p2.md`
