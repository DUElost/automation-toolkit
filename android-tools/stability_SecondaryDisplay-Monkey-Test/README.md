# stability_SecondaryDisplay-Monkey-Test

副屏（Display 2，翻盖机外屏）专用的 Monkey 测试与控件感知测试工具：
- `bin/monkey_d2.dex`：打补丁的 Android Monkey，只向副屏（logical display 2）注入事件；
- `bin/ControlMonkey.dex`：自研控件感知引擎（v3：启发式 + 可选 Fastbot 决策层，含 P0 轻量混合/硬复位/运行产物、P1-M1 弹窗处理/阈值参数化、P1-M2 按页调度/阈值自适应、P1-M3 转移图/卡页回放与 P2 阶段 1 精简优化），通过 UiAutomation 读取副屏节点树，按控件 bounds 点击/长按/滑动，统计页面与元素覆盖；支持 DeviceProfile（`--profile` / `--display-id` / `--camera-pkg`），并内置 `--wake-only` 替代旧 RearWake 小工具。

默认目标设备：`MLY-LX2`（Android 16 / API 36，adb shell 为 root），翻盖机，副屏为
`HDMI Screen`（logical display id **2**，物理 display id `4619827259835644673`，
296x240 横屏，rotation 270）。默认内置 DeviceProfile `mly_lx2`；其他机型/分辨率/包名可通过
`profiles/<name>.properties` + `--profile=<file>` 配置（脚本自动推送）并按真实副屏 `Display.getRealMetrics()` 自动读取尺寸。

## 结论

1. **原版 `monkey` 无法指定副屏**：
   - Android 16 上 `monkey` 没有 `--display` 选项；
   - `MonkeyTouchEvent` 构造时把 display id 写死为 `0`，随机坐标基于 display 0 的尺寸；
   - 触摸事件最终走 `libmonkey_jni` 的原生 `VirtualTouchscreen`（uinput 虚拟触摸屏
     "Monkey touch"），该设备没有绑定到 display 2，事件只会落到默认屏 display 0；
   - `MonkeyActivityEvent`（app switch）通过 `startActivityAsUserWithFeature` 在 display 0 上拉起 Activity。
2. 因此采用**给 monkey.jar 打补丁**的方式（不改 /system，从 `/data/local/tmp` 用 `app_process` 运行），
   把事件注入目标改为 display 2。已实测事件只到达副屏窗口，display 0 不受影响。
3. 副屏默认亮屏后约 10s 自动休眠（`rear_display_sleep_timeout_sec` 默认 10s），且休眠后
   触摸窗口为 `NOT_TOUCHABLE`、触摸设备视口 `isActive=[0]`。测试前需要：
   - `settings put system rear_display_sleep_timeout_sec 0`（0 = 不休眠，实测日志
     `rear display keep-awake, skip idle sleep`）；
   - 唤醒副屏：HonorExternalDisplay（`com.android.externaldisplay`，persistent 应用）只接受
     `REAR_GESTURE_KEY`（KeyEvent ACTION_DOWN + KEYCODE_U=49）广播来唤醒；该广播只能由
     系统（设备 6 `axs_ts` 的真实手势）发出，`input keyevent -d 2` 不会触发它，所以用
     `ControlMonkey --wake-only`（或脚本）以 app_process 系统上下文直接发带 KeyEvent extra 的广播，走它自己的
     `wakeRearDisplay()` 完整流程（`PowerManager.wakeUp(displayId=2)` +
     `DisplayManagerGlobal.requestDisplayPower(2, 2)` + 恢复触摸）；Profile 可配置唤醒 action/component/keycode/flags。

## 目录

```
stability_SecondaryDisplay-Monkey-Test/
├── scripts/
│   ├── run_control_d2.sh   ControlMonkey 一键脚本（推 dex(md5) → 预授权 → 不休眠 → 唤醒副屏 → 清残留触点 → 清产物 → 运行 → 清理）
│   ├── run_scenarios_d2.sh 外部事件/定向路径场景运行器（模式 A 独立逐场景 / 模式 B 与引擎并发；产出 scenario_report.json）
│   ├── summarize_steps_d2.sh 离线 steps.jsonl 汇总（按页停留/有效率/动作饱和 + 最近 N 步轨迹）
│   ├── run_ab_d2.sh       P4-M4 heuristic vs fastbot 长跑 A/B（逐轮复位/清模型/拉取 summary/TSV 与并集汇总）
│   ├── collect_incident_d2.sh 异常现场采集与归因（平台优先 + ControlMonkey 上下文 → incident.json + report.md）
│   ├── monkey_d2_stp.sh    STP/AIMonkey 统一包装（参数映射/预授权/运行/产物/incident/result.json/退出码）
│   └── run_monkey_d2.sh    补丁版 monkey 一键脚本（同上流程，参数透传给 monkey）
├── bin/
│   ├── ControlMonkey.dex   控件感知引擎（Java 源码经 javac+d8 构建；默认包 ControlMonkey 入口 + controlmonkey/* 模块）
│   ├── monkey_d2.dex       补丁版 monkey（基于设备 /system/framework/monkey.jar 重打包）
│   └── A11yProbe2.dex      无障碍节点树验证探针
├── src/
│   ├── java/               ControlMonkey 模块化 Java 源码（入口/配置/DeviceProfile、A11y 树、调度/回放、弹窗、输入、Fastbot 适配/FastbotStats、产物、场景配置/判定/执行/报告、异常归因/报告、Normalizer 归一化、PageActionState/CoverageLedger 动作账本、StepLog/StepAnalyzer/StepSummaryCli 步骤观测）
│   └── A11yProbe2.smali    无障碍节点树验证探针（smali）
├── profiles/mly_lx2.properties  DeviceProfile 示例/默认属性（display id/尺寸/包名/唤醒/睡眠/Fastbot）
├── scenarios/mly_lx2.json  外部事件场景目录（8 个场景：调试通知/短信/来电/音乐、相机预览、壁纸选择器、电量）
├── scenarios/mly_lx2_paths.json P4-M4 DSL 定向 UI 路径目录（长按壁纸→选择器→返回/tap 应用，opt-in）
├── stp/aimonkey/           STP/aimonkey 自定义 bundle（bundle.json/run.sh/README.md；不依赖 aim.jar/RearWake）
├── tests/java/controlmonkey/ 单测（SelfTestCore / HostTests / DeviceSelfTest）
├── patch/patch_monkey.py   生成 monkey_d2.dex 的补丁脚本（smali 文本替换）
├── tools/
│   ├── build_dex.sh        重新组装 dex（ControlMonkey: javac+d8；A11yProbe2: smali）
│   ├── run_tests.sh        测试入口（host/device/e2e/scenario/paths/all）
│   ├── profile.sh          宿主机脚本读取 DeviceProfile properties
│   └── toolchain.sh        发现 JAVAC/JAVA/D8/ANDROID_JAR/ADB_BIN（支持环境变量覆盖）
├── evidence/               验证与对比证据（display 2 节点树 dump、多种子验证、A/B、P0/P1/P2/P3 证据）
├── logs/                   测试运行日志与拉取的 scenario_report.json（已被 .gitignore 忽略）
```

前置条件：主机 `adb` 在 PATH、bash；设备 adb shell 为 root（本机为工程机）；多设备时脚本自动选择
带 `Display id <displayId>`（默认 profile 为 2）的设备，也可用 `ANDROID_SERIAL=<serial>` 指定。

## 用法

```bash
./scripts/run_monkey_d2.sh --pct-touch 60 --pct-motion 30 --pct-nav 10 --throttle 300 -v -v 200
./scripts/run_monkey_d2.sh --pct-touch 100 -s 12345 --throttle 200 -v 500
```

脚本行为：
1. `/data/local/tmp/monkey_d2.dex`、`/data/local/tmp/ControlMonkey.dex` 与本地 md5 不一致时自动重新 push；
2. `settings put system rear_display_sleep_timeout_sec 0`（原值未设置，恢复：
   `adb shell settings delete system rear_display_sleep_timeout_sec`）；
3. 运行 `ControlMonkey --wake-only --display-id=<displayId>` 唤醒副屏并等待 Display 状态变为 ON；
4. `input -d <displayId> motionevent CANCEL <x> <y>` 清掉上次可能残留的触点状态（值来自 profile）；
5. 执行：
   `CLASSPATH=/data/local/tmp/monkey_d2.dex app_process /system/bin com.android.commands.monkey.Monkey --pct-appswitch 0 <你的参数>`
6. 结束后再次发送 CANCEL，避免 monkey 在手势中途结束留下按下的触点。

> 参数会原样拼进设备端 shell 命令行，请只用不含空格/特殊字符的简单 token。
> 不需要（也不要）加 `-p <包名>`：副屏内容不是普通 Launcher Activity，Monkey 的 app switch
> 已被补丁屏蔽，加了 `-p` 反而可能因找不到可启动 Activity 而中止。

## 补丁内容（patch/patch_monkey.py）

| # | 类 | 修改 | 原因 |
|---|----|------|------|
| 1 | `MonkeyTouchEvent` | 构造时 display id 0 → 2 | 触摸事件目标屏 |
| 2 | `MonkeyTrackballEvent` | display id -1 → 2 | 同上（trackball） |
| 3 | `MonkeySourceRandom.generatePointerEvent` | `getRealDisplay(0)` → `getRealDisplay(2)`（用空闲寄存器 v12 传参，不能改共享常量 v4，否则 DOWN 动作/指针 id 会被一起改掉） | 随机坐标按副屏 296x240 生成 |
| 4 | `Monkey.createMonkeyService` | display 0 → 2 | `--port` 网络模式的屏幕尺寸 |
| 5 | `MonkeySourceNetworkVars` | display 0 → 2 | 同上（`display.width/height/density` 变量） |
| 6 | `MonkeyKeyEvent.injectEvent` | 注入前对 KeyEvent 调 `setDisplayId(2)` | 按键只投到副屏 |
| 7 | `Monkey.<clinit>` | 去掉 `System.loadLibrary("monkey_jni")` | /data/local/tmp 的 classloader 命名空间无法加载 libmonkey_jni（libdl_android 不可达） |
| 8 | `Monkey.<init>` | 不创建 native `mMonkeyService`（置 null） | 同上；正常注入路径不再依赖它 |
| 9 | `Monkey.injectEvent` | 触摸事件的 `injectTouchEvent` 分支改为直接走 `MonkeyEvent.injectEvent`，即 `InputManagerGlobal.injectInputEvent(event, WAIT_FOR_FINISH)` | 绕过 uinput "Monkey touch"（它只能到 display 0），使事件携带的 displayId=2 生效 |
| 10 | `MonkeyActivityEvent.injectEvent` | 屏蔽 `startActivityAsUserWithFeature` 调用 | app switch 会在 display 0 拉起随机 App；补丁版 monkey 只发事件不切应用（输出里的 `:Switch:` 行只是日志，不会真的启动） |

### 重新生成 monkey_d2.dex

```bash
# 1) 从设备拉取 monkey.jar 并反汇编
adb pull /system/framework/monkey.jar /tmp/monkey.jar
unzip -o -q /tmp/monkey.jar classes.dex -d /tmp/monkey_jar
baksmali d /tmp/monkey_jar/classes.dex -o /tmp/monkey_smali
# 2) 打补丁（文本替换，输出到 /tmp/monkey_d2_smali）
python3 patch/patch_monkey.py /tmp/monkey_smali /tmp/monkey_d2_smali
# 3) 重新组装 dex
smali a -o bin/monkey_d2.dex /tmp/monkey_d2_smali
```

ControlMonkey 已迁至 Java 源码（`src/java/`），通过 JDK 8 语法 `javac` + Android build-tools `d8` 构建：

```bash
./tools/build_dex.sh control   # 生成 bin/ControlMonkey.dex
```

依赖 `JAVAC` / `JAVA` / `D8` / `ANDROID_JAR`（或 `ANDROID_HOME`）；`tools/toolchain.sh` 会从 PATH、`$ANDROID_HOME`、
`$HOME/ai-coding-build/jdk*`、`$HOME/ai-coding-build/sdk`、`$HOME/Library/Android/sdk` 自动查找，也可用同名环境变量显式覆盖
（同时自动发现 `ADB_BIN`）。`A11yProbe2` 仍为 smali 源：`./tools/build_dex.sh probe|all`（需要 smali 2.5+）。

### 测试

```bash
./tools/run_tests.sh host     # 宿主 JVM 纯逻辑单测（无需 Android SDK，CI 可跑）
./tools/run_tests.sh device   # 构建 dex + 设备端 DeviceSelfTest（纯逻辑 + 隐藏 API 桥 + 产物 I/O + 尺寸探测）
./tools/run_tests.sh e2e      # 拉起副屏相机 → DeviceSelfTest hardreset 真机 E2E（使用 --wake-only）
./tools/run_tests.sh scenario # 副屏外部事件场景回归（scenarios/mly_lx2.json，需 adb + 副屏设备）
./tools/run_tests.sh paths    # P4-M4 DSL 定向 UI 路径回归（scenarios/mly_lx2_paths.json，需 adb + 副屏设备）
./tools/run_tests.sh all      # host + device
```

设备端单测类为 `controlmonkey.DeviceSelfTest`，以 `app_process` 方式与 `bin/ControlMonkey.dex` 同 classloader 运行。

## 实测验证

- 注入结果：`Events injected: N` 且 `Dropped: keys=0 pointers=0 ...`，无 `Injection Failed`。
- 事件落点（logcat）：
  ```
  input_interaction: Interaction with: 9433c1 com.android.externaldisplay, PointerEventDispatcher2
  GestureRouter: onTouch ... action=ACTION_DOWN x=41.0 y=104.0 ... mode=NORMAL
  ```
  坐标与 monkey 输出完全一致（如 `Sending Touch (ACTION_DOWN): 0:(41.0,104.0)`），且只在
  `PointerEventDispatcher2`（display 2）出现；按键在 `dumpsys input` 的 RecentQueue 中为
  `KeyEvent(... displayId=2 ...)`。
