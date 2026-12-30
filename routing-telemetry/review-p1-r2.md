基準 SHA：9479ac87d927e2522f734159d9b41c4a40a1cdd9
受審 SHA：a18bbbe15bab33fa0fa63ed1137b6cb22338a8f3

本輪未發現需阻塞整合的問題。上一輪 B1–B4 已有對應修正；以下結論限於 p1 範圍，不代表 M7 跨倉整合或使用者驗收完成。

以下 `records/` 代表 `/Users/eason/playground/ai-agent-loop-records/routing-telemetry/`，其餘相對路徑以受審工作目錄為準。

**1. 問題清單與修正核對**

- **B1 已處理：輸出不得覆寫遙測來源。** `scripts/loop-ctl.sh:576` 比對正規化路徑、檔案身分與別名，於 `scripts/loop-ctl.sh:646` 拒絕重疊輸出，且 `scripts/loop-ctl.sh:2802` 在探測與寫入前執行檢查。本輪直接呼叫驗證函式，絕對與相對來源路徑均以 exit 2 拒絕。六種別名及來源 SHA-256 不變的回歸斷言見 `tests/test_routing_telemetry_p1_bdd.py:682`。
- **B2 已處理：Python 3.9 JSON 遞迴例外。** `scripts/loop-ctl.sh:2392` 已捕捉 `RecursionError`。本輪以 Python 3.9.6 在記憶體替代讀取內容，3,000／8,000 bytes 兩組均得到 `unknown / invalid_json`，其餘指標全部為 null，檢查程序 exit 0。這是函式檢查，未宣稱為完整 CLI 重跑。
- **B3 已處理：逐層開啟目錄並拒絕符號連結。** `scripts/loop-ctl.sh:2153` 從根目錄逐層使用 `dir_fd` 與 `O_NOFOLLOW`；指定根目錄及未指定根目錄的流程分別見 `scripts/loop-ctl.sh:2259`、`scripts/loop-ctl.sh:2304`，最後由已開啟的目錄描述符開檔。相關符號連結案例見 `tests/test_routing_telemetry_loopctl.sh:267`。本項安全路徑以讀碼核對，未動態測試競態。
- **B4 已處理：範圍及驗收入口一致。** `records/plan.md:340` 已明列 Python BDD 測試及測試清單為允許檔案，指定 Shell 入口亦已交付，並於 `tests/test_routing_telemetry_loopctl.sh:405` 執行 BDD 套件。完整 diff 為 11 檔、+2,187／−7，與 `records/handoff-p1.md:9` 相符。
- **上一輪 S1 已處理。** `tests/test_routing_telemetry_p1_bdd.py:632` 開始直接檢查可見 `.routing-summary`，包含雙路由分布、熔斷建議數與非可用狀態的 `METRICS: N/A`。
- **[建議] 清理交接紀錄中的過時待辦措辭。** `records/handoff-p1.md:7`、`:25` 仍寫「待整合者提交」，`:76` 仍要求建立 R2 commit、重跑驗收；但 `:78` 起已補入固定版本與驗收資訊。建議將前段標為修正完成時的歷史狀態，避免接手者誤認尚未提交。此為紀錄一致性建議，不影響本輪程式判定。

**2. 本輪獨立驗證結果**

