# 交接紀錄：loop-ctl-wave2-telemetry-p1（第 2 輪修正）

- **一句話結論**：已完成 `review-p1-r1.md` 三項阻塞修正與驗收並推送遠端，最新 SHA 為 `468129a053eb582f4f2ffdb95ad21ebcdb2996b6`。
- **關鍵事實**：
  1. 僅修改 `scripts/loop-ctl.sh` 與 `tests/test_loop_ctl.sh`（commit `468129a053eb582f4f2ffdb95ad21ebcdb2996b6`，未含任何其他檔案）。
  2. **阻塞 1（數值溢位降級）**：`_extract_opt_float()` 與 `_probe_calibration_telemetry()` 捕捉 `(ValueError, OverflowError, TypeError)` 並統一降級為 `state: "unknown"`、所有遙測欄位 `None`；`SC-10h` 補上 `ece: 10**400` 回歸案例。
  3. **阻塞 2（消除目錄檢查與開檔間 TOCTOU）**：改由 `os.open(priv_dir, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)` 取得 `priv_fd`，再以 `_open_calibration_report_fd(priv_fd)` 逐層 `dir_fd` 開啟子目錄與目標檔（`O_NOFOLLOW`）、`os.fstat(file_fd)` 驗證一般檔案且 `<= 1 MiB`、`os.fdopen(file_fd, "r", encoding="utf-8")` 讀取，並於 `finally` 關閉所有 fd；`SC-10h` 補上中間目錄 symlink（`.private/reports` 指向外部目錄）拒讀降級測試。
  4. **阻塞 3（本機實測 `status --json` 證據）**：本機執行 `bash scripts/loop-ctl.sh status --json`（exit 0），確認 `agent-context.reason == null`、`agent-context.total_entries == 8`、`rag-harness.pending_state == "zero"`，且無 `/Users/` 路徑外洩。
  5. **驗收全過**：`bash -n`（exit 0）、`bash tests/test_loop_ctl.sh`（exit 0，112 passed, 0 failed；帶 `LOOP_CTL_AC_PYTHON` 為 115 passed, 0 failed）。

- **目前狀態**：待第 2 輪審查（分支：`feat/loop-ctl-wave2-telemetry-p1`，最新 SHA：`468129a053eb582f4f2ffdb95ad21ebcdb2996b6`）
- **基準起點**：`loop-ctl-wave2-telemetry-base-v1`（`c073ce7ac0417a6f0f2dac2b3621d10f3d1252d0`）
- **相關連結**：規劃書 `loop-ctl-wave2-telemetry-plan-v1` ｜ 上輪審查 `/Users/eason/playground/ai-agent-loop-records/loop-ctl-wave2-telemetry/review-p1-r1.md` ｜ 交接檔 `/Users/eason/playground/ai-agent-loop-records/loop-ctl-wave2-telemetry/handoff-p1.md`

## 1. 第 2 輪變更摘要
- `scripts/loop-ctl.sh`：
  - `_extract_opt_float()` 捕捉 `(ValueError, OverflowError, TypeError)` 轉為 `ValueError`，`_probe_calibration_telemetry()` 亦對 `(ValueError, OverflowError, TypeError)` 統一回傳 `_empty_calibration_telemetry("unknown")`。
  - `_open_calibration_report_fd(priv_fd)` 與 `_probe_calibration_telemetry()` 以 `dir_fd` 逐層開啟目錄（`O_RDONLY | O_DIRECTORY | O_NOFOLLOW`）與檔案（`O_RDONLY | O_NOFOLLOW`），以 `(st_dev, st_ino)` 確認 `priv_fd` 非 `repo_root`，以 `os.fstat(file_fd)` 驗證一般檔案與 1 MiB 上限後透過 `os.fdopen(file_fd, "r", encoding="utf-8")` 讀取，並於 `finally` 釋放所有開啟的 fd。
