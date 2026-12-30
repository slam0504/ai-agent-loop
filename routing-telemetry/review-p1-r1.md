# routing-telemetry-p1 第 1 輪審查紀錄

基準 SHA：9479ac87d927e2522f734159d9b41c4a40a1cdd9
受審 SHA：c7954641c2fc06157d67e927a23fbd6e162d71cf

**本輪發現 4 項阻塞、2 項建議。** 四態彙整與 HUD 基本呈現符合預期，但仍有遙測來源遭覆寫、Python 3.9 異常中斷、路徑隔離及修改範圍問題。

審查依據為 `git-branch-workflow-draft.md:131–165` 與 `bdd-acceptance` 第 9 節。本輪為首次完整審查。

以下紀錄路徑以 `records/` 代指 `../ai-agent-loop-records/routing-telemetry/`。

## 一、問題清單

### [阻塞] B1．dashboard 輸出可覆寫遙測來源

**判定為第一層硬阻塞，涉及資料損毀及唯讀契約。**

- `docs/acceptance/routing-telemetry.md:15` 明定不得寫入遙測來源。
- `scripts/loop-ctl.sh:526–566` 驗證輸出路徑時，未排除遙測來源。
- `scripts/loop-ctl.sh:2687、2755–2756、2532–2533` 先讀取遙測，再透過 `os.replace()` 將 HTML 寫入指定位置。

以現有 `valid_multi.jsonl` 同時設定為遙測來源與 dashboard 輸出，於記憶體攔截 `_atomic_write_html`，未實際寫入。

Python 3.9.6 與 3.15.2 均得到：

```text
writer receives source: True html bytes: 70445
write intercepted
```

已確認正式流程會將來源檔交給覆寫函式。

**修正要求**：寫入前拒絕輸出與遙測來源指向同一檔案的情況，涵蓋相對路徑、絕對路徑及路徑別名，並新增來源內容保持不變的回歸測試。

### [阻塞] B2．Python 3.9 深層 JSON 導致整體探測中斷

**判定為第一層硬阻塞，違反異常輸入不得阻擋其他子系統的規格。**

- `records/plan.md:133` 要求支援 Python 3.9+。
- `docs/acceptance/routing-telemetry.md:41` 要求異常輸入回傳 `unknown`、數值為 `null`、命令維持 exit 0。
- `scripts/loop-ctl.sh:2185–2194` 未捕捉 `json.loads()` 產生的 `RecursionError`。
- `scripts/loop-ctl.sh:1826–1828` 的深度檢查在 JSON 解析完成後才執行。

本輪以記憶體替代 `os.read()` 回傳值，直接執行受審版本的 `_probe_routing_telemetry()`，結果如下。

| Python | 3,000 bytes 巢狀陣列 | 8,000 bytes 巢狀陣列 |
|---|---|---|
| 3.9.6 | `RecursionError` | `RecursionError` |
| 3.15.2 | `invalid_json` | `invalid_json` |

兩個輸入均未超過 8 KiB。此結果也說明為何 Python 3.15.2 的既有綠燈報告未發現問題。

**修正要求**：將 JSON 解碼階段的 `RecursionError` 納入安全降級處理，並在最低支援版本驗證兩個入口均維持 exit 0。

### [阻塞] B3．授權根目錄的祖先路徑與未指定根目錄的開檔流程未完整隔離符號連結

**判定為第一層硬阻塞，涉及路徑安全契約。**

- `records/plan.md:252–256` 要求 `O_NOFOLLOW` 與越界拒絕。
- `docs/acceptance/routing-telemetry.md:41` 將 symlink 列為應回傳 `unknown` 的輸入。
- `scripts/loop-ctl.sh:2020–2036` 直接以完整路徑開啟授權根目錄，再執行 `resolve()`，未逐層限制根目錄本身的祖先元件。
- `scripts/loop-ctl.sh:2045–2065` 才開始使用目錄描述符逐層開啟，保護範圍限於授權根目錄以下。
- `scripts/loop-ctl.sh:2085–2097` 未指定根目錄時，先以 `realpath()` 檢查父目錄，再重新以完整路徑開檔，檢查與使用之間存在時間差。

交接紀錄 `records/handoff-p1.md:13` 所述逐層防護，無法涵蓋上述全部路徑。

**修正要求**：統一根目錄及父目錄的安全開啟方式，讓檢查與實際讀取綁定同一組目錄描述符，並補齊根目錄祖先含符號連結及未指定根目錄的回歸案例。

本項依程式碼判定，未動態建立符號連結或執行競態測試。

### [阻塞] B4．測試檔案超出規劃書允許範圍，指定驗收入口缺失

