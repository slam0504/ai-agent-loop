# Plan: docs-readme-wave2-sync

- **Topic**: `docs-readme-wave2-sync`
- **Base**: `origin/main` (`8e18ef4`)
- **目標**：同步 `ai-agent-loop/README.md` 與最新已合入 `main` 的三項變更：`loop-ctl.sh` Wave 2 校準遙測（`calibration_telemetry`）與 `~/.local/share/rag-harness/staging` 預設探測、跨倉測試可攜式 `AC_PYTHON` 解析，以及 `mcts-dual-system` `active` 模式 `--promotion-report` 強制晉升閘門。
- **範圍（單一階段 `p1`）**：
  - 允許修改檔案：`README.md`
  - 禁止修改檔案：`docs/**`、`scripts/**`、`tests/**` 及其他檔案。
- **自動化驗收指令**：
  - `bash tests/test_docs_architecture_contract.sh`
  - `bash tests/test_docs_install_flow.sh`
  - `! grep -n '/Users/' README.md`
