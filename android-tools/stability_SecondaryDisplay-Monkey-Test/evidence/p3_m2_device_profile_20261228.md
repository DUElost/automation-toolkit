# ControlMonkey P3-M2 验证：DeviceProfile + 硬编码收口 + `--wake-only` 淘汰 RearWake（2026-12-28）

- 设备：`MLY-LX2`（Android 16 / API 36，root），副屏 logical display id = 2（296x240）
- 分支/基线：`main@6c129e5`（PR #66 合入后）；依据 Issue #65 评审顺序 P3-M2
- 引擎：`bin/ControlMonkey.dex` 57,264 B，md5 `9948bfe9bca0d96f2d066c75661058b2`（Java 源码构建，含 PR #67 复核修复；初始提交 57,032 B `cf56b3c7…`）
- 对照基线：P2 阶段 1 dex（51,524 B，md5 `0f1a7d52b94bdbc6fae94da58d3c48e3`）
- 变更文件：`src/java/controlmonkey/{DeviceProfile,State,Config,Platform,A11yTree,Input,Fastbot,Engine}.java`、
  `tests/java/controlmonkey/{SelfTestCore,DeviceSelfTest}.java`、`tools/{build_dex,run_tests,toolchain}.sh` + 新增 `tools/profile.sh`、
  `scripts/{run_control_d2,run_monkey_d2}.sh`、新增 `profiles/mly_lx2.properties`、删除 `src/RearWake.smali` / `bin/RearWake.dex`

## 实现内容

### 1. DeviceProfile（`src/java/controlmonkey/DeviceProfile.java`）

- 字段与默认值（内置 `mly_lx2`）：`displayId=2`、`width=296`、`height=240`、`cameraPkg=com.myos.camera`、
  `shellPkg=com.android.externaldisplay`、`wakeAction=com.android.externaldisplay.action.REAR_GESTURE_KEY`、
  `wakeComponentPkg/Class=com.android.externaldisplay/.secondary.RearGestureKeyReceiver`、`wakeKeyCode=49`、`wakeFlags=0x11000000`、
  `sleepTimeoutSetting=rear_display_sleep_timeout_sec`、`fastbotModel=externaldisplay_d2`、`fastbotPagePrefix=d2_`、
  `cancelX=150`、`cancelY=120`。
- `load(String spec)`：接受内置名 `mly_lx2` 或 `.properties` 文件；逐键解析并严格校验（缺文件/非法数字/非法 hex/空关键字段抛
  `IllegalArgumentException`，`Engine` 捕获后打印错误+用法并 exit 2）。
- `applyOverrides(displayId, cameraPkg)`：CLI 高频覆盖 `--display-id`、`--camera-pkg`（`--display-id` 负数在 `Config` 阶段拒绝）。
- 示例/默认属性文件 `profiles/mly_lx2.properties`（15 个键）。

### 2. 硬编码收口

- **几何尺寸**：`Platform.detectDisplaySize(displayId)` 通过 `Display.getRealMetrics()` 读取逻辑真实尺寸（rotation 自动生效；
  MLY-LX2 实测返回 **296x240**，不是物理 mode 240x296）；探测失败回退 profile `display.width/height`；`Engine` 启动时探测并覆盖
  `sProfile.width/height`。`Input.globalGesture()` 改为按 profile 宽高比例计算，296x240 下与原计算数值范围完全一致
  （y 50..199、x 50..244、left=20/right=275、upper=30/lower=200）；`randTap`、`fbSwipeRect` 复位矩形同步使用 profile 尺寸。
- **显示 id**：`Platform.isDisplay2On()` 改为 `isDisplayOn(int displayId)`；`A11yTree.getRoot2()` 使用 `getWindowsOnAllDisplays().get(profile.displayId)`；
  `Input.makeMotionEvent`/`backKey`、`Platform.makeKeyEvent` 的 `setDisplayId` 全部改用 `sProfile.displayId`。
- **唤醒/包名/硬复位**：`A11yTree.tryWake()` 使用 profile 的 wake keycode/action/flags/component；`hardReset()` 构造
  `(am force-stop <cameraPkg>; input -d <displayId> motionevent CANCEL <cancelX> <cancelY>) >/dev/null 2>&1` 并保留 `clearPending`。
