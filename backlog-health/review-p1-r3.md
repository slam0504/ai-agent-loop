# backlog-health-p1 第 3 輪審查紀錄

基準 SHA：8627e1f7c021582572e8caa5d65e337b3a1506da
受審 SHA：74f9a92d5269fe9d0f92e3402c85b89914c16d51

**本輪需修正。** 前輪兩項阻塞均已修正。本輪另發現 1 項阻塞，外部探測回傳過深的 JSON 時，會違反非阻塞契約。

本輪為一般第 3 輪，依草案第 4.4 節審查完整差異，未套用確認輪 `3C`。

## 一、問題清單

### [阻塞] B1　外部探測回傳過深的 JSON 時，健康檢查中斷

**判定依據**

`docs/acceptance/backlog-health.md:14,33,40` 要求外部探測失敗時，保留其他可用指標，維持非阻塞 exit `0`。

**程式證據**

- `scripts/loop-ctl.sh:1259-1264` 新增的佇列天數探測以 `json.loads()` 解析外部輸出，僅捕捉 `ValueError`。
- `scripts/loop-ctl.sh:3110-3113,3162-3170` 的兩個入口均在其他子系統完成探測前呼叫該函式。
- `scripts/loop-ctl.sh:65-68` 支援 Python 3.9 以上版本。`../ai-agent-loop-records/backlog-health/run-report-p1.md:16` 記載本次驗收使用 Python 3.9.6。

**對抗查證**

使用 Python 3.9.6，在記憶體載入受審版本的實際 `main()`、`probe_pending()`、`_probe_oldest_age_days()` 與 `_run_ro_cmd()`，替換外部探測命令及來源位置，透過真實 Python 子程序提供以下輸出。

前置探測固定回傳有效的 `{"state":"count","pending_count":1}`，再改變佇列探測輸出。

| 佇列探測輸出 | 實測結果 |
|---|---|
| 一般損毀 JSON `invalid` | 回傳 `None` |
| 有效 JSON，天數為 14 | 回傳 `14` |
| `"[" * 1200 + "0" + "]" * 1200`，共 2,401 bytes | 拋出 `RecursionError` |

兩個入口的實測輸出如下。

```text
RecursionError: maximum recursion depth exceeded while decoding a JSON array from a unicode string
status exit=1

RecursionError: maximum recursion depth exceeded while decoding a JSON array from a unicode string
doctor exit=1
```

另以 Python 3.15.2 對照，相同深度可完成解析，顯示此缺陷具有 Python 版本差異。Python 3.9.6 仍屬明確支援且實際驗收使用的版本。

**阻塞判定**

符合草案 `git-branch-workflow-draft.md:151` 第一層「規格或完成條件未達」。已有實測 exit `1` 證據，毋須套用第二層重大三條件。

**修正要求**

- 在新增的外部 JSON 解析處一併處理 `RecursionError`，沿用既有解析失敗處理與備援機制。
- 同步檢查 `scripts/loop-ctl.sh:1017-1020,1091-1097,1672-1675` 的外部 JSON 解析，避免相同輸入從其他探測入口中斷。
- 在 `AALBH_S01_3` 補入回歸案例，驗證兩個入口維持 exit `0`、保留其他可用指標，且無可用備援時將天數列為不可觀測。

## 二、前輪問題複核

| 前輪項目 | 結果 | 查證證據 |
|---|---|---|
| B1 無效 UTF-8 導致探測中斷 | 已修正 | `scripts/loop-ctl.sh:918-925`、`tests/test_backlog_health_bdd.py:841-928`。實測 stdout 與 stderr 分別輸出 `0xff`，均回傳 `(None, '', '', 'decode_error')`。 |
| B2 符號連結使部分掃描誤報零天 | 已修正 | `scripts/loop-ctl.sh:1198-1214`、`tests/test_backlog_health_bdd.py:797-840`。記憶體模擬檔案狀態，單一一般草稿回傳 `0`，混入符號連結後回傳 `None`。 |
| S1 修正 commit 訊息與 trailer | 已修正 | `git show -s --format=%B 74f9a92` exit `0`，subject 含 `(r2)`，末段連續包含 `Refs: backlog-health-base-v1`、`Phase: backlog-health-p1`。 |

## 三、完成條件與交接紀錄

### 變更範圍

`git diff --stat 8627e1f 74f9a92` exit `0`，共 4 個檔案，新增 1,315 行、刪除 10 行。

- `README.md`
- `docs/acceptance/backlog-health.tests.md`
- `scripts/loop-ctl.sh`
- `tests/test_backlog_health_bdd.py`

