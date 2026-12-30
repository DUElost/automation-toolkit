# ControlMonkey P3-M3a 验证：异常现场采集与平台优先归因（2026-12-30）

- 设备：`MLY-LX2`（Android 16 / API 36，root；`ro.board.platform=ums9230`，SPRD Uniview `/data/ylog/uniview_exception` 存在），
  副屏 logical display id = 2（296x240）
- 分支/基线：`main@3fe723e`（PR #68 合入后）；依据 Issue #65 P3-M3a 与评审方向“平台优先 + 聚焦 ControlMonkey 上下文”
- 引擎/工具：`bin/ControlMonkey.dex` 116,188 B，md5 `094fd297d3cd3184f2715450344617d7`
- 新增：`scripts/collect_incident_d2.sh`、`src/java/controlmonkey/{IncidentInput,IncidentFinding,IncidentAnalyzer,IncidentPackager,IncidentReport,IncidentCli}.java`
- 修改：`scripts/run_scenarios_d2.sh`（场景失败自动采集并传 `--since-epoch` 与 steps log）、`tools/run_tests.sh`、README、`docs/project-guide.md`

## 调整后的定位（平台优先）

- MTK AEE / SPRD Uniview 已负责的 crash/ANR/tombstone 不重复做原始大日志采集：
  - 探测：`/data/ylog/uniview_exception` → `sprd_uniview`；`/data/aee_exp`、`/data/vendor/aee_exp`、
    `/data/vendor/mtklog/aee_exp`、`/data/mtklog/aee_exp` → `mtk_aee`；否则 `unknown`。
  - `raw/platform.txt` 记录 `platform=<...>`、`since_epoch=<...>`；`raw/platform_events.txt` 只记录窗口内平台事件文件元数据
    （`mtime|size|path`，来自 `find ... -mmin ... -exec stat`，不复制 tar.gz/日志大文件）。
  - 平台已知时默认**跳过** `logcat_crash/events/main.txt` 与 `dumpsys_activity/display/input.txt`；只有平台 `unknown`
    或显式 `--full-syslogs` 才采集这些 fallback 原始日志。
  - 始终采集轻量状态与 ControlMonkey 上下文：`display_state.txt`、`ps.txt`、`tombstones.txt`/`tombstones_before.txt`、
    `controlmonkey/{summary.json,dialogs.json,transitions.txt,scenario_report.json,pages/*.xml}`、`profile.properties`、
    可选 `recent_steps.log`（`--steps-log` 最后 200 行）。
- 价值收敛到：**平台事件 ↔ ControlMonkey 步骤/场景上下文的关联**，以及平台日志通常不判定的副屏功能异常。

## 归因与判定

### disposition / 置信度

| disposition | kind | 判定 | 置信度 |
|---|---|---|---:|
| `platform` | `platform_crash` / `platform_anr` / `platform_native_tombstone` / `platform_restart` | Uniview/AEE 窗口内事件（JE/FATAL.JE、NE/tombstone、ANR、Reboot） | 0.90–0.95 |
| `platform_info` | `platform_event` | 其他平台事件 | 0.80 |
| `fallback` | `camera_crash` / `externaldisplay_crash` / `systemui_crash` / `other_crash` / `anr` / `native_tombstone` | logcat 缓冲 fallback；平台已知时降级 | 平台已知 0.55–0.60；平台未知 0.70–0.76 |
| `controlmonkey` | `display_off` | 采集时实时 `state OFF`（0.95）或 summary `emptyReasons.off>0`（0.70） | 0.70–0.95 |
| `controlmonkey` | `scenario_failure` / 失败场景 `window_stuck/mode_camera` | 场景断言/恢复失败或失败场景 loading 页 | 0.80–0.90 |
| `candidate` | `injection_fail_transient` / 页面快照 mode_camera | 瞬态注入失败或仅页面快照上下文 | 0.45–0.65 |
| `expected` | passing `camera_preview` 的 `window_stuck/mode_camera`、passing `battery_low_15` 的 `display_off` | 预期过场/预期软灭屏，不判缺陷 | 0.90 |

