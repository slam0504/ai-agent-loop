## 1. 審查範圍與依據

本輪發現 **1 項規劃阻塞**：無 MCP 插件時的自動降級條件未完整覆蓋需求。

已全文讀取 `request.md`（38 行）、`milestones.md`（297 行）、`audit-checklist.md`（48 行）、`review-pack.md`（16 行），並讀完 `context-map.md`（38 行）；另交叉查閱現有 adapter、dispatch、設定解析、安裝器及測試註冊機制。

採用 `teamwork-workflow` 與 `git-branch-workflow` 的唯讀審查規則。以下只判斷規劃覆蓋與架構可行性，不以尚未實作或測試尚未執行判定阻塞。全程未修改檔案、未執行 git 寫入。

以下相對路徑皆以 `/Users/eason/playground/` 為根目錄。

## 2. 驗收標準逐項核對

| 項目 | 規劃核對結果與證據 |
|---|---|
| AC-1：workflow 適配 | M1、M2、M3 分別涵蓋 adapter／模型設定、唯讀調度、安裝卸載，M8 註冊測試並跑全套。**無 MCP 降級條件有缺口**，見問題 B1。依據：`ai-agent-loop-records/pi-agent-support/request.md:23`；`milestones.md:78`、`:103`、`:136`、`:241`。 |
| AC-2：agent-context 適配 | M4 涵蓋 adapter、MCP 註冊及註冊表測試；M5 涵蓋 hooks 安裝卸載、status、snapshot、rollback、同名檔案保護及 Claude 回歸。規劃覆蓋成立，非功能驗收通過。依據：`ai-agent-loop-records/pi-agent-support/milestones.md:161`、`:181`、`:188`、`:190`。 |
| AC-3：rag-harness 適配 | M6 涵蓋 skills 連結、不同 DB 碰撞拒絕、只卸載本倉連結、MCP 設定偵測及全套驗證。依據：`ai-agent-loop-records/pi-agent-support/milestones.md:202` 至 `:219`。 |
| AC-4：文件與契約 | M7 明列四份文件及兩份契約測試，保留控制面回歸，並等待功能契約定案。依據：`ai-agent-loop-records/pi-agent-support/milestones.md:221` 至 `:239`。 |
| 共用介面與檔案邊界 | skills／MCP／extension 路徑已集中定義；各里程碑允許修改的檔案清單未見重疊，M2、M3 可按既定檔案範圍平行。依據：`ai-agent-loop-records/pi-agent-support/milestones.md:32`、`:90`、`:121`、`:147`、`:171`、`:191`、`:210`、`:231`、`:249`。 |
| 高風險獨立切片 | M2 專責唯讀白名單與調度；M5 專責使用者 extension 的生命週期與復原，符合獨立切片要求。依據：`ai-agent-loop-records/pi-agent-support/milestones.md:21`、`:103`、`:181`。 |
| 相容性與既有行為 | 已規劃 Bash 3.2、ShellCheck、quiet scan、中立性檢查與既有 agent 回歸。真實 Pi／線上 API 明列非目標，未據此阻塞。依據：`ai-agent-loop-records/pi-agent-support/request.md:12`、`:17`；`milestones.md:69`、`:245`。 |

本輪重跑的文件結構檢查：

- 實測：`/bin/bash /Users/eason/playground/workflow/teamwork-workflow/skill/scripts/check-artifacts.sh request /Users/eason/playground/ai-agent-loop-records/pi-agent-support/request.md` exit 0。
- 實測：`/bin/bash /Users/eason/playground/workflow/teamwork-workflow/skill/scripts/check-artifacts.sh milestones /Users/eason/playground/ai-agent-loop-records/pi-agent-support/milestones.md` exit 0。
- 實測：`/bin/bash /Users/eason/playground/workflow/teamwork-workflow/skill/scripts/check-artifacts.sh review-pack /Users/eason/playground/ai-agent-loop-records/pi-agent-support/review-pack.md` exit 0。

上述只證明文件格式有效，不代表架構或功能正確。

## 3. 問題清單

### [阻塞] B1：設定檔存在但 MCP 插件未安裝／已停用的情況，未納入自動降級契約

**證據：**