- 副屏 UI 确实响应了 monkey 的手势（如左右滑动触发换壁纸 / 打开副屏相机 / 壁纸选择器）。
- 副屏窗口类型：
  - 常态：`com.android.externaldisplay` 的 `TYPE_PRESENTATION`(2037) 窗口，`NOT_FOCUSABLE` 但可触摸，
    事件由其 `GestureRouter` 处理；
  - 副屏相机 `com.myos.camera/.activity.SubScreenCameraActivity`、壁纸选择器
    `com.android.externaldisplay/.settings.RearWallpaperPickerActivity` 等也会显示在 display 2，
    monkey 事件同样会投递给它们。
  - display 2 `canHostTasks=false`，普通 App 不能直接 `am start --display 2`。

## 注意事项 / 已知问题

- **副屏截图是黑的**：display 2 带 `FLAG_SECURE`，`screencap -d 4619827259835644673` 得到全黑图，
  验证请用 `logcat`（`GestureRouter`/`MyPresentation`/`input_interaction`）和 `dumpsys input`。
- **残留触点**：monkey 的 COUNT 可能在一次手势中间结束（最后一个事件是 DOWN），
  下次注入会报 `Inconsistent event ... pointers already down` 导致第一段手势失败；
  脚本已通过前后各发一次 `input -d <displayId> motionevent CANCEL <cancelX> <cancelY>`（profile 默认 `2 150 120`）规避（实测清掉后立即恢复）。
- 若系统设置里副屏总开关被关闭（`rear_display_enabled=false`），唤醒会被
  HonorExternalDisplay 忽略（日志 `wakeRearDisplay ignored: feature disabled`）。
- 唤醒依赖 `com.android.externaldisplay` 处于启用/运行状态（persistent 应用，正常都在）。
- 当前设备上 `rear_display_sleep_timeout_sec` 已被设为 0（测试期间不休眠），
  恢复默认：`adb shell settings delete system rear_display_sleep_timeout_sec`。
- 设备上的文件：`/data/local/tmp/monkey_d2.dex`、`/data/local/tmp/ControlMonkey.dex`（脚本自动推送；旧版 RearWake 已淘汰，可从设备删除）。

---

# 控件感知引擎 ControlMonkey（v3，自研）

在现有 `monkey_d2` 链路上新增的“副屏控件感知”引擎（不依赖 AIMonkey / aim.jar）：
通过 UiAutomation 读取 **display 2** 的可访问性节点树，按 `text / content-desc / clickable /
scrollable / bounds` 识别控件，在控件 bounds 内点击或滑动；另有一定比例的全屏手势（左/右/上/下滑）。

## 前置验证结论（2026-12-24）

- `UiAutomation.connect()` 后必须把 `AccessibilityServiceInfo.flags` 加上
  `FLAG_RETRIEVE_INTERACTIVE_WINDOWS(0x40)`（代码里 `|= 0x42`），随后
  `getWindowsOnAllDisplays().get(2).getRoot()` 可拿到副屏完整节点树
  （证据：`evidence/a11y_display2_tree_20261224.txt`，探针：`bin/A11yProbe2.dex` / `src/A11yProbe2.smali`）。
- 不能依赖 `getRootInActiveWindow()`（只返回 display 0 活动窗口）和 `waitForIdle()`
  （本机长期不 idle，会 `TimeoutException`；`uiautomator dump` 也是同因失败）。
- 副屏常态（封面屏 Presentation）节点：`TextView`（日期保留原文，时间等由数字/`:`/空格/`.` 组成的文本归一化成 `#num`）、
  `ImageView`（content-desc=壁纸名）、`View`（content-desc=`Battery 100 percent`），
  但 `clickable` 全为 false（手势由 `GestureRouter` 处理）；
  副屏相机（`SubScreenCameraActivity`）等 Activity 上有标准控件：
  `ImageButton` "Take photo"/"Beauty mode"/"Session photos"/"Delete photo"、`ImageView` "Flash is on" 等，`clickable=false` 也带 content-desc。
- 副屏 `FLAG_SECURE`：截图黑图，因此不做截图，只用节点树 + 日志。

## 文件

引擎与源码：`bin/ControlMonkey.dex`、`src/java/`（默认包 `ControlMonkey` 入口 + `controlmonkey/*` 模块）；
单测：`tests/java/controlmonkey/` + `tools/run_tests.sh`；
运行脚本：`scripts/run_control_d2.sh`（其余文件见上方「目录」）。

## 用法

推荐使用 `--key=value` 命名参数（后续只扩展命名参数）：

```bash
./scripts/run_control_d2.sh --steps=200 --throttle-ms=500 --gesture-pct=20 --seed=0 --runtime-min=0 --depth=12 \
  --decider=heuristic --click-visit=4 --click-tried=2 --scroll-gate-pct=40 --sat-steps=20 --page-budget=40 \
  --replay=legacy --replay-load=0 [--empty-retry=2] [--profile=mly_lx2|<file>] [--display-id=N] [--camera-pkg=PKG] \
  [--scenarios=<file> --scenario-interval-steps=20 --scenario-ids=a,b --scenario-report=<device path>] \
  [--normalize=on|off] [--blacklist=on|off] [--coverage-load=on|off] [--coverage-save=on|off] \
  [--steps-log=on|off] [--steps-log-sample=N] [--steps-log-max-kb=8192]
./scripts/run_control_d2.sh --steps=15 --throttle-ms=300 --gesture-pct=20 --seed=777
```

仍兼容旧 14 位置参数（仅保留、不再新增）：

```bash
./scripts/run_control_d2.sh [steps] [throttleMs] [gesturePct] [seed] [runtimeMin] [depth] [decider] [clickVisit] [clickTried] [scrollGatePct] [satSteps] [pageBudget] [replay] [replayLoad]
# 默认: 200 500 20 0 0 12 heuristic 4 2 40 20 40 1 0
# steps<=0 表示不限步数（仅受 runtimeMin 限制；需同时指定 runtimeMin>0，否则脚本报错退出）
# clickVisit/clickTried/scrollGatePct: fastbot 混合门控阈值（P1-M1 参数化，默认 4/2/40）
#   clickVisit<=0 或 clickTried<=0 表示禁用对应点击门控；scrollGatePct=0 表示禁用滚动门控
# satSteps/pageBudget: 按页调度/自适应参数（P1-M2 生效，默认 20/40）；两者同时 <=0 时关闭按页调度与自适应
#   clickVisit/clickTried/scrollGatePct 在 P1-M2 中作为自适应基线（sBase*），仅 fastbot 门控受自适应影响
# replay: off|legacy|auto（位置参数 0=off，非 0=legacy；默认 legacy；auto: heuristic 保留现触发+动态 10% 比例预算，fastbot 仅 mode==2+5% 预算）
# replayLoad: 非 0=启动加载上一轮 transitions.txt（跨轮次复用，默认 0）；0=运行前清空目录并重建轨迹
# --empty-retry: 无窗口时步内重查次数（每次 120ms，默认 2；0=关闭；启用 waitRoot2，同时输出 raw/final 空窗口率）
# --profile: 内置 mly_lx2 或本地 properties 文件（脚本自动推送；键见 profiles/mly_lx2.properties）
# --display-id / --camera-pkg: 高频覆盖项（覆盖 profile 值）
# --wake-only: 仅按 DeviceProfile 发送唤醒广播后退出（脚本内部用于替代 RearWake）
# --scenarios: 模式 B 并发场景目录（本地 JSON，自动推送）；--scenario-interval-steps 注入间隔步数（默认 20）
# --scenario-ids: 逗号分隔场景 id 过滤；--scenario-report: 设备端报告路径（默认 <artifact_dir>/scenario_report.json）
# --normalize=on|off: 动态文本归一化 + 统一 stablePageKey（默认 on；off 为旧逻辑 fallback，summary 仍输出 rawUniqueNodes/rawPages）
# --blacklist=on|off: Profile 黑名单开关（默认 on；ignore.tap 仅禁止点选、保留树/页面签名；ignore.all 完全屏蔽）
# --coverage-load/--coverage-save: P4-M2 跨轮动作覆盖账本 coverage.json 加载/保存（load 默认跟随 replay-load，save 默认 on）
# --steps-log/--steps-log-sample/--steps-log-max-kb: P4-M3 流式 steps.jsonl（默认 on/每步/8192KB 上限）
```

设备端直接运行（等价；位置参数与命名参数均支持）：

```bash
CLASSPATH=/data/local/tmp/ControlMonkey.dex app_process /system/bin ControlMonkey 200 500 20 0 0 12
CLASSPATH=/data/local/tmp/ControlMonkey.dex app_process /system/bin ControlMonkey --steps=200 --replay=legacy
CLASSPATH=/data/local/tmp/ControlMonkey.dex app_process /system/bin ControlMonkey --wake-only --profile=mly_lx2
CLASSPATH=/data/local/tmp/ControlMonkey.dex app_process /system/bin ControlMonkey --profile=/data/local/tmp/my_profile.properties --display-id=2
```

脚本附加行为（v3 + P0 + P1-M1/M2/M3）：
- 校验本地 dex 存在；本地与设备端 **md5 不一致**时重推（兼容 GNU `md5sum`、BSD/macOS `md5 -q`、Android `md5sum`/`md5`；
  无法获取摘要时始终推送）；
- 运行前对 profile 的 `camera.pkg`、`shell.pkg` 执行 `pm grant` 预授权
  （CAMERA / RECORD_AUDIO / READ_MEDIA_IMAGES / READ_MEDIA_VIDEO / READ|WRITE_EXTERNAL_STORAGE /
  ACCESS_FINE_LOCATION / POST_NOTIFICATIONS，不支持的项忽略），减少权限弹窗阻塞；
- 按 DeviceProfile 设置副屏不休眠（`sleep.timeout.setting`）、`--wake-only` 唤醒、`cancel.x/y` 与 `display.id` 清理残留触点；
- 运行前清理产物：`replayLoad=0` 时删除整个 `/data/local/tmp/ControlMonkey`；`replayLoad` 非 0 时保留 `transitions.txt`
  仅清理 `pages/`、`summary.json`、`dialogs.json`；运行后设备端留下本轮产物：
  `summary.json`、`dialogs.json`、`pages/page-<id>.xml`（每新页面首次快照）与 `transitions.txt`（稳定页面键转移图 TSV，上限 200 条）。

## 外部事件场景（P3-M1）

`scenarios/*.json` 定义外部事件场景，`scripts/run_scenarios_d2.sh` 提供两种模式（默认模式 A）：

```bash
# 模式 A（solo，默认）：逐场景 reset -> inject -> observe -> cleanup -> 恢复基线
./scripts/run_scenarios_d2.sh                                    # 默认 catalog=scenarios/mly_lx2.json，报告拉取到 logs/scenario_report.json
./scripts/run_scenarios_d2.sh --scenario-ids=debug_notify,battery_level_16
./scripts/run_scenarios_d2.sh --profile=profiles/mly_lx2.properties --report=logs/report.json
./tools/run_tests.sh scenario                                    # 等价设备场景回归（报告写入 build/scenario_report.json）
./scripts/run_scenarios_d2.sh --catalog=scenarios/mly_lx2_paths.json  # P4-M4 定向 UI 路径（tap/longclick/back DSL）
./tools/run_tests.sh paths                                       # 等价定向路径回归（报告写入 build/scenario_paths_report.json）

# 模式 B（concurrent）：与 ControlMonkey 并发，在指定步数间隔注入事件并关联引擎日志
# 默认 steps=85 / scenario-interval-steps=10（覆盖全部 8 场景）；heuristic 默认追加 --replay=off
./scripts/run_scenarios_d2.sh --mode=concurrent --steps=90 --scenario-interval-steps=10
```

### 场景配置契约（`scenarios/mly_lx2.json`）

- `id`（必填唯一）、`description`、`inject`（必填，命令或命令数组）、`observe`（必填，谓词或谓词数组）、`cleanup`（命令数组，建议必填）、
  `timeout_ms`（默认 3000）、`hold_ms`（模式 B 事件保持时间，默认 1500）、`expect_recovery`（默认 true）、`modes`（可选 `["solo"]`/`["concurrent"]`，默认两者）。
- 命令 DSL：`sh:<shell 命令>`、`click:<按钮文本/desc>`（跨所有 display 找可点击节点并 `ACTION_CLICK`）、`sleep:<ms>`、`wake`（profile 唤醒广播）、
  `swipeup`（显示窗口内上滑，用于关闭 NOTIFY/SMS 等瞬态提示）。
- P4-M4 定向路径 DSL（仅副屏 display 2，轻量扩展 `ScenarioDevice`，不新增 schemas 引擎）：
  `tap:<目标>`、`longclick:<目标>`（`<目标>` 支持 `x,y` 坐标，或选择器：纯文本/desc/rid 精确优先再子串，大小写不敏感；
  可带 `text:`/`desc:`/`rid:` 前缀；跳过被 Profile 屏蔽/零尺寸节点，命中后取节点中心注入触摸）；
  `back`（通过 `Input.backKey()` 向副屏注入 BACK 键）。
  定向路径放在独立 opt-in 目录 `scenarios/mly_lx2_paths.json`（`modes=["solo"]`），不改变默认 8 个外部事件场景。
- 观测谓词（AND，取值支持 `=`/`>`/`>=`/`<`/`<=`）：`on=true|false`、`wins=0`、`nodes=0`、`nodes>=N`、`pkg=<包名>`、`text=<子串>`、`desc=<子串>`、
  `rid=<资源 id 子串>`、`page=<稳定页面键>`、`loading=true|false`、`battery=16`、`log=<日志子串>`（相对注入前日志快照的新增匹配）。
- 报告（设备端默认 `/data/local/tmp/ControlMonkey/scenario_report.json`，脚本拉取到 `logs/` 或 `--report`）：
  `schema/mode/profile/display_id/width/height/started_at/scenarios[]/summary`；每个场景包含
  `ok/inject_ok/observed/cleanup_ok/recovered/new_page/new_elements[]/loading_seen/crash_new/tombstone_new/residual_proc/duration_ms/`
  `baseline/observed_snapshot/after/matched/unmatched`；模式 B 额外包含 `inject_step/cleanup_step/new_pages_during/fails_during/empties_during/events[]`。
  `loading_seen` 显式识别 `com.android.externaldisplay:id/mode_camera`（nodes=5）过场页，不隐藏 `fails_during` 统计。
