# backlog-health-p1 第 1 輪審查紀錄

基準 SHA：8627e1f7c021582572e8caa5d65e337b3a1506da
受審 SHA：2ea71670fb4f77fcfca8bab35006a6e136ef7a7e

**本輪需修正。** 發現 2 項阻塞、2 項建議。依草案第 4.4 節，兩項阻塞均屬第一層規格未達。

## 一、問題清單

### [阻塞] B1　部分掃描失敗仍將最舊待審天數判定為可觀測

**證據**

- `docs/acceptance/backlog-health.md:14,40` 要求探測失敗的指標列為不可觀測，不得誤報 `0`。
- `scripts/loop-ctl.sh:1182-1208` 目錄遍歷失敗時設定 `walk_failed`，但只要已有任一筆有效資料，仍回傳部分掃描結果。個別檔案的 `lstat()` 失敗也直接略過。
- `scripts/loop-ctl.sh:1253-1266` 佇列探測失敗後會進入上述備援掃描。
- `../rag-harness/setup/rag-lib/queue.py:993-1000` 真實佇列實作遇到目錄遍歷錯誤時會回報失敗。

**對抗查證**

以記憶體載入受審版本的實際函式，模擬待審數量為 2、其中一個子目錄發生 `PermissionError`，另一筆可讀草稿建立於當天。

實測命令 exit `0`，取得以下結果。

```json
{
  "overall_status": "ok",
  "metrics": {
    "pending_count": 2,
    "oldest_age_days": 0
  },
  "observable_fields": [
    "pending_count",
    "oldest_age_days"
  ]
}
```

未讀取的草稿可能已超過 14 天，現有實作卻將部分資料判定為完整觀測，可能漏報 `degraded`。

**修正要求**

備援掃描無法完整取得候選草稿資料時，應回傳 `None`，將 `oldest_age_days` 列入 `unobservable_fields`。保留其他可信指標與非阻塞 exit `0`，並新增部分讀取失敗的回歸測試。

### [阻塞] B2　新增測試未依核准規格將夾具限制在工作目錄

**證據**

- `docs/acceptance/backlog-health.md:38,40` 明定測試夾具建立於 `./.scratch/` 隔離目錄。
- `tests/test_backlog_health_bdd.py:59-69` 使用 `tempfile.TemporaryDirectory(prefix="aalbh_")`，未指定 `dir`，後續於該位置建立假子系統與 SQLite 資料庫。
- `../workflow/bdd-acceptance/tools/ac_trace.py:1075-1079` 驗收工具設定 `AC_RUN_DIR`，未將 `TMPDIR` 指向該目錄。
- `tests/test_backlog_health_bdd.py:44-53` 僅資料來源紀錄使用 `AC_RUN_DIR`。

已反查驗收工具與 `junit_runner.py`，未找到代替測試指定夾具暫存目錄的機制。驗收報告位於 `.scratch/ac-runs/`，不足以證明夾具也建立於該處。

**修正要求**

明確指定工作目錄內的 `.scratch/` 作為 `TemporaryDirectory` 的父目錄，保留既有清理機制。重新驗證一般直接執行與 `ac_trace.py` 執行兩種情境。

### [建議] S1　補足精確門檻與混合警示等級測試

`tests/test_backlog_health_bdd.py:393-397,444-457` 的三組夾具主要驗證整組指標落在相同等級，未完整涵蓋每個門檻的前一個值、等於門檻，以及不同等級同時出現的情境。

本輪獨立執行五項指標共 25 組邊界檢查，全數通過。現有實作的比較運算符合預期，建議將這些檢查納入持久化測試，避免日後修改 `>=` 時未被察覺。

### [建議] S2　避免 dashboard 執行未使用的新增探測

`scripts/loop-ctl.sh:3156-3177,3228` 的 `status` 與 `dashboard` 共用流程會執行最舊天數探測及健康評估，但新增的 `backlog_health` 只由 `status` 輸出。

當 `pre-audit-pending.sh` 未提供天數時，可能額外執行一次 `rag_queue.py list`，見 `scripts/loop-ctl.sh:1240-1253`。

建議將新增探測限制於需要輸出健康警示的命令，避免增加 dashboard 的執行成本。本輪未實測效能影響，故不列阻塞。

## 二、完成條件與交接核對