**判定為第一層硬阻塞，涉及階段範圍與完成條件。**

`records/plan.md:154、261、265、269` 指定新增及執行：

```text
tests/test_routing_telemetry_loopctl.sh
```

實際新增：

```text
tests/test_routing_telemetry_p1_bdd.py
```

實測 `test -f tests/test_routing_telemetry_loopctl.sh` exit 1。

`git diff --numstat 9479ac8 c795464` 顯示新增 520 行 Python 測試，另新增測試清單及六份夾具。測試清單本身屬 M1 允許範圍，夾具亦屬 M6 允許範圍。

已查核 `records/acceptance-approval-v1.md:3–9`，核准內容為六個行為案例，未見測試檔案範圍變更的明確紀錄。

Python 測試確實執行真實入口，沒有因使用 Python 而判定為假測試。阻塞原因是已核定的檔案範圍及驗收指令與交付結果不一致。

**修正要求**：由整合者補齊正式範圍變更依據並同步驗收指令，或依原規劃交付指定入口。

### [建議] S1．HUD 測試應直接驗證可見的分流及熔斷指標

- `docs/acceptance/routing-telemetry.md:54` 要求 HTML 呈現實測分流與熔斷指標。
- `tests/test_routing_telemetry_p1_bdd.py:437–475` 對可見 HTML 主要檢查標籤、狀態及部分零值字串。`available` 的事件及任務計數則驗證 JSON。
- `scripts/loop_dashboard_hud.py:604–614` 已產生雙路由分布及熔斷建議數，本輪實測也有正確呈現。

建議針對 `.routing-summary` 的可見內容直接比對兩組分布、熔斷建議數及非可用狀態的 `METRICS: N/A`，避免日後移除指標仍通過測試。

### [建議] S2．交接紀錄應區分實作提交與完整送審範圍

`records/handoff-p1.md:4–7` 宣稱僅修改兩支腳本，且 `tests/**`、`docs/**` 未變更。

實測結果：

- `git diff --stat 9479ac8 c795464` exit 0，10 個檔案、1,299 行新增、5 行刪除。
- `git diff --name-only 3061160 c795464` exit 0，僅兩支產品腳本。
- `git diff --numstat 9479ac8 c795464` exit 0，產品腳本實際分別為 `+558/-4`、`+205/-1`。

交接內容符合紅燈提交之後的修改範圍，但未完整反映本次送審差異。建議分列兩段範圍，並修正新增行數。

## 二、驗證結果

### 本輪獨立實測

| 檢查項目 | 結果 |
|---|---|
| `git rev-parse HEAD origin/feat/routing-telemetry origin/feat/routing-telemetry-p1-loopctl-hud` | exit 0，均符合指定版本 |
| `git diff --check 9479ac8 c795464` | exit 0 |
| `git diff --quiet c795464 --` | exit 0，追蹤檔與受審版本一致 |
| `git merge-base --is-ancestor 3061160 c795464` | exit 0 |
| `/bin/bash -n scripts/loop-ctl.sh` | exit 0 |
| `python3 -B` AST 解析 HUD 與新增測試 | exit 0 |
| `ac_trace.py --verify-chain` 核對 v1 | exit 0，通過 |
| `/bin/bash tests/test_threshold_sync.sh` | exit 0，PASS=4、FAIL=0，12/12 指標與 5/5 節點一致 |
| `status --json`、`dashboard --json` 唯讀入口測試 | 18 次子程序均 exit 0 |
| 遙測來源與輸出重疊檢查 | 重現 B1，寫入前攔截 |
| Python 3.9.6／3.15.2 深層 JSON 檢查 | 重現 B2 |
| 規劃指定的 Shell 測試入口 | exit 1，檔案不存在 |

### 四態與 HUD 實測

兩個入口均以現有 JSONL 夾具執行，dashboard 採不指定 `--out` 的記憶體輸出。

| 輸入 | 實測狀態 | event_count | reason |
|---|---|---:|---|
| valid_multi | available | 4 | null |
| empty | available | 0 | null |
| corrupt | unknown | null | invalid_json |
| abort_true | unknown | null | executed_abort_violation |
| downgrade | unknown | null | illegal_downgrade |
| forbidden_key | unknown | null | forbidden_or_unknown_key |
| 缺檔 | unavailable | null | file_not_found |
| 未配置 | unavailable | null | routing_telemetry_unconfigured |
| `--no-link` | standalone | null | no_link_mode |

以上 18 次結果均保留五個子系統，非 `available` 狀態的其餘指標均為 `null`。輸出未出現 `/Users/`、`/home/`、`innerHTML`、HTTP 或 HTTPS URL。

