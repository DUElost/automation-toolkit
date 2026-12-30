# ControlMonkey P3-M3b 验证：STP / AIMonkey 包装（2026-12-30）

- 设备：`MLY-LX2`（Android 16 / API 36，root；`sprd_uniview` 平台探测生效），副屏 logical display id = 2（296x240）
- 分支/基线：`main@2644242`（PR #69 合入后）；依据 Issue #65 P3-M3b
- 引擎：复用 `bin/ControlMonkey.dex` 116,188 B，md5 `094fd297d3cd3184f2715450344617d7`（本阶段无 Java 引擎改动）
- 新增：`scripts/monkey_d2_stp.sh`、`stp/aimonkey/{run.sh,bundle.json,README.md}`
- 修改：`scripts/run_scenarios_d2.sh`（`--runtime-min/--gesture-pct/--depth/--replay/--empty-retry` 透传、预授权、`CM_AUTO_INCIDENT=0`
  支持以避免包装内重复采集）、`tools/run_tests.sh`（host 增加 `STP_DRYRUN_OK`）、README、`docs/project-guide.md`

## 实现内容

### 1. STP 参数映射（`scripts/monkey_d2_stp.sh`）

| STP/包装参数/环境变量 | 映射到子脚本/ControlMonkey |
|---|---|
| `--steps/-s/STP_STEPS` | `--steps=N` |
| `--duration-min/--runtime-min/--minutes/STP_DURATION_MIN` | `--runtime-min=N`；显式时长且未给 steps 时 `steps=0` 按时间跑 |
| `--seed/-r/STP_SEED` | `--seed=N` |
| `--decider/--ai/STP_DECIDER` | `--decider=heuristic|fastbot` |
| `--profile/STP_PROFILE` | `--profile=<mly_lx2|FILE>` |
| `--events=none|default|FILE/STP_EVENTS` | `none`→`run_control_d2.sh`；其它→`run_scenarios_d2.sh --catalog=...` |
| `--events-mode=solo|concurrent/STP_EVENTS_MODE` | events 默认 `concurrent`；`solo` 固定场景集（忽略步数/时长） |
| `--scenario-ids/STP_SCENARIO_IDS`、`--scenario-interval-steps` | `run_scenarios_d2.sh` 对应参数 |
| `--throttle-ms/STP_THROTTLE_MS`、`--gesture-pct`、`--depth`、`--replay`、`--empty-retry` | 对应 ControlMonkey 命名参数 |
| `--device/--serial/-d/STP_DEVICE/ANDROID_SERIAL` | 设备选择（多设备按 profile display id 匹配） |
| `--out-dir/--report-dir/STP_REPORT_DIR` | 宿主输出目录（默认 `logs/stp/<run-id>`） |
| `--dry-run` | 仅打印映射与解析命令，不访问设备/不写产物 |
| `--full-syslogs` / `--no-incident` | incident 是否强制原始系统日志 / 关闭 |

- 自动行为：选择/export 设备 → 子脚本 md5 推送 dex/profile/scenarios → 预授权副屏应用权限（`run_control_d2.sh` 原有、
  `run_scenarios_d2.sh` 新增）→ 设置不休眠 → `--wake-only` 唤醒 → 运行（events 并发/引擎）→ 拉取
  `artifacts/{summary.json,dialogs.json,transitions.txt,scenario_report.json,pages/}` → 调用 `collect_incident_d2.sh`
  以平台优先模式生成 `incident/{incident.json,report.md,raw/}`（传入 run 开始 epoch 与 `run.log` 作为 steps log；
  包装内设置 `CM_AUTO_INCIDENT=0` 禁止子运行器重复采集）。
- `stp/aimonkey/run.sh` 转发到 `scripts/monkey_d2_stp.sh`；`stp/aimonkey/bundle.json` 声明资源/参数/输出/退出码/device launch；
  `stp/aimonkey/README.md` 提供 STP 接入与 dry-run 命令。无 `aim.jar`/`RearWake` 依赖，Fastbot 工件不随 bundle。

