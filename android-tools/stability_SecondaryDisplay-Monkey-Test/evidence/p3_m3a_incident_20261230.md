# ControlMonkey P3-M3a 验证：异常现场自动归因（2026-12-30）

- 设备：`MLY-LX2`（Android 16 / API 36，root），副屏 logical display id = 2（296x240）
- 分支/基线：`main@3fe723e`（PR #68 合入后）；依据 Issue #65 P3-M3a
- 引擎/工具：`bin/ControlMonkey.dex` 110,088 B，md5 `9f4baf53896d86a45f40f0ce88171fee`
- 新增：`scripts/collect_incident_d2.sh`、`src/java/controlmonkey/{IncidentInput,IncidentFinding,IncidentAnalyzer,IncidentPackager,IncidentReport,IncidentCli}.java`
- 修改：`scripts/run_scenarios_d2.sh`（场景失败 rc!=0 时自动调用采集器并把场景输出保存到 `logs/scenarios_last.log`）；
  README、`docs/project-guide.md`

## 实现内容

### 1. 采集与打包（`scripts/collect_incident_d2.sh`）

- 选项：`--trigger`、`--id`、`--out-dir`、`--profile`、`--display-id`、`--camera-pkg`、`--artifact-dir`、
  `--steps-log=<host log>`（取最后 200 行）、`--tombstones-before=<host file>`。
- 采集到 `logs/incidents/<id>/raw/`（gitignored，不入库）：
  `logcat_crash.txt`、`logcat_events.txt`、`logcat_main.txt`、`dumpsys_activity.txt`、`dumpsys_display.txt`、`dumpsys_input.txt`、
  `ps.txt`、`display_state.txt`、`tombstones.txt`、`tombstones_before.txt`、
  `controlmonkey/{summary.json,dialogs.json,transitions.txt,scenario_report.json,pages/*.xml}`、
  `profile.properties`、可选 `recent_steps.log`。
- 产物：`incident.json`（schema 1，含 `raw_files`、`findings[]`、`summary`）与 `report.md`（表格 + evidence 路径）。
- tombstones 基线：`logs/incidents/.tombstones_baseline.txt`；首次采集建立基线（避免历史 tombstone 误报），后续按 `ls -l` 快照增量比对。
- 场景失败自动采集：`scripts/run_scenarios_d2.sh` 在 `rc!=0` 时自动调用 `collect_incident_d2.sh --trigger=scenario_failure`
  并传递 `--steps-log=logs/scenarios_last.log`；采集失败不覆盖原始 rc。
- 原始日志/堆栈/设备 dump 只留本地 gitignored `logs/incidents/`；仓库证据仅保留脱敏摘要。

### 2. 归因规则与去重（纯 Java，host 单测）

| kind | 规则 | 默认置信度 | 证据 |
|---|---|---:|---|
| `camera_crash` | FATAL EXCEPTION 进程包含 profile `camera.pkg` | 0.95 | `raw/logcat_crash.txt` |
| `externaldisplay_crash` | FATAL EXCEPTION 进程包含 profile `shell.pkg` | 0.95 | `raw/logcat_crash.txt` |
| `systemui_crash` | FATAL EXCEPTION 进程为 `com.android.systemui` | 0.90 | `raw/logcat_crash.txt` |
| `other_crash` | 其他进程 FATAL EXCEPTION | 0.50 | `raw/logcat_crash.txt` |
| `anr` | `am_anr`/`ANR in` 事件提取进程（含 `com.myos.camera` 等） | 0.90 | `raw/logcat_events.txt` / `main.txt` |
| `native_tombstone` | tombstones 增量/ls 快照变化，或 crash 日志 `Fatal signal` | 0.80–0.85 | `raw/tombstones*.txt` / `logcat_crash.txt` |
| `display_off` | 采集时 DisplayInfo `state OFF`，或 summary `emptyReasons.off>0` | 0.95 / 0.70 | `raw/display_state.txt` / `summary.json` |
| `window_stuck/mode_camera` | scenario_report `loading_seen=true` 或页面 XML 含 `mode_camera` | 0.90 / 0.85 | `raw/controlmonkey/scenario_report.json` / `pages/*.xml` |
| `scenario_failure` | scenario_report 中 `ok=false` 的场景 | 0.80 | `raw/controlmonkey/scenario_report.json` |
| `injection_fail_transient` | summary `fail>0`（无 crash/tombstone/anr 证据 0.75；伴随 0.45） | 0.75 / 0.45 | `raw/controlmonkey/summary.json` |