有效夾具的 HUD 實際輸出包含：

```text
events=4, tasks=2
triage=2 breaker=1 outcome=1
l0(fast=1 standard=1 mcts=0)
adopted(fast=1 standard=0 mcts=1)
breaker_recommend=1
downgrade_violations=0
executed_abort_all_false=true
```

非可用狀態均顯示 `METRICS: N/A`。對應實作為 `scripts/loop_dashboard_hud.py:584–621、1329–1340`。

### BDD 證據查核

| 項目 | 查核結果與依據 |
|---|---|
| 規格與核准版本 | `git rev-parse HEAD:docs/acceptance/routing-telemetry.md` 輸出 `478554ebfe44220702d7ad1a399b10effc87c129`，符合 `records/acceptance-approval-v1.md:5–6` |
| 核准歷史鏈 | 紀錄目錄僅有 v1。`git ls-files --error-unmatch`、`git diff --quiet HEAD`、`--verify-chain` 均 exit 0，該檔歷史僅 `c2ee279` |
| 紅燈失敗原因 | `records/red-p1.md:28–30` 顯示兩項未知旗標、一項缺少 `routing_telemetry`，符合功能尚未實作 |
| 測試對應 | `docs/acceptance/routing-telemetry.tests.md:5–8` 登記四項 p1 案例，對應測試函式第 126、249、356、477 行 |
| 資料來源 | `.scratch/ac-runs/ead1e822/data-sources.jsonl:1–4` 均宣告 `fake`，與靜態夾具、隔離測試及既有套件一致 |
| 真實入口 | `tests/test_routing_telemetry_p1_bdd.py:98–110、490–519` 使用子程序執行實際腳本 |
| 紅燈後測試完整性 | `git diff --name-only 3061160 c795464` 僅列兩支產品腳本，未修改測試 |
| 既有案例 | `docs/acceptance/routing-telemetry.md:55` 的 S02_2 呼叫四套既有測試，完整差異未修改這四套測試 |
| 階段驗收報告 | `records/acceptance-run-p1.md:7–16、40–57` 與 `.scratch/ac-runs/ead1e822/junit.xml:3–7` 一致，4 項通過、0 失敗、0 錯誤、0 跳過 |

核准紀錄未列人工例外。S03 兩項案例屬後續 M7，未將其缺席判為本階段失敗。

既有驗收報告屬指定案例的部分驗收，不能取代草案 4.6／4.7 的完整驗收。

## 三、未驗證項目與原因

嚴格唯讀限制下，以下指令未重新執行。

| 指令或項目 | 原因 |
|---|---|
| `junit_runner.py --out ... --pattern test_routing_telemetry_p1_bdd.py tests` | 產生 JUnit 報告及暫存目錄，測試亦會建立、刪除檔案。見新增測試第 60–69、287–299 行 |
| `ac_trace.py --run`、`--red` | 會建立驗收執行目錄及證據檔，本輪僅讀取既有報告與執行 `--verify-chain` |
| `bash tests/test_loop_ctl.sh` | 含 dashboard 落檔及隔離測試 |
| `bash tests/test_dashboard_hud_asset.sh` | `tests/test_dashboard_hud_asset.sh:955–965` 建立測試目錄 |
| `bash tests/test_redline_invariants.sh` | `tests/test_redline_invariants.sh:130–137` 在本倉及 workflow 倉建立暫存目錄 |
| `dashboard --out ...` 實際寫入 | 禁止修改檔案，改以無 `--out` 輸出及記憶體攔截驗證 |
| 動態 symlink、競態與實體超限檔案測試 | 必須建立或替換測試檔案。本輪僅查核程式碼、現有證據及記憶體輸入 |
| M7 跨倉端到端與完整整合驗收 | 後續階段範圍，且會產生執行檔案 |
| 遠端即時分支狀態 | 未執行會更新參照的 `git fetch`，本輪核對本機既有遠端追蹤參照 |

## 四、試跑觀察

1. 系統預設 Git 啟動時，macOS 的 `xcrun` 嘗試建立快取，遭唯讀環境拒絕。後續直接使用 `/Library/Developer/CommandLineTools/usr/bin/git`，完成唯讀核對。
2. 紅燈報告使用 Python 3.9.6，部分驗收報告使用 Python 3.15.2，見 `records/red-p1.md:17` 與 `records/acceptance-run-p1.md:18`。本輪實測確認兩版本對深層 JSON 的處理不同，建議後續納入最低支援版本回歸。
3. 本輪未執行任何 Git 寫入、檔案修改或實際覆寫測試。修正後應依草案第 4.4 節第 5 點，以新的受審版本重新送審。

審查結論：需修正