# 部分驗收（僅指定案例，非完整驗收）

本次只判定指定的案例，非完整驗收；不能用於 4.6／4.7 合併驗收。

## 結論與執行資訊

結論：通過

- 指定案例（4 個）：AALRT_S01_1、AALRT_S01_2、AALRT_S02_1、AALRT_S02_2
- 必驗案例 4 個（指定共 4 個案例，核准例外 0 個；規格共 6 個案例）：通過 4 個、未通過 0 個
- 指令：PYTHONDONTWRITEBYTECODE=1 /usr/bin/python3 -B /Users/eason/playground/workflow/bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_routing_telemetry_p1_bdd.py' tests
- 開始：2026-12-30T12:51:45.296+08:00
- 結束：2026-12-30T12:52:08.822+08:00
- 測試指令結束碼：0
- HEAD：a18bbbe15bab33fa0fa63ed1137b6cb22338a8f3
- 規格：docs/acceptance/routing-telemetry.md
- 規格雜湊：478554ebfe44220702d7ad1a399b10effc87c129
- 核准紀錄版本：v1
- Python 版本：3.9.6
- 作業系統：Darwin
- ac_trace.py 路徑：/Users/eason/playground/workflow/bdd-acceptance/tools/ac_trace.py
- ac_trace.py 內容雜湊：2387219ccdf6e7a71a1372792325d8b18cc9857d
- ac_trace.py 所在 commit：10e02df3b0f1a52b958e9f4756825cf8e5e51320
- ac_trace.py 位於受測工作目錄之外：是
- 執行型態：事後回放
- 執行目錄：/Users/eason/playground/ai-agent-loop-rt-p1/.scratch/ac-runs/90cc5f3f

## 未通過案例

- 無

## 核准例外

- 無

## 逐案例證據表

實際資料模式只是測試自己宣告的內容，宣告與程式碼是否一致需由審查核對。

### 紅燈證據綁定

- 紅燈 commit 3061160c5267442c1e3e0cadc0ff691ec85acc04 是 HEAD 的祖先；測試檔 git diff --stat（紅燈 commit 到 HEAD）：
     tests/test_routing_telemetry_p1_bdd.py | 268 +++++++++++++++++++++++++++++++++
     1 file changed, 268 insertions(+)

### 以 fake 通過

- AALRT_S01_1｜通過｜預期：`routing_telemetry.state` 為 `"available"`，精確輸出 `event_count`、`task_count`、`l0_route_distribution`、`adopted_route_distribution`、`breaker_recommend_count`、`downgrade_violations=0`、`executed_abort_all_false=true`；0 行空檔各計數為 `0`；stdout 與 JSON 皆不含 `/Users/` 或 `/home/`｜關鍵斷言：tests/test_routing_telemetry_p1_bdd.py:198 # AC-ASSERT: AALRT_S01_1 stdout 與 JSON 不得洩漏本機家目錄路徑｜紅燈證據：/Users/eason/playground/ai-agent-loop-records/routing-telemetry/red-p1.md｜紅燈 commit 3061160c5267442c1e3e0cadc0ff691ec85acc04｜規格雜湊 478554ebfe44220702d7ad1a399b10effc87c129｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::test_AALRT_S01_1_loop_ctl_valid_and_empty_routing_telemetry｜AssertionError｜64 != 0 : cli_valid/status: stderr=Error: unknown option: --routing-telemetry
    - 測試 test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::test_AALRT_S01_1_loop_ctl_valid_and_empty_routing_telemetry｜tests/test_routing_telemetry_p1_bdd.py:127｜通過｜資料模式：fake
- AALRT_S01_2｜通過｜預期：(1) `state="unavailable"` 且全部數值欄為 `null`；(2) `state="unknown"`（附清理後 `reason`）且全部數值欄為 `null`，命令維持 exit 0 且其餘子系統不受阻擋；(3) `state="standalone"` 且全部數值欄為 `null`｜關鍵斷言：tests/test_routing_telemetry_p1_bdd.py:281 # AC-ASSERT: AALRT_S01_2 未配置或缺檔應回傳 unavailable 且數值全為 null｜紅燈證據：/Users/eason/playground/ai-agent-loop-records/routing-telemetry/red-p1.md｜紅燈 commit 3061160c5267442c1e3e0cadc0ff691ec85acc04｜規格雜湊 478554ebfe44220702d7ad1a399b10effc87c129｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::test_AALRT_S01_2_loop_ctl_four_states_null_and_fail_safe｜AssertionError｜'routing_telemetry' not found in {'as_of': '2026-12-30', 'mode': 'linked', 'ok': True, 'pending_approvals': {'count': None, 'reason': 'pending_probe_unavailable…
    - 測試 test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::test_AALRT_S01_2_loop_ctl_four_states_null_and_fail_safe｜tests/test_routing_telemetry_p1_bdd.py:250｜通過｜資料模式：fake
- AALRT_S02_1｜通過｜預期：`available` 狀態於 HTML 呈現實測分流／熔斷指標；`unavailable`/`unknown`/`standalone` 不誤顯 `0`；HTML 無 `innerHTML`、無外部 HTTP／HTTPS URL、無 `/Users/` 或 `/home/`；既有 `loop-status/1` 與 `loop-dashboard/1` 頂層鍵不變｜關鍵斷言：tests/test_routing_telemetry_p1_bdd.py:573 # AC-ASSERT: AALRT_S02_1 保留既有 loop-dashboard/1 頂層鍵並附加 routing_telemetry｜紅燈證據：/Users/eason/playground/ai-agent-loop-records/routing-telemetry/red-p1.md｜紅燈 commit 3061160c5267442c1e3e0cadc0ff691ec85acc04｜規格雜湊 478554ebfe44220702d7ad1a399b10effc87c129｜規格資料計畫：fake｜實際資料模式：fake
    - 紅燈失敗訊息：test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::test_AALRT_S02_1_dashboard_hud_renders_four_states_safely｜AssertionError｜64 != 0 : available: stderr=Error: unknown option: --routing-telemetry
    - 測試 test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::test_AALRT_S02_1_dashboard_hud_renders_four_states_safely｜tests/test_routing_telemetry_p1_bdd.py:530｜通過｜資料模式：fake
- AALRT_S02_2｜通過｜預期：四套既有測試全數回傳 exit 0，`thresholds.json` 12 項指標鍵無異動｜關鍵斷言：tests/test_routing_telemetry_p1_bdd.py:782 # AC-ASSERT: AALRT_S02_2 既有總控、HUD、紅線與門檻同步套件全數 exit 0｜紅燈證據：既有案例，免填｜規格資料計畫：fake｜實際資料模式：fake
    - 測試 test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::test_AALRT_S02_2_existing_loop_ctl_hud_redline_threshold_suites_pass｜tests/test_routing_telemetry_p1_bdd.py:745｜通過｜資料模式：fake

### 以 sandbox／real 通過

- 無

### 未通過或核准例外（不計入通過）

- 無

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