- **Fastbot 适配**：`fbInit` 模型名改用 `sProfile.fastbotModel`（消息/调用一致），`pageActId` 前缀改用 `sProfile.fastbotPagePrefix`
  （默认 `d2_`），默认点击矩形 x2/y2 使用 profile 宽高。Fastbot 工件仍仅本地 `$HOME/fastbot_local/`（或 `$FASTBOT_LOCAL_DIR`），未入库。
- **`--wake-only` 替代 RearWake**：`Config` 支持裸 `--wake-only` 及 `--wake-only=0/1/true/false/on/off/yes/no`；
  `A11yTree.wakeOnly()` 执行 `Looper.prepareMainLooper()` + `tryWake()`，不初始化 UiAutomation；`Engine.main` 在加载 profile /
  applyOverrides 后若 `wakeOnly` 直接调用并 `System.exit(0)`。未设置 `--profile` 时默认 `mly_lx2`，行为与旧 RearWake 一致。
- **删除 `RearWake.smali` 与 `RearWake.dex`**：`tools/build_dex.sh` 移除 `wake` 目标（现仅 `control|probe|all`）；
  `run_control_d2.sh`、`run_monkey_d2.sh`、`tools/run_tests.sh e2e` 全部改为 `ControlMonkey --wake-only`，不再 push RearWake.dex。

### 3. 脚本与测试基础设施

- 新增 `tools/profile.sh`：宿主机 Bash 3.2 兼容读取 `.properties`，导出
  `CM_DISPLAY_ID/CM_WIDTH/CM_HEIGHT/CM_CAMERA_PKG/CM_SHELL_PKG/CM_SLEEP_SETTING/CM_CANCEL_X/CM_CANCEL_Y`。
- `run_control_d2.sh`：默认从 `profiles/mly_lx2.properties` 加载属性；支持 `--profile=<内置名|本地文件>`（本地文件自动推送为
  `/data/local/tmp/ControlMonkey-profile.properties`）、`--display-id`、`--camera-pkg`；设备筛选/显示状态检查/`pm grant` 预授权/
  sleep timeout/CANCEL 触点/唤醒/引擎实例化全部改为 profile 驱动；仅 push `bin/ControlMonkey.dex`（+ 自定义 profile）。
- `run_monkey_d2.sh`：从 profile 读取 displayId/sleepTimeSetting/cancel 坐标，并推送/调用 `ControlMonkey --wake-only`；
  monkey_d2 补丁本身仍固定 display 2 / 296x240（文档已注明边界）。
- `tools/run_tests.sh`：加载 profile 属性生成默认 `PROFILE_DISPLAY_ID`、`E2E_CAMERA_PKG`、`E2E_CANCEL_X/Y` 与按 296x240 比例派生的
  `E2E_SWIPE_*`（可由 `E2E_*` 覆盖）；`ADB_CMD` 使用 `$ADB_BIN`；e2e 唤醒改为 `ControlMonkey --wake-only --display-id=... --camera-pkg=...`；
  `DeviceSelfTest hardreset <displayId> <cameraPkg>` 透传覆盖。
- `tools/toolchain.sh`：新增 `_find_adb()`（`ADB_BIN` 环境变量、PATH、`$ANDROID_HOME`、`$ANDROID_SDK_ROOT`、
  `$HOME/ai-coding-build/sdk`、`$HOME/Android/Sdk`、`$HOME/Library/Android/sdk/platform-tools`）并导出 `ADB_BIN`。

## 验证结果

### 自动测试（设备在线，MLY-LX2）

- `./tools/run_tests.sh host`：`SELF_TEST_CORE_OK checks=308`（新增 Config `--profile/--display-id/--camera-pkg/--wake-only` 校验与
  `testDeviceProfile`：默认值/内置加载/临时 properties 全字段+覆盖/缺失 profile 抛错）。
- `./tools/run_tests.sh device`：`SELF_TEST_CORE_OK checks=308`、`DEVICE_DISPLAY_ON=true SIZE=296x240`、
  `DEVICE_TREE_NODES=9 WINS=1`、`DEVICE_TESTS_OK checks=324`（run_device 透传 display id）。
- `./tools/run_tests.sh e2e`：
  `HARD_RESET_E2E camera_before=10175 camera_after= pkg_before=com.myos.camera pkg_after=com.android.externaldisplay display_on=true`、
  `HARD_RESET_E2E_OK checks=7`（e2e 唤醒已走 `--wake-only`，未 push RearWake）。

