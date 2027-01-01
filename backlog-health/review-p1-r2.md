# backlog-health-p1 第 2 輪審查紀錄

基準 SHA：8627e1f7c021582572e8caa5d65e337b3a1506da
受審 SHA：42c53d5ec3dc4d6d35385157d2d6bea9938c8d9d

**本輪需修正。** 前輪兩項阻塞及兩項建議均已處理。本輪另發現 2 項阻塞與 1 項建議，兩項阻塞均涉及核准規格的非阻塞或不可觀測契約。

## 一、問題清單

### [阻塞] B1　探測程序輸出無效 UTF-8 時，健康檢查可能中斷

**判定依據**

`docs/acceptance/backlog-health.md:14,33,40` 要求外部探測失敗時保留其他可用指標，維持非阻塞 exit `0`。

**程式證據**

- `scripts/loop-ctl.sh:908-923` 的 `_run_ro_cmd()` 使用 `text=True` 解碼子程序輸出，只捕捉 `TimeoutExpired` 與 `OSError`。
- `scripts/loop-ctl.sh:1253-1266` 新增的佇列天數探測直接呼叫該函式，後續的 JSON 解析例外處理無法捕捉先前發生的解碼錯誤。
- `scripts/loop-ctl.sh:3104-3107,3156-3164` 的兩個入口均會在其他子系統完成探測前執行天數探測。

**對抗查證**

以 `python3 -B -c` 在記憶體載入受審版本的實際函式，保留原始 `_run_ro_cmd()`，將佇列命令替換為輸出單一 `0xff` 位元組並回傳非零結束碼的真實 Python 子程序。

實測 exit `1`，取得以下例外。

```text
UnicodeDecodeError: 'utf-8' codec can't decode byte 0xff
in position 0: invalid start byte
invalid_output=1
```

本次重現的是探測函式的例外傳遞，未建立外部夾具重跑完整 CLI。原始程式的 `main()` 入口也未攔截此例外，見 `scripts/loop-ctl.sh:3305-3306`。

**修正要求**

將子程序輸出解碼失敗納入探測失敗處理，確保無法取得可信資料時回報不可觀測，保留其他指標及 exit `0`。新增 stdout 或 stderr 含無效編碼的回歸測試。

### [阻塞] B2　備援掃描仍可能忽略佇列中的符號連結草稿，低估最舊天數

**判定依據**

`docs/acceptance/backlog-health.md:38,40` 要求健康警示依實際堆積指標判定，無法可靠觀測的指標不得誤報 `0`。

**程式證據**

本輪交叉比對實際 `rag-harness` 佇列實作。

- `../rag-harness/setup/rag-lib/queue.py:1007-1013` 將一般檔案及符號連結納入候選草稿。
- `../rag-harness/setup/rag-lib/queue.py:1056-1061` 使用 `lstat()` 取得草稿年齡。
- `../rag-harness/setup/rag-lib/queue.py:1070-1098` 即使草稿因邊界限制無法讀取內容，仍會加入佇列。
- `../rag-harness/setup/rag-lib/queue.py:385-401` 使用所有佇列項目計算數量及最舊天數。
- `scripts/loop-ctl.sh:1196-1204` 備援掃描只接受一般檔案，直接略過其他類型。
- `scripts/loop-ctl.sh:1253-1266` 佇列天數探測失敗時會進入這段備援掃描。

**對抗查證**

使用受審版本的 `_probe_oldest_age_days()`、`_extract_backlog_metrics()` 及 `evaluate_backlog_health()`，在記憶體模擬待審數量為 2，包含一筆當天草稿及一筆 20 天前的草稿。

`python3 -B -c` 實測 exit `0`，結果如下。

| 第二筆草稿類型 | 最舊天數 | 整體狀態 |
|---|---:|---|
| 一般檔案 | 20 | degraded |
| 符號連結 | 0 | ok |

兩種情境均將 `oldest_age_days` 列為可觀測。

此結果證明備援掃描與實際佇列的候選項目定義不一致。前輪修正已涵蓋 `walk` 與 `lstat` 拋出例外的情境，但尚未涵蓋成功取得檔案資訊後略過候選項目的情境。

**修正要求**

備援掃描應與佇列的候選項目定義一致，或在無法可靠計算完整佇列年齡時回傳 `None`。應維持符號連結的隔離限制，不得為取得年齡而讀取連結目標內容。

新增一般草稿與符號連結草稿混合的回歸測試。

### [建議] S1　修正 commit 缺少審查輪次及階段識別

`../workflow/git-branch-workflow/git-branch-workflow-draft.md:158,477-491` 規定小修正的 subject 標明對應審查輪次，一般階段 commit 使用 `Refs` 與 `Phase` trailer。

