# Review Pack: M7 (Round 1)

## 審查範圍
- 目標里程碑：M7（第 1 輪，rag-harness: `rag-harness-router` 連結、碰撞檢查、卸載與 `mcp.json` 偵測）
- 工作目錄：`/Users/eason/playground/rag-harness-pi-m7`
- 分支與 SHA：`feat/pi-agent-support-m7`（基準 SHA：`c6e9c38`，受審 SHA：`9f703582dba79dad7c0d91cdc4bd0cb09eb6dae7`）
- 里程碑切片：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/slice-m7.md`
- 需求規格：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/request.md`

## 純事實清單
### 變更檔案（皆在 M7 允許範圍內，未觸及禁止檔案）
- `setup/install.sh`（+30 / -13 行）
- `setup/rag-lib/tests/run_rag_all.sh`（+13 行，註冊 `[6/6]`）
- `setup/rag-lib/tests/test_pi_router.sh`（新增，376 行）

### 宿主端實測驗收結果（全部 exit 0）
- `bash setup/rag-lib/tests/test_pi_router.sh`：exit 0（`all 8 test groups passed, 0 failed`）
- `bash setup/rag-lib/tests/run_rag_all.sh`：exit 0（hygiene audit、282 unittest、`tw_smoke_test.sh`、determinism、`test_install.sh` 20/20、`test_pi_router.sh` 8/8 全數通過）
- 工作樹狀態：`git status --short` 乾淨。

<<<審查包結束>>>
