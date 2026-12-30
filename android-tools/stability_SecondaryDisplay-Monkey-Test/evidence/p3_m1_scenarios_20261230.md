# ControlMonkey P3-M1 验证：外部事件场景注入器（2026-12-30）

- 设备：`MLY-LX2`（Android 16 / API 36，root），副屏 logical display id = 2（296x240）
- 分支/基线：`main@18c3856`（PR #67 合入后）；依据 Issue #65 P3-M1
- 探测依据：`evidence/p3_secondary_mode_probe_20261228.md`（Step 0 只读探测）
- 引擎：`bin/ControlMonkey.dex` 90,612 B，md5 `c801750f09d09a0225dde9d64828fe3e`（Java 源码构建）
- 新增：`scenarios/mly_lx2.json`、`scripts/run_scenarios_d2.sh`、`tools/run_tests.sh scenario`、
  `src/java/controlmonkey/{Json,ScenarioObservation,ScenarioJudge,ScenarioCatalog,ScenarioReport,ScenarioDevice,ScenarioConductor}.java`
- 修改：`Config`（`--scenarios/--scenario-ids/--scenario-interval-steps/--scenario-report`）、`Engine`（模式 B 接入）、
  `run_control_d2.sh`（`--scenarios` 等参数透传与本地 JSON 推送）、`tools/run_tests.sh`、README、`docs/project-guide.md`

## 实现内容

### 1. 场景配置与运行器（模式 A / B）

- 配置 `scenarios/mly_lx2.json`：8 个场景，字段 `id/description/inject/observe/cleanup/timeout_ms/hold_ms/expect_recovery/modes`（`modes` 可选，默认两种模式）。
- 命令 DSL：`sh:<命令>`、`click:<文本/desc>`（跨 display 查找可点击节点并 `ACTION_CLICK`，不依赖坐标）、`sleep:<ms>`、`wake`（profile 唤醒广播）、`swipeup`（窗口内上滑，用于退出瞬态提示）。
- 观测谓词：`on`、`wins`、`nodes`（支持比较符）、`battery`、`pkg`、`text`、`desc`、`rid`、`page`、`loading`、`log`（相对注入前日志快照的新增匹配）。
- 模式 A（solo，默认）：`resetBaseline`（hardReset 关闭相机/清触点 + 等待监听态基线）→ inject → 轮询 observe 至 timeout → cleanup → 等待恢复基线
  （严判 display on、wins>0、非 loading、pageKey 与基线一致）→ crash/tombstone/residual 检查 → 写报告。
- 模式 B（concurrent）：Engine 通过 `ScenarioConductor` 在 `--scenario-interval-steps` 步间隔注入场景（每次注入前重置到监听态基线以保证可复现），
  `hold_ms` 期间引擎继续执行步进；输出 `[Scenario] step=.. id=.. phase=inject|observe|cleanup ok=..` 标记，报告记录
  `inject_step/cleanup_step/new_pages_during/new_elements/fails_during/empties_during/events[]`，不隐藏事件期间 fail/空窗统计。
- `mode_camera` 过场页：`ScenarioJudge.isModeCamera` 显式识别 `com.android.externaldisplay:id/mode_camera`（nodes=5）并记入 `loading_seen`
  （camera_preview 场景实测 `loading=true`）。
- 安全与清理：`ScenarioDevice` 使用 `try/finally` 执行 cleanup；脚本 `trap EXIT` 额外兜底 `cmd battery reset`、触点 CANCEL、
  `CAMERA_PREVIEW_CLOSE` / `WALLPAPER_PICKER_CLOSE` 广播；原始报告拉取到 gitignored `logs/` 或 `build/`，不入库。
- 宿主单测：`Json` 解析/转义、场景配置校验/过滤、谓词匹配（含 log 基线差/battery）、`mode_camera` 判定、恢复判定、
  new elements/new page、报告 JSON 生成与回读、`Config` 新参数（host checks 302→369，device 324→385）。

### 2. 设备场景清单（`scenarios/mly_lx2.json`）

