# Review Pack: M2 (Round 1)

## 審查範圍
- 目標里程碑：M2（第 1 輪，workflow: Dispatch 唯讀白名單、Isolation、MCP 判定與預取降級 — 高風險護欄切片）
- 工作目錄：`/Users/eason/playground/workflow-pi-m2`
- 分支與 SHA：`feat/pi-agent-support-m2`（基準 SHA：`d5d7f41`，受審 SHA：`a397c0d7f18c72996c05a69ed155912b3e704908`）
- 里程碑切片：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/slice-m2.md`
- 需求規格：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/request.md`

## 純事實清單
### 變更檔案（皆在 M2 允許範圍內，未觸及禁止檔案）
- `lib/wf-dispatch.sh`（+185 行）
- `lib/workflow-common.sh`（+544 行，新增 `wf_pi_mcp_available` 與預取輔助函式）
- `tests/test-pi-dispatch.sh`（新增，455 行）
- `tests/test-pi-prefetch-contract.sh`（新增，186 行）
- `tests/fixtures/pi/*`（新增 6 個 JSON fixture）
- `tests/test-rag-dispatch.sh`（+20 行）、`tests/test-ac-dispatch.sh`（+22 行）

### 宿主端實測驗收結果（全部 exit 0）
- `shellcheck -S warning lib/wf-dispatch.sh lib/workflow-common.sh tests/test-pi-dispatch.sh tests/test-pi-prefetch-contract.sh tests/test-rag-dispatch.sh tests/test-ac-dispatch.sh`：exit 0
- `/bin/bash tests/test-pi-dispatch.sh`：exit 0（`102 passed, 0 failed`）
- `/bin/bash tests/test-pi-prefetch-contract.sh`：exit 0（`18 passed, 0 failed`，直測真實 `tw_adapter.py` 與 `agent_context.workflow_adapter.entry`）
- `/bin/bash tests/test-rag-dispatch.sh`：exit 0（`128 passed, 0 failed`）
- `/bin/bash tests/test-ac-dispatch.sh`：exit 0（`224 passed, 0 failed`）
- `/bin/bash workflow-qa/check-agent-neutrality.sh`：exit 0（`12 targets checked, 1 exempted`）
- 工作樹狀態：`git status --short` 乾淨。

<<<審查包結束>>>
