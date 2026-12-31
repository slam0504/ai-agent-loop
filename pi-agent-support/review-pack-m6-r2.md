# Review Pack: M6 (Round 2)

## 審查範圍
- 目標里程碑：M6（第 2 輪，解除 R1 阻塞 B1 檔案邊界並強化 S1 rollback 測試）
- 工作目錄：`/Users/eason/playground/project/agent-context-mcp-server-pi-m6`
- 分支與 SHA：`feat/pi-agent-support-m6`（基準 SHA：`190c9cb`，受審 SHA：`972372d36fe9e82ae79491691b22ce59905b01a1`）
- 里程碑切片：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/slice-m6.md`（已由 Sentinel 補齊 `scripts/apply_pi_hooks.py` 與 M5->M6 最小斷言同步兩檔）
- 前輪審計報告：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/audit-m6-r1.md`

## 純事實清單
### 針對 R1 阻塞與建議項的修正
- **B1 解除**：Sentinel 已於 `milestones.md` 與 `slice-m6.md` 明確將 `agent-context-mcp-server/scripts/apply_pi_hooks.py`（對齊既有 `scripts/apply_claude_hooks.py` 慣例）及 `tests/test_installer_registry.py`、`tests/test_installer_pi_mcp.py`（僅同步 `hooks_support: no -> yes` 最小斷言）納入 M6 允許修改清單。
- **S1 強化**：`tests/test_installer_pi_hooks.py` 兩組 rollback 失敗注入測試改由 `_make_failing_rebuild_stub` 在 Step 5 失敗當下驗證 `agent-context-sync.ts` 已新建／已更新，並明確斷言注入退出碼（`42`、`43`）與 stderr 訊息。

### 實測驗收結果（全部 exit 0）
- `/Users/eason/.cache/agent-context-py314-venv/bin/pytest tests/test_installer_pi_hooks.py tests/test_installer_registry.py tests/test_installer_pi_mcp.py -v`：exit 0（`20 passed`，含 Node v26.14.0 離線執行驗證非阻塞背景啟動與唯讀零啟動）
- `/bin/bash -n install.sh uninstall.sh lib/installer-steps.sh agents.d/pi.sh`：exit 0
- 工作樹狀態：`git status --short` 乾淨。

<<<審查包結束>>>
