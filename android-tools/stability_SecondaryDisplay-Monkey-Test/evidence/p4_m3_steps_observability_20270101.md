# ControlMonkey P4-M3 验证：流式 steps.jsonl + 离线汇总 CLI + 事故取证接入（2027-01-01）

- 设备：`MLY-LX2`（P525AAN，Android 16 / API 36，root），副屏 Display 2（296x240）
- 依据：Issue #72 评审后 P4-M3（R6 每步观测与取证闭环）
- 引擎：`bin/ControlMonkey.dex` 144,740 B，md5 `ebc4ce45bfdc0cb6361c4ef36e0c21f0`
- 新增：`src/java/controlmonkey/StepLog.java`、`StepAnalyzer.java`、`StepSummaryCli.java`、`scripts/summarize_steps_d2.sh`
- 修改：`State/Config/Engine/Artifacts`、`scripts/run_control_d2.sh`、`scripts/run_scenarios_d2.sh`、`scripts/collect_incident_d2.sh`、`scripts/monkey_d2_stp.sh`、`tests/java/controlmonkey/SelfTestCore.java`、`tools/run_tests.sh`、README、`docs/project-guide.md`

## 实现内容

### 1. 流式 `steps.jsonl`（StepLog）

- `StepLog.open(path, sampleEvery, maxBytes)` 使用 `FileOutputStream` + `OutputStreamWriter(UTF-8)` + `BufferedWriter(8192)` 流式追加，
  每次记录不整文件覆写；每 20 条 `flush()`，`close()` 再 flush/close；
- 配置：`--steps-log=on|off`（默认 on）、`--steps-log-sample=N`（默认 1=每步，隔 N 采样）、`--steps-log-max-kb=N`（默认 8192=8MB）；
  达到上限后停止写入并置 `sStepsLogTruncated=true`，不会超过上限；
- 每行字段：`step/action/ok/target/pageStableKey/pageId/nodeCount/unique/newElements/emptyReason/mode`；
  Engine 正常步和 `SKIP_NO_WINDOW` 空窗步均记录（空窗 `emptyReason=off/no_win/no_root`）；
- `summary.json` 新增 `stepsLog/stepsLogLines/stepsLogBytes/stepsLogTruncated`；`run_control_d2.sh` 本轮清理包含 `steps.jsonl`；
  `monkey_d2_stp.sh` 与 `collect_incident_d2.sh` 拉取 `steps.jsonl`。

### 2. 离线汇总 CLI（纯 Java + Json）

- `StepAnalyzer`（纯逻辑）：解析 `steps.jsonl`（跳过非法行），汇总 `total/ok/fail/empty/okRate/emptyReasons`、按页 `steps/ok/fail/empty/
  okRate/firstStep/lastStep/newElements/actions/actionStates`（结合 `coverage.json` 的 action attempts/effects 计算
  valid/attempted/saturated）；输出 `head` 与 `tail`（最近 N 步）轨迹；`StepAnalyzer.buildText` 输出可读摘要；
- `StepSummaryCli`：`--steps=FILE [--coverage=FILE] [--out=FILE] [--format=json|text] [--limit=N]`；
- `scripts/summarize_steps_d2.sh`：宿主脚本（javac 临时目录 + trap 清理）调用 CLI；`tools/run_tests.sh host` 编译并测试纯类。

### 3. 事故取证接入

- `collect_incident_d2.sh` 拉取 `steps.jsonl` 后自动运行 `summarize_steps_d2.sh`，在 incident 目录生成
  `step_summary.json`（含按页有效率/饱和状态/最近 50 步轨迹）与 `step_summary.txt`；
- `monkey_d2_stp.sh` artifacts 拉取列表同步加入 `steps.jsonl`（以及 `coverage.json`）。

## 验证结果