- 去重键 `kind|process|timestamp|signature`：相同事件合并 `occurrences`、合并 evidence；按 kind/time/process/signature 排序，输出稳定。
- `IncidentAnalyzer` 使用 `Json` 解析 summary/scenario_report；`IncidentPackager` 读取 raw 目录并写出 `incident.json`/`report.md`；
  `IncidentCli` 为宿主入口（仅依赖 `Json + Incident*` 纯类）；`IncidentPackager.read` 采用整文件 UTF-8 解码避免分块截断。

## 验证结果

### 自动测试（最终 dex `9f4baf53…`）

- `./tools/run_tests.sh host`：`HOST_TESTS_OK checks=399` 通过（新增构造 raw 目录：3 类 crash、ANR、tombstone 增量、display_off×2、
  mode_camera×2、scenario_failure、injection_fail_transient；断言去重 occurrences/顺序/置信度/evidence/JSON+Markdown/文件打包/空输入）。
- `./tools/run_tests.sh device`：`SELF_TEST_CORE_OK checks=399`、`DEVICE_TESTS_OK checks=415` 通过（SIZE=296x240）。
- `./tools/run_tests.sh e2e`：`HARD_RESET_E2E_OK checks=7` 通过。

### 构造案例（host fixture → IncidentCli，包仅留 local logs/）

- `incidents/inc-fixture-demo`：`INCIDENT_OK findings=11`；分类结果
  `anr 1 + camera_crash 1 + externaldisplay_crash 1 + systemui_crash 1 + native_tombstone 1 + display_off 2 + window_stuck/mode_camera 2 + scenario_failure 1 + injection_fail_transient 1`；
  重复 camera crash 合并 `occurrences=2`；`summary.crashes=3`、`confidence_max=0.95`。

### 真机采集案例（MLY-LX2）

- `mode_camera` 过场页：清空设备产物后跑 `run_scenarios_d2.sh --scenario-ids=camera_preview`，再采集 `inc-mode-camera-clean`：
  `findings=1`，`kind=window_stuck/mode_camera`，confidence `0.90`，evidence `raw/controlmonkey/scenario_report.json`（`loading_seen=true`）；
  `summary.mode_camera=1`，无历史 tombstone 误报。
- 场景失败自动采集：concurrent 运行构造失败场景 `fail_obs`，运行器 rc=1 并自动生成 `incident-20261230-172041`：
  `trigger=scenario_failure`，`findings=1` kind `scenario_failure` confidence `0.80`，evidence `raw/controlmonkey/scenario_report.json`，
  `raw/recent_steps.log` 已含最近 200 行场景输出；原始 rc 仍为 1。
- `display_off` 真实状态：`adb shell cmd battery set level 15` 后采集 `inc-display-off-demo`：
  `kind=display_off` confidence `0.95`，evidence `raw/display_state.txt`（`state OFF`）；随后 `cmd battery reset` + wake 恢复 `state ON`/电量 100。
- 所有真实 raw 目录与 incident.json/report.md 仅留存 gitignored `logs/incidents/`，未提交；无设备序列号/私有通知文本入库。

## 边界与后续

- P3-M3a 通过 host 侧 JDK 运行 `IncidentCli` 做归因；`collect_incident_d2.sh` 需主机 JDK（`tools/toolchain.sh` 已发现 `JAVAC/JAVA`）。
- 真实 crash/ANR 未在本机人为触发（构造 fixture 覆盖规则，真机覆盖 mode_camera/scenario_failure/display_off）；后续 P3-M3b
  STP/aimonkey 包装运行时可按失败阈值自动调用同一采集脚本并归档到执行机。
- Fastbot 工件仍仅本地，未入库；无凭据/设备 dump 提交。
