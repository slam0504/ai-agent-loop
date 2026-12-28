# 交接紀錄：fix-portable-ac-python-p1

- **一句話結論**：已完成三支跨倉測試腳本的 `resolve_ac_python()` 實作並推送 `feat/fix-portable-ac-python-p1`，待送審（`fb1d193d1dec7812a96d7bd3c63f5a6b0dc0e894`）。
- **關鍵事實（最多 5 行）**：
  1. 僅修改 `tests/test_redline_invariants.sh`、`tests/test_wave1_integration.sh`、`tests/e2e/run.sh`，移除 `/Users/eason` 硬編碼路徑。
  2. `resolve_ac_python()` 依序解析 `WAVE1_AC_PYTHON`、`WORKFLOW_AC_PYTHON`、`roles.conf`（`ac_python=`）與三個 venv 候選路徑，無可用直譯器時回傳 `${AC_ROOT}/.venv/bin/python` 維持 fail-closed，不回退系統 Python。
  3. 五項指定驗收指令全部通過：`grep`（exit `0`）、`bash -n`（exit `0`）、`test_redline_invariants.sh`（exit `0`，`PASS=37 FAIL=0`）、fail-closed 負向測試（exit `1`）、`tests/e2e/run.sh`（exit `0`，`PASS=52 FAIL=0`）。
  4. 另以 `/bin/bash`（3.2.57）驗證三支腳本的 `resolve_ac_python()` 五層優先序、`test_wave1_integration.sh --e2e-only`（exit `0`，`PASS=22 FAIL=0`）與 `test_threshold_sync.sh`（exit `0`，`PASS=4 FAIL=0`）。
  5. 下一步由整合者在 `ai-agent-loop-integ` 對 `fb1d193d1dec7812a96d7bd3c63f5a6b0dc0e894` 呼叫唯讀審查者產出 `review-p1-r1.md`。

- **目前狀態**：待審查（分支：`feat/fix-portable-ac-python-p1`，最新 SHA：`fb1d193d1dec7812a96d7bd3c63f5a6b0dc0e894`）
- **基準起點**：`fix-portable-ac-python-base-v1`（`c073ce7ac0417a6f0f2dac2b3621d10f3d1252d0`）
- **相關連結**：規劃書 `fix-portable-ac-python-plan-v1`（`ai-agent-loop-records/fix-portable-ac-python/plan.md`）｜ 票單 `fix-portable-ac-python-plan-v1` ｜ 審查紀錄 待建立（`review-p1-r1.md`）

## 1. 已做的決定
- **於三支測試腳本各自內聯 `resolve_ac_python()`**：受限於階段檔案邊界（僅允許修改這 3 檔），不新增共用 helper 檔。
- **純 Bash 3.2 字串參數展開解析 `roles.conf`**：不用系統 Python 或外部工具解析設定，避開啟動循環依賴並維持 `LC_ALL=C`、`set -euo pipefail` 與 macOS `/bin/bash` 3.2 相容；去前後空白、成對單雙引號與前導 `~/`。

## 2. 已驗證／未驗證
- **已驗證**（受測 SHA：`fb1d193d1dec7812a96d7bd3c63f5a6b0dc0e894` 對應檔案內容）：
  - `! grep -rn "/Users/eason" tests/` → exit `0`
  - `bash -n tests/test_redline_invariants.sh tests/test_wave1_integration.sh tests/e2e/run.sh` → exit `0`
  - `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground bash tests/test_redline_invariants.sh` → exit `0`（`PASS=37 FAIL=0`）
  - `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground WAVE1_AC_PYTHON=/nonexistent/py bash tests/test_redline_invariants.sh` → exit `1`（fail-closed）
  - `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground bash tests/e2e/run.sh` → exit `0`（`PASS=52 FAIL=0`）
  - `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground bash tests/test_wave1_integration.sh --e2e-only` → exit `0`（`PASS=22 FAIL=0`）
  - `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground bash tests/test_threshold_sync.sh` → exit `0`（`PASS=4 FAIL=0`）
  - Bash 3.2.57 獨立單元測試（抽取三檔 `resolve_ac_python()` 驗證 5 層優先序與引號／不可執行回退）→ exit `0`
- **未驗證**：
  - `tests/test_wave1_integration.sh` 完整版 Part B（不含 `--e2e-only`）未在本階段執行，留待整合後視需要執行。

## 3. 下一步
1. 整合者將 `handoff-p1.md` 提交並推送至 `workflow-records` 分支。
2. 整合者以 `invoke-reviewer.sh` 審查 `feat/fix-portable-ac-python-p1`（`fb1d193d1dec7812a96d7bd3c63f5a6b0dc0e894`）。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 需準備 `WAVE1_PLAYGROUND_ROOT`（若為 worktree 佈局）及可執行的 `agent-context` Python 3.13+ 虛擬環境（`.venv/bin/python`、`~/.cache/agent-context-py314-venv/bin/python`、`~/.local/share/agent-context/.venv/bin/python`，或透過 `roles.conf` `ac_python=`／`WORKFLOW_AC_PYTHON`／`WAVE1_AC_PYTHON` 指定）。
