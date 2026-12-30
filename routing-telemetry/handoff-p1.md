# Handoff: routing-telemetry-p1 (Track B / M6)

- Worktree: `/Users/eason/playground/ai-agent-loop-rt-p1`
- Modified files (only):
  - `scripts/loop-ctl.sh` (+562/-4 lines)
  - `scripts/loop_dashboard_hud.py` (+206/-1 lines)
- Untouched boundaries: `tests/**`, `docs/**`, `README.md`, `config/thresholds.json`, and `workflow` (zero cross-repo imports or execution).

## Implemented Changes

1. `scripts/loop-ctl.sh`:
   - Added `--routing-telemetry <file>` and `--routing-telemetry-root <dir>` CLI flags (overriding `LOOP_CTL_ROUTING_TELEMETRY` / `LOOP_CTL_ROUTING_TELEMETRY_ROOT`), updated `usage()`, `_build_source_overrides`, and `_collect_known_paths` so paths are redacted and never leak `/Users/` or `/home/`.
   - Added self-contained read-only `_probe_routing_telemetry(cfg, no_link)` returning the 12-key `routing_telemetry` object across all 4 states (`available`, `unavailable`, `unknown`, `standalone`), enforcing `O_RDONLY | O_DIRECTORY | O_NOFOLLOW` root checks, component-wise `O_NOFOLLOW` traversal, 1 MiB file cap, 8 KiB line cap, strict non-finite and duplicate-key JSON rejection, strict `routing-telemetry/1` key whitelists, UTC ISO-8601 validation, monotonic route check (`adopted_route >= l0_route`), literal `executed_abort is False`, and path-pattern rejection.
   - Wired `routing_telemetry` additively into `status --json` (`loop-status/1`), `status` text output, `dashboard --out ... --json` (`loop-dashboard/1`), and the HUD renderer payload while keeping all existing top-level keys unchanged.
2. `scripts/loop_dashboard_hud.py`:
   - Normalized `routing_telemetry` in `build_hud_view_model` and preserved it in `<script id="hud-snapshot" type="application/json">`.
   - Added `ROUTING_TELEMETRY` to the `perception` dimension (`metrics`, `audit_logs`, `anomalies`) and rendered an additive visible `ROUTING_TELEMETRY` summary bar showing real counts only when `available` and `METRICS: N/A` (never `0`) for `unavailable`/`unknown`/`standalone`.
   - Maintained zero `innerHTML`, zero external URLs, strict `html.escape`, and full compatibility with the existing ES6 DOM shim and XSS tests.

## Verification

| Check | Exit | Result |
|---|---:|---|
| `/bin/bash -n scripts/loop-ctl.sh` | 0 | Pass (Bash 3.2 syntax clean; zero heredocs) |
| `python3 -B` AST syntax check on `scripts/loop_dashboard_hud.py` | 0 | Pass |
| `junit_runner.py --out .scratch/test-green-p1 --pattern "test_routing_telemetry_p1_bdd.py" tests` | 0 | 4/4 PASS (0 failures, 0 errors, 0 skipped, 23.56s); includes `test_loop_ctl.sh`, `test_dashboard_hud_asset.sh`, `test_redline_invariants.sh`, `test_threshold_sync.sh` |
| Adversarial probe (CLI > env override, >8 KiB line, parent/leaf symlinks, no-root mode, `/tmp`, `..`, duplicate key, `NaN`, invalid/non-UTC timestamp, Windows path, `10**400`) | 0 | `ALL_EDGE_CASES_PASSED` |
| Cleanup & `git status --porcelain --untracked-files=all` | 0 | `.scratch/test-green-p1` removed; only ` M scripts/loop-ctl.sh` and ` M scripts/loop_dashboard_hud.py` |

## Next Step

Run Codex read-only review on the worktree diff and proceed to Track B stage integration.

## 整合者補充（送審前固定資訊）
- 基準 SHA（origin/feat/routing-telemetry）：`9479ac87d927e2522f734159d9b41c4a40a1cdd9`
- 受審 SHA（origin/feat/routing-telemetry-p1-loopctl-hud）：`c7954641c2fc06157d67e927a23fbd6e162d71cf`
- 紅燈證據：`/Users/eason/playground/ai-agent-loop-records/routing-telemetry/red-p1.md`（紅燈 commit `3061160c5267442c1e3e0cadc0ff691ec85acc04`）
- 核准紀錄：`/Users/eason/playground/ai-agent-loop-records/routing-telemetry/acceptance-approval-v1.md`（v1，已通過 `--verify-chain`）
- 本階段驗收報告：`/Users/eason/playground/ai-agent-loop-records/routing-telemetry/acceptance-run-p1.md`（`--run --cases AALRT_S01_1..S02_2` 4/4 通過，exit 3）
- 審查要求：請依 `git-branch-workflow` §4.4 與 `bdd-acceptance` §9 嚴格審查唯讀安全（O_NOFOLLOW、symlink、根目錄邊界、1 MiB／8 KiB 上限）、四態與 null 語意、零本機路徑洩漏、HUD 無 innerHTML／無外部 URL、--no-link 與既有契約相容性。
