## 1. 審查範圍與依據

**功能實作與既有測試證據大致相符，但必要的整合驗證紀錄尚未完成，不能判定 Final Success 通過。**

已讀完指定需求、352 行規劃、反偷懶檢查清單及審查包，並核對程式差異、測試斷言與執行紀錄。全程未修改檔案或執行 git 寫入。

四倉目前皆位於 `main`；本次實際審查以下 `feat/pi-agent-support` 提交，後文程式行號均指這些版本：

| 儲存庫 | 受審提交 |
|---|---|
| `workflow` | `5932a01` |
| `project/agent-context-mcp-server` | `a3c232b` |
| `rag-harness` | `35c40eb` |
| `ai-agent-loop` | `43dc347` |

已獨立確認八個 squash 提交的檔案樹均與各自 `Reviewed-SHA` 相同。RAG 裁示 `aal-001`、`aal-004` 來源驗證皆為 `verified`、`has_violation=false`；本機記憶引用查核成功，但報告沒有待驗引用。

## 2. 驗收標準逐項核對

| 標準 | 核對結果與證據 |
|---|---|
| **AC-1：workflow** | 功能靜態符合。唯讀 argv 見 `workflow/agents.d/pi.sh:20`；模型解析見 `workflow/lib/workflow-common.sh:1024`；非互動／互動設定見 `workflow/install.sh:706`、`:1260`；白名單、子任務提示及預取注入見 `workflow/lib/wf-dispatch.sh:109`、`:1141`、`:1337`、`:1345`。已讀宿主紀錄：四支 Pi suite 為 68／115／18／108 項；全套結果見 `ai-agent-loop-records/pi-agent-support/m4-run-all.log:3792`。Python 紀錄另有一項 skip，見 `:3785`。 |
| **AC-2：agent-context** | 功能靜態符合。MCP 路徑與 hooks 能力見 `project/agent-context-mcp-server/agents.d/pi.sh:12`、`:20`；自有檔保護見 `scripts/apply_pi_hooks.py:172`、`:257`；安裝快照見 `install.sh:2024`；離線事件與唯讀測試見 `tests/test_installer_pi_hooks.py:476`、`:510`、`:533`。已讀完整 pytest 紀錄，`ai-agent-loop-records/pi-agent-support/m6-full-pytest.log:53` 為 **3116 passed**；命令及受審版本見 `review-pack-m6-r3.md:11`。 |
| **AC-3：rag-harness** | 功能靜態符合。連結保護、碰撞檢查、MCP 偵測及卸載見 `rag-harness/setup/install.sh:114`、`:223`、`:795`、`:1525`。新測試直接呼叫真實安裝腳本，檢查連結、設定與失敗副作用。宿主回報全套 exit 0、282 unittest、安裝測試 20/20、Pi 測試 8/8，見 `ai-agent-loop-records/pi-agent-support/review-pack-m7-r2.md:14`；**未取得完整原始 log，證據強度低於其他三倉**。 |
| **AC-4：文件與控制面** | 四份文件已記載 Pi 適配及實機驗證限制，見 `ai-agent-loop/README.md:79`、`docs/installation.md:191`、`docs/architecture.md:109`、`docs/troubleshooting.md:92`。已讀宿主紀錄：兩項文件契約檢查通過，控制面 **125 passed、0 failed**，見 `ai-agent-loop-records/pi-agent-support/m8-verify.log:164`、`:244`、`:372`。 |
| **共同邊界** | 變更未觸及禁止的推論管線、`agent-context/src/**` 或 `ai-agent-loop/scripts/**`。既有測試變更保留原斷言並增加 Pi 案例，未發現為湊通過而刪除或跳過測試。Git 整合驗證要求尚有缺口，詳見下節。 |

本次獨立唯讀實測另確認：

- 四倉 `git diff --check main...feat/pi-agent-support` 均 exit 0。
- 從受審提交讀取的 **24 支變更 Bash 腳本語法檢查、4 支 Python 語法樹解析**通過；宿主 Bash 為 3.2.57。
- 真實 RAG／agent-context parser 接受預取函式產生的 **10 組角色與介面組合**，檢查程序 exit 0。
- Pi extension 記憶體內 TypeScript 載入、事件註冊及兩種唯讀條件檢查 exit 0；未啟動 reconcile。

## 3. 問題清單

**[阻塞 B1] 缺少規範要求的 squash 後整合驗證紀錄。**

- 需求明定遵守 `git-branch-workflow`：`ai-agent-loop-records/pi-agent-support/request.md:19`。
- [git-branch-workflow 規範:217](/Users/eason/playground/workflow/git-branch-workflow/git-branch-workflow-draft.md:217) 明定：「整合測試在 squash commit 建立後才執行，因此驗證結論以獨立的驗證 commit 保存進 git 歷史。」`:235`、`:238` 要求 `chore(verify)` 與 `Validated-SHA`。
- 本次查閱四倉完整新增提交歷史，僅有八個 squash 提交，皆無 `Validated-SHA`，亦無 `chore(verify)`。例如實測：`/Library/Developer/CommandLineTools/usr/bin/git -C workflow log main..feat/pi-agent-support --format='%h %(trailers:key=Validated-SHA,valueonly)'` exit 0，四筆提交的 trailer 均空白；另三倉結果相同。
- 現有測試紀錄綁定階段受審版本；檔案樹相同可支持功能判斷，**不能證明已執行規範要求的整合分支驗證程序**。指定需求、規劃及審查包未記載本次豁免。

這屬第一層「規格／流程要求未達」，不套用第二層重大三條件。應由整合者在最終整合版本重新驗收並留下版本紀錄；不得補寫成歷史階段當時已完成驗證。

**[建議] 修正工作樹狀態描述。**  
`review-pack-final.md:25` 宣稱四倉乾淨；本次 `ai-agent-loop` 的 `git status --porcelain --untracked-files=all` exit 0，列出六個 `.agent/` 未追蹤檔案。未發現指定測試直接引用它們，不據此推定測試污染，也不建議直接刪除。

**[建議] 保留 RAG 全套原始 log。**  
目前僅有 `review-pack-m7-r2.md:14` 的宿主結果摘要，後續應保留完整輸出及版本身分。

**[領域提醒] 無新增項目。** 真實 Pi 相容性依既定非目標處理，不列阻塞。

## 4. 未驗證項目與原因

- **未獨立重跑四倉完整驗收**：測試會建立假 HOME、資料庫、快照及暫存檔，與本次嚴格唯讀要求衝突；本次沒有申請寫入權限。
- 安裝、卸載、rollback、背景程序時序與最終副作用，依程式、測試斷言及宿主紀錄交叉核對；本次未實際操作。
- RAG 全套原始輸出未取得；workflow 一項 Python skip 的實際觸發原因未由該非 verbose log 確認。
- 未執行變異測試，未驗證 BDD 先行的歷史時序，也未實測 Linux runtime。
- 真實 Pi CLI 旗標、`settings.json` schema、Pi extension 載入器、`pi-subagents` 與線上模型呼叫均未驗證，符合 `request.md:12` 的既定界線。
- 未驗證遠端推送狀態、合併回 `main` 或使用者最終驗收。

結論：目前未發現新增功能缺陷的充分證據；仍須處理 B1 的必要整合驗證紀錄缺口，才能結束本次 Final Success Audit。

審計結論：需修正