- 安全兜底：脚本退出时额外执行 `cmd battery reset`、触点 `CANCEL`、相机预览/壁纸选择器 `CLOSE` 广播；原始日志与完整报告只写入 gitignored `logs/`。

## 工作流程（每步）

1. `getWindowsOnAllDisplays().get(profile.displayId)` 遍历副屏各窗口并取 `getRoot()`：优先选择系统弹窗窗口
   （包名含 `permissioncontroller`/`packageinstaller`，或获得焦点的 `android`/`systemui` 窗口），否则回退第 1 个窗口
   （P1-M1；实测副屏上权限弹窗在窗口列表第 2 项，旧逻辑只取首个窗口会看不到弹窗）；无窗口则记 `SKIP_NO_WINDOW` 并等待重试
   （副屏 Activity 切换瞬间窗口列表可能短暂为空，约 0.5~1s 后自动恢复）。连续空窗口计数 `v13` 仅在有窗口时清零：
   - 计数恰为 3 时：用 `DisplayManagerGlobal.getRealDisplay(profile.displayId).getState()` 判断副屏是否 OFF；
     仅当副屏确实 OFF 才通过 `REAR_GESTURE_KEY` 广播自愈唤醒（计入 `rewakes`，不重置计数）；
   - 计数 ≥5 时执行硬复位：`am force-stop <camera.pkg>; input -d <displayId> motionevent CANCEL <cancelX> <cancelY>`，
     副屏若 OFF 则再唤醒，等待 800ms 后计数归零继续（日志 `action=HARD_RESET ...`，计入 `hardResets`）。
2. 深度优先遍历（默认限深 12），收集 `bounds 宽高>0` 的节点为 `NodeInfo`：
   `cls / text(仅由数字/`:`/空格/`.` 组成的文本归一化为 `#num`，含其他字符保留原文) / desc / rid / bounds / clickable / scrollable`，
   签名 = `cls#text#desc#rid`。
3. **页面/元素跟踪（v2）**：用当前节点树的签名序列（`sig;` 拼接）作为页面 key，统计唯一页面数 `pages` 与页面标签；
   通过 `PageActionState` 记录 `(稳定页面键, 动作类型, 稳定控件键)` 的尝试/因果计数与饱和状态，并在同页停留步数 `sSamePageStreak` 超阈值（6）时进入逃逸逻辑。
4. 选择动作：
   - **弹窗优先（P1-M1）**：先检测弹窗（`detectDialog`）：`PERM`（权限弹窗，包名 permissioncontroller/packageinstaller）、
     `CONFIRM`（rid 含 `sub_screen_delete_confirm/title` 或 Delete+Cancel / 删除+取消按钮对）、
     `SYSTEM_BLOCK`（android/systemui 聚焦窗口且含 isn't responding/keeps stopping/has stopped/无响应/已停止运行/Close app/关闭应用；
     `Wait/等待` 仅作为策略优先点击按钮，不作为检测关键词）、`GENERIC`（其他被聚焦的 android/systemui 弹窗）。
     策略：`PERM` 默认允许（优先用 `AccessibilityNodeInfo.performAction(ACTION_CLICK)` 点击
     `While using the app/Allow/允许/确定` 等**精确文本匹配**按钮——`findAccessibilityNodeInfosByText` 为子串匹配，
     必须再校验 `getText()/getContentDescription()` 与关键词 `equalsIgnoreCase`，避免误点 `Don't allow/不允许`；
     失败再 `tapNode`，再失败 BACK；`dlg=PERM` 时实测副屏 Presentation 窗口层高于权限弹窗导致触摸被遮蔽，a11y 点击可绕过）；
     `SYSTEM_BLOCK` 点 `Wait/等待` → `Close app/关闭应用` → BACK；
     `GENERIC` 点 `Cancel/取消 → OK/确定 → BACK`；`CONFIRM` 前 2 步按正常流程探索（可覆盖 Delete/Cancel 两分支），
     同签名连续第 3 步起强制取消/BACK；同签名第 4 步起直接 BACK 升级兜底。
     动作记 `action=DLG_ALLOW/DLG_DISMISS/DLG_FORCE_DISMISS`，弹窗事件写 `dialogs.json`（`step` 与日志 `step=` 一致，含空窗口步）；
   - **按页调度（P1-M2）**：非弹窗步骤先 `updatePageStats`，按 pageId 维护**本次访问**步数/最近新元素步号（`sCurStep+1`）/DONE/未尝试数：
     页面切换重置本次访问步数与 stale；同页有新元素被访问时更新 lastNew 并清除 DONE。模式：`CLICK(0)`（未尝试>0）；
     `SCROLL(1)`（未尝试=0 且存在 scrollable 节点；当前仅作为状态观测标记，不改变执行路径/权重，仅避免可滚动页因 stale 提前 ESCAPE）；
     `ESCAPE(2)`（本次访问步数≥预算 `pageBudget`（DONE 页为 `max(budget/4,4)`），或未尝试=0 且无可滚动节点且 `stale>=satSteps`）。
     ESCAPE 置 DONE、`satEscapes++`，并令 `sSamePageStreak=6` 走既有逃逸分支；`sPgEnter` 记录进页步号，
     `sPgLastNew` 仅在该次访问确有新元素被访问时非零（`stale` 取距新元素或进页的步数）；
     `satSteps<=0 && pageBudget<=0` 时关闭调度与自适应。页面/模式变化打印 `[ControlMonkey] PAGE page=.. mode=.. steps=.. untried=.. stale=..`；
   - **阈值自适应（P1-M2）**：仅 fastbot 模式执行（`sUseFastbot=0` 直接返回，heuristic 模式不打印 ADAPT/不修改阈值）；
     以启动参数为基线（`sBaseVisit/Tried/ScrollPct`），页面切换或每 10 步评估，`half = satSteps>0 ? satSteps/2 : 10`：
     高产页（本次访问确有新元素 `sPgLastNew!=0`、steps≥5 且 `stale < half`）→ `visit=base+1`、`tried` 不变、`scrollPct=base-10`；
     停滞页（`satSteps>0` 且 `stale >= half` 且 untried>0，与高产条件互斥）→ `visit=base-1`、`tried=base-1`、`scrollPct=base+20`；
     夹紧范围 visit 1..8 / tried 1..4 / scroll 0..70 并保留 `base<=0` 禁用语义；
     变化时打印 `[ControlMonkey] ADAPT page=.. visit=.. tried=.. scroll=..` 并 `sAdapts++`；
   - **转移记录与回放（P1-M3）**：每步 `computeStableKey` 计算稳定页面键 `sCurStableKey`（由节点 `cls|desc|rid;` 拼接后 hashCode
     十六进制，排除易变 `text`）；动作后 `setPendingAction` 记录动作类别（`TAP_NODE/REPLAY_TAP/FB_CLICK→TAP`、
     `LONG_NODE/ESCAPE_LONG/REPLAY_LONG/FB_LONG_CLICK→LONG`、`SWIPE_NODE/REPLAY_SWIPE→SWIPE`、
     `BACK/ESCAPE_BACK/REPLAY_BACK/FB_BACK→BACK`；`GESTURE/TAP_RANDOM/FB_SCROLL_*/FB_NOP/FB_FUZZ/DLG_*` 不记）
     与动作执行时缓存的目标键 `sLastTargetKey`（`nodeTarget` 按 `R:<rid>` > `D:<desc>` > `C:<cls>` 生成并清洗 `|`/Tab/CR/LF 为 `_`；
     `TAP/LONG/SWIPE` 需 `sLastOk!=0` 且目标有效（非 `-`/`fb:rect`/`back`/空），否则清空 pending；`BACK` 目标 `-`）；
     下一步 `recordTransition` 在页面稳定键变化且 dst≠src 时写入
     `sTrans["<srcStable>|<kind>|<targetKey>"]="<dstStable>"`（上限 200 条，`transitions.txt` TSV）；`REWAKE`/`HARD_RESET` 清空 pending；
     卡页时（`sPageMode==2` 或 `sSamePageStreak>=6`）`tryReplay` 选取当前页未尝试的转移边回放（`TAP/LONG/SWIPE/BACK`，
     `findNodeByKey` 支持 `R:`/`D:`/`C:` 且所有命中必须 `isCandidate`；当前页无未尝试边时清空该页前缀的 tried 记录实现轮转复用；
     `execReplay` 返回 1=成功 / 2=暂不可执行（如 `BACK` 时无焦点窗口，移除 tried 待后续重试）/ 0=失败），
     执行动作 `REPLAY_TAP/REPLAY_LONG/REPLAY_SWIPE/REPLAY_BACK` 并计入 `replays`；每页连续回放上限 2，切页时重置该计数；
     `replay=0` 关闭回放；`replayLoad` 非 0 时启动从 `transitions.txt` 加载轨迹（默认关闭，避免跨轮次污染 A/B）。
   - **卡页逃逸**（同页 ≥6 步）：有焦点窗口（如壁纸选择器）时 35% `ESCAPE_BACK` / 45% `ESCAPE_LONG` / 20% `GESTURE`；
     无焦点（封面屏/相机页）时 35% `ESCAPE_LONG` / 65% `GESTURE`；
   - 正常路径：`gesturePct` 概率全屏手势（右滑=开副屏相机、左滑=换壁纸、上/下滑，四个方向按序列轮换保证都测到）；
     有焦点窗口时再加 10% `BACK`；
     否则从候选中选节点：候选 = `text` 或 `desc` 非空 或 `clickable` 或 `scrollable`；
     权重 = 10 + clickable(8) + scrollable(3) + 有文本/描述(4) + 本页未试过(8) − 3×全局访问次数 − 3×本页元素尝试次数（最小 1，不硬排除）；
   - 节点动作：可滚动节点 50% 概率在节点内滑动（`SWIPE_NODE`）；否则 20% 长按（`LONG_NODE`，720ms；封面屏长按=换壁纸→打开壁纸选择器）、
     其余在节点 bounds 内（留 1/8 边距）点击（`TAP_NODE`）；无候选时全屏随机点击（`TAP_RANDOM`）。
5. 注入：
   - 触摸：`InputManagerGlobal.injectInputEvent(MotionEvent, WAIT_FOR_FINISH)`，`displayId=profile.displayId`、坐标使用 profile/自动探测的真实副屏尺寸；
   - 长按：DOWN → 保持 720ms → UP（返回按 DOWN 或 UP 任一成功计，避免动作已生效但界面切换导致 UP 失败被误记）；
   - BACK：`KeyEvent(downTime,eventTime,action,KEYCODE_BACK,0,0,-1,0,0,SOURCE_KEYBOARD(0x101))` + `setDisplayId(profile.displayId)`
     （注意 `KeyEvent(II)` 构造的 source=UNKNOWN 会被注入拒绝，必须用 10 参构造并设 source=KEYBOARD），失败自动重试 1 次（间隔 150ms）。
6. 每步间隔 = `max(throttle + random(0..150ms), 350ms)`：副屏 GestureRouter 的“双击灭屏”判定窗口是
   两次 DOWN 间隔 20~300ms（`getDoubleTapTimeout=300ms`，`rearDoubleTapSleep`），350ms 下限可避免连续点击误触灭屏。
7. 记录访问次数，打印每步日志：
   `step=<n> action=<TAP_NODE|LONG_NODE|SWIPE_NODE|GESTURE|BACK|ESCAPE_BACK|ESCAPE_LONG|REPLAY_TAP|REPLAY_LONG|REPLAY_SWIPE|REPLAY_BACK|TAP_RANDOM|SKIP_NO_WINDOW|REWAKE|HARD_RESET|DLG_ALLOW|DLG_DISMISS|DLG_FORCE_DISMISS|FB_*> ok=<0|1> nodes=<树节点数> unique=<已覆盖唯一节点数> target=<cls|text|desc|bounds> mode=<0|1|2>`
   （`mode` 为 P1-M2 当前页模式：0=CLICK / 1=SCROLL（观测标记）/ 2=ESCAPE；另有 `[ControlMonkey] PAGE ...` 与 `ADAPT ...` 辅助日志；
   `summary.json` 中 `escapes` 仅统计实际执行的 ESCAPE_BACK/ESCAPE_LONG 动作数，`satEscapes` 为调度 ESCAPE 步数（含该步走 GESTURE 的逃逸））
   结束打印：`SUMMARY steps=.. ok=.. fail=.. empty=.. uniqueNodes=.. pages=.. rewakes=.. hardResets=..`，
   随后打印 `PAGES n=..` + 每页标签（`page#k: 首个候选节点信息|nodes=N`）与 `elem: <cls|text|desc|rid> x<访问次数>` 全部元素清单；
   同时把 `summary.json`（`decider/seed/steps/ok/fail/empty/uniqueNodes/pages/rewakes/hardResets/dialogs/dialogPages/satEscapes/escapes/adapts/replays/transitions/thresholds`，
   其中 `thresholds={visit,tried,scrollPct,satSteps,pageBudget}` 为当前生效阈值）写到 `/data/local/tmp/ControlMonkey/summary.json`，
   弹窗事件写 `/data/local/tmp/ControlMonkey/dialogs.json`（`[{step,type,pkg,sig,pageId,count,action,ok}]`），
   转移图写 `/data/local/tmp/ControlMonkey/transitions.txt`（行格式 `srcStable<TAB>kind<TAB>targetKey<TAB>dstStable`），
   并在每个新页面首次出现时保存 `pages/page-<id>.xml`（与 Fastbot 输入相同的 `<node ... bounds="[l,t][r,b]">` 树，限深 25）。

### 复核修复记录（2026-12-25 外部门禁评审）