- `/Users/eason/playground/ai-agent-loop-records/pi-agent-support/request.md:38` 明確要求「未裝 MCP 插件或停用 MCP」時自動降級。
- `/Users/eason/playground/ai-agent-loop-records/pi-agent-support/milestones.md:59` 卻只定義「未註冊 `mcp.json`」或 `WORKFLOW_RAG_MODE=cli`。
- 同文件 `:143`、`:168` 又會建立 MCP 設定，因此「設定存在、插件不可用」是規劃本身會遇到的有效狀態。
- M2 測試在同文件 `:118` 僅列「降級路徑可重現」，未要求覆蓋此狀態。

**對抗查證：**已核對共用契約、M2 子任務與風險表；未找到其他插件可用性判定，或「無法確認時一律走 CLI」的補充契約。手動指定 CLI 模式不能替代需求中的自動降級。

**雙層判定：**屬第一層「需求／AC 規劃覆蓋不足」，不是指控未完成實作。此問題也具備重大三條件：屬主要檢索路徑；照現有條件無法涵蓋已要求的狀態；現列測試可只驗證缺設定檔而漏掉此情境。

**必要修正：**補明 MCP 可用性的判定依據、未知狀態的處置，並加入「設定存在但插件未裝／停用」的離線案例，驗證確實選擇 CLI 檢索。

### [建議] S1：補齊模型設定的讀取與優先序契約

目前明列 `roles.conf` tier 鍵讀寫、環境變數 family 選擇及安裝旗標，但未完整定義 family 的持久化鍵，以及 dispatch 如何取得已儲存的模型設定。建議補一份優先序與「安裝後重新啟動 dispatch」的 argv 驗收案例。

依據：`ai-agent-loop-records/pi-agent-support/milestones.md:45`、`:85`、`:142`。未證明照做必錯，故不列阻塞。

### [領域提醒] D1：CLI 降級須明訂誰執行檢索

Pi 唯讀工具集合不含 shell 執行能力；現有 dispatch 則主要注入可用 CLI 指引。請明訂是否由 dispatch 先執行唯讀檢索，以及結果、引用與錯誤如何交付，避免測試只確認提示文字存在。

依據：`ai-agent-loop-records/pi-agent-support/milestones.md:44`、`:110`；`workflow/lib/wf-dispatch.sh:1158` 至 `:1166`。現有規劃仍可能由 Builder 正確補足，未認定必壞。

### [領域提醒] D2：Extension 的執行驗證與唯讀角色邊界

M5 的測試清單集中於檔案安裝生命週期，尚未明列事件觸發後是否真的啟動 reconcile。另須確認唯讀 Planner／Auditor 執行期間如何處理背景同步，維持既有禁止寫回的邊界。可用離線事件 fixture 與假 reconcile 程序驗證，不需要安裝真實 Pi。

依據：`ai-agent-loop-records/pi-agent-support/milestones.md:67`、`:186`、`:190`；`ai-agent-loop/docs/architecture.md:105`。

## 4. 未驗證項目與原因

- **功能測試、lint、四倉完整回歸：未執行。**本輪是 Plan Audit，且測試可能建立暫存檔或安裝產物；未將其列為失敗或通過。
- **真實 Pi、pi-subagents、MCP 插件與 Extension 相容性：未驗證。**遵守 `request.md:12` 的非目標；mock 結果不能證明真實相容性。
- **工作樹狀態：未完整確認。**唯讀 `git status --porcelain` 過程出現 `/tmp/xcrun_db-*` 快取建立遭沙盒拒絕的錯誤，因此不宣稱四倉乾淨；未提升權限重跑。
- **本機記憶索引：未取得內容。**`search_context` 回傳「interactive approval is unavailable in exec mode」；未引用其內容或據此判定符合規範。
- **RAG：已完成有限查證。**查得 approved 裁示 AAL-004，`rag_verify` 回傳 `ok: true`、`has_violation: false`，未見來源雜湊不符；不代表已查遍所有裁示。
- **既有測試註冊方式已查明。**`workflow/tests/run-all.sh:73` 至 `:95` 為明列測試清單；規劃 `milestones.md:12` 的此項未知可更新。註冊表測試路徑也已確認存在，見 `project/agent-context-mcp-server/tests/test_installer_registry.py:71`。

審計結論：需修正