# ControlMonkey P4-M2 验证：按页动作饱和状态机 + 跨轮覆盖账本（2027-01-01）

- 设备：`MLY-LX2`（P525AAN，Android 16 / API 36，root），副屏 Display 2（296x240）
- 依据：Issue #72 评审后 P4-M2（R2 按页动作饱和状态机 + R3 跨轮 coverage.json）
- 引擎：`bin/ControlMonkey.dex` 133,880 B，md5 `2eda2d72e88c3e43737362df84bcae0d`
- 新增：`src/java/controlmonkey/PageActionState.java`、`CoverageLedger.java`
- 修改：`State/NodeOps/Actions/Replay/Fastbot/Engine/Config/Artifacts/NodeOps`、`scripts/run_control_d2.sh`、
  `scripts/run_scenarios_d2.sh`、`scripts/collect_incident_d2.sh`、`tests/java/controlmonkey/SelfTestCore.java`、`tools/run_tests.sh`、README、`docs/project-guide.md`

## 实现内容

### R2：PageActionState（动作饱和状态机）

- 替代旧 `sTried`（单调度器）：按 `stablePageKey × action kind × 稳定控件键` 记录：
  - `attempts`、`effectCount`、`failCount`、`firstStep`、`lastStep`；
  - 状态：`UNVISITED`（attempts=0）→ `ATTEMPTED`（已试无因果）→ `VALID`（有因果/状态变化）或 `SATURATED`（attempts≥阈值且无 effect）；
  - 跨页隔离；条数上限 `MAX_ENTRIES=2000`。
- 因果判定：Engine 在下一步 `Pages.beginPage` 后调用 `PageActionState.resolvePending(newPageKey, visitedSize, step)`：
  页面键变化或 visited 增长即 `effectCount++`，失败且无变化计 `failCount++`；每步结束 `setPendingResult(ok)`；
  运行结束再结算最后一步。
- 动作分类：`Actions`/`Replay`/`Fastbot` 分别记录 `TAP`/`LONG`/`SWIPE`；`Dialog` TAP；`BACK`/`GESTURE` 单独记录；
  `NodeOps.markElemTried` 兼容为 `NODE`，`triedElem`/`countUntried`/`fbClickBlocked` 均走 `PageActionState` 聚合。
- 加权采样（`PageActionState.weighted`）：`UNVISITED base+8`、有因果 `+2`、`SATURATED` 下限 1 且
  `sCurStep - lastStep >= EPOCH_DECAY_STEPS(100)` 追加 `+2` 周期衰减，避免长跑饱和后失去状态回路压力；
  `summary.json` 输出 `actions` 与 `actionStates{unvisited,valid,attempted,saturated}`。

### R3：CoverageLedger（跨轮覆盖账本）

- `Artifacts.coveragePath()` = `<artifact_dir>/coverage.json`；JSON schema 1：
  `{schema, profile, display_id, pages:[stablePageKey...], actions:[{page,kind,target,attempts,effects,fails,first,last}...]}`；
  `MAX_PAGES=500`、`MAX_ACTIONS=PageActionState.MAX_ENTRIES=2000`，超限截断；
- `CoverageLedger.load()` 按页/动作合并回 `sPages` 与 `PageActionState`（保留 `transitions.txt` 独立兼容）；
- `Config` 新增 `--coverage-load=on|off`（默认继承 `replay-load`，显式值优先）与 `--coverage-save=on|off`（默认 on）；
  `Engine` 启动加载、结束保存；
- 脚本修复（评审陷阱 7）：`run_control_d2.sh` 清理改为按文件精确操作，只删除本轮一次性产物
  `pages/`、`summary.json`、`dialogs.json`、`steps.jsonl`、`scenario_report.json`；`REPLAY_LOAD=0` 才删 `transitions.txt`，
  `COVERAGE_LOAD=0` 才删 `coverage.json`，因此支持 `--coverage-load=1 --replay-load=0` 保留上一轮覆盖账本；
  `run_scenarios_d2.sh` 透传 `--coverage-load/--coverage-save`；`collect_incident_d2.sh` 拉取 `coverage.json`。

## 验证结果

### 自动测试