- 去重键 `kind|process|timestamp|signature`；平台事件按 `父目录 + 分钟桶 + kind` 合并（例如同一 Uniview 事件的 tar.gz 与 unievent_info 合并 occurrences）。
- `summary.verdict` 优先级：`confirmed_platform_defect`（平台硬事件）→ `confirmed_defect`（无平台时的 logcat fallback 硬事件）→
  `controlmonkey_anomaly`（ControlMonkey 功能异常）→ `anomaly_candidate`（候选/平台 fallback 平台已知）→ `expected_transition` → `no_issue`。
- 窗口过滤：平台事件按 `--since-epoch` 过滤；测试窗口默认 `now-3600`，场景自动采集传 run 开始 epoch；平台已知时旧的 Uniview/tombstone 不进入本次 findings。

## 验证结果

### 自动测试（最终 dex `094fd297…`）

- `./tools/run_tests.sh host`：`HOST_TESTS_OK checks=439` 通过（含 fallback fixture 11 findings、平台优先 fixture、
  platform 事件合并/窗口过滤、fallback 降级、expected 过场/软灭屏、verdict 优先级与 report JSON/Markdown）。
- `./tools/run_tests.sh device`：`SELF_TEST_CORE_OK checks=439`、`DEVICE_TESTS_OK checks=455` 通过。
- `./tools/run_tests.sh e2e`：`HARD_RESET_E2E_OK checks=7` 通过。

### 构造 fixture（host）

- fallback fixture（平台 unknown，含 camera/externaldisplay/systemui crash、ANR、tombstone 增量、display_off×2、
  mode_camera×2、scenario_failure、injection_fail_transient）：11 findings；重复 camera crash 合并 `occurrences=2`；
  verdict `confirmed_defect`。
- 平台优先 fixture（`sprd_uniview` + 窗口内 JE/NE/ANR 元数据 + logcat camera crash）：`platform_crash`（occurrences=2）、
  `platform_native_tombstone`、`platform_anr` 为 `platform` disposition/0.95，logcat camera crash 降为 `fallback`/0.55，
  `mode_camera`/`display_off` 标 `expected`；verdict `confirmed_platform_defect`。
- 预期过场（passing camera_preview + battery_low_15）：verdict `expected_transition`；失败 camera_preview loading →
  `controlmonkey_anomaly`。

### 真机采集案例（MLY-LX2 / `sprd_uniview`）

1. **正常 camera_preview（平台优先最小包）**
   - 清空设备产物后跑 `run_scenarios_d2.sh --scenario-ids=camera_preview`，再 `collect_incident_d2.sh --trigger=mode_camera_case`：
   - `platform=sprd_uniview`、`verdict=expected_transition`、`findings=1`（`window_stuck/mode_camera` disposition=`expected`，confidence 0.90）；
   - `raw/` 仅 `platform.txt`、`platform_events.txt`、`display_state.txt`、`ps.txt`、`tombstones*.txt`、`profile.properties`、
     `controlmonkey/scenario_report.json`（**无 logcat/dumpsys，无新/旧平台事件误报**）。
2. **场景失败自动采集**
   - concurrent 构造失败场景 `fail_obs`：运行器 rc=1 自动生成 `incident-20261230-182439`；
   - `platform=sprd_uniview`、`verdict=controlmonkey_anomaly`、finding `scenario_failure` disposition=`controlmonkey` 0.80；
   - `raw/recent_steps.log` 已保存，`raw/` 无大 logcat/dumpsys（含 `platform_events.txt` 窗口内为空）。
3. **真实显示 OFF 状态**
   - `cmd battery set level 15` 后采集：`platform=sprd_uniview`、`verdict=controlmonkey_anomaly`、finding `display_off`
     disposition=`controlmonkey` 0.95（`raw/display_state.txt` `state OFF`）；随后 `cmd battery reset` + wake 恢复 `state ON`/电量 100。
