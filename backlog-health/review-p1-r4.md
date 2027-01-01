# backlog-health-p1 第 4 輪審查紀錄

基準 SHA：8627e1f7c021582572e8caa5d65e337b3a1506da
受審 SHA：a30d5a55c3f8ea244b883c22cf4f57b5d542af6c

**本輪通過。** 第 3 輪 B1 已修正，獨立重驗通過。本輪未發現符合草案第 4.4 節阻塞條件的問題，另有 1 項測試補強建議。

## 一、問題清單

### [建議] S1　移除部分 `metrics` 斷言的條件判斷

**證據**：`tests/test_backlog_health_bdd.py:620-621,714-716`

目前部分案例使用以下寫法：

```python
if "metrics" in bh:
    for field in exp_unobs:
        self.assertIsNone(bh["metrics"][field], ...)
```

若特定執行路徑漏掉整個 `metrics` 物件，這些斷言會被跳過。

建議直接存取 `bh["metrics"]` 並檢查各欄位，與同檔 `792-793,838-839,975-976` 的寫法一致。

**判定理由**：`scripts/loop-ctl.sh:2958,2999-3009` 已提供指標物件，本輪實測未配置來源及獨立模式亦均有完整五項指標。此項屬測試防退化能力的補強，沒有證據顯示目前實作違反規格，未達阻塞條件。

## 二、前輪問題複核

### B1　外部探測回傳過深 JSON 導致健康檢查中斷

**判定：已修正。**

程式證據如下。

| 路徑與行號 | 查核結果 |
|---|---|
| `scripts/loop-ctl.sh:932-939` | `_safe_json_loads()` 捕捉 `ValueError`、`TypeError`、`RecursionError` |
| `scripts/loop-ctl.sh:1027,1097` | 兩個待審數量探測入口均採用安全解析 |
| `scripts/loop-ctl.sh:1262-1270` | 佇列天數解析失敗後保留 staging 備援 |
| `scripts/loop-ctl.sh:1670-1691` | Agent Context 探測解析失敗時保留不可觀測狀態 |
| `tests/test_backlog_health_bdd.py:930-976` | 新增真實子程序輸出 1,200 層巢狀 JSON 的回歸案例 |

本輪使用 Python 3.9.6，在記憶體載入受審版本的實際主程式、待審探測、天數探測與子程序執行函式，以真實 Python 子程序提供不同探測輸出。

| 佇列探測輸入 | `status` 回傳碼 | `doctor --deep` 回傳碼 | `oldest_age_days` |
|---|---:|---:|---|
| 損毀 JSON `invalid` | 0 | 0 | `null` |
| 有效 JSON，天數 14 | 0 | 0 | `14` |
| 1,200 層巢狀 JSON，2,401 bytes | 0 | 0 | `null` |

過深 JSON 情境下，兩個入口均保留以下實測結果：

```json
{
  "conflict_count": 0,
  "draft_candidate_count": 1,
  "oldest_age_days": null,
  "pending_count": 2,
  "stale_count": 6
}
```

`unobservable_fields` 均恰為 `["oldest_age_days"]`，符合 `docs/acceptance/backlog-health.md:14,40` 的失敗隔離與非阻塞要求。

## 三、完成條件與交接紀錄

### 變更範圍

`git diff --stat 8627e1f a30d5a5` exit `0`，共 4 個檔案，新增 1,376 行、刪除 27 行。

- `README.md`
- `docs/acceptance/backlog-health.tests.md`
- `scripts/loop-ctl.sh`
- `tests/test_backlog_health_bdd.py`

與 `../ai-agent-loop-records/backlog-health/handoff-p1.md:27-32` 一致，未修改核准規格、既有回歸測試或門檻設定檔。

修正 commit 經 `git show -s --format=%B HEAD` 查核，subject 含 `(r3)`，末段具有 `Refs: backlog-health-base-v1` 與 `Phase: backlog-health-p1`。

### BDD 驗收證據

以下紀錄檔均位於 `../ai-agent-loop-records/backlog-health/`。

| 查核項目 | 結果與證據 |
|---|---|
| 規格與核准版本 | `acceptance-approval-v1.md:4-9` 的規格雜湊與 `git rev-parse HEAD:docs/acceptance/backlog-health.md` 輸出的 `a67c47c5e9b43f543205a86baffd10b795f8a239` 一致 |
| 核准紀錄完整性 | `git ls-files --error-unmatch`、`git diff --quiet HEAD` 均 exit `0`，歷史僅有 `eb8baf1`，目前只有 v1 |
| 紅燈原因 | `red-evidence-p1.md:26-30` 的三個新增案例分別因缺少 `backlog_health` 或尚未支援 `--deep` 而失敗 |
| 紅燈後測試增修 | `run-report-p1.md:37-41` 記載新增 420 行、刪除 2 行。實際 diff 顯示刪除部分僅為原暫存目錄建立與清理方式，未刪除既有斷言 |
| 測試清單 | `docs/acceptance/backlog-health.tests.md:5-8` 登記四個規格案例，與 `run-report-p1.md:45-55` 相符 |
| 資料來源 | `tests/test_backlog_health_bdd.py:44-53,90,318,440,577,654,1029` 與驗收報告的 `fake` 宣告相符 |
| 完整驗收報告 | `run-report-p1.md:5-23,45-55` 記載受審版本 4/4 案例通過、零核准例外，測試指令 exit `0` |
| 交接紀錄 | `handoff-p1.md:3-12,34-41` 的版本、修正摘要及驗收結果與上述證據一致 |