### 2. 统一日志 / 输出 / 退出码

- 日志：`[StpWrapper] ...` 行 + 末行 `STP_RESULT run_id=... status=... verdict=... exit_code=... report_dir=...`；全部同时写入 `run.log`。
- 输出：`result.json`（schema 1：run_id/status/exit_code/profile/display_id/decider/steps/runtime_min/throttle_ms/gesture_pct/depth/seed/
  events/events_mode/scenario_ids/scenario_interval_steps/run_rc/incident_rc/verdict/run_log/artifacts_dir/incident_dir/out_dir）、
  `run.log`、`artifacts/`、`scenario_report.json`（events）、`incident/`。
- 退出码：`0`=pass/no_issue/expected_transition；`1`=controlmonkey_anomaly/anomaly_candidate 或引擎失败；
  `2`=参数/配置错误；`3`=设备/adb/incident 采集环境错误；`4`=confirmed_platform_defect/confirmed_defect。

## 验证结果

### 自动测试（当前 dex `094fd297…`）

- `./tools/run_tests.sh host`：`HOST_TESTS_OK checks=439` + `STP_DRYRUN_OK`（dry-run 参数映射、`--steps=12`/`--mode=concurrent` 透传、
  `stp/aimonkey/run.sh` 入口、`--steps=0` 无时长拒绝）。
- `./tools/run_tests.sh device`：`SELF_TEST_CORE_OK checks=439`、`DEVICE_TESTS_OK checks=455` 通过。
- `./tools/run_tests.sh e2e`：`HARD_RESET_E2E_OK checks=7` 通过。

### Dry-run（无设备）

- `./stp/aimonkey/run.sh --dry-run --steps=12 --seed=7 --events=default --events-mode=concurrent --scenario-ids=debug_notify`
  输出 `STP_DRY_RUN ... events=.../scenarios/mly_lx2.json events_mode=concurrent steps=12 runtime_min=0 seed=7 decider=heuristic`
  与解析后的 `run_scenarios_d2.sh ... --steps=12 ... --decider=heuristic --scenario-interval-steps=10 --scenario-ids=debug_notify`；
  `STP_RESULT ... status=dry_run exit_code=0`。
- 纯引擎 dry-run `--duration-min=5` 自动映射 `steps=0 runtime_min=5`；`--steps=0`（无时长）返回参数错误。

### 真机试跑（MLY-LX2）

1. **事件并发场景**：`--run-id=stp-smoke-scenario --steps=12 --throttle-ms=200 --seed=7 --decider=heuristic
   --events=default --events-mode=concurrent --scenario-ids=debug_notify`
   - rc=`0`，`result.json`: `status=pass exit_code=0 verdict=no_issue run_rc=0 incident_rc=0`；
   - 产物：`artifacts/summary.json`、`dialogs.json`、`transitions.txt`、`scenario_report.json`、`pages/page-1..5.xml`；
   - `incident/incident.json`: `platform=sprd_uniview`, `findings=0`, `verdict=no_issue`；
   - `run.log` 末行 `STP_RESULT run_id=stp-smoke-scenario status=pass verdict=no_issue exit_code=0 ...`。
2. **纯引擎**：`--run-id=stp-smoke-engine --steps=5 --throttle-ms=200 --seed=3 --events=none`
   - rc=`0`，`result.json`: `status=pass exit_code=0 verdict=no_issue run_rc=0 incident_rc=0`；
   - `artifacts/{summary.json,dialogs.json,transitions.txt}` 与 `incident/{incident.json,report.md}` 生成，incident findings=0。
