# 紅燈證據（--red）

結論：通過

本報告記錄選定案例的測試在目前 HEAD 全部失敗（紅燈）；只有結論為通過時才附證據區塊。

## 執行資訊

- 指令：python3 /Users/eason/playground/workflow/bdd-acceptance/tools/junit_runner.py --out {junit_dir}/results.xml --pattern test_backlog_health_bdd.py tests
- 開始：2027-01-02T01:06:09.886+08:00
- 結束：2027-01-02T01:06:28.673+08:00
- 測試指令結束碼：1
- HEAD：0db935f9aff3fe8f8b1ed15eec55b95e4647b75f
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
- 執行目錄：/Users/eason/playground/ai-agent-loop-p1/.scratch/ac-runs/b746c293

## 紅燈結果

- AALBH_S01_1｜test_backlog_health_bdd.AalBacklogHealthBddTests::test_AALBH_S01_1_backlog_health_thresholds_and_immutability｜failure｜AssertionError｜'backlog_health' not found in {'as_of': '2026-12-27', 'mode': 'linked', 'ok': True, 'pending_approvals': {'count': 2, 'reason': None, 'state': 'count'}, 'routing_telemetry': {'adopted_route_distribution': None, 'breaker_event_count': None, 'breaker_recommend_count': None, 'downgrade_violations': None, 'event_count': None, 'executed_abort_all_false': None, 'l0_route_distribution': None, 'outcome_count': None, 'reason': 'routing_telemetry_unconfigured', 'state': 'unavailable', 'task_count': None, 'triage_count': None}, 'schema': 'loop-status/1', 'subsystems': {'agent-context': {'available': True, 'conflict_count': 1, 'conflict_reason': None, 'draft_candidate_count': 1, 'memory_lifecycle': 'available', 'memory_source_configured': True, 'rag_available': True, 'reason': None, 'stage': 'As-Is', 'stale_count': 1, 'status': 'available', 'total_entries': 1}, 'kev-harness': {'active_traffic_allowed': False, 'available': True, 'calibration_telemetry': {'abstain_rate': None, 'can_promote': None, 'ece': None, 'ece_max': None, 'human_approved': None, 'recommendation': None, 'sample_count': None, 'state': 'unavailable', 'system1_calls_after_rollback': None}, 'entrypoints_available': True, 'l1_enabled': False, 'node_effective_modes': {'WF-01': 'shadow', 'WF-03': 'shadow', 'WF-08': 'shadow', 'WF-12': 'shadow', 'WF-15': 'shadow'}, 'private_dir_mode': 'unset', 'reason': None, 'stage': 'To-Be/Shadow', 'status': 'shadow'}, 'mcts-dual-system': {'available': True, 'calibration_telemetry': {'abstain_rate': None, 'can_promote': None, 'ece': None, 'ece_max': None, 'human_approved': None, 'recommendation': None, 'sample_count': None, 'state': 'unavailable', 'system1_calls_after_rollback': None}, 'reason': None, 'stage': 'To-Be/Shadow', 'status': 'shadow'}, 'rag-harness': {'available': True, 'data_source_configured': True, 'pending_count': 2, 'pending_state': 'count', 'reason': None, 'stage': 'As-Is', 'status': 'available'}, 'workflow': {'available': True, 'capabilities': {'circuit_breaker': 'available', 'pending_surface': 'available', 'state_gate': 'available', 'triage': 'available'}, 'reason': None, 'stage': 'As-Is', 'status': 'available'}}} : low/status --json: missing backlog_health
- AALBH_S01_2｜test_backlog_health_bdd.AalBacklogHealthBddTests::test_AALBH_S01_2_doctor_default_lightweight_and_nolink_standalone｜error｜KeyError｜'backlog_health'
- AALBH_S01_3｜test_backlog_health_bdd.AalBacklogHealthBddTests::test_AALBH_S01_3_unconfigured_missing_corrupt_fail_safe｜failure｜AssertionError｜64 != 0 : unconfigured/doctor --deep --json: rc=64, stderr=Error: unknown option: --deep

## 發現

- 無

## 證據區塊