與 `../ai-agent-loop-records/backlog-health/handoff-p1.md:23-28` 一致，未發現修改既有回歸測試或驗收規格。

### 規格與測試證據

- 核准規格的 Git blob 為 `a67c47c5e9b43f543205a86baffd10b795f8a239`，與 `../ai-agent-loop-records/backlog-health/acceptance-approval-v1.md:4-9` 一致。
- `../ai-agent-loop-records/backlog-health/red-evidence-p1.md:26-30` 記錄三個新增案例分別因缺少 `backlog_health` 或尚未支援 `--deep` 而失敗，符合新增功能的測試意圖。
- `../ai-agent-loop-records/backlog-health/run-report-p1.md:5-23,37-41` 記錄受審版本 4/4 案例通過、零核准例外，並綁定紅燈 commit。
- `git diff -U0 0db935f 74f9a92 -- tests/test_backlog_health_bdd.py` 顯示移除的兩行為原有暫存目錄建立與清理方式，未發現刪除既有斷言。
- `tests/test_backlog_health_bdd.py:978-1019` 實際執行四套既有測試並檢查結束碼。

交接紀錄與既有驗收報告一致，但尚未涵蓋本輪 B1 重現的失敗情境。

## 四、驗證結果

以下為本輪獨立執行結果。

| 檢查項目 | 實測結果 |
|---|---|
| `git diff --check 8627e1f 74f9a92` | exit `0` |
| `git diff --exit-code 74f9a92 --` | exit `0`，追蹤檔案與受審版本一致 |
| `git rev-parse feat/backlog-health feat/backlog-health-p1 backlog-health-base-v1^{}` | exit `0`，本機分支與標籤符合指定版本 |
| `bash -n scripts/loop-ctl.sh` | exit `0` |
| `bash tests/test_threshold_sync.sh` | exit `0`，PASS=4、FAIL=0 |
| `bash tests/test_docs_architecture_contract.sh` | exit `0`，全部文件契約檢查通過 |
| 記憶體執行 `_assert_per_metric_threshold_matrix()` | exit `0`，5 項指標共 25 組邊界通過，見 `tests/test_backlog_health_bdd.py:409-437` |
| 實際執行 `status --no-link --json`、`doctor --no-link --json`、`doctor --deep --no-link --json` | 三者均 exit `0`、`standalone`、空警示、五項指標皆為 `null` |
| 無效 UTF-8 子程序輸出 | stdout、stderr 均正確回報 `decode_error` |
| 一般草稿混合符號連結 | 記憶體模擬回傳 `None` |
| Python 3.9.6 過深 JSON 對抗驗證 | **失敗，status 與 doctor deep 均 exit `1`** |

## 五、未驗證項目與原因

嚴格唯讀限制下，未重新執行以下會建立或修改檔案的指令。

| 指令 | 原因 |
|---|---|
| `python3 -m unittest discover -s tests -p 'test_backlog_health_bdd.py' -v` | `tests/test_backlog_health_bdd.py:59-70` 會建立及清理暫存目錄。 |
| `ac_trace.py --run --red-evidence ... --report ...` | 會產生驗收執行目錄、JUnit 輸出與報告，見 `run-report-p1.md:8,23`。 |
| `tests/test_loop_ctl.sh` | `tests/test_loop_ctl.sh:14-19` 會建立及刪除測試目錄。 |
| `tests/test_redline_invariants.sh` | `tests/test_redline_invariants.sh:131-140` 會建立及刪除測試目錄。 |

上述結果僅核對既有驗收報告及交接紀錄，未列為本輪獨立重跑通過。

另外，本輪的過深 JSON 驗證使用實際內嵌 Python 主程式及真實子程序，替換外部資料來源，未建立完整磁碟夾具。符號連結複核亦採記憶體模擬，未建立實體連結。

## 六、試跑觀察

- 本機 `git branch -a --list '*backlog-health*'` 僅列出兩個本機分支。`git rev-parse origin/feat/backlog-health` 回報 `unknown revision`，因此無法從本機遠端追蹤參照獨立確認推送狀態。依唯讀要求未執行 `git fetch`。此項不作為未推送的判定。
- macOS Git 執行時出現 `/tmp/xcrun_db-*` 快取建立遭拒訊息。已分別核對相關命令的結束碼及有效輸出，未提升權限或修改檔案。
- 本輪仍有第一層硬阻塞。依草案 `git-branch-workflow-draft.md:156`，目前不符合進入單次確認輪 `3C` 的前提。

審查結論：需修正