| 檢查 | 實測結果 |
|---|---|
| `git diff --check 9479ac8 a18bbbe` | exit 0 |
| `git diff --quiet a18bbbe --` | exit 0，追蹤檔與受審版本一致 |
| `git status --porcelain --untracked-files=all` | exit 0、空輸出；審查結束再次核對亦相同 |
| `git merge-base --is-ancestor 3061160 a18bbbe` | exit 0，紅燈提交可追溯 |
| 規格、四支既有回歸測試及 `config/thresholds.json` 的基準差異檢查 | `git diff --quiet … -- <上述檔案>` exit 0 |
| `/bin/bash -n` 檢查產品及新增 Shell 入口 | 兩項均 exit 0 |
| Python 3.9.6 AST 解析 HUD 與 BDD 測試 | exit 0，`AST PASS` |
| `ac_trace.py --verify-chain …/acceptance-approval-v1.md` | exit 0，v1 通過 |
| 核准紀錄追蹤與未修改檢查 | `git ls-files --error-unmatch`、`git diff --quiet HEAD -- …` 均 exit 0 |
| `PYTHONDONTWRITEBYTECODE=1 /bin/bash tests/test_threshold_sync.sh` | exit 0，`PASS=4 FAIL=0`；12/12 指標、5/5 節點一致 |
| 現有夾具的 `status --json`／`dashboard --json` | 18/18 次均 exit 0 |
| 來源重疊與深層 JSON 記憶體函式檢查 | exit 0，`READ_ONLY_FUNCTION_CHECKS PASS` |
| 與 `workflow-rt-p1` 的列舉集合比對 | exit 0，35 項風險標籤與 13 項原因代碼完全一致 |

18 次 CLI 檢查涵蓋有效、空檔、毀損、未知欄位、降級、`executed_abort=true`、缺檔、未配置及 `--no-link`。有效檔為 4 events／2 tasks；空檔為 available／0；其餘狀態與原因均符合預期，非 available 指標全為 null，五個子系統均保留。Dashboard 的記憶體 HTML 輸出未含本機家目錄路徑、`innerHTML` 或 HTTP／HTTPS URL，四態可見摘要亦通過檢查。

**3. BDD 與完成條件證據**

依 `bdd-acceptance` §9 核對：

- 四個 p1 案例均已登記，見 `docs/acceptance/routing-telemetry.tests.md:5`；測試透過真實 CLI 子程序執行，見 `tests/test_routing_telemetry_p1_bdd.py:99`。
- 紅燈失敗源於旗標與彙整欄位尚未實作，見 `records/red-p1.md:28`，與目標行為相符。
- 紅燈至受審版本的 Python 測試僅新增 268 行；本輪逐行比較得到 `removed lines: 0`，未削弱原有斷言。
- 已讀取保存的 JUnit 與資料來源紀錄：`.scratch/ac-runs/90cc5f3f/junit.xml:3` 為 4 tests、0 failures、0 errors、0 skipped；資料宣告與靜態夾具、真實 CLI 呼叫相符。
- `records/acceptance-run-p1.md:9` 記錄本受審版本的四個 p1 案例通過；報告明確標為部分驗收，並未冒充完整六案例驗收。M7 範圍仍保留於 `records/plan.md:272`。

上述保存結果為本輪核讀的既有證據，與本輪獨立重跑結果分開計算。

**4. 未驗證項目與原因**

因嚴格唯讀，本輪未執行：

- `bash tests/test_routing_telemetry_loopctl.sh`：會建立及清除目錄、檔案與連結，見該檔 `:23`、`:173`、`:178`。
- BDD unittest／JUnit runner／`ac_trace.py --run`：會建立測試目錄、HTML 與報告，見 `tests/test_routing_telemetry_p1_bdd.py:64`、`:188`。
- `tests/test_loop_ctl.sh`、`tests/test_dashboard_hud_asset.sh`、`tests/test_redline_invariants.sh` 的完整重跑：包含暫存產物建立或清除；例如 `tests/test_dashboard_hud_asset.sh:24`、`tests/test_redline_invariants.sh:131`。
- 實際 `dashboard --out` 寫入、動態符號連結／硬連結及競態測試。本輪僅核讀其測試與程式防護。
- M7 真實日常入口跨倉整合、瀏覽器 DOM／視覺操作及完整六案例驗收；不屬本輪已完成的驗證。

**5. 試跑觀察**

初期 `/usr/bin/git`、`/usr/bin/python3` 啟動時嘗試建立系統 `xcrun` 快取，遭唯讀環境拒絕，但相關檢查仍 exit 0 並產生結果。後續直接使用 CommandLineTools 的執行檔完成核對，未要求放寬權限。全程未修改檔案或執行 Git 寫入操作。

審查結論：通過