- `./tools/run_tests.sh host`：`HOST_TESTS_OK checks=558` + `STP_DRYRUN_OK` 通过；
  新增 `testP4ActionStateAndLedger` 覆盖 attempt/effect/fail 迁移、saturated/valid 判定、跨页隔离、权重优先级
  （unvisited 30 > valid 21 > saturated 16、epoch decay +2、非零 floor 1）、2000 条上限、ledger JSON 读写/加载/兼容 transitions。
- `./tools/run_tests.sh device`：`SELF_TEST_CORE_OK checks=558`、`DEVICE_TESTS_OK checks=574` 通过。
- `./tools/run_tests.sh e2e`：`HARD_RESET_E2E_OK checks=7` 通过。
- `./tools/run_tests.sh scenario`：设备场景 `8/8` 通过。

### 真机跨轮验证（MLY-LX2）

1. 首次运行 `--steps=6 --replay=off --coverage-load=0 --coverage-save=1`：
   设备端生成 `/data/local/tmp/ControlMonkey/coverage.json`（schema 1，pages/actions 已写入）。
2. 第二轮运行 `--steps=6 --replay=off --replay-load=0 --coverage-load=1 --coverage-save=1`：
   - 清理逻辑在 `replay-load=0` 下未删除 `coverage.json`（文件仍存在）；
   - run1：`coverageLoad=false actions=11 actionStates={valid:3,attempted:8,saturated:0} pages=5`；
   - run2：`coverageLoad=true actions=14 actionStates={valid:5,attempted:8,saturated:1} pages=2`——
     `summary.pages` 仅统计本轮页面（不再混入历史页），历史 5 页保留在 `coverage.json` 的 `pages[]`，本轮 `pages/page-1/2.xml` 正常落盘；
   - 加载并合并上一轮动作账本后继续探索，`coverage.json` 条目保留并可追踪 `attempts/effects/fails/first/last`。

## PR #74 评审复核修复

- **P0 因果判定**：`resolvePending` 仅以 `sPendingOk && newPageKey != sPendingPage` 判定 causal（不再使用 `sVisited`，
  `markVisited` 增长不再把每个首次动作误判为 VALID）；新增真实 `markElemAction + markVisited` 调用链 host 测试：
  点击无响应目标保持 ATTEMPTED，达到阈值进入 SATURATED。
- **P1 权重/跨轮衰减**：`weighted()` 先夹紧基础衰减，再叠加状态保底（UNVISITED base+8；VALID `max(4,floor+2)`；
  ATTEMPTED `max(2,floor)`；SATURATED 新鲜 1 / 衰减 `max(3,floor+1)`），移除 `pickCandidate` 重复 `-visitCount*3`；
  跨轮 `lastStep > sCurStep` 视为历史已过期，可立即触发 epoch 衰减；host 新增高 attempts（20）排序与 `lastStep=30000`
  跨轮衰减测试。
- **P1 历史页面隔离**：`CoverageLedger.load()` 不再预填 `State.sPages/sPageLabels`，改为维护 `sHistoricalPages`；
  `buildJson()` 合并当前/历史页（受 500 上限）；当前页 XML 快照与 `summary.pages` 仅统计本轮。
- **P1 恢复清理**：`NodeOps.clearPending()` 同步清 `PageActionState.clearPending()`；`tryWake()`/`hardReset()` 不再把恢复切页
  计作上一步动作效果；`Pages` 内部使用 `clearTransitionPending()` 保留动作结果待结算。
- **P2 账本校验**：`CoverageLedger.load()` 校验 `profile`/`display_id` 与当前 profile 一致，不匹配跳过并 log；
  `attempts/effects/fails` 钳位为非负。
- **P3**：`run_control_d2.sh` 启动横幅增加 `covLoad/covSave`；`monkey_d2_stp.sh` 拉取 `coverage.json`；README 更新
  `sTried`/`buildFastbotPageXml` 旧描述；重新构建 dex 并完成上述真机跨轮复核。

## 边界与后续

- 本 PR 为 P4-M2；P4-M3（steps.jsonl 流式观测 + 离线汇总 CLI + incident 接入）与 P4-M4（Fastbot/heuristic 长跑 A/B + R4 按需 DSL）
  按 Issue #72 评审顺序后续实施。
- `coverage.json` 为有界摘要（500 页/2000 动作），不替代控件 XML/完整动作日志；默认不加载账本（除非 `--replay-load=1` 或显式
  `--coverage-load=1`），避免跨轮行为默认漂移。
