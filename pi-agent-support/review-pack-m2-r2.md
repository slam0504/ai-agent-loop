# Review Pack: M2 (Round 2)

## 審查範圍
- 目標里程碑：M2（第 2 輪，修正 R1 阻塞 B1 與 `-B` 建議項）
- 工作目錄：`/Users/eason/playground/workflow-pi-m2`
- 分支與 SHA：`feat/pi-agent-support-m2`（基準 SHA：`d5d7f41`，受審 SHA：`855f8cb972d221f13265b80779da57cd57a6fb75`）
- 前輪審計報告：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/audit-m2-r1.md.rejected`

## 純事實清單
### 針對 R1 阻塞與建議項的修正
- **B1 修正（C8 暫存位置）**：`lib/workflow-common.sh` 抽出 `_wf_pi_run_prefetch_with_scratch` 與 `_wf_pi_rmdir_if_empty`，改用 `${WORKFLOW_SCRATCH_DIR:-${PWD%/}/.scratch}/pi-prefetch` 建立預取暫存檔並於結束後清除，完全不使用 `/tmp`。
- **建議項修正（禁 bytecode）**：`wf_pi_build_rag_prefetch_argv` 在所有角色分支均加入 `python3 -B`，防止產生 `__pycache__`。
- **補測**：`tests/test-pi-dispatch.sh` 新增 T4.37–T4.49，驗證 `TMPDIR=/nonexistent-tmp-blocked` 搭配唯讀 `--workdir`、`WORKFLOW_SCRATCH_DIR` 覆寫與 `-B`/`dont_write_bytecode=1`；`tests/test-pi-prefetch-contract.sh` 同步驗證 `-B`。

### 宿主端實測驗收結果（全部 exit 0）
- `shellcheck -S warning lib/wf-dispatch.sh lib/workflow-common.sh tests/test-pi-dispatch.sh tests/test-pi-prefetch-contract.sh`：exit 0
- `/bin/bash tests/test-pi-dispatch.sh`：exit 0（`115 passed, 0 failed`）
- `/bin/bash tests/test-pi-prefetch-contract.sh`：exit 0（`18 passed, 0 failed`）
- `/bin/bash workflow-qa/check-agent-neutrality.sh`：exit 0（`12 targets checked, 1 exempted`）
- 工作樹狀態：`git status --short` 乾淨，無 `.scratch/` 殘留。

<<<審查包結束>>>
