# Review Pack: M7 (Round 2)

## 審查範圍
- 目標里程碑：M7（第 2 輪，修正 R1 阻塞 B1）
- 工作目錄：`/Users/eason/playground/rag-harness-pi-m7`
- 分支與 SHA：`feat/pi-agent-support-m7`（基準 SHA：`c6e9c38`，受審 SHA：`23ad8f9bcaa11e4bffcdc0e0cb5f1035fcaa312c`）
- 前輪審計報告：`/Users/eason/playground/ai-agent-loop-records/pi-agent-support/audit-m7-r1.md.rejected`

## 純事實清單
### 針對 R1 阻塞的修正
- **B1 修正**：`setup/install.sh` 的 `check_link_target` 與 `link_router`（`flock` 內）改為檢查既有符號連結是否 `isdir` 且 `realpath` 等於 `ROOT/skills`，不符（指向他處之外來連結或失效連結）即回報錯誤並 exit 1，於預檢中止避免部分安裝。
- **新增測試**：`setup/rag-lib/tests/test_pi_router.sh` 新增 S4d（外來連結）與 S4e（失效連結）案例，驗證 exit 1、原連結保持不變且未產生 Claude/Codex 連結或 `.rag-harness.json`。

### 宿主端實測驗收結果（全部 exit 0）
- `bash setup/rag-lib/tests/test_pi_router.sh`：exit 0（`all 8 test groups passed, 0 failed`）
- `bash setup/rag-lib/tests/run_rag_all.sh`：exit 0（hygiene 122 檔、282 unittest、`test_install.sh` 20/20、`test_pi_router.sh` 8/8）
- `bash setup/tests/test_link_prompt.sh`：exit 0（8/8）
- `/bin/bash -n setup/install.sh setup/rag-lib/tests/test_pi_router.sh`：exit 0
- 工作樹狀態：`git status --short` 乾淨。

<<<審查包結束>>>
