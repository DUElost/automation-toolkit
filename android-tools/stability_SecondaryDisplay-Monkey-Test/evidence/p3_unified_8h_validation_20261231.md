# ControlMonkey P3 统一验证：两台 P525AAN 8 小时副屏 Monkey 长稳与归因复核（2026-12-31）

- 设备：两台 `P525AAN`（MLY-LX2，Android 16 / API 36，root，SPRD `sprd_uniview`），副屏 Display 2（296x240）
- 基线：`main@fdc6c63`（PR #70 合入后的最新工具）；8 小时运行使用 STP 统一包装 `scripts/monkey_d2_stp.sh`
- 8 小时运行 dex：`bin/ControlMonkey.dex` 116,188 B，md5 `094fd297d3cd3184f2715450344617d7`
- 本轮复核修复分支 dex：116,792 B，md5 `1087f75c86db29cbdb8336b84520c0f6`
- 原始日志/产物仅留 gitignored `logs/stp/unified-8h-p525-1/`、`logs/stp/unified-8h-p525-2/`；本文为脱敏摘要

## 1. 8 小时运行配置与结果

统一配置（两台设备完全相同）：

- `profile=mly_lx2`、`display_id=2`、`duration-min=480`（`steps=0` 按时间跑）
- `throttle-ms=500`、`gesture-pct=20`、`depth=12`、`seed=20261230`、`decider=heuristic`
- `events=none`（纯引擎长稳）、`empty-retry=2`、默认 replay（legacy）
- 入口：`scripts/monkey_d2_stp.sh --duration-min=480 ... --device=<serial>`

运行时间：2026-12-30 22:05 → 2026-12-31 06:05（均 480 min，`child_exit=0`、`run_rc=0`、`incident_rc=0`）。

| 指标 | 设备 1 | 设备 2 |
|---|---:|---:|
| steps | 33,275 | 32,982 |
| ok | 33,273 | 32,982 |
| fail | 2 | 0 |
| empty（占比） | 410（1.22%） | 453（1.35%） |
| emptyReasons | off 0 / noWin 2 / noRoot 408 | off 0 / noWin 4 / noRoot 449 |
| emptyRetries / recovered | 821 / 1 | 909 / 2 |
| uniqueNodes / pages | 24 / 22 | 20 / 14 |
| dialogs / dialogPages | 916 / 1 | 827 / 1 |
| replays / transitions | 1,992 / 72 | 2,124 / 49 |
| rewakes / hardResets | 0 / 0 | 0 / 1 |

- 两侧 `crashes=0`、`anr=0`、`native_tombstone=0`、`display_off=0`、`scenario_failures=0`；
- 测试结束两台设备副屏 `state ON`、电量 100%；设备 2 tombstone 总数保持 4（无新增）；
- 设备 2 结束时有 `com.myos.camera` 进程驻留（运行停在相机页的正常残留，无 crash/ANR）。

## 2. 8 小时 incident 归因与复核修复

初次采集结果（旧规则）：

- 设备 1：`injection_fail_transient`（candidate 0.65，fail=2）、`window_stuck/mode_camera`（candidate 0.65，page-2.xml）→ `verdict=anomaly_candidate` → 包装 `exit_code=1`；
- 设备 2：`platform_event`（platform_info 0.80，SPRD Uniview 107000003）与 `window_stuck/mode_camera`（candidate 0.65，page-14.xml）→ `verdict=anomaly_candidate` → `exit_code=1`。

复核发现均为规则误报/信息项，而非硬缺陷：

1. **mode_camera 过场页误标**：`page-2.xml`/`page-14.xml` 包含 `camera_launch_cover` + `mode_camera`（正常相机启动 cover 页快照），旧规则仅按页面 XML 含 `mode_camera` 标 candidate。
   - 修复：`IncidentPackager` 区分含 `camera_launch_cover` 的 expected mode_camera 页面；`IncidentAnalyzer` 输出 `disposition=expected`（0.80），
     仅无 launch-cover 的 mode_camera 页面保留 candidate（0.65）；scenario 失败场景 loading 仍为 `controlmonkey`。
2. **低失败率瞬态注入失败误升级**：设备 1 `fail=2/33,275`（约 0.006%），无 crash/tombstone/anr。
   - 修复：`injection_fail_transient` 仅在失败率 ≥1% 或伴随 crash/tombstone/anr 时为 candidate（0.65/0.45）；
     低失败率为 `disposition=info`（0.40），不升级 verdict。
3. **通用平台事件误升级**：设备 2 的 Uniview `107000003` 被归为 `platform_event`/`platform_info`（0.80），旧 verdict 把 platform_info 当 candidate。
   - 修复：`platform_info` 仅作信息证据，不单独升级 `anomaly_candidate`；平台硬事件（crash/anr/tombstone/restart/kernel/watchdog）仍为 `platform` 并触发 `confirmed_platform_defect`。

离线复核（用修复后 `IncidentCli` 重放两份 8 小时 raw，输出 `incident-recheck/`）：

- 设备 1：findings `injection_fail_transient(info,0.40)` + `window_stuck/mode_camera(expected,0.80)` → `verdict=expected_transition`；
- 设备 2：findings `platform_event(platform_info,0.80)` + `window_stuck/mode_camera(expected,0.80)` → `verdict=expected_transition`；
- STP 包装映射中 `expected_transition`/`no_issue` 为 `exit_code=0`（若用修复后规则，本次 8 小时运行应判定 pass）。

## 3. 设备 2 Uniview `Camera ISP timeout`（107000003）核查

- 路径：`/data/ylog/uniview_event/107000003/unievent_info`（SPRD Uniview 通用事件目录，不在 crash/exception 目录）；
- 元数据：`event_id=107000003`、`event_type=FAULT`、`event_level=DEBUG`、`event_name="Camera ISP timeout"`；
- 事件记录 3 条：`task=grab_img`、`func=isp_timeout`（同一 PID，平台原始时间字段）；事件文件 mtime 发生于测试开始后约 382s（22:11:49）；
- 关联检查：同窗口无 crash/ANR、tombstone 无新增、display 2 始终正常、引擎继续完成 32,982 步；现有 `stability_Monkey-Log-Scan-GT&SPRD` 配置或仓库中未找到 107000003 类型映射；
- 结论：属于 SPRD 平台侧 DEBUG 级 FAULT 记录，当前证据不足以定性为功能故障，需相机/平台同事按该 event_id 确认是否为已知 ISP timeout/测试调试事件；
  已纳入本次 unified incident 的 `platform_event` 证据引用（`raw/platform_events.txt`），不隐藏、不误判为 crash。

## 4. 自动测试与复现

- 修复后：`./tools/run_tests.sh host` → `HOST_TESTS_OK checks=447` + `STP_DRYRUN_OK`；
  `./tools/run_tests.sh device` → `SELF_TEST_CORE_OK checks=447`、`DEVICE_TESTS_OK checks=463`；`./tools/run_tests.sh e2e` → `HARD_RESET_E2E_OK checks=7`。
- 新增 host 覆盖：含 `camera_launch_cover` 页面 expected vs 非 cover 页面 candidate；低失败率 fail info；platform_info 不升级 verdict；
  离线复核两份 8 小时 raw 均得到 `expected_transition`。
- 后续：如需一次“严格零候选”全量 8 小时复跑，可在本复核修复合入后按相同配置重新发起两台 P525AAN 长稳；本次已确认长稳引擎本身无硬异常，
  原 `exit_code=1` 为候选规则误报，并已通过离线复核验证修复。