- **PR #57 评审**：`fbClickBlocked` 分支反转（`visitCount>=4` 或 `triedElem>=2` 才拦截重复点击）；滚动门控概率修正为
  40%（`scrollGate`，存在未尝试元素时 `rand<40` 拦截）、门控改为惰性计算；XML 快照仅在 `sPages.size()` 增长时写入；
  `REWAKE`（仅 `streak==3`，不清零计数）与 `HARD_RESET`（`streak>=5`）解耦；`writeText` 改用 `java.nio.file.Files.write`
  并记录失败日志；`hardReset` 重定向子进程输出并记录异常；dex 推送改为 md5 比对（跨平台）。
- **PR #54 评审**：`norm` 4 处跳转反转（此前所有非空文本都被归一化为 `#num`）→ 改为仅数字/`:`/空格/`.` 组成的文本归一化，
  其余保留原文；`weight` 下限钳制 `if-lez`→`if-gtz`（此前试过 1 次权重即塌缩为 1）；`tapNode` 边界判断 `if-le`→`if-gt`
  （此前恒定点击控件左上 1/8 固定点，现为 1/8 边距内随机点）；`run_control_d2.sh`/`run_monkey_d2.sh` 去除 Bash 4 `mapfile`，
  兼容 macOS Bash 3.2；`tryWake` 缓存 system Context（`sWakeCtx`）；`steps<=0` 表示不限步数（仅受 `runtimeMin` 限制，
  脚本在两者同时为 0 时报错退出）。
- **PR #56 评审**：`findNodeAt` 改为返回包含坐标的**最小面积**候选节点（同面积取 DFS 靠后/最内层），避免子按钮点击被
  归因给外层全屏容器；`FB_SCROLL_*` 不再调用 `markPointTried`（日志 target=`fb:scroll`，不污染元素覆盖/尝试计数）；
  `fbInit`/`fastbotAct` 增加异常兜底（`InitAgent` 失败自动回退启发式并关闭 fastbot；`fastbotAct` 异常回退启发式并打印日志）；
  `FB_FUZZ` 每个 burst 动作后间隔 400ms（降低双击灭屏窗口风险）；启动横幅补充 `decider` 参数。
- 修复后重建 `bin/ControlMonkey.dex`（20,212 B，md5 `bcff29e3a152731c721283a6f83f388d`），并重跑多种子验证与 A/B
  以刷新基线数据（见 `evidence/multiseed_validation_20261225.md`、`evidence/p0_hybrid_ab_20261225.md`）。

### P1 M1 进展（2026-12-26）：弹窗处理 + 参数化/窗口枚举

- 引擎：`bin/ControlMonkey.dex` 25,324 B，md5 `60d46a7d70731c94e2f7f0fd4ca388a7`；详细验证见
  `evidence/p1_m1_popup_20261226.md`。
- **PR #58 复核修复**：`a11yClickByTexts` 增加文本/描述精确匹配（防子串误点 `Don't allow/不允许`）；`popupAct` 点击失败回退
  BACK、同弹窗第 4 步起强制 BACK 升级；`dialogs.json` 的 `step` 改用循环步号 `sCurStep`（与日志一致）；`getRoot2` 回退首个
  非空根窗口；`fbClickBlocked` 阈值 `<=0` 视为禁用对应门控；`detectDialog` 对 `android`/`systemui` 增加 `sFocused` 校验。
- 阶段 0：`main` 支持可选参数 8~12（`clickVisit clickTried scrollGatePct satSteps pageBudget`，缺省 4/2/40/20/40），
  `fbClickBlocked`/`scrollGate` 改用静态阈值；`summary.json` 新增 `dialogs/dialogPages/thresholds`；
  `getRoot2` 改为遍历 display 2 窗口并优先系统弹窗窗口（`permissioncontroller`/`packageinstaller`，或焦点 `android`/`systemui`），
  并记录 `sWinCount`/`sRootPkg`。
- 阶段 1：`detectDialog`（PERM/CONFIRM/SYSTEM_BLOCK/GENERIC）与 `popupAct` 策略；`PERM` 默认允许——
  副屏实测 Presentation 窗口层（mBaseLayer 31000）高于权限弹窗（21000，无 `canOccludePresentation`），注入触摸被 Presentation
  遮挡，改用 `AccessibilityNodeInfo.performAction(ACTION_CLICK)` 点击弹窗按钮（失败回退 `tapNode`/BACK），实测权限弹窗允许成功；
  `CONFIRM` 前 2 步正常探索，连续第 3 步起 `DLG_FORCE_DISMISS`（取消/BACK）；`dialogs.json` 记录弹窗事件。
- 验证：反射单测（`isOverlayPkg` 5 例、`detectDialog` 4 例）通过；5 步启发式冒烟与参数透传通过；权限弹窗端到端
  （`DLG_ALLOW` 后 CAMERA `granted=true`、弹窗关闭、相机页正常）与删除确认弹窗端到端（步 4/5 正常探索 Delete/Cancel，
  步 6 `DLG_FORCE_DISMISS` 取消成功，`dialogs=2 dialogPages=1`）通过；30 步 fastbot `fail=0 empty=0`。

### P1 M2 进展（2026-12-26）：按页调度 + 阈值自适应

- 引擎：`bin/ControlMonkey.dex` 27,564 B，md5 `c0f8bc0a82f203915f76529f4452a3e0`；详细验证见
  `evidence/p1_m2_sched_adapt_20261226.md`。
- 阶段 2：按 pageId 维护**本次访问**步数/进页步号 `sPgEnter`/最近新元素 `sPgLastNew`（仅本次访问确有新元素时非零）/DONE/未尝试数（上限 256）；
  页面切换重置本次访问统计；模式 `CLICK(0)/SCROLL(1)/ESCAPE(2)`（`untried>0` → CLICK；`untried=0 && 可滚动` → SCROLL 观测标记；
  预算达到或 `untried=0 && 无滚动 && stale>=satSteps` → ESCAPE）；ESCAPE 置 DONE、`satEscapes++` 并走既有逃逸分支；
  `PAGE` 日志、每步 `mode=`、`summary.json` 增 `satEscapes/escapes/adapts`；`satSteps<=0 && pageBudget<=0` 关闭调度与自适应。
- 阶段 3：仅 fastbot 模式执行（heuristic 不打印 ADAPT/不修改阈值）；以启动参数为基线，`half = satSteps>0 ? satSteps/2 : 10`：
  高产页（本次确有新元素、steps≥5 且 `stale < half`）→ `visit+1 / tried 不变 / scroll-10`；
  停滞页（`satSteps>0` 且 `stale >= half` 且 untried>0，互斥）→ `visit-1 / tried-1 / scroll+20`；夹紧（visit 1..8 / tried 1..4 / scroll 0..70）。
- **PR #59 复核修复**：`sPgEnter` 与真实新元素区分（零产出不再误判高产）；高产/停滞条件互斥；自适应仅 fastbot；`sEscapes` 仅计实际
  ESCAPE_BACK/ESCAPE_LONG；弹窗后同步 `sPrevVisitedSize`；tighten 的 visit 下限改 1；README 注明 SCROLL 为观测标记。
- 最终版 A/B（PR #59 修复后，4 seed × 500 步 × 2 组，2026-12-26 18:38–19:20）：
  - heuristic：`1940 ok + 60 empty`，`fail=0`，`adapts=0`；uniqueNodes 全 18（均值 18.0），pages 7/7/7/7（均值 7.0），并集 **18 元素 / 8 页面形态（去重标签）**。
  - fastbot：`1899 ok + 99 empty + 2 fail（seed31415926 step350-351 瞬态）`，`fail` 外其余 0；uniqueNodes 18/18/17/18（均值 17.75），
    pages（summary 计数）9/11/10/10（均值 **10.0**），并集 **19 元素 / 8 页面形态（去重标签）**（独有 `Corgi pet live wallpaper` 元素与 `nodes=9` 页面）。
  - 自适应 `ADAPT` 仅 fastbot `(5,2,30)` 6 次 / 基线 6 次（修复前 64/64 对）；收紧 `(3,1,60)` 在 A/B 中 0 次（单测已覆盖）。
  - 与 M1 基线（heuristic 1946/54，unique 17.75、pages 8.0；fastbot 1949/49+2fail，unique 17.75、pages 9.0/并集 8）相比：
    fastbot unique/pages 标签并集持平，summary pages 均值升（9.0→10.0），空窗口 4.95% vs 2.45%；heuristic unique 更稳定（全 18）、pages 略降（8.0→7.0）。
  - 调优记录：初版累计页统计/强 SCROLL 偏置/大幅放宽（6/3/20）导致回归，改为按次访问统计并保守调优；M2 关闭对照
    （`4 2 40 0 0`，2 seed fastbot）unique 19/19、pages 9/8、empty 12/30。

### P1 M3 进展（2026-12-27；PR #60 复核修复重测 2026-12-28）：稳定页面键 + 转移图/卡页回放

- 引擎：`bin/ControlMonkey.dex` 31,888 B，md5 `aef9bb95e3c46e5d424cc59aa0d26f49`；详细验证见
  `evidence/p1_m3_replay_20261227.md`。
- 稳定页面键 `sCurStableKey` = hash(`cls|desc|rid;`)，排除易变 `text`；每步 `computeStableKey` + `recordTransition`
  在页面变化且 dst≠src 时记录 `sTrans["srcStable|kind|targetKey"]="dstStable"`（上限 200 条）；
  kind 映射 `TAP_NODE/REPLAY_TAP/FB_CLICK→TAP`、`LONG_NODE/ESCAPE_LONG/REPLAY_LONG/FB_LONG_CLICK→LONG`、
  `SWIPE_NODE/REPLAY_SWIPE→SWIPE`、`BACK/ESCAPE_BACK/REPLAY_BACK/FB_BACK→BACK`（`GESTURE/TAP_RANDOM/FB_SCROLL_*/FB_NOP/FB_FUZZ/DLG_*` 不记）；
  目标键由 `nodeTarget` 生成并缓存 `sLastTargetKey`（`R:<rid>` > `D:<desc>` > `C:<cls>`，清洗 `|`/Tab/CR/LF 为 `_`）；
  无效目标/`sLastOk=0` 清空 pending，`REWAKE`/`HARD_RESET` 后清 pending。
- 卡页（`mode==2` 或 `sSamePageStreak>=6`）时 `tryReplay` 回放当前页未尝试转移边（`REPLAY_TAP/LONG/SWIPE/BACK`）：
  `findNodeByKey` 支持 `R:`/`D:`/`C:` 且仅命中候选节点（`isCandidate`，不误点非候选根容器）；
  `execReplay` 返回 1=成功 / 2=暂缓（`BACK` 无焦点时移除 tried 待后续重试）/ 0=失败；当前页边耗尽时清空该页前缀 tried 实现轮转复用；
  每页连续回放上限 2（切页重置计数）；`replay=0` 关闭；`replays` 计数。
- 结束时写 `transitions.txt`（TSV，`split("\\|", 3)`）；`replayLoad` 非 0 时启动加载（默认 0 关闭），此时脚本保留该文件。
- PR #60 复核修复：P1-1 目标键 `R>`D>`C` + `findNodeByKey` 强制 `isCandidate`；P1-2 切页重置 `sReplayPage/sReplayCnt`；
  P1-3 补 `FB_CLICK/FB_LONG_CLICK/FB_BACK` 映射；P2-1 去 `GESTURE/TAP_RANDOM`；P2-2 tried 轮转与 `BACK` 暂缓重试；
  P2-3 分隔符清洗 / `sLastOk` 校验 / 硬复位清 pending / 脚本 `REPLAY_LOAD != "0"` 口径统一。
- 最终 A/B（4 seed × 500 步 × 2 组，2026-12-28 01:06–01:47，默认 `replay=1 replayLoad=0`）：
  - heuristic：`1921 ok + 79 empty`，`fail=0`，replays 126；uniqueNodes 16/19/18/18（均值 17.75），pages 7/9/10/7（均值 8.25），
    并集 **19 元素 / 10 页面标签**（含空标签与 nodes 数变体；覆盖 Corgi/Dark beach/确认弹窗）；
  - fastbot：`1904 ok + 94 empty + 2 fail`（seed 20261225 step 99/100 `FB_SCROLL_*` 瞬态），replays 156；
    uniqueNodes 18/18/19/12（均值 **16.75**；seed 27182818 仅 12），pages 8/8/9/8（均值 8.25），
    并集 **19 元素 / 9 页面标签**（与 heuristic 并集元素完全一致）；
  - **两组并集均 19 个候选元素且集合一致，无 `android.widget.FrameLayout###` 非候选根容器**；
    2026-12-27 初版的“fastbot 并集 20 新增 `FrameLayout###`”为 P1-1 缺陷造成的统计污染，已作废并由本轮替换；
  - 与 M2 基线（fastbot unique 17.75/并集 19、pages 10.0/8；heuristic 18.0/18、pages 7.0/8）相比：
    heuristic 并集 18→19（补齐 Corgi 元素）、fastbot 并集持平 19；pages 标签并集 10 / 9（含空标签与节点数变体）；
    空窗口 3.95% / 4.7%（基线 3.0% / 4.95%）；回放 126 / 156 次全部 `ok=1`。
- `replay=0` 消融对照（4 seed × 500 步 × 2 组，2026-12-28 09:41–10:22，其余参数/seed 与 `replay=1` 配对一致）：
  - heuristic：`1934 ok + 66 empty`、`fail=0`、replays 0；uniqueNodes 16/15/16/16（均值 15.75），pages 全 7（均值 7.0），
    并集 **16 元素 / 7 页面标签**；对比 `replay=1`（17.75 / 19 / 8.25 / 10）：unique 均值 +2.00、并集 +3（补回 Dark beach、
    `home_time_image`、`home_date`）、pages 均值 +1.25，空窗口 +0.65pp（3.30% vs 3.95%）；
  - fastbot：`1895 ok + 105 empty`、`fail=0`、replays 0；uniqueNodes 16/19/19/19（均值 18.25），pages 8/8/9/10（均值 8.75），
    并集 **19 元素 / 9 页面标签**；对比 `replay=1`（16.75 / 19 / 8.25 / 9）：unique 均值 −1.50（seed 27182818 12 vs 19 离群）、
    pages −0.50、并集持平，空窗口 −0.55pp（5.25% vs 4.70%）；fastbot 侧未观测到回放稳定增益；
  - 两组合计空窗口 4.28% vs 4.33%（+0.05pp，基本持平），跨组元素并集均 19；`replay=1` 的覆盖收益主要体现在 heuristic，
    fastbot 回放约占 8% 步数。详见 `evidence/p1_m3_replay_20261227.md`「replay=0 消融对照」。