- `tests/test_loop_ctl.sh`：
  - 新增 `SC-10h`：驗證 `ece: 10**400` 與中間目錄 symlink（`.private/reports` 指向含有效報告之外部目錄）均回傳 exit 0、stderr 為空、`calibration_telemetry.state == "unknown"` 且全欄位為 `None`。

## 2. 本機實測 `bash scripts/loop-ctl.sh status --json` 輸出證據（已確認無 `/Users/` 外洩）
```json
{
  "as_of": "2026-12-29",
  "mode": "linked",
  "ok": true,
  "pending_approvals": {"count": 0, "reason": null, "state": "zero"},
  "schema": "loop-status/1",
  "subsystems": {
    "agent-context": {
      "available": true,
      "conflict_count": 0,
      "draft_candidate_count": 0,
      "memory_lifecycle": "available",
      "reason": null,
      "stage": "As-Is",
      "stale_count": 6,
      "status": "available",
      "total_entries": 8
    },
    "kev-harness": {
      "available": true,
      "calibration_telemetry": {
        "abstain_rate": null,
        "can_promote": null,
        "ece": null,
        "ece_max": null,
        "human_approved": null,
        "recommendation": null,
        "sample_count": null,
        "state": "unavailable",
        "system1_calls_after_rollback": null
      },
      "l1_enabled": false,
      "private_dir_mode": "unset",
      "reason": null,
      "stage": "To-Be/Shadow",
      "status": "shadow"
    },
    "mcts-dual-system": {
      "available": true,
      "calibration_telemetry": {
        "abstain_rate": null,
        "can_promote": null,
        "ece": null,
        "ece_max": null,
        "human_approved": null,
        "recommendation": null,
        "sample_count": null,
        "state": "unavailable",
        "system1_calls_after_rollback": null
      },
      "reason": null,
      "stage": "To-Be/Shadow",
      "status": "shadow"
    },
    "rag-harness": {
      "available": true,
      "pending_count": 0,
      "pending_state": "zero",
      "reason": null,
      "stage": "As-Is",
      "status": "available"
    },
    "workflow": {
      "available": true,
      "capabilities": {
        "circuit_breaker": "available",
        "pending_surface": "available",
        "state_gate": "available",
        "triage": "available"
      },
      "reason": null,
      "stage": "As-Is",
      "status": "available"
    }
  }
}
```
- **唯讀沙盒差異說明**：若在唯讀沙盒環境執行 `status --json`，因沙盒阻擋存取 `~/.claude/docs/memories/approved` symlink 及預設家目錄資源，`agent-context` 會回報 `exit_3`（或 `unknown_exit_1`），`rag-harness` 會回報 `staging_dir_unavailable`；此為沙盒權限邊界所致，基準 SHA 亦同，非本次變更新增之回歸。

## 3. 已驗證／未驗證
- **已驗證**（受測 SHA：`468129a053eb582f4f2ffdb95ad21ebcdb2996b6`）：
  - `/bin/bash -n scripts/loop-ctl.sh tests/test_loop_ctl.sh` → exit 0
  - `bash tests/test_loop_ctl.sh` → exit 0（112 passed, 0 failed；未設 `LOOP_CTL_AC_PYTHON` 時略過 `SC-09`）
  - `LOOP_CTL_AC_PYTHON=/Users/eason/.cache/agent-context-py314-venv/bin/python bash tests/test_loop_ctl.sh` → exit 0（115 passed, 0 failed）
  - `bash scripts/loop-ctl.sh status --json` → exit 0，`pending_approvals.state == "zero"`、`rag-harness.pending_state == "zero"`、`agent-context.reason == null`、`agent-context.total_entries == 8`、零 `/Users/` 外洩
- **未驗證**：
  - 跨倉整合驗收（`tests/test_wave1_integration.sh`、`tests/e2e/run.sh`）→ 依工作流留待整合者於合併階段分支後執行。

## 4. 下一步
1. 整合者針對受審 SHA `468129a053eb582f4f2ffdb95ad21ebcdb2996b6` 呼叫唯讀審查者執行第 2 輪審查（基準為 `c073ce7ac0417a6f0f2dac2b3621d10f3d1252d0`）。