3. **失败路径（构造失败场景）**：`--events=<fail_obs catalog> --events-mode=concurrent --steps=8 --scenario-interval-steps=5`
   - rc=`1`，`result.json`: `status=fail exit_code=1 verdict=controlmonkey_anomaly run_rc=1 incident_rc=0`；
   - `run.log` 仅出现 1 次包装采集（`trigger=stp_scenarios_failure`），子运行器自动采集已由 `CM_AUTO_INCIDENT=0` 关闭；
   - `incident/incident.json` finding=`scenario_failure`（disposition=`controlmonkey`, 0.80, evidence=`raw/controlmonkey/scenario_report.json`）。

### 约束检查

- 原始日志/incident/artifacts 仅留 gitignored `logs/stp/` 或调用方输出目录；未提交设备序列号、私有通知文本、Fastbot 工件或平台 tar 包。
- 本仓库/模块无 STP 服务端 dry-run 入口，未调用外部 STP 服务；以 `monkey_d2_stp.sh --dry-run` 与 `stp/aimonkey/run.sh` 本地验证并记录
  接入限制（STP 平台侧可直接调用 `stp/aimonkey/run.sh` 并读取 `result.json`/`incident/incident.json`）。

## PR #70 第 1 轮复核修复

- **P1-1 环境变量读取**：`SCENARIO_IDS="${STP_SCENARIO_IDS:-}"`、`SCENARIO_INTERVAL="${STP_SCENARIO_INTERVAL:-10}"`；help/README/bundle/证据同步补齐；
  host dry-run 断言 `STP_SCENARIO_IDS=debug_notify` 透传 `--scenario-ids=debug_notify` 与 `--scenario-interval-steps=7`。
- **P1-2 时长 0 与 solo 校验**：仅在 `RUNTIME_SET=1 && RUNTIME_MIN>0 && STEPS_SET=0` 时置 `steps=0`，`STP_DURATION_MIN=0` 保留默认
  `steps=200`；`events-mode=solo` 跳过 `steps<=0 && runtime_min<=0` 拦截；host 断言 `STP_DURATION_MIN=0`→`steps=200 runtime_min=0`、
  `--duration-min=5`→`steps=0 runtime_min=5`、solo+`--steps=0` 正常 dry-run。
- **P1-3 out-dir 复用与陈旧 verdict**：非 dry-run 启动前清理 `out/incident`、`out/artifacts`、`out/scenario_report.json`、`out/result.json`；
  校验 `OUT_DIR` 非空/非 `/`；`VERDICT` 仅在 `INCIDENT_RC=0` 且新 `incident.json` 存在时读取，`INCIDENT_RC!=0` 或无报告直接
  `exit_code=3/status=incident_error`。真机复用 `logs/stp/stp-smoke-scenario` 目录复测：旧产物清理、新 `run_id=stp-reuse-test`、
  `status=pass exit_code=0 verdict=no_issue`。
- **P2**：
  - `--display-id` 非空且非负整数校验、`--camera-pkg`/`--profile` 空值拒绝、`--seed` 严格整数校验（拒绝 `-`/`1-2`）；
  - 支持 `--monkey-steps=N`/`--total-steps=N`；
  - `--no-incident` 时 `result.json` 的 `incident_dir`/`incident_report` 置空；
  - `run_scenarios_d2.sh` 注释 `--runtime-min=MIN` 修正；
  - `tools/run_tests.sh host` 增加上述 dry-run 断言（`STP_DRYRUN_OK`）。

## 边界与后续

- STP 实际服务端参数命名/上传协议以 `stp/aimonkey/bundle.json` 和 `stp/aimonkey/README.md` 约定为参数/环境变量入口；若平台已有固定字段，
  可在平台侧适配层做字段到这些参数/环境变量的映射，无需改 ControlMonkey 引擎。
- events `solo` 模式忽略步数/时长/seed/decider（固定场景集），需要时长并发请使用 `events-mode=concurrent`；
  Fastbot 仍要求本地工件放入 `FASTBOT_LOCAL_DIR`（不入库）。
- 后续可在 STP Agent 侧按失败阈值/周期触发同一包装，并将 `result.json` 与脱敏 `incident/report.md` 作为结果上传，完整 raw 仅留执行机。