### P2 阶段 0 工程复利底座（2026-12-28）：Java 源码 + javac/d8 + 入库单测 + 命名参数

- 引擎：`bin/ControlMonkey.dex` 47,552 B，md5 `3d04f7ab4b87ce6e4525ef988eeaba63`（由 `src/java/` 经 `javac -source 8 -target 8` + `d8` 构建）。
- 源码拆分（`src/java/controlmonkey/`）：`Engine`（主循环/入口）、`Config`（命名+位置参数解析）、`State`、`NodeInfo`/`Bounds`、
  `Util`、`NodeOps`、`Pages`（页面/调度/阈值/转移）、`Replay`、`Dialogs`、`Actions`、`A11yTree`、`Input`、
  `Platform`（隐藏 API 反射桥，集中 `UiAutomation`/`InputManagerGlobal`/`DisplayManagerGlobal`/隐藏事件构造）、`Fastbot`（反射适配，仓库不含 Fastbot API/工件）、`Artifacts`；
  默认包 `ControlMonkey` 仅保留兼容 `app_process /system/bin ControlMonkey` 的入口。
- 构建：`tools/build_dex.sh control`（`tools/toolchain.sh` 自动发现 JDK/d8/android.jar，支持 `JAVAC/JAVA/D8/ANDROID_JAR/ANDROID_HOME` 覆盖）；
  `RearWake`/`A11yProbe2` 当时仍用 smali 构建（P3-M2 已移除 RearWake，仅 A11yProbe2 保留 smali）；原 `src/ControlMonkey.smali`、`src/NodeInfo.smali` 已移除。
- 单测入库：`tools/run_tests.sh host`（纯逻辑 `SelfTestCore`，215 checks 通过，无需 Android SDK）、
  `tools/run_tests.sh device`（`tests/java/controlmonkey/DeviceSelfTest.java`：纯逻辑 + 隐藏 API 桥 + 产物 I/O（临时目录 + 清理），231 checks 通过）。
- 命名参数契约：`--steps --throttle-ms --gesture-pct --seed --runtime-min --depth --decider --click-visit --click-tried
  --scroll-gate-pct --sat-steps --page-budget --replay=off|legacy|auto --replay-load=0|1 --empty-retry=N`；
  仅保留原 14 个位置参数向后兼容；脚本内部已改用命名参数调用引擎。`--replay=auto` 与 `--empty-retry` 在阶段 0 仅解析预留（阶段 1 已实现）。
- 等价性：与 `main@b24cee0`（smali dex 31,888 B md5 `aef9bb95…`）在相同 seed=555、20 步 heuristic 直接运行下完整日志 **0 差异**（逐字节一致，含 PAGE/步骤/SUMMARY/PAGES/elements；在 `816d3c9` 验证）；
  fastbot 25 步冒烟通过（含 `FB_CLICK/FB_SCROLL_*` 经反射适配正常）。
- PR #63 复核 P2 修复：`DeviceSelfTest` 改用独立临时产物目录 `/data/local/tmp/ControlMonkeyTest` 并在 `finally` 清理（不污染 `--replay-load=1` 正式产物），`SelfTestCore` 临时文件改用 `java.io.tmpdir`；`tools/run_tests.sh device` 直接 d8 测试用主 dex 到 `build/` 推送，不再覆写版本控制的 `bin/ControlMonkey.dex`；`Config` 校验 `--decider=heuristic|fastbot`、拒绝 >14 位置参数及以 `--` 开头的空格取值；`toolchain.sh` 增加 macOS SDK 路径并新增 GitHub Actions host 单测 CI（`.github/workflows/stability-secondary-display-monkey.yml`）。
- 4×500×2 回归 A/B（2026-12-28 11:36–12:17，默认 `replay=1/legacy`）：heuristic `1967 ok + 33 empty`、`fail=0`，
  unique 18/19/18/18（均值 18.25）/并集 19，pages 7/8/8/6（均值 7.25）/标签并集 8，replays 107；
  fastbot `1929 ok + 69 empty + 2 fail`（瞬态 FB_SCROLL），unique 全 19（均值 19.0）/并集 19，pages 10/9/11/10（均值 10.0）/标签并集 8，replays 149；
  与 PR #60 基线（heuristic 1921 ok+79 empty/unique 17.75/并集 19/pages 8.25；fastbot 1904 ok+94 empty+2 fail/unique 16.75/并集 19/pages 8.25）
  相比无覆盖/稳定性回归（并集均 19、rewakes/hardResets 0、无新增 crash/tombstone）；因逻辑等价，数值差异归因于运行批次波动。
  详见 `evidence/p2_stage0_foundation_20261228.md` 与 `evidence/stage0_equiv_seed555.txt`。

### P2 阶段 1：精简版 P2（2026-12-28）：空窗口观测 / auto 回放 / 安全滑动 / hardReset E2E

- 引擎：`bin/ControlMonkey.dex` 51,524 B，md5 `0f1a7d52b94bdbc6fae94da58d3c48e3`。
- **空窗口观测 + `waitRoot2()`**：`Empty.classifyEmpty(displayOn,winCount)`（off>no_win>no_root）+ `summary.json` 新字段
  `emptyReasons`/`emptyRetries`/`emptyRecovered`/`emptyRaw` + `[ControlMonkey] EMPTY_STATS ... rawPct/finalPct`；
  `Engine` 仅在最终 SKIP 时重新分类并累计原因，恢复成功时同一步继续（不记 SKIP/步号）；观测 A/B（`empty-retry=0`，4×500×2）中 133 次空窗口
  全为 `no_root` 106（79.7%）/`no_win` 27（20.3%），`off=0` → 默认开启 `--empty-retry=2`（2×120ms）。
- **`--replay=auto`**：`ReplayPolicy.allowAuto` — heuristic 保留原触发 + 动态 10% 比例预算（`sStepsDone>=20 && sReplays*100 >= sStepsDone*10` 暂停）；
  fastbot 仅 `mode==2` 触发 + 动态 5% 预算；`off/legacy/auto` 命名参数可用，默认仍 `legacy` 兼容。
- **安全 `swipe()`**：新增 `Swipe.run` 状态机 — DOWN 失败仅重试 1 次；DOWN 成功后 MOVE/UP 失败补发 `ACTION_CANCEL` 且不重试；`Input.swipe` 委托之。
- **`clearPending()` 下沉 + E2E**：`A11yTree.tryWake()`/`hardReset()` 内部清 pending；`tools/run_tests.sh e2e` 拉起副屏相机后调用 `hardReset()`，
  验证进程退出、副屏恢复、pending 清空（`HARD_RESET_E2E_OK`）。
- 测试：`tools/run_tests.sh host` 256 checks；`tools/run_tests.sh device` 272 checks；`e2e` 通过（当时先 RearWake 唤醒再滑屏拉起相机；P3-M2 起改为 ControlMonkey `--wake-only`）。
- PR #64 复核修复：rebase main 解决 changelog 冲突；`run_e2e` 退出码修正 + RearWake 唤醒；`Swipe` DOWN 重试前 80ms 退避；启动横幅打印 `emptyRetry`。
- 验证 A/B（`--replay=auto --empty-retry=2`，4×500×2，15:19–16:01）：heuristic `1980 ok + 20 empty`、`fail=0`、replays 117（5.9%，未触顶 10% 预算）、
  unique 均值 15.25 / 并集 16（本轮批次缺封面屏 3 元素）；fastbot `1929 ok + 68 empty + 3 fail`（瞬态 FB_CLICK）、replays 19（仅 mode==2，较 legacy 143 降 86.7%）、
  unique 均值 18.25 / 并集 19；`emptyRecovered=3`（fastbot raw 71→final 68）。
- 2000 步长跑（`--replay=auto --empty-retry=2`）：heuristic `1958 ok + 42 empty`、`fail=0`、unique 19 / pages 8、replays 115；
  fastbot `1928 ok + 66 empty + 6 fail`（既有 loading 过场页瞬态）、unique 19 / pages 12、replays 18（0.93%）。详见 `evidence/p2_stage1_minimal_20261228.md`。

### P3-M2：DeviceProfile + 硬编码收口 + `--wake-only`（2026-12-28）

- 引擎：`bin/ControlMonkey.dex` 57,264 B，md5 `9948bfe9bca0d96f2d066c75661058b2`（含 PR #67 复核修复；初始提交为 57,032 B `cf56b3c7…`）。
- **DeviceProfile**：新增 `src/java/controlmonkey/DeviceProfile.java`，字段含 `displayId/width/height/cameraPkg/shellPkg/wakeAction/
  wakeComponentPkg/wakeComponentClass/wakeKeyCode/wakeFlags/sleepTimeoutSetting/fastbotModel/fastbotPagePrefix/cancelX/cancelY`；
  内置默认 `mly_lx2`，支持 `--profile=<内置名|本地 properties 文件>`（脚本自动推送为 `/data/local/tmp/ControlMonkey-profile.properties`）
  与高频 CLI 覆盖 `--display-id`、`--camera-pkg`；示例/默认属性见 `profiles/mly_lx2.properties`。
- **硬编码收口**：
  - 尺寸：`Platform.detectDisplaySize(displayId)` 通过 `Display.getRealMetrics()` 读取逻辑真实尺寸（rotation 自动生效；MLY-LX2 返回 **296x240** 而非物理 mode 240x296），
    失败时回退 profile 的 width/height；`Input` 全屏手势/随机点击/FB 滑动矩形全部改按 profile 宽高比例计算且在 296x240 下保持原值；
  - 显示 id：`Platform.isDisplayOn(displayId)`、`A11yTree.getRoot2()` 窗口选择、MotionEvent/KeyEvent displayId、`hardReset`/`input` 命令全部使用 profile；
  - 包名/唤醒/睡眠：`tryWake()` 使用 profile 的 action/component/keycode/flags，`hardReset()` 使用 cameraPkg/displayId/cancelX/cancelY；
    `Fastbot` 模型名/`pageActId` 前缀/默认矩形使用 profile；
  - **淘汰 `RearWake.smali`/`RearWake.dex`**：新增 `ControlMonkey --wake-only`（`Looper.prepareMainLooper()` + Profile `tryWake()`，无 UiAutomation 初始化），
    `run_control_d2.sh`、`run_monkey_d2.sh`、`tools/run_tests.sh e2e` 均已改为调用 `--wake-only`；`tools/build_dex.sh` 移除 wake 目标；
  - 脚本/E2E：`run_control_d2.sh` 通过 `tools/profile.sh` 读取 profile 属性（预授权包、睡眠设置、显示检测、CANCEL 坐标、wake-only/引擎参数），
    本地 profile 自动推送；`tools/run_tests.sh e2e` 的 display id/camera 包/CANCEL/swipe 坐标可由 `E2E_*` 环境变量覆盖并从 profile 派生默认值；
    `tools/toolchain.sh` 增补 `ADB_BIN` 自动发现（含 macOS `$HOME/Library/Android/sdk/platform-tools/adb`）。
- 测试：host `308` checks；device `324` checks（`DEVICE_DISPLAY_ON=true SIZE=296x240`、`DEVICE_TREE_NODES=...`）；e2e `7` checks 通过。
- 等价性：旧 dex（`0f1a7d52…`）与新 dex（`cf56b3c7…`）同初始状态、seed=555、20 步 heuristic 位置参数直跑完整日志 **0 差异**（逐字节一致）；
  PR #67 复核修复仅新增边界校验/`positiveSpan`（296x240 下数值不变），冒烟/命名参数/`--profile` 文件/`--display-id`/`--camera-pkg` 与 `--wake-only` 均通过。
- PR #67 复核修复：`run_monkey_d2.sh` 两个 dex 改为 md5 比对重推（实测设备残留旧 dex 时自动更新并运行成功）；空 `sleep.timeout.setting` 跳过设置；
  `DeviceProfile.validate()` 校验 `wake.action` 非空与 `cancel.x/y >= 0`；`Input.globalGesture()` 使用 `Util.positiveSpan()` 防 1px 越界并补 host 单测；
  脚本 display id 匹配改为数字边界正则；`run_device` 透传 display id；`run_control_d2.sh` 拒绝空 `--display-id=`/`--camera-pkg=`。

### P3-M1：外部事件场景注入器（2026-12-30）

- 引擎：`bin/ControlMonkey.dex` 90,612 B，md5 `c801750f09d09a0225dde9d64828fe3e`（含 P3-M1 场景模块）。
- 新增 `scenarios/mly_lx2.json`（8 场景）与 `scripts/run_scenarios_d2.sh`（模式 A/B）、`tools/run_tests.sh scenario`；
  纯逻辑模块 `Json/ScenarioObservation/ScenarioJudge/ScenarioCatalog/ScenarioReport`，设备侧 `ScenarioDevice`（模式 A 执行器，
  无障碍 `ACTION_CLICK` 精确点击 MainActivity 调试按钮）与 `ScenarioConductor`（模式 B 并发注入）。
- 模式 A（默认 solo）：逐场景 `resetBaseline`（hardReset 关闭相机/清触点 + 返回键退出壁纸轮播 + 校验监听态）→
  inject → 轮询 observe → cleanup → 等待恢复 → crash/tombstone/residual 检查；报告含每场景注入/观测/清理/恢复结果、
  `new_page`/`new_elements`/`loading_seen`/`after` 快照；脚本退出兜底 `cmd battery reset`/CANCEL/CLOSE 广播。