### 各案例完成條件

| 案例 | 查核結果 |
|---|---|
| `AALBH_S01_1` | `scripts/loop-ctl.sh:2916-2922,2972-3009` 實作五項門檻分級與非阻塞警示。`tests/test_backlog_health_bdd.py:409-437,490-521` 檢查邊界、警示內容、路徑洩漏及夾具雜湊與修改時間 |
| `AALBH_S01_2` | `scripts/loop-ctl.sh:1225-1226,2954-2965,3103-3110` 保留輕量探測與獨立模式。`tests/test_backlog_health_bdd.py:613-650` 檢查不可觀測欄位與既有頂層契約 |
| `AALBH_S01_3` | `scripts/loop-ctl.sh:920-939,1175-1215,1260-1270` 處理解碼、解析及掃描失敗。`tests/test_backlog_health_bdd.py:698-719,792-839,884-976` 涵蓋異常來源及前輪回歸情境 |
| `AALBH_S02_1` | `tests/test_backlog_health_bdd.py:1027-1067` 實際呼叫四套既有測試並核對結束碼。原測試檔未修改 |

文件於 `README.md:227-233` 說明五項門檻、`--deep`、不可觀測欄位及非阻塞行為，與實作一致。

## 四、本輪獨立驗證結果

| 檢查項目 | 實測結果 |
|---|---|
| `git rev-parse feat/backlog-health feat/backlog-health-p1 'backlog-health-base-v1^{}'` | exit `0`，本機分支及標籤符合指定版本 |
| `git diff --check 8627e1f a30d5a5` | exit `0` |
| `git diff --exit-code a30d5a5 --` | exit `0`，追蹤檔案與受審版本一致 |
| `git merge-base --is-ancestor 0db935f HEAD` | exit `0` |
| `bash -n scripts/loop-ctl.sh` | exit `0` |
| `ac_trace.py --verify-chain`，提供全部核准版本 | exit `0`，v1 通過 |
| `bash tests/test_threshold_sync.sh` | exit `0`，PASS=4、FAIL=0 |
| `bash tests/test_docs_architecture_contract.sh` | exit `0`，全部文件契約檢查通過 |
| 記憶體執行 `_assert_per_metric_threshold_matrix()` | exit `0`，5 項指標共 25 組邊界通過 |
| 實際執行 `status`、`doctor`、`doctor --deep` 搭配 `--no-link --json` | 三者均 exit `0`、`standalone`、空警示、五項指標皆為 `null` |
| 停用相鄰專案自動探索，執行上述三個 JSON 入口 | 三者均 exit `0`，五項指標皆為 `null` 且列入 `unobservable_fields`，`blocking=false` |
| Python 3.9.6 深層 JSON 對抗驗證 | 驗證程式 exit `0`，兩個入口共六組情境均符合預期 |

## 五、未驗證項目與原因

依嚴格唯讀要求，未重新執行以下會建立、修改或刪除檔案的指令。

| 指令 | 原因 |
|---|---|
| `python3 -m unittest discover -s tests -p 'test_backlog_health_bdd.py' -v` | `tests/test_backlog_health_bdd.py:59-74` 會建立及清理 `.scratch` 測試目錄 |
| `ac_trace.py --run --red-evidence ... --report ...` | `run-report-p1.md:8,23` 顯示會產生執行目錄、JUnit 結果與驗收報告 |
| `bash tests/test_loop_ctl.sh` | `tests/test_loop_ctl.sh:14-19` 會建立及刪除測試目錄 |
| `bash tests/test_redline_invariants.sh` | `tests/test_redline_invariants.sh:131-140` 會建立及刪除測試目錄 |

上述項目僅核對交接紀錄與既有驗收證據，未計入本輪獨立重跑結果。

深層 JSON 對抗驗證使用真實子程序及受審版本的解析與主程式邏輯，替換外部探測來源和部分其他子系統回傳值，未建立完整磁碟夾具。檔案不可變性、權限異常及實體符號連結情境亦未重新建立。

草案第 4.6、4.7 節的合併後完整驗證尚未執行，屬後續整合階段。

## 六、試跑觀察

- `git branch -a --list '*backlog-health*'` 僅列出兩個本機分支。依唯讀限制未執行 `git fetch`，無法獨立確認遠端推送狀態，不據此推定尚未推送。
- macOS 預設 Git 啟動時出現 `/tmp/xcrun_db-*` 快取建立遭拒訊息。改用 `/Library/Developer/CommandLineTools/usr/bin/git` 後完成版本、差異及核准紀錄核對，相關命令均成功，未提升權限。
- 本輪依一般第 4 輪完整審查範圍執行，未套用確認輪 `3C` 的縮減範圍。依 `git-branch-workflow-draft.md:146-156` 雙層判定，未發現硬阻塞或同時符合重大三條件的其他問題。

審查結論：通過