| id | 外部事件注入 | 观测要点 | 清理/恢复 | 模式 A 新增元素数 |
|---|---|---|---|---|
| `debug_notify` | MainActivity 点击 `Simulate notification (debug)` | `desc=App icon`, `text=调试通知` | `swipeup` + BACK + wake | 4（notify_icon/notify_title/notify_preview/clock） |
| `debug_sms` | MainActivity 点击 `Simulate SMS` | `desc=App icon`, `text=Notification title` | `swipeup` + BACK + wake | 4（sms_icon/sms_title/sms_preview/clock） |
| `debug_call` | MainActivity 点击 `Simulate incoming call` | `text=Incoming call`, `desc=Hang up call` | 点击 `Hang up` + `swipeup` + BACK + wake | 5（call_name/btn_hangup/btn_answer 等） |
| `debug_music` | MainActivity 点击 `Music mode` | `desc=Album artwork`, `text=Unknown Track` | `TP touch test` → `Exit factory test` + BACK + wake | 7（music_artwork/title/artist/btn_prev/play_pause/next 等） |
| `camera_preview` | 广播 `CAMERA_PREVIEW_OPEN` | `log=camera preview open`, `loading=true` | 广播 `CAMERA_PREVIEW_CLOSE` + sleep 2000 + wake | 0（`mode_camera` loading 页 `loading_seen=true`） |
| `wallpaper_picker` | 广播 `WALLPAPER_PICKER_OPEN` | `on=true`, `nodes=0`（Presentation 隐藏） | 广播 `WALLPAPER_PICKER_CLOSE` + sleep 800 + wake | 0 |
| `battery_level_16` | `cmd battery set level 16` | `battery=16`（壁纸状态栏同步显示 `Battery 16 percent`） | `cmd battery reset` + sleep 800 + wake | 1（Battery 16 percent） |
| `battery_low_15` | `cmd battery set level 15` | `battery=15`, `on=false`, `wins=0`（lowBatterySoftOff） | `cmd battery reset` + sleep 1200 + wake | 0（display 2 软灭屏） |

> 说明：真实第三方通知/来电/SMS/音乐受通知白名单、无 SIM、无活跃 MediaSession 限制（见 Step 0 探测证据），
> 本批使用 ROM 自带 MainActivity 调试入口/广播/电量命令作为可重复代理；未引入真实隐私通知文本。

## 验证结果

### 自动测试（最终 dex `c801750f…`）

- `./tools/run_tests.sh host`：`HOST_TESTS_OK checks=369` 通过。
- `./tools/run_tests.sh device`：`SELF_TEST_CORE_OK checks=369`、`DEVICE_DISPLAY_ON=true SIZE=296x240`、`DEVICE_TESTS_OK checks=385` 通过。
- `./tools/run_tests.sh e2e`：`HARD_RESET_E2E_OK checks=7` 通过。

### 模式 A（solo）全量 8 场景（脚本拉取报告 `logs/scenario_report_final.json`）

- `SUMMARY mode=A total=8 ok=8 failed=0`；`summary={total:8, ok:8, failed:0, observed:8, recovered:8, new_pages:8, new_elements:21, loading_seen:1, crashes:0, tombstones:0, residual_procs:0}`。
- 8 个场景均：inject/observe/cleanup 成功、恢复基线 `recovered=true`、无新 crash/tombstone、无残留进程；
  `camera_preview` 命中 `loading_seen=true`（mode_camera 过场页），`debug_notify/sms/call/music` 分别新增 4/4/5/7 个页面元素。
- 自定义 profile（`--profile=<本地 properties>`）冒烟 `debug_notify` 通过；筛选 `--scenario-ids` 通过。
- 复核修复后重跑全量 Mode A：`total=8 ok=8`（同上 summary，报告 `logs/scenario_report_review.json`）。

### 模式 B（concurrent）并发场景

- `scripts/run_scenarios_d2.sh --mode=concurrent --steps=85 --scenario-interval-steps=10` 全量 8 场景：
  `[Scenario] SUMMARY mode=B total=8 ok=8 failed=0`；`summary={total:8, ok:8, failed:0, observed:8, recovered:8, new_pages:8,
  new_elements:22, loading_seen:1, crashes:0, tombstones:0, residual_procs:0, fails_during:3, empties_during:5}`；
  引擎 `SUMMARY steps=80 ok=77 fail=3 empty=5 uniqueNodes=11 pages=11 rewakes=1 hardResets=0`（复核修复后全量回归 `logs/scenario_report_mb_review.json`）；
  `events[]` 与 `[Scenario] step=10/20/.../80` 注入/观测/清理时间线一致，camera_preview `loading_seen=true`，
  `fails_during=3` 与 `empties_during=5`（wallpaper_picker 2 + battery_low_15 3）未隐藏。
