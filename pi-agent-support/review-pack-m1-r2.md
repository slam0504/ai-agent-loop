# Review Pack: M1 (Round 2)

## 審查範圍
- 目標里程碑：M1（第 2 輪，修正 R1 阻塞 B1 與 B2）
- 工作目錄：`/Users/eason/playground/workflow-pi-m1`
- 分支與 SHA：`feat/pi-agent-support-m1`（基準 SHA：`9e642aa`，受審 SHA：`b9dac182487bb46342e003f898bc2a077247bf59`）
- 前輪審計報告：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/audit-m1-r1.md`

## 純事實清單
### 針對 R1 阻塞的修正
- **B1 修正**：移除 `tests/test-pi-adapter.sh:8` 未使用變數 `PI_ADAPTER`；四個變更檔案皆通過 `shellcheck -S warning`（exit 0）。
- **B2 修正**：還原 `lib/workflow-common.sh` 既有的 `wf_cfg_write_full`（維持 16 參數原介面不變）；改於新增之 pi 專用函式 `wf_cfg_set_pi_options` 寫入 `pi_family` / `pi_tier_*`，並於 `tests/test-pi-adapter.sh` 驗證重啟後還原 argv。

### 宿主端實測驗收結果（全部 exit 0）
- `shellcheck -S warning agents.d/pi.sh lib/workflow-common.sh tests/test-pi-adapter.sh tests/test-adapter.sh`：exit 0
- `/bin/bash tests/test-pi-adapter.sh`：exit 0（`68 passed, 0 failed`）
- `/bin/bash tests/test-adapter.sh`：exit 0（`249 passed, 0 failed`）
- `/bin/bash tests/test-config-lib.sh`：exit 0（`144 passed, 0 failed`）
- `/bin/bash workflow-qa/check-agent-neutrality.sh`：exit 0（`12 targets checked, 1 exempted`）
- 工作樹狀態：`git status --short` 乾淨。

<<<審查包結束>>>