4. **真实平台事件引用解析（`--since-epoch=0` 引用演示）**
   - 设备现有 uniview 事件元数据被解析为 `platform_crash`（JE/FATAL.JE）、`platform_native_tombstone`（NE/tombstone）、
     `platform_restart`（Reboot）与 `platform_event`，`verdict=confirmed_platform_defect`；
   - 仅证明真实 SPRD Uniview 目录元数据格式可被读取；默认窗口（run 开始时间）会排除这些历史事件。
5. **约束检查**：所有 raw 与 incident.json/report.md 仅留 gitignored `logs/incidents/`；未提交设备序列号、私有通知文本、
   Fastbot 工件或平台 tar 包原件。

## PR #69 第 1 轮复核修复

- **P1-1 display_off 多屏误判**：`analyzeDisplay()` 按 `Display id <displayId>`（数字边界解析）逐行匹配目标屏后才判断 `state OFF`；
  host 单测覆盖 `Display id 0 OFF + Display id 2 ON`（不报 display_off）与 `Display id 2 OFF`（报 0.95）。
- **P1-2 platformKind 双向误判**：先剥离平台根路径（`/data/ylog/uniview_exception/`、`/data/aee_exp/` 等）再按路径段 token 匹配
  `JE/FATAL`→`platform_crash`、`NE`/tombstone→`platform_native_tombstone`、`KE`→`platform_kernel_exception`、`SWT/HWT`→`platform_watchdog`、
  `ANR`→`platform_anr`、`reboot/restart`→`platform_restart`；`MODEM.001/modem_info.txt` 不再被根目录 `exception` 劫持；
  host 单测覆盖上述全部路径并验证 MTK AEE `db.XX.JE/NE/KE` 与 SWT/HWT/ANR。
- **P1-3 时钟域**：`run_scenarios_d2.sh` 改为通过设备端 `date +%s` 获取 `RUN_START_EPOCH`（非数字才回退宿主），与 `stat -c '%Y'` 同域。
- **P1-4 crash 缓冲隔离**：`parseCrashes()` 分别扫描 `crashLog`（证据 `raw/logcat_crash.txt`）与 `mainLog`（`raw/logcat_main.txt`），
  每个缓冲独立建块、异常类扫描限 25 行/块距离上限 40 行；`Fatal signal` 证据按来源记录；host 单测验证双缓冲来源不串。
- **P2**：
  - `incident.json summary` 增加 `platform_crashes/platform_anrs/platform_tombstones/platform_restarts/platform_watchdogs/platform_events`；
  - 采集脚本平台探测补齐 `/data/mtklog/aee_exp`；tombstones 基线按 `serial+profile` 隔离；IncidentCli 编译目录改用 `mktemp -d` + `trap` 清理；
    `--id` 限制 `[A-Za-z0-9_.-]` 且禁止 `..`；
  - `IncidentPackager` 在 `--since-epoch<=0` 时回读 `raw/platform.txt` 的 `since_epoch`；
  - 移除 `namesBefore`/`hasKind`/未使用 `HashSet` 导入；`IncidentCli` 输出 disposition/verdict。
- 复核后重跑：host 439 / device 455 checks + e2e 7 checks 通过；采集脚本 smoke（per-device baseline 生成、mktemp 清理）通过。

## 边界与后续

- 平台事件目前仅引用路径/类型/时间，不解析 Uniview `unievent_info` 内容或 AEE 内部堆栈（继续由既有 Log-Scan 工具消费完整问题包）；
  MTK AEE 路径已实现探测与通用事件元数据，真机验证仅 SPRD 设备。
- 平台已知时 logcat fallback 默认不采集，仅做交叉验证时使用 `--full-syslogs`；确实需要原始系统 dump 时再打开。
- P3-M3b STP/aimonkey 包装运行时按阈值调用本采集器并关联平台问题包；P3-M3a 不替代 MTK AEE / SPRD Uniview 长稳日志工具。