- 4 场景快速回归（`debug_notify,debug_call,battery_level_16,camera_preview`，steps=45, interval=10）：
  `total=4 ok=4 failed=0 observed=4 recovered=4 new_pages=4 new_elements=10 loading_seen=1 residual_procs=0 fails_during=3 empties_during=0`；
  引擎日志 `[Scenario]` 事件标记与报告时间线一致，camera_preview 期间 `fails_during=3` 如实记录，`mode_camera` 命中 `loading=true`。

## PR #68 复核修复

- **P1**：
  - `ScenarioDevice.main` 增加 `ScenarioCatalog.filterMode(scenarios, "solo")`（空列表抛错），并调用 `Platform.detectDisplaySize()` 刷新 `sProfile.width/height`
    （实测报告 `width=296 height=240`）；Mode A 遇到 concurrent-only 目录返回 rc=2；
  - `Engine`/`ScenarioConductor`：`finish()` 返回失败标志并由 `Engine` 设置 `System.exit(1)`（实测失败场景 Mode B rc=1 且报告正常拉取）；
    `runLoop` 包 `try/finally` 保证异常时也执行 cleanup/写报告；`runLoop` 返回循环步号传给 `finish` 避免 `cleanup_step < inject_step`；
    `beforeStep` 移到 runtime 超时判断之后；
  - `shell()`/`shellCapture()` 改用 `ProcessBuilder("sh","-c",cmd).redirectErrorStream(true)` 单流排空，消除 stderr 管道死锁风险。
- **P2**：
  - `run_control_d2.sh` 新增 `--scenario-report=<device path>` 解析与透传（实测写入自定义路径成功）、`--scenario-ids` 字符集校验；
  - `run_scenarios_d2.sh` `--help` 不再打印 `set -euo pipefail`；设备选择后 `export ANDROID_SERIAL`；concurrent 默认改为
    `steps=85 / interval=10`（覆盖 8 场景）并在 help 注明 heuristic 自动追加 `--replay=off`；
  - `ScenarioJudge.isModeCamera` 接收 `shellPkg` 参数、`mainActivityResidual()` 使用 `sProfile.shellPkg`，去除硬编码 `com.android.externaldisplay`；
  - `waitRecovery` 不再采集 logcat；crash 检测改为 `logcat -b crash -v epoch` 时间戳过滤，tombstone 改为 `ls -l` 快照比对（兼容环缓冲/目录轮转）；
    `finishActive` 在未观测时补最后一次 `tryObserve`；
  - 移除 `Engine` 未使用局部变量、`ScenarioConductor` 未使用 `cameraBefore` 与不可达分支；证据 MD5 与最终 dex 对齐。
- 复核后回归：host `369` / device `385` checks + e2e `7` checks 通过；Mode A 8/8、自定义 `--scenario-report` 冒烟通过；
  Mode B 失败场景退出码 rc=1、concurrent-only Mode A 过滤 rc=2；全量 Mode B 回归结果见下。

## 边界与后续

- 真实第三方通知/来电/SMS/音乐仍依赖白名单 App、SIM/MediaSession（本机无 SIM、白名单 App 通知权限 ignore）；后续可按需开启权限或接入真实数据源。
- 模式 B 每个场景注入前重置到监听态基线以保证可复现；会关闭相机界面（hardReset），不将其误计为自然发现页面；事件期间引擎 fail/空窗仍如实统计。
- `mode_camera` 过场页仅显式识别与上报，未对其做隐藏或自动过滤；后续可作为 guard 评估输入。
- 证据基线：`evidence/p3_secondary_mode_probe_20261228.md`（Step 0）、本文件（P3-M1）；原始报告与完整日志保留在 gitignored `logs/`。
