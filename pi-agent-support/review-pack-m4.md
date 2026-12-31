# Review Pack: M4 (Round 1)

## 審查範圍
- 目標里程碑：M4（第 1 輪，workflow: 中立性、shellcheck 與 `run-all.sh` 整合）
- 工作目錄：`/Users/eason/playground/workflow-pi-m4`
- 分支與 SHA：`feat/pi-agent-support-m4`（基準 SHA：`c89ecd7`，受審 SHA：`bafb468cf92200c401d9e50736d536f6d7baa9de`）
- 里程碑切片：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/slice-m4.md`
- 需求規格：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/request.md`

## 純事實清單
### 變更檔案（皆在 M4 允許範圍內，未觸及 `agents.d/{agy,claude,codex}.sh` 或另三倉）
- `tests/run-all.sh`（+4 行：在明列 `suites` 陣列註冊 `tests/test-pi-adapter.sh`、`tests/test-pi-dispatch.sh`、`tests/test-pi-prefetch-contract.sh`、`tests/test-pi-installer.sh`）
- `workflow-qa/tests/test-agent-neutrality.sh`（+10/-1 行：新增 T3m 負向案例驗證中立檔含 pi 具體模型字串會被攔截，預期總數更新為 `EXPECTED=29`）
- `tests/test-pi-prefetch-contract.sh`（+2/-2 行：回應 M2 R2 建議，T1.6/T1.7 負向 RAG 呼叫補上 `-B`）

### 宿主端實測驗收結果（全部 exit 0，完整紀錄檔：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/m4-run-all.log`）
- `/bin/bash tests/run-all.sh`：exit 0（全 6 階段通過：77 支 `.sh` 語法與 `shellcheck -S warning`、25 支 shell suites 含 4 支 pi 測試經 `scan-quiet.sh`、doc-size + agent-neutrality 品質閘門、Python unittest 全數通過、乾淨工作樹檢查通過）
- `/bin/bash workflow-qa/tests/test-agent-neutrality.sh`：exit 0（`PASS=29 FAIL=0 EXPECTED=29`）
- 工作樹狀態：`git status --short` 乾淨。

<<<審查包結束>>>
