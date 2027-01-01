# 驗收規格：ai-agent-loop 總控唯讀堆積健康警示（AALBH）

- 主題：於 `scripts/loop-ctl.sh` 新增唯讀、非阻塞的 `backlog_health` 累積堆積健康警示（支援 `status --json` 與 `doctor --deep --json`），依門檻分級 `ok`／`warn`／`degraded`、嚴格區分 `null` 與 `0`、維持 `exit 0` 非阻塞且不破壞既有契約與紅線
- ID 前綴：AALBH

## 案例展開檢查清單

| 項目 | 是否適用 | 對應情境或不適用原因 |
|---|---|---|
| 正常流程 | 適用 | AALBH_S01_1、AALBH_S02_1 |
| 輸入邊界值 | 適用 | AALBH_S01_1（低／中／高三段門檻邊界）、AALBH_S01_2（預設 `doctor` 未帶 `--deep`、未配置資料源、`--no-link` 獨立模式區分 `null` 與 `0`） |
| 無效輸入 | 適用 | AALBH_S01_3（資料源不可用、未設定或夾具毀損時不誤判 `0` 且維持非阻塞 `exit 0`） |
| 權限不足 | 不適用 | `loop-ctl.sh` 為純唯讀控制面，不執行任何需要權限提升的寫入、核准或拒絕操作 |
| 外部相依失敗 | 適用 | AALBH_S01_3（`rag-harness` 或 `agent-context` 探測失敗時僅將對應欄位記為不可觀測，不阻擋其餘子系統） |
| 重複或併發操作 | 不適用 | `status` 與 `doctor` 為純唯讀單次快照計算，無共享寫入狀態 |
| 狀態轉換 | 不適用 | 唯讀門檻評估為無狀態純函式輸出，不修改待審佇列或記憶檔案狀態 |
| 真實入口路徑 | 適用 | AALBH_S01_1、AALBH_S01_2、AALBH_S01_3 以子程序呼叫真實 `scripts/loop-ctl.sh status --json` 與 `doctor [--deep] --json` |

## 人工例外申請

無。

## 索取清單

無。全部案例皆使用本機隔離假夾具（`fake`）與既有離線回歸測試套件，無須外部憑證或真實外部服務。

## AALBH_S01 loop-ctl.sh 唯讀堆積健康評估與非阻塞邊界

```gherkin
Scenario: loop-ctl.sh 依累積堆積門檻輸出唯讀健康警示並嚴守非阻塞與路徑遮罩紅線
  Given 隔離的模擬堆積夾具（低、中、高堆積；未配置資料源；毀損記憶檔；--no-link 獨立模式）
  When 執行 scripts/loop-ctl.sh status --json、doctor --json 與 doctor --deep --json
  Then status 與 doctor --deep 依門檻輸出 ok、warn 或 degraded 與結構化 warnings；預設 doctor 與 --no-link 區分 null 與 0；全程維持 exit 0、零寫回且無本機絕對路徑外洩
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| AALBH_S01_1 | 準備低／中／高三組隔離堆積夾具（`pending_count`、`oldest_age_days`、`stale_count`、`conflict_count`、`draft_candidate_count`），分別執行 `loop-ctl.sh status --json` 與 `doctor --deep --json` | 兩命令皆回傳 exit `0`；JSON 含 `backlog_health` 物件，包含 `overall_status`（低=`"ok"`、中=`"warn"`、高=`"degraded"`）、`warnings`（每筆含 `metric`/`value`/`threshold`/`level`/`action="advisory_only_review_backlog"`）、`observable_fields`、`unobservable_fields`、`blocking=false`、`recommended_exit_code=0`；stdout 與 JSON 不含 `/Users/` 或 `/home/`，夾具檔案雜湊與 mtime 零異動 | 正常 | 新增 | integration | fake（於 `./.scratch/` 隔離暫存目錄建立合成 staging 草稿與記憶夾具並呼叫真實 `scripts/loop-ctl.sh`） |
| AALBH_S01_2 | 測試：(1) 預設 `loop-ctl.sh doctor --json`（不帶 `--deep`）；(2) `loop-ctl.sh doctor --no-link --json` 與 `status --no-link --json` | (1) 維持輕量 `deep=False`，未執行 AC 深掃描的欄位列於 `unobservable_fields` 且值為 `null`（不誤報 `0`），exit `0`；(2) `--no-link` 模式下 `backlog_health.overall_status` 為 `"standalone"`、`warnings` 為 `[]`、`blocking=false`，exit `0`；既有 `loop-status/1` 與 `loop-doctor/1` 頂層鍵不破壞 | 邊界 | 新增 | integration | fake（呼叫真實 `scripts/loop-ctl.sh` 搭配隔離夾具與 `--no-link`） |
| AALBH_S01_3 | 以未配置來源、不存在 staging 目錄或毀損 JSON 記憶夾具執行 `loop-ctl.sh doctor --deep --json` 與 `status --json` | 命令維持非阻塞 exit `0`，其餘可用子系統仍正常回報；失敗或不可用指標歸入 `unobservable_fields` 不誤報 `0`；不產生任何寫回、approve、reject 或 `.private/` 洩漏 | 錯誤 | 新增 | integration | fake（於 `./.scratch/` 隔離目錄配置缺失／毀損夾具並呼叫真實 `scripts/loop-ctl.sh`） |

## AALBH_S02 既有控制面契約與紅線回歸

```gherkin
Scenario: 新增堆積健康警示不破壞既有控制面、紅線與跨倉門檻契約
  Given 已整合 backlog_health 的 scripts/loop-ctl.sh 與同步文件
  When 執行既有控制面、紅線與門檻同步測試套件
  Then 既有測試全數通過且 thresholds.json 12 項指標鍵與既定介面契約無退化
```

| 案例 ID | 描述 | 預期結果 | 類型 | 行為狀態 | 自動化手段 | 資料計畫 |
|---|---|---|---|---|---|---|
| AALBH_S02_1 | 執行既有測試套件 `tests/test_loop_ctl.sh`、`tests/test_redline_invariants.sh`、`tests/test_threshold_sync.sh`、`tests/test_docs_architecture_contract.sh` | 四套既有測試全數回傳 exit `0` | 正常 | 既有 | integration | fake（於本 repo 工作目錄執行既有自動化測試腳本） |
