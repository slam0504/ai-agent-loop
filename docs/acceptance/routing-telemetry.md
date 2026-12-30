# 驗收規格：ai-agent-loop 總控唯讀彙整路由與熔斷遙測（AALRT）

- 主題：於 `scripts/loop-ctl.sh` 與 `scripts/loop_dashboard_hud.py` 新增唯讀 `routing_telemetry` 四態彙整與離線 HUD 呈現，嚴格區分 `null` 與 `0`、保留 `--no-link` 獨立模式並驗證與 `workflow` 之跨倉契約一致
- ID 前綴：AALRT

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | AALRT_S01_1、AALRT_S02_1、AALRT_S03_1 |
| 輸入邊界值 | 適用 | AALRT_S01_1（合法 0 行空檔回 `available`＋`0`）、AALRT_S01_2（未配置／缺檔回 `unavailable`＋`null`、`--no-link` 回 `standalone`＋`null`、1 MiB 讀取上限） |
| 無效輸入 | 適用 | AALRT_S01_2（毀損 JSONL、含降級紀錄、`executed_abort=true`、非白名單鍵、symlink 與越界路徑皆回 `unknown`＋`null` 且不阻擋其他子系統） |
| 權限不足 | 適用 | AALRT_S01_2（`O_NOFOLLOW` 與授權根目錄檢查阻擋符號連結與越界讀取） |
| 外部相依失敗 | 適用 | AALRT_S01_2（遙測來源異常時僅降級 `routing_telemetry` 為 `unknown`，維持非阻擋 exit 0 且不影響其餘子系統） |
| 重複或併發操作 | 不適用 | `loop-ctl.sh` 與 HUD 渲染為純唯讀單次快照讀取，不寫入遙測來源 |
| 狀態轉換 | 不適用 | 唯讀探測與摘要彙整無狀態機寫入轉換 |
| 真實入口路徑 | 適用 | AALRT_S01_1、AALRT_S02_1、AALRT_S03_1 以子程序呼叫真實 `scripts/loop-ctl.sh status --json` 與 `dashboard --out ... --json` |

## 人工例外申請

無。

## 索取清單

| 要什麼 | 格式 | 為什麼無法模擬 | 用在哪些案例 | 提供方式（環境變數名稱或機密設定位置） |
|---|---|---|---|---|
| 同機 `workflow` 倉庫（含本次 `routing-telemetry` 入口） | 本地 Git 儲存庫 | 跨倉契約一致測試須由真實 `workflow` 日常入口產生 JSONL 再交由 `loop-ctl.sh` 彙整比對 | AALRT_S03_1 | `--workflow-root` 參數或 `LOOP_CTL_WORKFLOW_ROOT` 環境變數 |

## AALRT_S01 loop-ctl.sh 唯讀遙測彙整與四態語意

