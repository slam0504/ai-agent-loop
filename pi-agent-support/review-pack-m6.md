# Review Pack: M6 (Round 1)

## 審查範圍
- 目標里程碑：M6（第 1 輪，agent-context-mcp-server: Pi Extension Hooks 生命週期與事務性回滾 — 高風險切片）
- 工作目錄：`/Users/eason/playground/project/agent-context-mcp-server-pi-m6`
- 分支與 SHA：`feat/pi-agent-support-m6`（基準 SHA：`190c9cb`，受審 SHA：`deedcc9e5d258581090b239f72932bf9fe34f599`）
- 里程碑切片：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/slice-m6.md`
- 需求規格：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/request.md`

## 純事實清單
### 變更檔案（皆在 M6 允許範圍內，含 Sentinel 核准同步 M5 遺留 `hooks_support=no` 斷言之 2 檔）
- `agents.d/pi.sh`（`hooks_support` 由 `no` 改為 `yes`）
- `hooks/pi/agent-context-sync.ts`（新增，111 行，含 `// managed-by: agent-context` 標記、非阻塞背景 `spawn(..., { detached: true, stdio: "ignore" })`、`WORKFLOW_READONLY=1`／`--no-session` 跳過）
- `scripts/apply_pi_hooks.py`（新增，343 行，處理安裝／狀態／卸載／使用者自有檔保護）
- `lib/installer-steps.sh`（+116 行，抽為 per-agent hooks dispatch，Claude 分支維持原邏輯）
- `install.sh`（+180 行，納入 Pi extension 預檢、交易快照、rollback、`--with-hooks`、`--status`）
- `uninstall.sh`（+162 行，只移除帶 `managed-by: agent-context` 標記之 Pi extension）
- `tests/test_installer_pi_hooks.py`（新增，496 行，7 項測試含 R3-B1 三項 rollback 失敗注入與 Node v26.14.0 離線執行實測）
- `tests/test_installer_registry.py`（+2/-2 行，Sentinel 核准同步 `hooks_support: no -> yes`）
- `tests/test_installer_pi_mcp.py`（+6/-6 行，Sentinel 核准同步 `HOOKS:yes` 與 `--with-hooks` 冪等斷言）

### 宿主端實測驗收結果（全部 exit 0）
- `/bin/bash -n install.sh uninstall.sh lib/installer-steps.sh agents.d/pi.sh`：exit 0
- `/Users/eason/.cache/agent-context-py314-venv/bin/pytest tests/test_installer_pi_hooks.py tests/test_installer_registry.py tests/test_installer_pi_mcp.py -v`：exit 0（`20 passed in 30.61s`，含 Node v26.14.0 實測非阻塞背景啟動與唯讀零啟動）
- 全套回歸：Builder 回報 `tests/` 3,116 項全數通過（Claude hooks 零退化）
- 工作樹狀態：`git status --short` 乾淨。

<<<審查包結束>>>