- 模式 B（concurrent）：`run_control_d2.sh --scenarios=<file> --scenario-interval-steps=N` 驱动 `ScenarioConductor`，
  在步数间隔注入场景并输出 `[Scenario] step=.. id=.. phase=inject|observe|cleanup ok=..`；报告记录 `inject_step/cleanup_step/
  new_pages_during/new_elements/fails_during/empties_during/events[]`（事件期间引擎 fail/空窗不隐藏）。
- `mode_camera` 过场页：`ScenarioJudge.isModeCamera` 显式识别 `com.android.externaldisplay:id/mode_camera`（nodes=5）并记录 `loading_seen`。
- 验证：host `369` checks / device `385` checks / e2e `7` checks 通过；模式 A 全量 8/8 通过
  （observed 8、recovered 8、new_pages 8、new_elements 21、loading_seen 1、crashes/tombstones/residual 0，
  camera_preview 命中 `loading=true`）；模式 B 全量 8 场景（steps=85, interval=10）`total=8 ok=8 failed=0 observed=8 recovered=8
  new_pages=8 new_elements=22 loading_seen=1 crashes/tombstones/residual=0 fails_during=3 empties_during=5`
  （引擎 `SUMMARY steps=80 ok=77 fail=3 empty=5 uniqueNodes=11 pages=11`），`[Scenario]` 时间线标记与报告 `events[]` 一致。
  详见 `evidence/p3_m1_scenarios_20261230.md`。

## 异常现场采集与归因（P3-M3a）

`scripts/collect_incident_d2.sh` **平台优先（Platform-first）**：MTK AEE / SPRD Uniview 负责的 crash/ANR/tombstone 现场只记录引用与窗口内元数据，
不重复 dump 大体积 logcat/dumpsys；ControlMonkey 侧补充平台日志不覆盖的副屏功能异常与 Monkey 上下文关联。

```bash
# 手动采集（默认输出 logs/incidents/<id>/，含 incident.json、report.md 与 raw/）
./scripts/collect_incident_d2.sh --trigger=manual
./scripts/collect_incident_d2.sh --trigger=scenario_failure --id=inc-001 \
  --profile=mly_lx2 --display-id=2 --camera-pkg=com.myos.camera \
  --steps-log=logs/run.log --since-epoch=$(date +%s)
# 平台未知或需要原始 logcat/dumpsys fallback 时
./scripts/collect_incident_d2.sh --full-syslogs

# 场景运行器失败时自动调用（run_scenarios_d2.sh rc!=0 时，自动传 run 开始时间与 steps log）
./scripts/run_scenarios_d2.sh --mode=concurrent --steps=85 --scenario-interval-steps=10
```

- 平台探测：`/data/ylog/uniview_exception` → `sprd_uniview`；`/data/aee_exp` / `/data/vendor/aee_exp` /
  `/data/vendor/mtklog/aee_exp` → `mtk_aee`；均不存在为 `unknown`。`raw/platform.txt` 记录 `platform/since_epoch`，
  `raw/platform_events.txt` 记录窗口内文件元数据行 `mtime|size|path`（不复制平台大文件）。
- 默认平台已知时只采集：平台事件引用、`ps.txt`、`display_state.txt`、`tombstones.txt`/`tombstones_before.txt`、
  `controlmonkey/{summary.json,dialogs.json,transitions.txt,scenario_report.json,pages/*.xml}`、`profile.properties`、可选 `recent_steps.log`；
  仅平台 `unknown` 或指定 `--full-syslogs` 时才额外采集 `logcat_crash/events/main.txt`、`dumpsys_activity/display/input.txt`。
- 归因结果（`disposition` 区分证据来源）：
  - `platform`：平台事件 `platform_crash` / `platform_anr` / `platform_native_tombstone` / `platform_restart`（0.90–0.95）
    与 `platform_info` 通用事件（0.80）；
  - `fallback`：logcat 原始缓冲区 fallback 规则 `camera_crash` / `externaldisplay_crash` / `systemui_crash` / `other_crash` /
    `anr` / `native_tombstone`；平台已知时置信度降级至 0.55–0.60，仅作交叉验证；
  - `controlmonkey`：`display_off`（采集时实时 OFF 0.95 / summary off 0.70）、`scenario_failure`（0.80）、
    失败场景的 `window_stuck/mode_camera`（0.90）；`candidate`：高失败率或伴随 crash/tombstone/anr 的 `injection_fail_transient`
    （0.65/0.45）、非 launch-cover 的 mode_camera 页面快照（0.65）；
  - `info`：低失败率（<1%）`injection_fail_transient`（0.40）、`platform_info` 通用平台事件（0.80，不单独升级 verdict）；
  - `expected`：正常通过的 `camera_preview` loading、含 `camera_launch_cover` 的 `mode_camera` 页面快照（0.80）、
    通过的 `battery_low_15` 软灭屏空窗，不判为缺陷。
- `incident.json` 含 `raw_files`/`findings[]`（kind/disposition/confidence/process/timestamp/signature/occurrences/evidence/summary）
  与 `summary`（含 `platform`、`verdict`：`confirmed_platform_defect` / `confirmed_defect` / `controlmonkey_anomaly` /
  `anomaly_candidate` / `expected_transition` / `no_issue`）；`report.md` 为表格摘要。
- `IncidentCli`/`IncidentPackager`/`IncidentAnalyzer`/`IncidentReport` 纯 Java 逻辑由 `tools/run_tests.sh host` 覆盖
  platform-first、fallback 降级、expected 过场、去重与 verdict；真实设备采集见 `evidence/p3_m3a_incident_20261230.md`。
- 原始日志/设备 dump 只留 gitignored `logs/incidents/`，仓库仅保留脱敏证据摘要。

## STP / AIMonkey 包装（P3-M3b）

统一入口：`scripts/monkey_d2_stp.sh`（`stp/aimonkey/run.sh` 等价转发，`stp/aimonkey/bundle.json` 为 STP bundle 元数据）。

```bash
# 本地/CI dry-run（不访问设备，验证 STP 参数 -> ControlMonkey 命名参数映射）
./stp/aimonkey/run.sh --dry-run --steps=12 --seed=7 --events=default \
  --events-mode=concurrent --scenario-ids=debug_notify --report-dir=/tmp/stp-dry-run

# 真机：事件并发模式（run_scenarios + ControlMonkey）
./scripts/monkey_d2_stp.sh --run-id=stp-001 --out-dir=logs/stp/stp-001 \
  --steps=200 --seed=7 --decider=heuristic --events=default --events-mode=concurrent --scenario-ids=debug_notify

# 真机：纯引擎（run_control）
./scripts/monkey_d2_stp.sh --run-id=stp-002 --steps=0 --duration-min=10 --profile=mly_lx2 --events=none
```

- STP 参数映射（CLI 与 `STP_*` 环境变量）：`--steps/STP_STEPS`、`--duration-min/--runtime-min/STP_DURATION_MIN`
  （显式时长且未给 steps 时 steps=0 按时间跑）、`--seed/STP_SEED`、`--decider/STP_DECIDER`、`--profile/STP_PROFILE`、
  `--events=none|default|FILE/STP_EVENTS`（启用事件时默认 `events-mode=concurrent`，可显式 solo）、`--events-mode/STP_EVENTS_MODE`、
  `--scenario-ids/STP_SCENARIO_IDS`、`--scenario-interval-steps/STP_SCENARIO_INTERVAL`、`--throttle-ms/STP_THROTTLE_MS`、`--gesture-pct`、`--depth`、`--replay`、`--empty-retry`、
  `--device/STP_DEVICE/ANDROID_SERIAL`、`--out-dir/STP_REPORT_DIR`；`--full-syslogs`/`--no-incident` 控制采集。
- 行为：自动选择设备（多设备按 profile display id 匹配）→ 子脚本自动推送 `ControlMonkey.dex`/`profile`/`scenarios`（md5 校验）、
  预授权副屏应用权限、设置不休眠、`--wake-only` 唤醒 → 运行 → 拉取 `artifacts/`（summary/dialogs/transitions/scenario_report/pages）
  → 调用 `collect_incident_d2.sh` 生成平台优先 `incident/`（incident.json/report.md/raw；子运行器自动采集在包装内关闭以避免重复）。
- 输出目录：`result.json`、`run.log`、`artifacts/`、`scenario_report.json`（events 模式）、`incident/`；同一 `run.log` 含
  `[StpWrapper] ...` 与 `STP_RESULT run_id=... status=... verdict=... exit_code=...`。
- 统一退出码：`0` pass/no_issue/expected_transition；`1` controlmonkey_anomaly/anomaly_candidate 或引擎失败；`2` 参数/配置错误；
  `3` 设备/adb/incident 采集环境错误；`4` confirmed_platform_defect/confirmed_defect。
- 参数映射/输出契约与平台接入说明见 `stp/aimonkey/README.md` 与 `stp/aimonkey/bundle.json`；本仓库不含 STP 服务端，
  dry-run 以 `monkey_d2_stp.sh --dry-run`（及 `tools/run_tests.sh host` 的 `STP_DRYRUN_OK`）为准。
- Fastbot 工件仍仅本地，不随 bundle/仓库分发；无 `aim.jar`、`RearWake` 依赖；raw/incident 仅留 gitignored `logs/` 或 STP 指定输出目录。

## P4-M1：覆盖统计归一化 + Profile 黑名单 + Fastbot 归一化输入（2027-01-01）

- 引擎：`bin/ControlMonkey.dex` 125,924 B，md5 `d118a42e0319fecb9496b864f7727e93`
- **R1 动态归一化与稳定键**
  - 新增纯逻辑 `Normalizer`：保守归一化 `Battery N percent`、`N%`、`HH:MM`/AM/PM、日期/星期/ISO 日期、纯数字；语义文本（`Delete`/`Cancel`/`Flash is on` 等）保持不变；
  - `A11yTree.collectNodes` **保留原始 `NodeInfo.text/desc`**（弹窗、Scenario 断言、页面 XML 快照仍用原文），新增派生
    `normText/normDesc/stableSig/legacySig`；`normalize.rid` 可按 RID 显式归并非结构化动态文本；
  - `Pages` 统一为单一归一化 `stablePageKey`（页面 key/页面统计/Fastbot actId 共用），`sPgSteps/sPgLastNew/sPgEnter/sPgDone/sPgUntried`
    从 `int[256]` 改为 `HashMap<String,Integer>`，移除页面数上限；`sRawPages`/`sRawVisited` 跟踪旧口径，`summary.json` 与
    `NORM_STATS` 输出 `normalize/blacklist/rawUniqueNodes/rawPages/ignoredTap/ignoredAll`；`--normalize=off` 可退回旧式归一化做 A/B。
- **R5 Profile 黑名单**
  - `DeviceProfile` 支持 `ignore.tap.rid`/`ignore.tap.desc`/`ignore.tap.regex`、`ignore.all.rid`/`ignore.all.desc`/`ignore.all.regex`
    （正则多模式用 `;` 分隔）；`ignore.tap` 节点仍保留在树/页面签名/XML 中但不作为随机动作候选，`ignore.all` 从候选、页面键与
    Fastbot 归一化 XML 中完全屏蔽（原始 XML 快照仍保留）；
  - MLY-LX2 默认仅将 `home_time_image`/`home_date`/`Battery N percent` 设为 tap-only 黑名单，**不拉黑壁纸节点**（`pet_wallpaper`/
    `home_static_wallpaper` 保持可长按进入壁纸选择器）；`--blacklist=off` 可关闭并输出 `ignoredTap=0/ignoredAll=0`。
- **R7 Fastbot 归一化输入**
  - `Fastbot.pageActId()` 改用统一 `sCurStableKey`（`d2_<stablePageKey>`），归一化后的电量/时间/日期变化不再分裂 actId；
  - `Fastbot` 调用 `AiClient.getAction` 时传入 `A11yTree.buildFastbotPageXml(root)`（按 R1/profile 归一化并遵守 ignore.all），
    `pages/page-*.xml` 与审核快照仍保持原始文本；`--normalize=off` 时回退 raw XML 与旧式键。
- 验证：host `512` checks + `STP_DRYRUN_OK`；device `528` checks；e2e `7` checks 通过；设备场景回归 8/8 通过；
  真机 `--normalize=on --blacklist=on` 8 步 `NORM_STATS ... ignoredTap=15` 对比 `--normalize=off --blacklist=off` 的
  `rawUniqueNodes` 口径符合预期；Fastbot 6 步 `ok=6` 使用归一化 actId/XML 正常。详见 `evidence/p4_m1_normalization_20270101.md`。

## P4-M2：按页动作饱和状态机 + 跨轮覆盖账本（2027-01-01）

- 引擎：`bin/ControlMonkey.dex` 133,880 B，md5 `2eda2d72e88c3e43737362df84bcae0d`
- **R2 PageActionState**
  - 新增纯逻辑 `PageActionState` 替代旧 `sTried`：按 `stablePageKey × action kind(TAP/LONG/SWIPE/NODE/BACK/GESTURE) × 稳定控件键`
    记录最小因果计数 `attempts/effectCount/failCount` 与 `firstStep/lastStep`；状态 `unvisited/valid/attempted/saturated`
    （有因果 effect 为 valid；无 effect 且 attempts 达到阈值 saturated）；
  - `NodeOps.weight` 改为 `PageActionState.weighted`：先对基础衰减 `max(1, base-attempts*3)` 夹紧，再叠加状态保底
    （入 `UNVISITED base+8`、`VALID >= max(4, floor+2)`、`ATTEMPTED max(2,floor)`、`SATURATED` 新鲜 1 / epoch 衰减
    `max(3, floor+1)`，历史 `lastStep` 大于当前步也视为已过期），移除 `pickCandidate` 双重 visit 扣权；
  - `Actions`/`Replay`/`Fastbot`/`Dialog` 按具体动作类型记录 TAP/LONG/SWIPE，`NodeOps.markElemTried` 兼容为 NODE；
    Engine 在每步 `Pages.beginPage` 后用下一步页面/visited 增量 `resolvePending` 判定 causal，结束时结算最后一步；
  - `summary.json` 新增 `actions` 与 `actionStates{unvisited,valid,attempted,saturated}`；动作状态条目上限 `MAX_ENTRIES=2000`。
