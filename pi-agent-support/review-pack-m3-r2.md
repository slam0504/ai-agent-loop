# Review Pack: M3 (Round 2)

## 審查範圍
- 目標里程碑：M3（第 2 輪，修正 R1 阻塞 B1 同名 RAG MCP 衝突保護與建議項 S1 斷言總數）
- 工作目錄：`/Users/eason/playground/workflow-pi-m3`
- 分支與 SHA：`feat/pi-agent-support-m3`（基準 SHA：`bc8d473`，受審 SHA：`984d140faa6632596831eba8eaad1626edc4c31d`）
- 里程碑切片：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/slice-m3.md`
- 前輪審計報告：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/audit-m3-r1.md`

## 純事實清單
### 針對 R1 阻塞與建議項的修正
- **B1 修正**：`install.sh` 新增 `_rag_mcp_has_existing_entry`，於任何寫入前預檢 `ai-harness-rag` 同名條目：當既有設定檔已含 `ai-harness-rag` 且狀態為 `mismatch` 且未傳 `--backup` 時，以 exit `4` 拒絕靜默覆寫並保留原檔；傳入 `--backup` 時備份原檔並更新。既有 `test-rag-installer.sh` 290/290 全數維持通過。
- **S1 修正**：`tests/test-pi-installer.sh` 新增 S3.14–S3.26（同名衝突無 `--backup` 拒絕、帶 `--backup` 備份更新）並固定 `wf_test_summary 108`。

### 宿主端實測驗收結果（全部 exit 0，完整紀錄檔：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/m3-r2-verify.log`）
- `shellcheck -S warning install.sh uninstall.sh lib/workflow-common.sh tests/test-pi-installer.sh`：exit 0
- `/bin/bash tests/test-pi-installer.sh`：exit 0（`108 passed, 0 failed (EXPECTED=108)`）
- `/bin/bash tests/test-installer.sh`：exit 0（`339 passed, 0 failed (EXPECTED=339)`）
- `/bin/bash tests/test-uninstall.sh`：exit 0（`235 passed, 0 failed (EXPECTED=235)`）
- `/bin/bash tests/test-rag-installer.sh`：exit 0（`290 passed, 0 failed (EXPECTED=290)`）
- `/bin/bash tests/test-ac-installer.sh`：exit 0（`105 passed, 0 failed (EXPECTED=105)`）
- `/bin/bash workflow-qa/check-agent-neutrality.sh`：exit 0（`12 targets checked, 1 exempted`）
- 工作樹狀態：`git status --short` 乾淨。

<<<審查包結束>>>
