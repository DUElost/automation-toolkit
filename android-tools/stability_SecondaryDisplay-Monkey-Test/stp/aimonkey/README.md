# STP / AIMonkey 自定义 bundle（P3-M3b）

本目录是 ControlMonkey 的 STP/aimonkey 兼容入口，不依赖/修改 `aim.jar`，也不包含 RearWake（已由 `ControlMonkey --wake-only` 替代）。
`stp/aimonkey/run.sh` 直接转发到模块统一包装脚本 `scripts/monkey_d2_stp.sh`，可由 STP 平台或本地/CI dry-run 调用。

## 参数映射

| STP/包装参数 | 环境变量 | ControlMonkey / 子脚本映射 |
|---|---|---|
| `--steps=N` / `-s N` | `STP_STEPS` | `--steps=N` |
| `--duration-min=N` / `--runtime-min=N` | `STP_DURATION_MIN` | `--runtime-min=N`；未显式给 steps 时 steps=0（按时间跑） |
| `--seed=N` / `-r N` | `STP_SEED` | `--seed=N` |
| `--decider=heuristic\|fastbot` | `STP_DECIDER` | `--decider=...`（Fastbot 工件仅本地，不随 bundle） |
| `--profile=mly_lx2\|FILE` | `STP_PROFILE` | `--profile=...`（本地文件自动推送设备端） |
| `--events=none\|default\|FILE` | `STP_EVENTS` | `none` 走 `run_control_d2.sh`；否则走 `run_scenarios_d2.sh --catalog=...` |
| `--events-mode=solo\|concurrent` | `STP_EVENTS_MODE` | events 启用时默认 `concurrent`（solo 为固定场景集，忽略步数/时长） |
| `--scenario-ids=a,b` | `STP_SCENARIO_IDS` | `--scenario-ids=a,b` |
| `--scenario-interval-steps=N` | `STP_SCENARIO_INTERVAL` | `--scenario-interval-steps=N`（默认 10） |
| `--throttle-ms=N` | `STP_THROTTLE_MS` | `--throttle-ms=N` |
| `--gesture-pct=N` / `--depth=N` / `--replay=...` / `--empty-retry=N` | 同名 `STP_*` | 透传对应 ControlMonkey 命名参数 |
| `--device=SERIAL` | `STP_DEVICE` / `ANDROID_SERIAL` | 设备选择（多设备时默认按 profile display id 匹配） |
| `--out-dir=DIR` / `--report-dir=DIR` | `STP_REPORT_DIR` | 宿主输出目录（默认 `logs/stp/<run-id>`） |
| `--dry-run` | — | 仅打印映射与子命令，不访问设备/不写产物 |
| `--full-syslogs` / `--no-incident` | — | 是否强制采集原始系统日志 / 关闭平台优先 incident |

## 输出与退出码

- 输出目录：`result.json`、`run.log`、`artifacts/`（`summary.json`/`dialogs.json`/`transitions.txt`/`scenario_report.json`/`pages/`）、
  `incident/`（`incident.json`、`report.md`、平台优先 `raw/`，若启用）。
- 统一日志：`[StpWrapper] ...` + `STP_RESULT run_id=... status=... verdict=... exit_code=...`；`run.log` 保存完整输出。
- 退出码：`0` pass/no_issue/expected_transition；`1` controlmonkey_anomaly/anomaly_candidate 或引擎失败；
  `2` 参数/配置错误；`3` 设备/adb/incident 采集环境错误；`4` confirmed_platform_defect/confirmed_defect。
- 原始日志/incident 包只写入宿主 `logs/` 或 STP 指定的本地输出目录，不提交公开仓库；Fastbot 工件不入库。

## Dry-run 验证（无设备环境）

```bash
./stp/aimonkey/run.sh --dry-run --steps=12 --seed=7 --events=default --events-mode=concurrent \
  --scenario-ids=debug_notify --report-dir=/tmp/stp-dry-run
```

若 STP 平台有自身 dry-run/预检入口，可把 `stp/aimonkey/run.sh --dry-run` 作为前置校验命令；平台侧只需按上表传入参数
并读取 `result.json` / `incident/incident.json`。当前仓库不含 STP 服务端，dry-run 以本脚本输出为准。