- `./tools/run_tests.sh host`：`HOST_TESTS_OK checks=583` + `STP_DRYRUN_OK` + `STEP_SUMMARY_CLI_OK` 通过；新增 `testP4StepLogAnalyzer` 覆盖：
  - StepLog JSON 行字段/行数状态/采样（每 2 步）/硬上限（120B truncate，bytes<=120）/关闭状态；
  - StepAnalyzer 汇总 total/ok/fail/empty/okRate/pages/actionStates/tail limit 与 text 输出；
  - Config `--steps-log/--steps-log-sample/--steps-log-max-kb` 默认/解析/校验/apply。
- `./tools/run_tests.sh device`：`SELF_TEST_CORE_OK checks=583`、`DEVICE_TESTS_OK checks=599` 通过。
- `./tools/run_tests.sh e2e`：`HARD_RESET_E2E_OK checks=7` 通过。
- 真机 10 步冒烟（`--steps=10 --throttle-ms=150 --steps-log=on --steps-log-sample=1 --steps-log-max-kb=8192`）：
  - 设备端 `/data/local/tmp/ControlMonkey/steps.jsonl` 10 行、2320 B，与 `summary.json stepsLogLines=10/stepsLogBytes=2320/stepsLogTruncated=false` 一致；
  - 采集 incident `logs/incidents/inc-steps-smoke/` 自动生成 `step_summary.json`/`step_summary.txt`：
    `total=10 ok=10 fail=0 empty=0 okRate=100 actionStates={unvisited:0,valid:3,attempted:0,saturated:1} pages=3 tail=10`，
    与 `steps.jsonl`、`summary.json` 计数一致。

## PR #75 评审复核修复

- **P1-1 CLI 输出/读取/参数**：`StepSummaryCli` 改用 `BufferedReader` 流式逐行读取 `steps.jsonl`（空文件 0 行，不整文件 split）；
  无 `--out` 时 stdout 仅输出纯 JSON/文本结果，`STEP_SUMMARY_OK` 仅在写文件时输出到 stdout；`--format` 仅接受 `json|text`，
  `--limit<0`/非数字 exit 2；`summarize_steps_d2.sh` 删除 `ARGS="$*"`，改为 `"$@"` 透传支持空格/特殊字符路径；
  host 新增 `STEP_SUMMARY_CLI_OK` 回归（空格路径、stdout 纯 JSON 可解析、非法 format 拒绝）。
- **P1-2 Engine 弹窗步 newElements**：`visitedBeforeAction` 移到 `if (dlg != 0)` 前，`Actions.popupAct()` 的 visited 增量计入本步。
- **P1-3 空窗页归属**：`SKIP_NO_WINDOW` 固定记录 `pageStableKey=""`、`pageId=0`，不再沿用上一页污染按页统计。
- **P2 观测/工程**：`StepLog` 首次截断打印 `[ControlMonkey] steps log truncated ...`，写异常 catch 同步置 `sStepsLogTruncated=true`；
  文档注明 8h 长跑可用 `--steps-log-max-kb=16384` 或 `--steps-log-sample=2`；`collect_incident_d2.sh` 将 `StepAnalyzer/StepSummaryCli`
  并入同一 `CLASSES` 临时编译目录，单次 javac 后分别生成 JSON/文本 summary，失败保留错误提示。
- **P3**：移除 `StepAnalyzer` 未使用 `pageActionStates`；`buildText` 使用确定性 states 格式化；tail 改 `ArrayDeque` 并处理 `limit=0`；
  删除 `SelfTestCore` 误粘贴的 `sStepsLog*` 重置块；重建 dex 并复测真机 6 步 incident summary：
  `total=6 ok=6 okRate=100 actionStates={valid:3,saturated:1} pages=3 tail=6`。

## 边界与后续

- `steps.jsonl` 默认每步写入（可采样/限额），以 8MB 上限防止写满 `/data/local/tmp`；长跑步数超过上限后会截断并标记 `stepsLogTruncated=true`；
  原始日志/步骤文件仅留设备 artifact 与 gitignored `logs/`，证据只保留脱敏摘要。
- 本 PR 为 P4-M3；P4-M4（Fastbot/heuristic 归一化长跑 A/B + R4 按需 ScenarioDevice DSL）按 Issue #72 评审顺序后续实施。