### 默认行为等价性（旧/新 dex）

- 条件：初始副屏相机状态一致，`steps=20 throttle=500 gesture=20 seed=555 depth=12`，heuristic，位置参数直跑，完整 stdout/stderr 对比（初始构建 `cf56b3c7…`；复核修复仅增边界校验与 `positiveSpan`，296x240 下数值不变）。
- 结果：`diff=0`（逐字节一致），两侧均 `SUMMARY steps=20 ok=20 fail=0 empty=0 uniqueNodes=10 pages=4`；完整日志见
  `evidence/p3_m2_equiv_seed555.txt`。

### 脚本冒烟与 profile 路径

- 命名参数冒烟（`run_control_d2.sh` 默认 profile）：`SUMMARY steps=10 ok=10 fail=0 empty=0 uniqueNodes=5 pages=3`。
- 自定义 profile 文件（复制 `mly_lx2.properties` 后本地运行，脚本自动 push 到设备 `ControlMonkey-profile.properties`）：
  `SUMMARY steps=5 ok=5 fail=0 empty=0`，设备端已加载推送文件；`--display-id`/`--camera-pkg` 覆盖可用。
- `--wake-only` 直接调用 `CLASSPATH=... app_process /system/bin ControlMonkey --wake-only` 返回 rc=0 且副屏恢复点亮。

## PR #67 复核修复

- **P1**：`run_monkey_d2.sh` 对 `monkey_d2.dex` 与 `ControlMonkey.dex` 均改为本地/设备 md5 比对，不一致即重推；实测先向设备推送旧版
  `ControlMonkey.dex`（`6c129e5` 基线）再执行 `run_monkey_d2.sh --pct-touch 100 -s 1 -v 1`，设备端 dex 自动更新为 `9948bfe9…` 且 rc=0。
- **P2**：空 `sleep.timeout.setting` 时跳过 `settings put`（`run_control_d2.sh`/`run_monkey_d2.sh`/`tools/run_tests.sh`；实测自定义空 sleep profile 跑 2 步正常）；
  `DeviceProfile.validate()` 校验 `wake.action` 非空与 `cancel.x/y >= 0`（host 单测覆盖）；`Util.positiveSpan()` 兜底 1px/反向区间，`Input.globalGesture`
  改用该函数（host 单测覆盖相等/反向/正常区间）；所有 `Display id` grep 改为数字边界正则 `Display id N([^0-9]|$)`；`run_tests.sh run_device` 透传
  `PROFILE_DISPLAY_ID` 给 `DeviceSelfTest`；`run_control_d2.sh` 拒绝空 `--display-id=`/`--camera-pkg=` 与非数字 display id（实测 rc=2）；
  文档修正绝对路径、README `%%` 笔误、profile 键数（15）与手势范围（y 50..199 / x 50..244），项目索引语言列更新为 `Java / Bash / smali`。
- **第 2 轮 P2（仅测试代码）**：`DeviceSelfTest` 用局部 `targetDisplayId` 保存透传 display id，并在最后一次 `SelfTestCore.reset()` 之后恢复，
  避免 reset 将其重置为默认 2；`PROFILE_DISPLAY_ID=0 ./tools/run_tests.sh device` 实测 `SIZE=720x1600` 且 324 checks 通过，证明透传生效；
  `ControlMonkey.dex` 无需重编（仍为 `57,264 B` / `9948bfe9…`）。

## 边界与后续

- 本 PR 聚焦“运行时配置/硬编码收口”；Step 0 probe 发现的 `MainActivity` 调试入口（NOTIFY/SMS/CALL/MUSIC 按钮触发外部事件）
  及外部事件注入仍属 P3-M1，本 PR 未接入，也未将其硬编码进 DeviceProfile。
- `run_monkey_d2.sh` 的 monkey.jar 补丁仍固定 logical display 2 与 296x240 坐标（非 ControlMonkey 路径）；其他机型仅 profile 化
  ControlMonkey 引擎侧；如后续需要 monkey_d2 多机型，再另开补丁参数化。
- Fastbot 模型/工件仍仅本地存在，仓库不包含任何 Fastbot 工件；`fastbot.model` 仅在本地有对应工件时有效。