實測以下命令 exit `0`。

```bash
git log -3 --format='%h %s | %(trailers:key=Phase,key=Refs,separator=%x2C)'
```

```text
42c53d5 fix(backlog-health): fail closed on partial scan, isolate fixtures, cover boundaries |
2ea7167 feat(loop-ctl): add --deep doctor probe and read-only backlog_health warnings | Phase: backlog-health-p1
0db935f test(backlog-health): add red BDD tests and manifest for AALBH | Phase: backlog-health-p1
```

最新修正 commit 未標明 `r1`，也缺少 `Phase`。三筆 commit 均未列 `Refs`。

交接紀錄仍可追溯修正內容及階段，因此本項歸為流程建議。後續修正 commit 應依草案補齊，避免為此改寫既有歷史。

## 二、前輪問題複核

| 前輪項目 | 複核結果 | 證據 |
|---|---|---|
| B1 部分掃描失敗 | 原始問題已修正 | `scripts/loop-ctl.sh:1196-1208`；記憶體模擬 `walk`、`lstat` 失敗均回傳 `None` |
| B2 暫存夾具位置 | 已修正 | `tests/test_backlog_health_bdd.py:59-82,446` 明確指定工作目錄內 `.scratch` 並註冊清理 |
| S1 門檻與混合等級 | 已補強 | `tests/test_backlog_health_bdd.py:409-456,523-573`；獨立執行 25 組邊界檢查全數通過 |
| S2 dashboard 額外探測 | 已修正 | `scripts/loop-ctl.sh:3156-3162,3178-3183`；`tests/test_backlog_health_bdd.py:797-844` 新增呼叫紀錄檢查 |

前輪 B1 的獨立重現結果如下，`python3 -B -c` exit `0`。

```text
walk None ok ['pending_count']
lstat None ok ['pending_count']
regular 20 degraded ['pending_count', 'oldest_age_days']
```

兩種失敗均保留待審數量，且未將天數誤報為可觀測。本輪 B2 涉及另一種候選草稿類型，與前輪例外處理問題分開判定。

## 三、完成條件與交接核對

以下紀錄檔均位於 `../ai-agent-loop-records/backlog-health/`。

| 核對項目 | 結果 | 證據 |
|---|---|---|
| 基準與階段版本 | 符合 | `git rev-parse HEAD backlog-health-base-v1^{}`、`git rev-parse feat/backlog-health` 輸出符合指定版本 |
| Commit 順序 | 符合 | `git log -3 --format='%h %p %s'` 顯示 `8627e1f → 0db935f → 2ea7167 → 42c53d5` |
| 修改範圍 | 符合交接清單 | `git diff --stat 8627e1f 42c53d5` 顯示 4 files changed、1175 insertions、8 deletions；對照 `handoff-p1.md:17-22` |
| 核准規格 | 雜湊一致 | `git rev-parse HEAD:docs/acceptance/backlog-health.md` 輸出 `a67c47c5e9b43f543205a86baffd10b795f8a239`，符合 `acceptance-approval-v1.md:5-8` |
| 紅燈證據 | 符合 | `red-evidence-p1.md:12-16,26-30` 記錄缺少健康欄位及不支援 `--deep` 的實際失敗 |
| 測試完整性 | 未發現削弱既有斷言 | `git diff 0db935f HEAD -- tests` 僅移除原本兩行暫存目錄建立及清理程式；替代實作見 `tests/test_backlog_health_bdd.py:59-73` |
| 綠燈報告 | 紀錄符合 | `run-report-p1.md:5-15,37-55` 記載 4/4 案例通過、無核准例外，HEAD 符合受審版本 |
| 原始 JUnit 結果 | 與交接一致 | `.scratch/ac-runs/01fe26a4/results.xml/junit.xml:3-8` 顯示 5 tests、0 failures、0 errors、0 skipped |
| 非阻塞契約 | 未完全達成 | 本輪 B1 |
| 不可觀測指標契約 | 未完全達成 | 本輪 B2 |
| 遠端階段分支頂端 | 未驗證 | `git show-ref --verify refs/remotes/origin/feat/backlog-health-p1` exit `128` |

### 測試真實性核對

- `tests/test_backlog_health_bdd.py:479-521` 呼叫真實 CLI，檢查警示內容、退出狀態、路徑遮罩及夾具異動。
- `tests/test_backlog_health_bdd.py:721-795` 使用實際目錄權限限制，觸發備援掃描失敗，並檢查其他指標仍可觀測。
- `tests/test_backlog_health_bdd.py:855-885` 透過子程序執行四套既有測試，檢查各自的結束碼。
- `docs/acceptance/backlog-health.md:25,38-40,53` 明確允許隔離假夾具。

