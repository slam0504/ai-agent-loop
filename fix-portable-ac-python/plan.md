# Plan: fix-portable-ac-python

- **Topic**: `fix-portable-ac-python`
- **Base**: `origin/main` (`c073ce7`)
- **目標**：移除 `ai-agent-loop` 三支公開跨倉測試腳本中硬編碼的個人家目錄路徑（`AC_PYTHON` 預設值），改為可攜式動態偵測（維持 fail-closed 行為），並還原主工作樹誤刪的 `assets/dashboard-hud.png`。
- **範圍（單一階段 `p1`）**：
  - 允許修改檔案：
    - `tests/test_redline_invariants.sh`
    - `tests/test_wave1_integration.sh`
    - `tests/e2e/run.sh`
  - 禁止修改檔案：`README.md`、`docs/**`、`scripts/**`、`tests/test_loop_ctl.sh`、`tests/test_threshold_sync.sh`、`tests/test_docs_*.sh` 及其他兄弟倉檔案。
- **解析優先序契約（`resolve_ac_python`）**：
  1. `${WAVE1_AC_PYTHON}`（若非空，直接回傳並維持 fail-closed）
  2. `${WORKFLOW_AC_PYTHON}`（若非空且可執行）
  3. `${WORKFLOW_CONFIG:-${HOME}/.config/workflow/roles.conf}` 的 `ac_python=`（若可讀且可執行）
  4. 依序探測可執行檔：`${AC_ROOT}/.venv/bin/python`、`${HOME}/.cache/agent-context-py314-venv/bin/python`、`${HOME}/.local/share/agent-context/.venv/bin/python`
  5. 若皆不存在或不可執行，維持既有 fail-closed 錯誤訊息並回傳 exit `1`（絕不靜默跳過或回退系統 Python）。
- **自動化驗收指令**：
  - `! grep -rn "/Users/eason" tests/`
  - `bash -n tests/test_redline_invariants.sh tests/test_wave1_integration.sh tests/e2e/run.sh`
  - `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground bash tests/test_redline_invariants.sh`
  - `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground WAVE1_AC_PYTHON=/nonexistent/py bash tests/test_redline_invariants.sh`（預期 exit `1` fail-closed）
  - `WAVE1_PLAYGROUND_ROOT=/Users/eason/playground bash tests/test_threshold_sync.sh`
