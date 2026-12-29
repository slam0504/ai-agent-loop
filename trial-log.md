
## 2026-12-29 loop-hardening §§4.7-4.8 試跑紀錄
- 角色：整合者（主 session）
- 草案小節：4.7 步驟 3、4.8
- 發生什麼事：(1) 本次 11 個階段分支均未推送遠端 `origin`，僅在本機以 worktree 與獨立唯讀審計執行；(2) `ai-agent-loop` 主 checkout 含有使用者未追蹤輸入檔（`.agent/`、`.scratch/`）。
- 怎麼處理：(1) §4.8 逐一驗證 `origin/feat/loop-hardening` 的 `Reviewed-SHA`、`Validated-SHA`、`git ls-remote` 確認無遠端階段分支，並以 `git update-ref -d <ref> <Reviewed-SHA>` 核對刪除本機階段分支與 worktree；(2) `ai-agent-loop` 依 §6.5 先以 `git stash push -u` 暫存未追蹤檔，待 §4.7 步驟 3 乾淨合併推送 `main` 後以 `git stash pop` 完整還原。
