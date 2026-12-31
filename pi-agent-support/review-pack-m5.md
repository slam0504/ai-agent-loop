# Review Pack: M5 (Round 1)

## 審查範圍
- 目標里程碑：M5（第 1 輪，agent-context-mcp-server: `pi` Adapter 與 MCP 註冊）
- 工作目錄：`/Users/eason/playground/project/agent-context-mcp-server-pi-m5`
- 分支與 SHA：`feat/pi-agent-support-m5`（基準 SHA：`d188993`，受審 SHA：`5944ab537bc1efc2b56810e39be172c0666f6307`）
- 里程碑切片：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/slice-m5.md`
- 需求規格：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/request.md`

## 純事實清單
### 變更檔案（皆在 M5 允許範圍內，未觸及 `install.sh` / `uninstall.sh` / `lib/installer-steps.sh` / `src/**`）
- `agents.d/pi.sh`（新增，26 行；`hooks_support=no` 留待 M6 實作 per-agent hooks dispatch 後改為 `yes`）
- `lib/installer-cli.sh`（+46 / -9 行；`ac_cli_detect_from_mcp` 改由 `ac_agent_list` 驅動並保留 legacy agy 候補）
- `tests/test_installer_registry.py`（+8 行；更新為 `LIST:agy,claude,codex,pi,`）
- `tests/test_installer_pi_mcp.py`（新增，378 行；6 個 `# @bdd-scenario:` 案例）

### 宿主端實測驗收結果（全部 exit 0）
- `/Users/eason/.cache/agent-context-py314-venv/bin/pytest tests/test_installer_registry.py tests/test_installer_pi_mcp.py -v`：exit 0（`13 passed in 9.12s`）
- `/Users/eason/.cache/agent-context-py314-venv/bin/pytest tests -k "installer" -q`：exit 0（`193 passed, 2916 deselected`）
- `/bin/bash -n agents.d/pi.sh lib/installer-cli.sh`：exit 0
- 工作樹狀態：`git status --short` 乾淨。

<<<審查包結束>>>
