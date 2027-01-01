# 核准紀錄：ai-agent-loop 總控唯讀堆積健康警示（AALBH） v1

- 版本：v1
- 規格路徑：docs/acceptance/backlog-health.md
- 規格 commit：8627e1f7c021582572e8caa5d65e337b3a1506da
- 規格雜湊：a67c47c5e9b43f543205a86baffd10b795f8a239
- 核准日期：2027-01-02
- 使用者原話：「核准 AALBH v1（8627e1f）」
- 核准範圍：新增 4、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

## 接受的例外

| 案例 ID | 例外種類 | 剩餘風險 |
|---|---|---|

## 本版差異

- 摘要：新增 4、修改 0、移除 0、未變 0；區段變動：開頭、案例展開檢查清單、人工例外申請、索取清單

| 異動 | 項目 | 說明 | 來源 |
|---|---|---|---|
| 新增 | AALBH_S01_1 | 準備低／中／高三組隔離堆積夾具（`pending_count`、`oldest_age_days`、`stale_count`、`conflict_count`、`draft_candidate_count`），分別執行 `loop-ctl.sh status --json` 與 `doctor --deep --json` | 方案 2（候選 B 實測結論） |
| 新增 | AALBH_S01_2 | 測試：(1) 預設 `loop-ctl.sh doctor --json`（不帶 `--deep`）；(2) `loop-ctl.sh doctor --no-link --json` 與 `status --no-link --json` | 方案 2（既有契約相容） |
| 新增 | AALBH_S01_3 | 以未配置來源、不存在 staging 目錄或毀損 JSON 記憶夾具執行 `loop-ctl.sh doctor --deep --json` 與 `status --json` | 方案 2（L0 非阻塞紅線） |
| 新增 | AALBH_S02_1 | 執行既有測試套件 `tests/test_loop_ctl.sh`、`tests/test_redline_invariants.sh`、`tests/test_threshold_sync.sh`、`tests/test_docs_architecture_contract.sh` | 方案 2（回歸防退化） |
| 區段新增 | 區段：開頭 | 不影響案例指紋 | 初版建置 |
| 區段新增 | 區段：案例展開檢查清單 | 不影響案例指紋 | 初版建置 |
| 區段新增 | 區段：人工例外申請 | 不影響案例指紋 | 初版建置 |
| 區段新增 | 區段：索取清單 | 不影響案例指紋 | 初版建置 |

## 指紋表

| 項目 | 指紋 | 狀態 | 核准於 |
|---|---|---|---|
| AALBH_S01_1 | 9590811c8c56497ab1e2d2a01046034670620b31a02a0aeb2bd300c9d87a911f | 有效 | v1 |
| AALBH_S01_2 | cd8b47fa69dc20ac5c6d1644975bd3a81ab0cf6f996c63af0e72ec53fad6df92 | 有效 | v1 |
| AALBH_S01_3 | 3e18b1b0a9f021a83357e80a56f00b6ef2daca12253c6c02a9fb32802aeeda31 | 有效 | v1 |
| AALBH_S02_1 | 4af6afe4edc78e2739db62b5c8d7b3630ac94c933107208d13632172d158b730 | 有效 | v1 |
| 區段：開頭 | 242ed0a0ecbfef9741b54069f970dc1c9153d2a218365e73d9c87646fc6e847b | 有效 | v1 |
| 區段：案例展開檢查清單 | 2b7e6a4a19cfbdf9261524ebe1c36186359f04f436a099b660404f1bdc5510e1 | 有效 | v1 |
| 區段：人工例外申請 | ee5a7cd22f00fc36baa7315e1f84824c87342c8698b20e1d7b9b4d66ae417014 | 有效 | v1 |
| 區段：索取清單 | 69a64d9987f7c816188d0c5f9af9a37fb7b02cecc1825fa4a1badb40ffce99d2 | 有效 | v1 |