本輪未發現以假結果直接替代受測健康評估邏輯，亦未發現刪除既有回歸測試。

## 四、獨立驗證結果

### 靜態檢查與回歸測試

| 實測命令或項目 | 結果 |
|---|---|
| `bash -n scripts/loop-ctl.sh` | exit `0` |
| `git diff --check 8627e1f 42c53d5` | exit `0` |
| `git diff --exit-code HEAD -- scripts tests README.md docs` | exit `0` |
| `bash tests/test_threshold_sync.sh` | exit `0`，PASS=4、FAIL=0，12/12 指標及 5/5 L1 節點一致 |
| `bash tests/test_docs_architecture_contract.sh` | exit `0`，全部通過 |
| `python3 -B -c` 執行 `_assert_per_metric_threshold_matrix()` | exit `0`，25/25 通過 |
| 記憶體模擬部分掃描失敗 | exit `0`，兩種失敗均正確回傳 `None` |
| 記憶體模擬一般檔案與符號連結混合 | exit `0`，重現 B2 |
| 實際子程序輸出無效 UTF-8 | exit `1`，重現 B1 |

### 真實 CLI 唯讀驗證

設定 `PYTHONDONTWRITEBYTECODE=1` 與 `LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1`，透過 Python 子程序執行下列命令。

| 命令 | Exit | 健康狀態 |
|---|---:|---|
| `bash scripts/loop-ctl.sh status --json` | 0 | ok |
| `bash scripts/loop-ctl.sh status --json --no-link` | 0 | standalone |
| `bash scripts/loop-ctl.sh doctor --json` | 0 | ok |
| `bash scripts/loop-ctl.sh doctor --json --no-link` | 0 | standalone |
| `bash scripts/loop-ctl.sh doctor --deep --json` | 0 | ok |
| `bash scripts/loop-ctl.sh doctor --deep --json --no-link` | 0 | standalone |

六組輸出均通過下列程式斷言，整體驗證程序 exit `0`。

- `blocking=false`、`recommended_exit_code=0`。
- `warnings=[]`。
- 未配置來源的五項指標均為 `null`，且列入 `unobservable_fields`。
- stdout 未出現 `/Users/`、`/home/` 或 `.private/`。

## 五、未驗證項目與原因

| 未執行項目 | 原因 |
|---|---|
| `ac_trace.py --red`、`ac_trace.py --run` | 會建立驗收目錄與報告，見 `../workflow/bdd-acceptance/tools/ac_trace.py:999-1012,1076` |
| `python3 -m unittest discover -s tests -p 'test_backlog_health_bdd.py' -v` | `setUp()` 會建立夾具目錄、假子系統及 SQLite 資料庫，見 `tests/test_backlog_health_bdd.py:59-82` |
| `bash tests/test_loop_ctl.sh` | 會建立及刪除測試目錄，見 `tests/test_loop_ctl.sh:14-19` |
| `bash tests/test_redline_invariants.sh` | 會建立及刪除本倉及 workflow 測試目錄，見 `tests/test_redline_invariants.sh:131-140` |
| 完整低、中、高堆積及權限異常端對端重跑 | 需要建立檔案、調整 mtime 或權限，見 `tests/test_backlog_health_bdd.py:459-469,742-761` |
| B1、B2 完整外部夾具 CLI 重現 | 需要建立異常子程序腳本或符號連結。已改以記憶體載入實作及唯讀子程序查證 |
| 遠端推送狀態 | 本機缺少遠端追蹤參照，嚴格唯讀限制下未執行 `git fetch` |

`handoff-p1.md:26-31` 記載的完整驗收、125 項控制面測試及 37 項紅線測試結果，均列為階段執行者提供的證據。本輪已核對驗收報告與原始 JUnit，但未將其計入獨立重跑結果。

## 六、試跑觀察

- macOS 系統 Git 啟動時嘗試建立 `xcrun` 快取，遭唯讀環境拒絕。改用 `/Library/Developer/CommandLineTools/usr/bin/git` 後，版本及差異檢查正常完成。
- `git branch -a` 顯示本機存在兩個 backlog-health 分支，但缺少對應的遠端追蹤參照。目前證據不足以判定是否已推送，合併前仍須核對遠端頂端。
- 本輪全程未修改檔案，未執行 Git 寫入操作。
- 本輪仍有第一層硬阻塞。依草案第 4.4 節，修正後應重新驗證受影響案例，並以最新版本進入第 3 輪完整審查。

審查結論：需修正