- **R3 CoverageLedger**
  - 新增纯逻辑 `CoverageLedger`：`/data/local/tmp/ControlMonkey/coverage.json`（schema 1，profile/display_id/pages[]/actions[]，
    每 action 含 page/kind/target/attempts/effects/fails/first/last）；`MAX_PAGES=500`、`MAX_ACTIONS=2000` 有上限；
  - `Config`/`State` 新增 `--coverage-load=on|off`（默认继承 `replay-load`）与 `--coverage-save=on|off`（默认 on）；
    `Artifacts.coveragePath()`；Engine 启动加载、结束保存；`transitions.txt` 保持独立兼容；
  - `run_control_d2.sh` 清理改为按文件精确清理（只删 `pages/`、`summary.json`、`dialogs.json`、`steps.jsonl`、`scenario_report.json`），
    按 `REPLAY_LOAD`/`COVERAGE_LOAD` 分别保留 `transitions.txt`/`coverage.json`；`run_scenarios_d2.sh` 透传 coverage 选项；
    `collect_incident_d2.sh` 产物拉取包含 `coverage.json`。
- 验证：host `558` checks + `STP_DRYRUN_OK`；device `574` checks；e2e `7` checks；场景 `8/8` 通过；
  真机验证 `coverage-load=0` 首次生成 `coverage.json`，随后 `--replay-load=0 --coverage-load=1` 跨轮加载成功且清理后文件保留
  （run1 `actions=11 actionStates={valid:3,attempted:8,saturated:0}`；run2 `actions=14 actionStates={valid:5,attempted:8,saturated:1}`，
  `pages=2` 不混入历史页、旧页保留在 coverage.json（5 pages），本轮 `pages/page-*.xml` 正常保存）。详见 `evidence/p4_m2_action_ledger_20270101.md`。

## P4-M3：流式步骤观测 steps.jsonl + 离线汇总 CLI + 事故取证接入（2027-01-01）

- 引擎：`bin/ControlMonkey.dex` 144,740 B，md5 `ebc4ce45bfdc0cb6361c4ef36e0c21f0`
- **R6 流式 `steps.jsonl`**
  - 新增 `StepLog`：`BufferedWriter`(8KB) 流式追加，严禁整文件覆写；每 20 行批量 flush + `close()` flush；
    支持 `--steps-log=on|off`（默认 on）、`--steps-log-sample=N`（默认 1 全部，隔 N 采样）、`--steps-log-max-kb=N`（默认 8192KB=8MB）
    硬体积上限，首次截断打印日志并置 `truncated=true`，异常分支同步置截断标志（8h 长跑建议按需 `--steps-log-max-kb=16384` 或 `--steps-log-sample=2`）；
    写 `summary.json` 的 `stepsLog/stepsLogLines/stepsLogBytes/stepsLogTruncated`；
  - 每行 JSON 字段：`step/action/ok/target/pageStableKey/pageId/nodeCount/unique/newElements/emptyReason/mode`；
    Engine 正常步与 `SKIP_NO_WINDOW` 空窗步均记录；`run_control_d2.sh` 清理本轮 `steps.jsonl`，`monkey_d2_stp.sh`/`collect_incident_d2.sh` 拉取。
- **离线汇总**
  - 新增纯 Java `StepAnalyzer` + `StepSummaryCli` + `scripts/summarize_steps_d2.sh`：
    `--steps=FILE [--coverage=FILE] [--out=FILE] [--format=json|text] [--limit=N]`；
  - 输出 `step_summary.json`：`total/ok/fail/empty/okRate/emptyReasons/actionStates`、按页 `steps/ok/fail/empty/okRate/newElements/actions/actionStates`
    （按页停留/有效率/饱和状态曲线）以及 `head`/`tail` 最近 N 步操作轨迹；text 格式输出可读摘要；
  - `collect_incident_d2.sh` 事故包拉取 `steps.jsonl` 并复用同一编译目录单次编译生成 `step_summary.json` / `step_summary.txt`；
  - `StepSummaryCli` 流式按行读取、无 `--out` 时 stdout 仅输出纯结果（`STEP_SUMMARY_OK` 仅写 stderr/带 `--out` 时写 stdout），
    校验 `json|text` 与 `limit>=0`；`summarize_steps_d2.sh` 原样 `"$@"` 透传支持空格路径。
- 验证：host `583` checks + `STP_DRYRUN_OK` + `STEP_SUMMARY_CLI_OK`；device `599` checks；e2e `7` checks 通过；
  真机 10 步 `steps.jsonl` 10 行（2320 B）与 `summary.json stepsLogLines=10` 一致，incident 包生成 `step_summary.json/txt`
  （`total=10 ok=10 okRate=100 actionStates={valid:3,saturated:1} pages=3 tail=10`）。详见 `evidence/p4_m3_steps_observability_20270101.md`。

## P4-M4：Fastbot 归一化 A/B 可观测性 + ScenarioDevice 定向路径 DSL（2027-01-01）

- 引擎：`bin/ControlMonkey.dex` 151,572 B，md5 `a8b5a8742ff580c0ab09c78b9091ffb8`
- **R7 Fastbot 归一化长跑 A/B 与统计**
  - 新增纯逻辑 `FastbotStats`：`fastbotAct` 记录 `calls/returned/handled/fallback/blocked/noAction/unsupported/errors`，
    `Operate` 动作类型 `click/longClick/scroll/back/nop/fuzz/other`，点按命中 `node/rid/desc/cls/miss`，
    以及可选 `operate.targetSeen/aidSeen`；`summary.json` 输出 `fastbot` 对象，摘要日志输出 `FASTBOT_STATS`（heuristic 全 0）。
  - 沿用 P4-M1 归一化 `stablePageKey` actId（`d2_<stablePageKey>`）与归一化 XML；Fastbot 仍仅反射访问本地工件，仓库不含工件。
  - 新增 `scripts/run_ab_d2.sh`：逐轮复位副屏、fastbot 组默认清 `/sdcard/fastbot_<model>.fbm`、调用 `run_control_d2.sh`、
    拉取 summary、生成 `runs.tsv` 与 `unions.tsv`；支持 `--dry-run` 与 `--fastbot-model-reset=off`（模型复用对照）。
    典型用法：
    ```bash
    ANDROID_SERIAL=<serial> ./scripts/run_ab_d2.sh --steps=500 --throttle-ms=200 \
      --seeds=20261225,20261226,31415926,27182818 --modes=heuristic,fastbot \
      --replay=legacy --normalize=on --blacklist=on
    ```
    指标口径：同 seed/步数/参数下对比 `steps/ok/fail/empty/uniqueNodes/pages/rawUniqueNodes/rawPages`、动作态
    `actions/actionStates`、Fastbot `calls/handled/fallback/actions/hits` 以及每组跨 seed 的元素/页面标签并集；
    Fastbot 等模型冷启动（每轮清 `.fbm`），原始日志与 summary 只留 gitignored `logs/`。
- **R4 ScenarioDevice 轻量定向路径 DSL**（不新建 schemas 引擎）
  - `ScenarioJudge`/`ScenarioDevice` 新增 `tap:<目标>`、`longclick:<目标>`、`back`：目标支持 `x,y` 坐标或
    纯文本/desc/rid 选择器（精确优先再子串，可带 `text:`/`desc:`/`rid:` 前缀并允许前缀值含逗号，跳过 `tapBlocked`/零尺寸节点），
    命中后取节点中心注入副屏触摸；兼容原 `click:` 与 8 个外部事件场景。
  - 新增 opt-in `scenarios/mly_lx2_paths.json`（2 条 solo 定向路径：长按壁纸→返回、长按壁纸→tap 应用→封面屏校验），
    `tools/run_tests.sh paths` 运行路径回归。
- 验证：host `639` + `STP_DRYRUN_OK` + `STEP_SUMMARY_CLI_OK` + `AB_DRYRUN_OK`；device `655`；e2e `7`；
  默认场景 `8/8`；定向路径 `2/2`；两台 MLY-LX2 各 `4 seed × 500 步 × heuristic/fastbot` 长跑（16 轮 rc=0，heuristic fail=0、
  fastbot 15 次过渡窗口瞬态 fail；稳定键并集 15 vs 16，Fastbot 统计覆盖 calls/动作/命中/回退分类）详情与指标见
  `evidence/p4_m4_ab_dsl_20270101.md`。
- **定位结论（Issue #72 P4-M4 验收）**：默认稳定性/长稳压测推荐 `heuristic`（两机合计 fail=0、empty=118，无过渡窗口注入失败）；
  `fastbot` 保留为可选探索补充（归一化稳定键下 union 16 元素/11 页面标签略高于 15/9，但 4000 loop 中 15 次过渡窗口瞬态 fail、
  门控回退 45.0%、点按 pointMiss 56.6%，需继续优化门控与注入稳定性后再评估默认切换）。
- **PR #76 评审复核**：`run_ab_d2.sh` 修复稀疏自定义 profile 合并默认 `mly_lx2.properties`（含 fastbot.model 回退/覆盖与校验）、
  `unions.tsv` 按本轮 seed 精确读取并剥离 `\r`、`jget` 强制至少 1 位数字；补充 `--fastbot-model` 仅用于清理 `.fbm` 名称的注释；
  Java/dex 未改动（保持 `151,572 B` / md5 `a8b5a8742ff580c0ab09c78b9091ffb8`）。

## 实测结果（2026-12-24）

- 封面屏常态起步：识别并点击 `TextView`（日期/时钟）、`View "Battery 100 percent"`、`ImageView`（壁纸，content-desc），
  unique 1→4；随后一次 GESTURE 滑动手势打开副屏相机，自动继续识别
  `ImageButton "Beauty mode"/"Session photos"/"Take photo"/"Delete photo"` 等并点击，
  相机界面切换（拍照/预览/删除）后节点树自动跟随。
- 20 步 / 15 步运行均 `ok=N fail=0`，`SUMMARY uniqueNodes=7~8`。
- **长跑稳定性（logs/）**：
  - 500 步（200ms throttle、15% 手势、seed 20261224）：`SUMMARY steps=500 ok=500 fail=0 empty=0 uniqueNodes=11 rewakes=0`，
    动作分布 `TAP_NODE 418 + GESTURE 82`，无 `TAP_RANDOM`、无崩溃。跑完后副屏 `state ON`，`/data/tombstones` 无新增，
    `com.android.externaldisplay`/`com.myos.camera` 无 crash/ANR，无残留 ControlMonkey 进程。
  - **1000 步**（200ms throttle、15% 手势、seed 424242，耗时约 475s，log `logs/control_run_1000_20261224_212516.log`）：
    `SUMMARY steps=988 ok=988 fail=0 empty=12 uniqueNodes=15 rewakes=0`；
    动作分布 `TAP_NODE 836 + GESTURE 151 + TAP_RANDOM 1 + SKIP_NO_WINDOW 12`；无 `ok=0`、无 ControlMonkey 崩溃、
    无残留进程；跑完后副屏 `state ON`、`rear_display_sleep_timeout_sec=0`，`/data/tombstones` 仍只有 12-17/12-21 的旧文件。
    4 次 `SKIP_NO_WINDOW` 小段（每次 3 步）均紧跟在 GESTURE 之后（手势打开了副屏 Activity，切换瞬间窗口列表短暂为空），数步后自动恢复，
    `rewakes=0` 说明自愈唤醒未误触发，也没有再发生双击灭屏。
  - 此前版本的长跑发现并修复了：封面屏连续快速点击被 GestureRouter 判为双击灭屏（`rearDoubleTapSleep`，间隔 20~300ms）导致
    副屏 OFF 后一直 `SKIP_NO_WINDOW` → 已加 350ms 最小步间隔 + 副屏 OFF 时自愈唤醒（`rewakes`）；
    “每个节点最多访问 4 次”导致约 60 步后候选耗尽退化为 `TAP_RANDOM` → 改为权重衰减不硬排除。
    Activity 切换瞬间（GESTURE 后）窗口列表可能短暂为空，数步后自动恢复，计入 `empty`，不是故障。
- 提醒：引擎会像 monkey 一样把副屏 UI 操作到其它界面（相机、相册预览等），在封面屏与副屏 Activity 间自动切换。

## v2 深度增强（2026-12-24 晚）

目标：尽可能覆盖副屏所有可达页面与元素。相对 v1 增加：
页面/元素覆盖率统计与清单、长按动作（封面屏长按→壁纸选择器）、BACK（有焦点窗口时）、每页“未试过元素”优先、
卡页逃逸、手势方向轮换、BACK 重试。

实测（`logs/control_v2_*`）：
- 150 步：`SUMMARY steps=150 ok=148 fail=2 empty=0 uniqueNodes=18 pages=8`，动作含 `TAP_NODE 83 + LONG_NODE 24 + GESTURE 22 + ESCAPE_LONG 15 + SWIPE_NODE 4 + BACK 2`。
- 400 步：`SUMMARY steps=390 ok=389 fail=1 empty=10 uniqueNodes=18 pages=7`（`TAP_NODE 221 + GESTURE 79 + LONG_NODE 44 + ESCAPE_LONG 41 + SKIP_NO_WINDOW 10 + SWIPE_NODE 3 + BACK 1 + TAP_RANDOM 1`）。
- 覆盖到的副屏页面/元素（18 个元素）：
  - 封面屏（NORMAL）：`home_date`/`home_time_image`（该记录采集于复核修复前，`norm` 缺陷使全部非空文本显示 `#num`；修复后日期等保留原文，时间仍为 `#num`）、`home_static_wallpaper`（ImageView，desc=壁纸名）、`Battery 100 percent`；
  - 壁纸选择器（长按封面屏触发，`focused=true`）：`ViewPager(wallpaper_carousel)`、`RecyclerView`、`FrameLayout(wallpaper_carousel_page_root)`（点击应用壁纸回封面屏）；
  - 副屏相机（手势右滑触发）：`Take photo`(sub_screen_shutter)、`Session photos`(sub_screen_thumbnail)、`Beauty mode`(sub_screen_beauty_frosted)、
    `Flash is on`(sub_screen_flash_tip)、`Delete photo`(sub_screen_delete)、`Session photo preview`(sub_screen_review_image)、
    `sub_screen_review_layer`、`sub_screen_delete_layer`、`sub_screen_delete_title/cancel/confirm` 等。
