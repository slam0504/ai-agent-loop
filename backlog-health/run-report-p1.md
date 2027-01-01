# 完整驗收（--run）

## 結論與執行資訊

結論：通過

- 必驗案例 4 個（規格共 4 個案例，核准例外 0 個）：通過 4 個、未通過 0 個
- 指令：python3 /Users/eason/playground/workflow/bdd-acceptance/tools/junit_runner.py --out {junit_dir}/results.xml --pattern test_backlog_health_bdd.py tests
- 開始：2027-01-02T01:36:57.743+08:00
- 結束：2027-01-02T01:37:40.406+08:00
- 測試指令結束碼：0
- HEAD：a30d5a55c3f8ea244b883c22cf4f57b5d542af6c
- 規格：docs/acceptance/backlog-health.md
- 規格雜湊：a67c47c5e9b43f543205a86baffd10b795f8a239
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：a3c70e840fb8f8d8313e72078485fca9ca54b20f
- ac_trace.py 位於受測工作目錄之外：是
- 執行型態：事後回放
- 執行目錄：/Users/eason/playground/ai-agent-loop-p1/.scratch/ac-runs/2826a44f

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 0db935f9aff3fe8f8b1ed15eec55b95e4647b75f 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_backlog_health_bdd.py | 422 ++++++++++++++++++++++++++++++++++++++-
     1 file changed, 420 insertions(+), 2 deletions(-)

### 以 fake 通過

- AALBH_S01_1｜通過｜預期：兩命令皆回傳 exit `0`；JSON 含 `backlog_health` 物件，包含 `overall_status`（低=`"ok"`、中=`"warn"`、高=`"degraded"`）、`warnings`（每筆含 `metric`/`value`/`threshold`/`level`/`action="advisory_only_review_backlog"`）、`observable_fields`、`unobservable_fields`、`blocking=false`、`recommended_exit_code=0`；stdout 與 JSON 不含 `/Users/` 或 `/home/`，夾具檔案雜湊與 mtime 零異動｜關鍵斷言：tests/test_backlog_health_bdd.py:491 # AC-ASSERT: AALBH_S01_1 stdout 與 JSON 不得包含宿主絕對路徑｜紅燈證據：/Users/eason/playground/ai-agent-loop-records/backlog-health/red-evidence-p1.md｜紅燈 commit 0db935f9aff3fe8f8b1ed15eec55b95e4647b75f｜規格雜湊 a67c47c5e9b43f543205a86baffd10b795f8a239｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_backlog_health_bdd.AalBacklogHealthBddTests::test_AALBH_S01_1_backlog_health_thresholds_and_immutability｜AssertionError｜'backlog_health' not found in {'as_of': '2026-12-27', 'mode': 'linked', 'ok': True, 'pending_approvals': {'count': 2, 'reason': None, 'state': 'count'}, 'routin…
    - 測試 test_backlog_health_bdd.AalBacklogHealthBddTests::test_AALBH_S01_1_backlog_health_thresholds_and_immutability｜tests/test_backlog_health_bdd.py:438｜通過｜資料模式：fake
- AALBH_S01_2｜通過｜預期：(1) 維持輕量 `deep=False`，未執行 AC 深掃描的欄位列於 `unobservable_fields` 且值為 `null`（不誤報 `0`），exit `0`；(2) `--no-link` 模式下 `backlog_health.overall_status` 為 `"standalone"`、`warnings` 為 `[]`、`blocking=false`，exit `0`；既有 `loop-status/1` 與 `loop-doctor/1` 頂層鍵不破壞｜關鍵斷言：tests/test_backlog_health_bdd.py:613 # AC-ASSERT: AALBH_S01_2 預設 doctor 維持輕量 deep=False，未深掃描欄位列於 unobservable_fields 且值為 null｜紅燈證據：/Users/eason/playground/ai-agent-loop-records/backlog-health/red-evidence-p1.md｜紅燈 commit 0db935f9aff3fe8f8b1ed15eec55b95e4647b75f｜規格雜湊 a67c47c5e9b43f543205a86baffd10b795f8a239｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_backlog_health_bdd.AalBacklogHealthBddTests::test_AALBH_S01_2_doctor_default_lightweight_and_nolink_standalone｜KeyError｜'backlog_health'
    - 測試 test_backlog_health_bdd.AalBacklogHealthBddTests::test_AALBH_S01_2_doctor_default_lightweight_and_nolink_standalone｜tests/test_backlog_health_bdd.py:575｜通過｜資料模式：fake
- AALBH_S01_3｜通過｜預期：命令維持非阻塞 exit `0`，其餘可用子系統仍正常回報；失敗或不可用指標歸入 `unobservable_fields` 不誤報 `0`；不產生任何寫回、approve、reject 或 `.private/` 洩漏｜關鍵斷言：tests/test_backlog_health_bdd.py:698 # AC-ASSERT: AALBH_S01_3 缺源、缺目錄或毀損夾具維持非阻塞 exit 0｜紅燈證據：/Users/eason/playground/ai-agent-loop-records/backlog-health/red-evidence-p1.md｜紅燈 commit 0db935f9aff3fe8f8b1ed15eec55b95e4647b75f｜規格雜湊 a67c47c5e9b43f543205a86baffd10b795f8a239｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_backlog_health_bdd.AalBacklogHealthBddTests::test_AALBH_S01_3_unconfigured_missing_corrupt_fail_safe｜AssertionError｜64 != 0 : unconfigured/doctor --deep --json: rc=64, stderr=Error: unknown option: --deep
    - 測試 test_backlog_health_bdd.AalBacklogHealthBddTests::test_AALBH_S01_3_unconfigured_missing_corrupt_fail_safe｜tests/test_backlog_health_bdd.py:652｜通過｜資料模式：fake
- AALBH_S02_1｜通過｜預期：四套既有測試全數回傳 exit `0`｜關鍵斷言：tests/test_backlog_health_bdd.py:1062 # AC-ASSERT: AALBH_S02_1 四套既有控制面、紅線、門檻同步與文件契約測試全數 exit 0｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_backlog_health_bdd.AalBacklogHealthBddTests::test_AALBH_S02_1_existing_control_plane_redline_threshold_suites｜tests/test_backlog_health_bdd.py:1027｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
