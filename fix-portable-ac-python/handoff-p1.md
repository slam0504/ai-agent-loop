# 交接紀錄：fix-portable-ac-python-p1

- **一句話結論**：已依 `review-p1-r1.md` 修正三支腳本的 `roles.conf` 前導 `~/` 展開為 `${cfg_val#\~/}`，完成 Bash 3.2.57 實測與回歸驗證並推送 `feat/fix-portable-ac-python-p1`（`af305eab370d7849e8933cca1816f83dd0b7e022`）。
- **關鍵事實（最多 5 行）**：
  1. 僅修改 `tests/test_redline_invariants.sh:83`、`tests/test_wave1_integration.sh:106`、`tests/e2e/run.sh:86`，將 `${cfg_val#~/}` 改為 `${cfg_val#\~/}`，避免 Bash 3.2 將 pattern 內的 `~` 展開成 `$HOME`。
  2. 以 `/bin/bash`（3.2.57）抽取三檔 `resolve_ac_python()` 實測：在同時存在獨立 mock 檔 `~/custom-ac-venv/bin/python` 與候選路徑 `~/.cache/agent-context-py314-venv/bin/python` 的隔離環境下，三支腳本皆優先回傳展開後的設定路徑（exit `0`）。
  3. 靜態與語法檢查皆通過：`! grep -rn "/Users/eason" tests/`（exit `0`）、`/bin/bash -n tests/test_redline_invariants.sh tests/test_wave1_integration.sh tests/e2e/run.sh`（exit `0`）、`git diff --check`（exit `0`）。
  4. 套件回歸通過：`test_redline_invariants.sh`（exit `0`，`PASS=37 FAIL=0`）、`WAVE1_AC_PYTHON=/nonexistent/py` 負向測試（exit `1`，fail-closed）、`test_threshold_sync.sh`（exit `0`，`PASS=4 FAIL=0`）。
  5. 已於 `feat/fix-portable-ac-python-p1` 提交 `af305eab370d7849e8933cca1816f83dd0b7e022` 並 `git push origin feat/fix-portable-ac-python-p1`（無 rebase／force push），待整合者送交第 2 輪審查。

- **目前狀態**：待審查 r2（分支：`feat/fix-portable-ac-python-p1`，最新 SHA：`af305eab370d7849e8933cca1816f83dd0b7e022`）
- **基準起點**：`fix-portable-ac-python-base-v1`（`c073ce7ac0417a6f0f2dac2b3621d10f3d1252d0`）
- **相關連結**：規劃書 `fix-portable-ac-python-plan-v1`（`ai-agent-loop-records/fix-portable-ac-python/plan.md`）｜ 票單 `fix-portable-ac-python-plan-v1` ｜ 審查紀錄 `review-p1-r1.md`

## 1. 第 2 輪修正內容
- **根因與修正**：Bash 3.2 對未跳脫的 `${cfg_val#~/}` 會把 pattern 內的 `~` 展開為 `$HOME`，導致無法剝除字面 `~/` 而組出 `$HOME/~/...`。三支腳本皆改為 `${cfg_val#\~/}`，與外側 `case "$cfg_val" in "~/"*)` 搭配精確去除前導 `~/`。

## 2. 已驗證／未驗證
- **第 2 輪已驗證**（對應 SHA：`af305eab370d7849e8933cca1816f83dd0b7e022`）：
  - `/bin/bash`（3.2.57）抽取三檔 `resolve_ac_python()` 驗證 `roles.conf` `ac_python=~/custom-ac-venv/bin/python` 優先於 `~/.cache/agent-context-py314-venv/bin/python` 並正確展開 → exit `0`
  - `! grep -rn "/Users/eason" tests/` → exit `0`
  - `/bin/bash -n tests/test_redline_invariants.sh tests/test_wave1_integration.sh tests/e2e/run.sh` → exit `0`
  - `git diff --check` → exit `0`
  - `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground bash tests/test_redline_invariants.sh` → exit `0`（`PASS=37 FAIL=0`）
  - `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground WAVE1_AC_PYTHON=/nonexistent/py bash tests/test_redline_invariants.sh` → exit `1`（fail-closed）
  - `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground bash tests/test_threshold_sync.sh` → exit `0`（`PASS=4 FAIL=0`）
- **第 2 輪未重跑**：
  - `tests/e2e/run.sh`（第 1 輪於 `fb1d193` 通過 `PASS=52 FAIL=0`）與 `tests/test_wave1_integration.sh`（第 1 輪 `--e2e-only` 通過 `PASS=22 FAIL=0`，完整 Part B 未執行）本輪僅完成語法檢查與 `resolve_ac_python()` 實測，未重跑整支腳本。

## 3. 下一步
1. 整合者將更新後的 `handoff-p1.md` 提交並推送至 `workflow-records` 分支。
2. 整合者以 `invoke-reviewer.sh` 對 `af305eab370d7849e8933cca1816f83dd0b7e022` 進行第 2 輪唯讀審查。

## 4. 環境設定（嚴禁寫入密碼或 Token）
- 需準備 `WAVE1_PLAYGROUND_ROOT`（若為 worktree 佈局）及可執行的 `agent-context` Python 3.13+ 虛擬環境（`.venv/bin/python`、`~/.cache/agent-context-py314-venv/bin/python`、`~/.local/share/agent-context/.venv/bin/python`，或透過 `roles.conf` `ac_python=`／`WORKFLOW_AC_PYTHON`／`WAVE1_AC_PYTHON` 指定）。