- 副屏 `SecondaryMode` 还有 `CALL/SMS/NOTIFY/MUSIC/GAME` 等模式，需来电/短信/通知/播放音乐/游戏等外部条件才会出现，随机交互不可达。
- 已知边界：壁纸选择器轮播 5 页在无障碍树中节点签名相同（仅小圆点差异），页面/元素计数不区分轮播页，但滑动会切页、点击卡片会应用不同壁纸
  （回封面屏后壁纸 desc 变化即产生新元素/新页面）；副屏相机页面窗口为 `NOT_FOCUSABLE`，BACK 键注入无效（仅在焦点窗口如壁纸选择器有效），
  相机页靠手势/点击返回；BACK 紧贴 Activity 启动瞬间偶尔仍失败（重试 1 次后，400 步中仅 1 次）。

### 多种子长跑验证（2026-12-25，统一复核修复后刷新）

4 个种子 × 500 步（throttle 200ms、gesture 15%、depth 12，约 20.5 分钟；每个种子开始前复位到封面屏）：
`20261225 / 20261226 / 31415926 / 27182818`。引擎 md5 `bcff29e3a152731c721283a6f83f388d`（20,212 B）。

| seed | steps(ok) | fail | empty | uniqueNodes | pages | rewakes | hardResets |
|---|---|---|---|---|---|---|---|
| 20261225 | 485 | 0 | 15 | 16 | 7 | 0 | 0 |
| 20261226 | 488 | 0 | 12 | 19 | 9 | 0 | 0 |
| 31415926 | 494 | 0 | 6 | 18 | 9 | 0 | 0 |
| 27182818 | 479 | 0 | 21 | 18 | 7 | 0 | 0 |

- 合计 2000 次循环 = 1946 次成功注入 + 54 次 `SKIP_NO_WINDOW`（2.7%，副屏 Activity 切换瞬间空档）；`fail=0`、`ok=0` 行 0、`rewakes=0`。
- 跨种子并集：**19 个元素、10 种页面形态**（均值 17.75 元素、8.0 页面）；两组（含 A/B fastbot 组）均覆盖宠物壁纸页
  （`ImageView "Corgi pet live wallpaper" (id=pet_wallpaper)`）。
- `norm` 修复后文本标签正确：`home_date` = `"Fri, Dec 25"`、`delete_title` = `"Delete this photo?"`、`delete_confirm` = `"Delete"`、`delete_cancel` = `"Cancel"`，`home_time_image`（时间）仍为 `#num`。
- 跑后检查：副屏 `state ON`、ControlMonkey 崩溃 0、残留进程 0、`/data/tombstones` 无新增、副屏应用无 crash/ANR。
- 完整汇总与元素清单见 `evidence/multiseed_validation_20261225.md`（原始日志在本地 `logs/`，不入库）。

## Fastbot 决策层（可选，v3）

> 说明：Fastbot 2.0 已开源（[bytedance/Fastbot_Android](https://github.com/bytedance/Fastbot_Android)，Java + C++），
> 其许可证为 **Fastbot Revised License**（仅限内部使用，不得向第三方提供/分发，须保留声明）。
> 因此 **本仓库不包含任何 Fastbot 工件**；工件仅放本地/内部环境，不得提交到公开仓库或对外分发。

ControlMonkey 在 v2 启发式之上增加可选决策层 `decider=fastbot`：
保留现有 display 2 感知（`getWindowsOnAllDisplays(2)` + `flags|=0x40`）、注入（`displayId=2`）、唤醒/防休眠/自愈与覆盖统计，
仅把"选什么动作"交给 Fastbot 开源原生决策引擎（`AiClient` + `libfastbot_native.so`）。

### 本地 Fastbot 工件（不入库）

默认目录 `~/fastbot_local/`（可用环境变量 `FASTBOT_LOCAL_DIR` 指定）：

```
fastbot_local/
├── monkeyq.jar                              # 含 com.bytedance.fastbot.AiClient / Operate / ActionType
├── fastbot-thirdpart.jar                    # Gson 依赖
├── LICENSE-Fastbot                          # Fastbot Revised License 原文（保留）
└── arm64-v8a/libfastbot_native.so           # 官方预编译 native 引擎
```

来源：`bytedance/Fastbot_Android` 仓库根目录 `monkeyq.jar`、`fastbot-thirdpart.jar`、`libs/arm64-v8a/libfastbot_native.so`、`LICENSE`。
脚本在设备缺失工件且本地目录存在时自动推送至：
`/data/local/tmp/monkeyq.jar`、`/data/local/tmp/fastbot-thirdpart.jar`、`/data/local/tmp/arm64-v8a/libfastbot_native.so`。

### 用法

```bash
./scripts/run_control_d2.sh 200 500 20 0 0 12 fastbot    # Fastbot 决策层
./scripts/run_control_d2.sh 200 500 20 0 0 12            # 默认：启发式（heuristic）
```

### 集成方式（v3）

1. 每步把 display 2 节点树按 Fastbot `TreeBuilder` 格式序列化为 XML（`<node index=... text=... resource-id=... class=... package=... content-desc=... checkable=... checked=... clickable=... enabled=... focusable=... focused=... scrollable=... long-clickable=... password=... selected=... bounds="[l,t][r,b]">...</node>`，含 XML 转义，限深 25）；
2. 启动时 `AiClient.InitAgent(AlgorithmType.Reuse, "externaldisplay_d2")`；
3. 每步 `AiClient.getAction(actId, xml)`：`actId` = `<fastbot.page.prefix><stablePageKey>`（默认 `d2_`，P4-M1 起使用归一化稳定页面键，动态电量/时间/日期变化不再分裂状态；XML 使用归一化文本并遵守 `ignore.all`）；
4. `Operate` 映射到副屏动作：
   - `CLICK`/`FEED` → 在 `pos=[l,t,r,b]` 内点击（`FEED` 不做文本输入）；`LONG_CLICK` → 720ms 长按；
     点击/长按后按“包含该坐标的**最小面积**候选节点（同面积取最内层）”记录元素覆盖（`findNodeAt`）；
   - `SCROLL_TOP_DOWN`/`SCROLL_BOTTOM_UP`/`SCROLL_LEFT_RIGHT`/`SCROLL_RIGHT_LEFT` → rect 内对应方向滑动（`SCROLL_BOTTOM_UP_N` 执行 2 次）；
     滑动只记手势/滚动（日志 target=`fb:scroll`），**不**把中心点处控件计入元素覆盖/尝试计数；
   - `BACK` → 仅副屏有焦点窗口（如壁纸选择器）时执行，否则回退；`NOP` → 空操作；
   - `FUZZ` → 2~3 次随机手势/点击 burst（每个动作后间隔 400ms，避开双击灭屏窗口）；
   - `START`/`RESTART`/`CLEAN_RESTART`/`ACTIVATE`/`SHELL_EVENT`/`CRASH` 等副屏不适用动作 → 回退启发式 `chooseAndAct()`；
   - `getAction` 返回空/失败时同样回退启发式；`InitAgent` 或 `fastbotAct` 抛出异常时捕获并回退启发式（打印日志，
     `InitAgent` 失败还会置 `sUseFastbot=false`，`summary.json` 中 decider 记为 heuristic）。
5. 模型文件由 Fastbot native 自动维护：`/sdcard/fastbot_externaldisplay_d2.fbm`（跨轮次复用 Q 模型）。
6. **P0 轻量混合（启发式 + Fastbot）**：对 Fastbot 的提案做两层门控（阈值可通过脚本第 8~10 参数配置，默认 4/2/40），被拦截则回退启发式 `chooseAndAct()`：
   - 点击类（`CLICK`/`FEED`）：坐标命中节点若全局 `visitCount >= 4` 或本页 `triedElem >= 2` → 拦截（防重复点击）；
   - 滚动类（`SCROLL_*`）：当前页存在未尝试候选元素（`triedElem == 0`）时，40% 概率拦截滚动，先触达未尝试元素；
   - `LONG_CLICK`/`BACK`/`NOP`/`FUZZ` 及其它回退规则不变。

### 验证（2026-12-25，MLY-LX2 / Android 16）

- 探针：Android 16 `app_process` 下成功加载官方 `libfastbot_native.so`（日志 `fastbot native : library load!`），
  `InitAgent(Reuse, ...)` 成功，`getAction` 返回 `Operate` JSON（如 `{"act":"CLICK","pos":[0,0,296,240],...}`）。
- 接入后 15 步 fastbot 模式：`steps=15 ok=15 fail=0`（首步即返回 `FB_CLICK`）；
  50 步 fastbot 模式：`SUMMARY steps=44 ok=44 fail=0 empty=6 uniqueNodes=6 pages=5`，
  动作为 `FB_CLICK`（主）、`FB_SCROLL_BU`/`FB_SCROLL_TD`，偶发不支持动作回退为启发式 `TAP_NODE`/`LONG_NODE`。
- 启发式默认模式回归通过（5 步 `ok=5 fail=0`）。
- 备注：Fastbot 冷启动阶段模型探索较保守（短跑会重复点同一控件）；模型文件跨轮次复用，长时间/多轮运行后覆盖应逐步提升。

#### A/B 多种子长跑对比（2026-12-25，统一复核修复后重测，4 seed × 500 步，每种子前清 `.fbm`）

> 说明：早先“纯 Fastbot（无 P0 门控）”与首版 P0（门控反转）两批数据均采集于含复核缺陷的旧引擎/错误门控，已作废。
> 下表为 PR #57 评审 + PR #54/#55/#56 统一复核全部修复后的重测（fastbot 决策层含 P0 轻量混合门控；
> 约 41 分钟，16:58:56–17:40:18；完整数据见 `evidence/p0_hybrid_ab_20261225.md` 与 `evidence/ab_heuristic_vs_fastbot_20261225.md`）：

- heuristic：`1946 ok + 54 empty`（2000 次循环），`fail=0`，`hardResets=0`；uniqueNodes 16/19/18/18（均值 17.75），pages 7/9/9/7（均值 8.0），并集 **19 元素 / 10 页面形态**。
- fastbot(P0)：`1949 ok + 49 empty + 2 fail`（2 次为 seed 20261226 step 431–432 连续两步 nodes=5 过渡窗口的瞬态注入失败，step 433 恢复），`hardResets=0`，native 失败 0；uniqueNodes 19/16/17/19（均值 **17.75**），pages 8/10/9/9（均值 **9.0**），并集 **19 元素 / 8 页面形态**。
- 元素覆盖两组持平：均值 17.75 vs 17.75、并集 19 vs 19（元素并集完全一致）；两组均覆盖宠物壁纸页。
  页面形态 fastbot 均值更高（9.0 vs 8.0），启发式并集更多（10 vs 8，独有 `FrameLayout nodes=11/8`）。
- fastbot 组 1951 步中 Fastbot 自身动作 1046 步（53.6%：`FB_SCROLL_*` 890、`FB_CLICK` 152、`FB_BACK` 4），
  回退启发式 905 步（46.4%，门控拦截重复点击/部分滚动后由启发式接管）；`FB_SCROLL_*` 仅记手势（target=`fb:scroll`）。
- 硬复位（连续 5 步空窗口）与 REWAKE 在本轮 A/B 未自然触发（`hardResets=0`、`rewakes=0`），已用反射冒烟单独验证 `hardReset()` 设备端 `rc=0`。

## 局限与后续

- 启发式：不区分界面语义，权重随访问衰减但同一控件仍可能被重复点击；无 FastBot 模型。
- 纯数字/时间类文本归一化为 `#num`，但动态文案（如日期 `Fri, Dec 25`、通知）保留原文，跨天/内容变化会产生新签名，覆盖率数字偏高。
- 页面签名基于节点 `cls#text#desc#rid`，不含位置/选中态；结构相同但内容不同的轮播页无法细粒度区分。
- fastbot 门控在 P1-M2 中按页自适应（高产页 visit+1/scroll-10，停滞页 visit-1/tried-1/scroll+20），但仍为启发式规则；
  fastbot 在 A/B 中回退启发式约 50%，页面形态并集存在批次波动，空窗口占比 M2 后有所上升（5.35% vs 2.45%），需在后续迭代评估逃逸手势影响。
- 阶段 0（2026-12-28）已完成 Java 源码化、javac/d8 构建、入库单测与命名参数；阶段 1（同日）已实现 `--replay=auto`、空窗口 `EMPTY_STATS`/`waitRoot2`（默认 `--empty-retry=2`）、安全 `swipe()` 及 `hardReset` E2E。
- 动作回放/转移图（P1-M3）已实现：回放触发于卡页（mode=2 或同页 ≥6 步），每页连续回放上限 2（切页重置），未尝试边耗尽后按页前缀轮转复用；目标键 `R:`>`D:`>`C:` 且 `findNodeByKey` 仅命中候选节点；跨轮次 `replayLoad` 默认关闭（0），`replay=0` 可关闭回放。`replay=0` 消融（4×500×2）显示：heuristic 覆盖明显依赖回放（unique 均值 17.75 vs 15.75、并集 19 vs 16、pages 8.25 vs 7.00），fastbot 侧无稳定增益（16.75 vs 18.25，受 seed 27182818 离群影响）且回放约占 8% 步数；两组合计空窗口基本持平（4.33% vs 4.28%）。fastbot 覆盖批次波动仍需后续观察。
- 硬复位只在连续 5 步空窗口时触发，A/B 中未自然触发（仅单元级验证）；fastbot 在窗口切换过渡期偶发瞬态注入失败（历史上 2/2000 步量级）。
- 如需上 STP：可把本引擎包装进自定义 `aimonkey` bundle（`monkey_resource_push` 的 `aimonkey_dir` 指向自定义目录，
  `aim`/`MonkeyTestAi.sh`/`aimwd` 改为启动本引擎），或新增 `monkey_d2_*` 脚本族，无需改 aim.jar。
