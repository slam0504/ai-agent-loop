# Review Pack: M3 (Round 1)

## 審查範圍
- 目標里程碑：M3（第 1 輪，workflow: Installer／Uninstaller、`roles.conf` 與互動／非互動、`--link`）
- 工作目錄：`/Users/eason/playground/workflow-pi-m3`
- 分支與 SHA：`feat/pi-agent-support-m3`（基準 SHA：`bc8d473`，受審 SHA：`26ff897ff7c5984767759fcf95cc616f2200541c`）
- 里程碑切片：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/slice-m3.md`
- 需求規格：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/request.md`

## 純事實清單
### 變更檔案（皆在 M3 允許範圍內，未觸及 `lib/wf-dispatch.sh` / `agents.d/**` / `tests/run-all.sh`）
- `install.sh`（+257 行：支援 `--agents pi`、`--pi-family`/`--pi-tier-{high,fast,lite}`、互動選單、寫入 `roles.conf`、`~/.pi/agent/mcp.json`、`~/.pi/agent/skills`、`--status`、`--project-dir --copy`）
- `uninstall.sh`（+159 行：僅移除本工具建立之 pi skills symlink 與符合 ownership 的 MCP 條目，保留使用者自有檔與其他 MCP server）
- `lib/workflow-common.sh`（+23/-6 行：`wf_link_probe_mcp` 納入 `.pi/agent/mcp.json` 與 `roles.conf` 整合）
- `tests/test-pi-installer.sh`（新增，481 行，95 項測試涵蓋互動／非互動／優先序／`--link` 與 `--no-link` SHA-256 冪等／`--status`／`--project-dir --copy`／重啟 dispatch dry-run 驗證 `--model`／乾淨卸載）

### 宿主端實測驗收結果（全部 exit 0）
- `shellcheck -S warning install.sh uninstall.sh lib/workflow-common.sh tests/test-pi-installer.sh`：exit 0
- `/bin/bash tests/test-pi-installer.sh`：exit 0（`95 passed, 0 failed`）
- `/bin/bash workflow-qa/check-agent-neutrality.sh`：exit 0（`12 targets checked, 1 exempted`）
- Builder 回報既有回歸套件全部 exit 0：`test-installer.sh` (339/339)、`test-uninstall.sh` (235/235)、`test-rag-installer.sh` (290/290)、`test-ac-installer.sh` (105/105)、`test-config-lib.sh` (144/144)、`test-link-prompt.sh` (110/110)、`test_cli_i18n_bdd.py` (16/16)。
- 工作樹狀態：`git status --short` 乾淨。

<<<審查包結束>>>
