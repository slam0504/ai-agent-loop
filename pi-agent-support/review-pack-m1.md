# Review Pack: M1 (Round 1)

## 審查範圍
- 目標里程碑：M1（第 1 輪，workflow: `pi` Adapter 與模型／Tier 解析）
- 工作目錄：`/Users/eason/playground/workflow-pi-m1`
- 分支與 SHA：`feat/pi-agent-support-m1`（基準 SHA：`9e642aa`，受審 SHA：`a5f155e2c40aaff989b17d065a462738e8721f96`）
- 里程碑切片：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/slice-m1.md`
- 需求規格：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/request.md`

## 純事實清單
### 變更檔案（皆在 M1 允許範圍內，未觸及禁止檔案）
- `agents.d/pi.sh`（新增，150 行）
- `lib/workflow-common.sh`（+271 / -9 行）
- `tests/test-adapter.sh`（+25 行）
- `tests/test-pi-adapter.sh`（新增，293 行）

### 宿主端實測驗收結果（全部 exit 0）
- `/bin/bash tests/test-pi-adapter.sh`：exit 0（`68 passed, 0 failed`）
- `/bin/bash tests/test-adapter.sh`：exit 0（`249 passed, 0 failed`）
- `/bin/bash tests/test-config-lib.sh`：exit 0（`144 passed, 0 failed`）
- `/bin/bash workflow-qa/check-agent-neutrality.sh`：exit 0（`12 targets checked, 1 exempted`）
- 工作樹狀態：`git status --short` 乾淨。

<<<審查包結束>>>