```gherkin
Scenario: loop-ctl.sh 唯讀解析 routing-telemetry.jsonl 並維持四態與 null 語意
  Given 隔離遙測測試夾具（有效、0 行空檔、缺檔、毀損、超限、symlink 逃逸、含降級與 executed_abort=true）
  When 執行 loop-ctl.sh status --json 與 dashboard --out <path> --json（搭配旗標、環境變數或 --no-link）
  Then 有效檔回 available 與精確計數；未配置或無檔回 unavailable 與 null；違規或越界回 unknown 與 null 且不阻擋其他子系統；--no-link 回 standalone；全程不洩漏本機路徑
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| AALRT_S01_1 | 以 `--routing-telemetry`／`--routing-telemetry-root` 與環境變數 `LOOP_CTL_ROUTING_TELEMETRY`／`LOOP_CTL_ROUTING_TELEMETRY_ROOT` 讀取有效多事件夾具與合法 0 行空檔，執行 `status --json` 與 `dashboard --out ... --json` | `routing_telemetry.state` 為 `"available"`，精確輸出 `event_count`、`task_count`、`l0_route_distribution`、`adopted_route_distribution`、`breaker_recommend_count`、`downgrade_violations=0`、`executed_abort_all_false=true`；0 行空檔各計數為 `0`；stdout 與 JSON 皆不含 `/Users/` 或 `/home/` | 正常 | 新增 | integration | fake（於 `./.scratch/` 隔離目錄建置靜態 JSONL 夾具並以子程序呼叫真實 `loop-ctl.sh`） |
| AALRT_S01_2 | 測試：(1) 未配置或檔案不存在；(2) 毀損 JSONL、超過 1 MiB、含非白名單鍵、含降級紀錄、`executed_abort=true`、symlink 或越界路徑；(3) `--no-link` 獨立模式 | (1) `state="unavailable"` 且全部數值欄為 `null`；(2) `state="unknown"`（附清理後 `reason`）且全部數值欄為 `null`，命令維持 exit 0 且其餘子系統不受阻擋；(3) `state="standalone"` 且全部數值欄為 `null` | 邊界 | 新增 | integration | fake（於 `./.scratch/` 隔離目錄建置異常與越界夾具並以子程序呼叫真實 `loop-ctl.sh`） |

## AALRT_S02 離線 HUD 呈現與既有契約相容

```gherkin
Scenario: 離線儀表板 HUD 以加性方式呈現路由遙測且不破壞既有 schema 與安全規則
  Given 有效、unavailable、unknown 與 standalone 四種遙測狀態
  When 執行 loop-ctl.sh dashboard --out <path> --json 並以 DOM shim 與契約測試驗證輸出
  Then HTML 呈現正確狀態（未配置不顯 0），維持無 innerHTML、無外部 URL、無本機路徑洩漏，且既有 loop-ctl／HUD／紅線測試全數通過
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| AALRT_S02_1 | 以四態夾具執行 `loop-ctl.sh dashboard --out <path> --json`，驗證輸出 JSON（`loop-dashboard/1`）與離線 HTML 檔案內容 | `available` 狀態於 HTML 呈現實測分流／熔斷指標；`unavailable`/`unknown`/`standalone` 不誤顯 `0`；HTML 無 `innerHTML`、無外部 HTTP／HTTPS URL、無 `/Users/` 或 `/home/`；既有 `loop-status/1` 與 `loop-dashboard/1` 頂層鍵不變 | 入口 | 新增 | integration | fake（於 `./.scratch/` 隔離目錄產生離線 HTML 並以腳本與 DOM shim 驗證） |
| AALRT_S02_2 | 執行既有總控、HUD、紅線與門檻同步測試套件（`test_loop_ctl.sh`、`test_dashboard_hud_asset.sh`、`test_redline_invariants.sh`、`test_threshold_sync.sh`） | 四套既有測試全數回傳 exit 0，`thresholds.json` 12 項指標鍵無異動 | 正常 | 既有 | integration | fake（於本 repo 工作目錄執行既有自動化測試腳本） |

## AALRT_S03 跨倉契約一致與操作文件同步

```gherkin
Scenario: 跨倉驗證 workflow 日常入口產物與 loop-ctl 唯讀彙整同快照完全一致且文件契約通過
  Given 具備本次路由遙測入口之 workflow 倉庫與隔離 run-dir
  When 從 workflow 真實日常入口寫入 triage／breaker／outcome，再由 workflow summarize、review-pack 與 loop-ctl 各自讀取同一快照
  Then 四處統計數值與違規判定口徑完全一致，操作文件同步更新且文件與整合回歸測試通過
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| AALRT_S03_1 | 透過顯式 `--workflow-root` 呼叫 `workflow` 的 `init-run.sh` → `pre-audit.sh`（帶 `--breaker-input` 與 `--record-outcome`）產生 `routing-telemetry.jsonl` 與 `review-pack.md`，再以 `workflow summarize --json` 與 `loop-ctl.sh status --json`／`dashboard --out ... --json` 讀取同一快照，並對照毀損／降級／`executed_abort=true` 夾具 | JSONL、審查包 `### 路由遙測`、`workflow summarize`、`loop-ctl status` 與 `dashboard` 之 `event_count`、`task_count`、雙路由分佈、`breaker_recommend_count`、`downgrade_violations`、`executed_abort_all_false` 逐欄一致；兩倉對違規夾具均一致拒絕／標為 `unknown` | 入口 | 新增 | integration | sandbox（串接本機同層唯讀 `workflow` 倉庫之真實腳本，於 `./.scratch/` 隔離目錄執行跨倉對照） |
| AALRT_S03_2 | 檢核 `docs/daily-loop.md` 與 `README.md` 同步載明路由遙測旗標、環境變數與四態語意，並執行 `tests/test_docs_architecture_contract.sh` 與 `tests/test_wave1_integration.sh` | 兩份文件包含正確契約說明，且兩套既有契約與整合測試全數回傳 exit 0 | 正常 | 既有 | integration | fake（於本 repo 工作目錄執行既有文件契約與 Wave 1 整合測試） |
