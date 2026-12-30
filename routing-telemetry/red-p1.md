# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：PYTHONDONTWRITEBYTECODE=1 python3 -B /Users/eason/playground/workflow/bdd-acceptance/tools/junit_runner.py --out {junit_dir} --pattern 'test_routing_telemetry_p1_bdd.py' tests
- 開始：2026-12-30T12:25:12.924+08:00
- 結束：2026-12-30T12:25:31.827+08:00
- 測試指令結束碼：1
- HEAD：3061160c5267442c1e3e0cadc0ff691ec85acc04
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
- 執行目錄：/Users/eason/playground/ai-agent-loop-rt-p1/.scratch/ac-runs/f84910a8

## 紅燈結果

- AALRT_S01_1｜test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::test_AALRT_S01_1_loop_ctl_valid_and_empty_routing_telemetry｜failure｜AssertionError｜64 != 0 : cli_valid/status: stderr=Error: unknown option: --routing-telemetry
- AALRT_S01_2｜test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::test_AALRT_S01_2_loop_ctl_four_states_null_and_fail_safe｜failure｜AssertionError｜'routing_telemetry' not found in {'as_of': '2026-12-30', 'mode': 'linked', 'ok': True, 'pending_approvals': {'count': None, 'reason': 'pending_probe_unavailable', 'state': 'unavailable'}, 'schema': 'loop-status/1', 'subsystems': {'agent-context': {'available': False, 'conflict_count': None, 'conflict_reason': 'rag_db_unavailable', 'draft_candidate_count': None, 'memory_lifecycle': 'unavailable', 'memory_source_configured': False, 'rag_available': False, 'reason': 'ac_root_missing', 'stage': 'As-Is', 'stale_count': None, 'status': 'unavailable', 'total_entries': None}, 'kev-harness': {'active_traffic_allowed': False, 'available': False, 'calibration_telemetry': {'abstain_rate': None, 'can_promote': None, 'ece': None, 'ece_max': None, 'human_approved': None, 'recommendation': None, 'sample_count': None, 'state': 'unavailable', 'system1_calls_after_rollback': None}, 'entrypoints_available': False, 'l1_enabled': False, 'node_effective_modes': {'WF-01': 'shadow', 'WF-03': 'shadow', 'WF-08': 'shadow', 'WF-12': 'shadow', 'WF-15': 'shadow'}, 'private_dir_mode': 'unset', 'reason': 'kevh_root_missing', 'stage': 'To-Be/Shadow', 'status': 'unavailable'}, 'mcts-dual-system': {'available': False, 'calibration_telemetry': {'abstain_rate': None, 'can_promote': None, 'ece': None, 'ece_max': None, 'human_approved': None, 'recommendation': None, 'sample_count': None, 'state': 'unavailable', 'system1_calls_after_rollback': None}, 'reason': 'mcts_root_missing', 'stage': 'To-Be/Shadow', 'status': 'unavailable'}, 'rag-harness': {'available': False, 'data_source_configured': False, 'pending_count': None, 'pending_state': 'unavailable', 'reason': 'rag_root_missing', 'stage': 'As-Is', 'status': 'unavailable'}, 'workflow': {'available': False, 'capabilities': {'circuit_breaker': 'unavailable', 'pending_surface': 'unavailable', 'state_gate': 'unavailable', 'triage': 'unavailable'}, 'reason': 'workflow_root_missing', 'stage': 'As-Is', 'status': 'unavailable'}}} : unconfigured: missing routing_telemetry
- AALRT_S02_1｜test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::test_AALRT_S02_1_dashboard_hud_renders_four_states_safely｜failure｜AssertionError｜64 != 0 : available: stderr=Error: unknown option: --routing-telemetry

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "事後回放", "head": "3061160c5267442c1e3e0cadc0ff691ec85acc04", "spec_path": "docs/acceptance/routing-telemetry.md", "spec_hash": "478554ebfe44220702d7ad1a399b10effc87c129", "approval_version": "v1", "cases": {"AALRT_S01_1": [{"test": "test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::test_AALRT_S01_1_loop_ctl_valid_and_empty_routing_telemetry", "result": "failure", "type": "AssertionError", "message": "64 != 0 : cli_valid/status: stderr=Error: unknown option: --routing-telemetry"}], "AALRT_S01_2": [{"test": "test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::test_AALRT_S01_2_loop_ctl_four_states_null_and_fail_safe", "result": "failure", "type": "AssertionError", "message": "'routing_telemetry' not found in {'as_of': '2026-12-30', 'mode': 'linked', 'ok': True, 'pending_approvals': {'count': None, 'reason': 'pending_probe_unavailable', 'state': 'unavailable'}, 'schema': 'loop-status/1', 'subsystems': {'agent-context': {'available': False, 'conflict_count': None, 'conflict_reason': 'rag_db_unavailable', 'draft_candidate_count': None, 'memory_lifecycle': 'unavailable', 'memory_source_configured': False, 'rag_available': False, 'reason': 'ac_root_missing', 'stage': 'As-Is', 'stale_count': None, 'status': 'unavailable', 'total_entries': None}, 'kev-harness': {'active_traffic_allowed': False, 'available': False, 'calibration_telemetry': {'abstain_rate': None, 'can_promote': None, 'ece': None, 'ece_max': None, 'human_approved': None, 'recommendation': None, 'sample_count': None, 'state': 'unavailable', 'system1_calls_after_rollback': None}, 'entrypoints_available': False, 'l1_enabled': False, 'node_effective_modes': {'WF-01': 'shadow', 'WF-03': 'shadow', 'WF-08': 'shadow', 'WF-12': 'shadow', 'WF-15': 'shadow'}, 'private_dir_mode': 'unset', 'reason': 'kevh_root_missing', 'stage': 'To-Be/Shadow', 'status': 'unavailable'}, 'mcts-dual-system': {'available': False, 'calibration_telemetry': {'abstain_rate': None, 'can_promote': None, 'ece': None, 'ece_max': None, 'human_approved': None, 'recommendation': None, 'sample_count': None, 'state': 'unavailable', 'system1_calls_after_rollback': None}, 'reason': 'mcts_root_missing', 'stage': 'To-Be/Shadow', 'status': 'unavailable'}, 'rag-harness': {'available': False, 'data_source_configured': False, 'pending_count': None, 'pending_state': 'unavailable', 'reason': 'rag_root_missing', 'stage': 'As-Is', 'status': 'unavailable'}, 'workflow': {'available': False, 'capabilities': {'circuit_breaker': 'unavailable', 'pending_surface': 'unavailable', 'state_gate': 'unavailable', 'triage': 'unavailable'}, 'reason': 'workflow_root_missing', 'stage': 'As-Is', 'status': 'unavailable'}}} : unconfigured: missing routing_telemetry"}], "AALRT_S02_1": [{"test": "test_routing_telemetry_p1_bdd.AalRoutingTelemetryP1BddTests::test_AALRT_S02_1_dashboard_hud_renders_four_states_safely", "result": "failure", "type": "AssertionError", "message": "64 != 0 : available: stderr=Error: unknown option: --routing-telemetry"}]}, "tool": {"path": "/Users/eason/playground/workflow/bdd-acceptance/tools/ac_trace.py", "commit": "10e02df3b0f1a52b958e9f4756825cf8e5e51320", "hash": "2387219ccdf6e7a71a1372792325d8b18cc9857d", "outside_worktree": true}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