| 核對項目 | 結果 | 證據 |
|---|---|---|
| 基準與階段版本 | 符合 | `git rev-parse HEAD backlog-health-base-v1^{}` 輸出與指定版本一致 |
| Commit 順序 | 符合 | `git log -2 --format='%h %p %s'` 顯示 `8627e1f → 0db935f → 2ea7167` |
| 修改範圍 | 符合交接清單 | `git diff --stat 8627e1f 2ea7167` 顯示 4 files changed、934 insertions、8 deletions。對照 `handoff-p1.md:10-15` |
| 核准規格 | 雜湊一致 | `git rev-parse HEAD:docs/acceptance/backlog-health.md` 輸出 `a67c47c5e9b43f543205a86baffd10b795f8a239`，符合 `acceptance-approval-v1.md:5-8` |
| 紅燈證據 | 符合 | `red-evidence-p1.md:12-15,26-30` 記錄缺少健康欄位與不支援 `--deep` 的實際失敗 |
| 紅燈後測試完整性 | 符合 | `git diff --exit-code 0db935f 2ea7167 -- tests docs/acceptance` exit `0` |
| 綠燈報告 | 紀錄符合 | `run-report-p1.md:5-15,37-54` 記載 4/4 通過、無核准例外，HEAD 與受審版本一致 |
| 非阻塞與獨立模式 | 已驗證 | 本輪六組 CLI 實測均 exit `0` |
| 不可觀測指標契約 | 未達 | B1 |
| 測試夾具隔離位置 | 未達 | B2 |
| 遠端階段分支頂端 | 未驗證 | `git show-ref --verify refs/remotes/origin/feat/backlog-health-p1` exit `128` |

上述交接及驗收紀錄均位於 `../ai-agent-loop-records/backlog-health/`。

## 三、獨立驗證結果

以下均為本輪直接執行的唯讀檢查。

| 測試／檢查 | 實測結果 |
|---|---|
| `bash -n scripts/loop-ctl.sh` | exit `0` |
| `git diff --check 8627e1f 2ea7167` | exit `0` |
| `git diff --exit-code HEAD -- README.md docs/acceptance tests scripts` | exit `0` |
| `bash tests/test_threshold_sync.sh` | exit `0`，PASS=4、FAIL=0，12/12 指標與 5/5 L1 節點一致 |
| `bash tests/test_docs_architecture_contract.sh` | exit `0`，全部通過 |
| `bash tests/test_docs_install_flow.sh` | exit `0`，全部通過 |
| 記憶體載入 `evaluate_backlog_health`，逐項檢查零值及兩級門檻邊界 | exit `0`，25/25 通過 |
| 記憶體模擬部分目錄讀取失敗 | 成功重現 B1 |

另設定 `PYTHONDONTWRITEBYTECODE=1` 與 `LOOP_CTL_DISABLE_SIBLING_AUTODISCOVER=1`，直接執行真實 CLI。

| 命令 | Exit | 健康狀態 |
|---|---:|---|
| `bash scripts/loop-ctl.sh status --no-link --json` | 0 | standalone |
| `bash scripts/loop-ctl.sh doctor --no-link --json` | 0 | standalone |
| `bash scripts/loop-ctl.sh doctor --deep --no-link --json` | 0 | standalone |
| `bash scripts/loop-ctl.sh doctor --json` | 0 | ok |
| `bash scripts/loop-ctl.sh doctor --deep --json` | 0 | ok |
| `bash scripts/loop-ctl.sh status --json` | 0 | ok |

六組輸出均通過 `blocking=false`、空警示、五項不可觀測指標為 `null`，以及無 `/Users/`、`/home/`、`.private/` 洩漏的斷言。

## 四、未驗證項目與原因

| 未執行項目 | 原因 |
|---|---|
| `ac_trace.py --red`、`ac_trace.py --run` | 會建立驗收執行目錄及報告，違反本輪嚴格唯讀要求。見 `../workflow/bdd-acceptance/tools/ac_trace.py:1075-1079` |
| `tests/test_backlog_health_bdd.py` 完整執行 | `setUp()` 會建立暫存目錄、假子系統與 SQLite 資料庫。見 `tests/test_backlog_health_bdd.py:59-70` |
| `bash tests/test_loop_ctl.sh` | 會建立及刪除測試目錄。見 `tests/test_loop_ctl.sh:14-22` |
| `bash tests/test_redline_invariants.sh` | 會建立及刪除本倉與 workflow 測試目錄。見 `tests/test_redline_invariants.sh:131-144` |
| 遠端推送狀態 | 本機缺少對應遠端追蹤參照，未執行會更新 Git 狀態的 `git fetch` |
| 真實低、中、高堆積夾具端對端重跑 | 需要建立及調整夾具檔案與 mtime。本輪僅核對既有報告、測試程式與獨立記憶體邊界檢查 |

`handoff-p1.md:19-25` 記載的完整驗收、125 項控制面測試及紅線測試結果，均視為階段執行者提供的證據，未計入本輪獨立重跑結果。

## 五、試跑觀察

- macOS `/usr/bin/git` 在唯讀環境嘗試建立 `xcrun` 快取時遭拒。改用 `/Library/Developer/CommandLineTools/usr/bin/git` 後，版本、差異及完整性檢查可正常完成。
- `git branch -a` 僅列出本機的 `feat/backlog-health` 與 `feat/backlog-health-p1`。目前證據不足以判定是否已推送，整合者應於合併前另行核對遠端頂端。
- 本輪未修改檔案、未執行 Git 寫入操作。修正 B1、B2 後應重新執行受影響的驗收項目，並以最新版本送第 2 輪審查。

審查結論：需修正