```json ac-trace-evidence
{"mode": "red", "run_type": "事後回放", "head": "0db935f9aff3fe8f8b1ed15eec55b95e4647b75f", "spec_path": "docs/acceptance/backlog-health.md", "spec_hash": "a67c47c5e9b43f543205a86baffd10b795f8a239", "approval_version": "v1", "cases": {"AALBH_S01_1": [{"test": "test_backlog_health_bdd.AalBacklogHealthBddTests::test_AALBH_S01_1_backlog_health_thresholds_and_immutability", "result": "failure", "type": "AssertionError", "message": "'backlog_health' not found in {'as_of': '2026-12-27', 'mode': 'linked', 'ok': True, 'pending_approvals': {'count': 2, 'reason': None, 'state': 'count'}, 'routing_telemetry': {'adopted_route_distribution': None, 'breaker_event_count': None, 'breaker_recommend_count': None, 'downgrade_violations': None, 'event_count': None, 'executed_abort_all_false': None, 'l0_route_distribution': None, 'outcome_count': None, 'reason': 'routing_telemetry_unconfigured', 'state': 'unavailable', 'task_count': None, 'triage_count': None}, 'schema': 'loop-status/1', 'subsystems': {'agent-context': {'available': True, 'conflict_count': 1, 'conflict_reason': None, 'draft_candidate_count': 1, 'memory_lifecycle': 'available', 'memory_source_configured': True, 'rag_available': True, 'reason': None, 'stage': 'As-Is', 'stale_count': 1, 'status': 'available', 'total_entries': 1}, 'kev-harness': {'active_traffic_allowed': False, 'available': True, 'calibration_telemetry': {'abstain_rate': None, 'can_promote': None, 'ece': None, 'ece_max': None, 'human_approved': None, 'recommendation': None, 'sample_count': None, 'state': 'unavailable', 'system1_calls_after_rollback': None}, 'entrypoints_available': True, 'l1_enabled': False, 'node_effective_modes': {'WF-01': 'shadow', 'WF-03': 'shadow', 'WF-08': 'shadow', 'WF-12': 'shadow', 'WF-15': 'shadow'}, 'private_dir_mode': 'unset', 'reason': None, 'stage': 'To-Be/Shadow', 'status': 'shadow'}, 'mcts-dual-system': {'available': True, 'calibration_telemetry': {'abstain_rate': None, 'can_promote': None, 'ece': None, 'ece_max': None, 'human_approved': None, 'recommendation': None, 'sample_count': None, 'state': 'unavailable', 'system1_calls_after_rollback': None}, 'reason': None, 'stage': 'To-Be/Shadow', 'status': 'shadow'}, 'rag-harness': {'available': True, 'data_source_configured': True, 'pending_count': 2, 'pending_state': 'count', 'reason': None, 'stage': 'As-Is', 'status': 'available'}, 'workflow': {'available': True, 'capabilities': {'circuit_breaker': 'available', 'pending_surface': 'available', 'state_gate': 'available', 'triage': 'available'}, 'reason': None, 'stage': 'As-Is', 'status': 'available'}}} : low/status --json: missing backlog_health"}], "AALBH_S01_2": [{"test": "test_backlog_health_bdd.AalBacklogHealthBddTests::test_AALBH_S01_2_doctor_default_lightweight_and_nolink_standalone", "result": "error", "type": "KeyError", "message": "'backlog_health'"}], "AALBH_S01_3": [{"test": "test_backlog_health_bdd.AalBacklogHealthBddTests::test_AALBH_S01_3_unconfigured_missing_corrupt_fail_safe", "result": "failure", "type": "AssertionError", "message": "64 != 0 : unconfigured/doctor --deep --json: rc=64, stderr=Error: unknown option: --deep"}]}, "tool": {"path": "/Users/eason/playground/workflow/bdd-acceptance/tools/ac_trace.py", "commit": "a3c70e840fb8f8d8313e72078485fca9ca54b20f", "hash": "2387219ccdf6e7a71a1372792325d8b18cc9857d", "outside_worktree": true}, "external_tools": []}
```

本報告只保證規格、測試清單、本次結果與紅燈證據之間的對照；測試是否真的驗證了預期行為，需由審查核對交付證據。
