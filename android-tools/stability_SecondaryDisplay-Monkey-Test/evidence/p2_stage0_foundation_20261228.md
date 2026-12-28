# ControlMonkey P2 阶段 0 验证：Java 源码 + javac/d8 + 入库单测 + 命名参数（2026-12-28）

- 设备：`MLY-LX2`（Android 16 / API 36，root），副屏 logical display id = 2（296x240）
- 引擎：`bin/ControlMonkey.dex` 47,552 B，md5 `3d04f7ab4b87ce6e4525ef988eeaba63`（Java 源码经 `javac -source 8 -target 8` + `d8 --min-api 26` 构建；含 PR #63 复核 P2 修复）
- 行为基线：`main@b24cee0`（原 smali dex 31,888 B，md5 `aef9bb95e3c46e5d424cc59aa0d26f49`）
- 依据：Issue #62 规划者裁决 **路线 A**（先完成工程复利底座，再做精简版 P2）；本文件只记录阶段 0，未改变 P2-M1/M2 行为。

## 实现内容

### Java 源码化（`src/java/controlmonkey/`）

原 4,510 行 `ControlMonkey.smali` + `NodeInfo.smali` 迁移为模块化 Java（`src/ControlMonkey.smali`、`src/NodeInfo.smali` 已移除）：

| 模块 | 职责 |
|---|---|
| 默认包 `ControlMonkey` | 兼容入口：`app_process /system/bin ControlMonkey` → `controlmonkey.Engine.main` |
| `Engine` | 主循环、摘要输出、页面产物写盘 |
| `Config` | 旧 14 位置参数兼容 + `--key=value` 命名参数解析/校验 |
| `State` | 一次运行的全部静态状态 |
| `NodeInfo` / `Bounds` | 纯 Java 节点快照与 Rect 等价实现（日志格式保持 `Rect(l, t - r, b)`） |
| `Util` / `NodeOps` | 文本归一化、候选/权重/查找/点击门控/节点目标键 |
| `Pages` | 页面 ID/标签、按页调度、自适应阈值、转移记录 |
| `Replay` | 卡页回放执行与未尝试边旋转选择 |
| `Dialogs` / `Actions` | 弹窗检测/登记/事件 JSON、启发式动作与弹窗动作 |
| `A11yTree` | 窗口选择、节点采集、页面 XML、文本 a11y 点击、唤醒/硬复位 |
| `Input` | MotionEvent/KeyEvent 构造与 tap/swipe/longPress/back/gesture/FB 滑动 |
| `Platform` | 隐藏 API 反射桥（`UiAutomation`/`InputManagerGlobal`/`DisplayManagerGlobal`/`ActivityThread`/隐藏事件构造与 `setDisplayId`） |
| `Fastbot` | Fastbot 反射适配（`AiClient`/`Operate`/`ActionType` 仅字符串反射，仓库不含 Fastbot API/工件） |
| `Artifacts` | `summary.json`/`dialogs.json`/`pages/*.xml`/`transitions.txt` 读写 |

### 可复现构建

- `tools/build_dex.sh control`：`javac` + `d8` 构建 `bin/ControlMonkey.dex`；
  `tools/toolchain.sh` 发现 `JAVAC/JAVA/D8/ANDROID_JAR`（支持同名环境变量或 `ANDROID_HOME` 覆盖）；
  `RearWake`/`A11yProbe2` 仍用 `smali` 构建（`tools/build_dex.sh wake|probe|all`）。
- 构建命令实测：`JAVAC=.../jdk11/bin/javac D8=.../build-tools/29.0.3/d8 ANDROID_JAR=.../platforms/android-29/android.jar ./tools/build_dex.sh control`（本机工具链自动发现亦通过）。

### 单测入库（`tests/java/controlmonkey/`）

- `SelfTestCore.java`：纯逻辑断言（215 checks），覆盖 `Util`（norm/esc/clamp/sanitize/kind/dialogType）、`Bounds`/`NodeOps`
  （候选/权重/点击门控/目标键/`findNodeAt` 小面积优先/`findNodeByKey` R:D:C + isCandidate/文本匹配/未试计数/scrollGate）、
  `Pages`（beginPage/稳定键/updatePageStats 模式与切页重置/adaptThresholds 高产与停滞及夹紧/setPendingAction/recordTransition 上限与更新）、
  `Dialogs`（关键词/检测/登记/JSON）、`Config`（默认/14 位置参数/命名参数/错误分支）、`Artifacts`（summary JSON 与读写文本）。
- `HostTests.java`：宿主 JVM 入口，不依赖 Android SDK：`./tools/run_tests.sh host` → `HOST_TESTS_OK checks=215`。
- `DeviceSelfTest.java`：设备端入口（`app_process`，与 `ControlMonkey.dex` 同 classloader），在 `SelfTestCore` 上追加
  transitions/summary/dialogs/page XML 文件 I/O、`Platform.isDisplay2On()`、`A11yTree.connect()+getRoot2()+collectNodes`
  以及无注入的 `Replay.tryReplay` 规则（无触发/未聚焦 BACK 暂缓、缺失节点保留 tried、同页边跳过并旋转 tried、每页连续上限）：
  `./tools/run_tests.sh device` → `DEVICE_TESTS_OK checks=231`（`SELF_TEST_CORE_OK 215`、`DEVICE_TREE_NODES=13 WINS=1`）。
  `./tools/run_tests.sh all` 实测通过。

### 命名参数契约

- 引擎与 `scripts/run_control_d2.sh` 均支持：`--steps --throttle-ms --gesture-pct --seed --runtime-min --depth --decider
  --click-visit --click-tried --scroll-gate-pct --sat-steps --page-budget --replay=off|legacy|auto --replay-load=0|1
  --empty-retry=N`。
- 仅保留原 14 个位置参数兼容（不再新增位置参数）；命名参数覆盖同名位置参数；未知选项/缺少值返回退出码 2。
- 脚本内部已改为以命名参数调用引擎；`--replay=auto` 与 `--empty-retry` 为阶段 1（精简版 P2-M1/M2）预留：
  阶段 0 中 `auto` 行为等同 `legacy`，`empty-retry` 仅解析保存、不改变行为。
- 兼容验证：新脚本位置参数/命名参数/`--replay=off` 冒烟均正常；旧 dex 不识别命名参数（预期，等价对照使用位置参数直跑）。

## 等价性验证

### 旧/新 dex 同状态同 seed 逐步对照

- 条件：同一设备、清相机/BACK 后相同初始副屏页、`seed=555 throttle=500 gesture=20 depth=12 heuristic`、位置参数直跑 20 步。
- 结果：旧 dex（`aef9bb95…`）与新 dex（`0d902356…`，`816d3c9`；P2 修复后重建为 `3d04f7ab…`）完整输出日志 **0 行差异**（逐字节一致，含 `[ControlMonkey] PAGE/ADAPT`、
  每步 `action/ok/nodes/unique/target/mode`、SUMMARY、PAGES、元素清单）；两份日志 sha256 均为
  `266f3675bc2239299d964ed220fa8ed13a8f30be90f4d0b6bade01b8c50b4d89`，完整日志见 `evidence/stage0_equiv_seed555.txt`。
- 冒烟：
  - heuristic 命名参数 20 步（seed=777）：`steps=20 ok=20 fail=0 empty=0 uniqueNodes=7 pages=2`；
  - fastbot 命名参数 25 步（seed=777，反射适配 `AiClient/Operate`）：`steps=25 ok=25 fail=0 empty=0 uniqueNodes=8 pages=3`（含 `FB_CLICK/FB_SCROLL_*`）。

### 4×500×2 回归 A/B（2026-12-28 11:36:00–12:17:31）

- 时间：heuristic 11:36:00–11:56:53；fastbot 11:56:55–12:17:31；默认参数（`replay=1/legacy replayLoad=0`，`4 2 40 20 40`，throttle 200，gesture 15%，depth 12）。
- 日志（本地 `logs/`，gitignored）：`logs/ab_heur_500_seed*_20261228_11*.log`、`logs/ab_summary_heur_20261228_113600.txt`；
  `logs/ab_fb_500_seed*_20261228_11*/12*.log`、`logs/ab_summary_fb_20261228_115653.txt`。
- 对照基线：PR #60 重测（同设备同 seed/参数，smali dex `aef9bb95…`，2026-12-28 01:06–01:47）。

| 组 | seed | steps(ok) | fail | empty | uniqueNodes | pages | replays |
|---|---|---|---|---|---|---|---|
| heuristic (Stage 0) | 20261225 | 488 | 0 | 12 | 18 | 7 | 27 |
| heuristic (Stage 0) | 20261226 | 497 | 0 | 3 | 19 | 8 | 27 |
| heuristic (Stage 0) | 31415926 | 488 | 0 | 12 | 18 | 8 | 23 |
| heuristic (Stage 0) | 27182818 | 494 | 0 | 6 | 18 | 6 | 30 |
| fastbot (Stage 0) | 20261225 | 479 | 0 | 21 | 19 | 10 | 28 |
| fastbot (Stage 0) | 20261226 | 485 | 0 | 15 | 19 | 9 | 46 |
| fastbot (Stage 0) | 31415926 | 480 | 2 | 18 | 19 | 11 | 35 |
| fastbot (Stage 0) | 27182818 | 485 | 0 | 15 | 19 | 10 | 40 |

合计：
- heuristic：2000 次循环 = 1967 ok + 33 `SKIP_NO_WINDOW`（1.65%），`fail=0`，`rewakes=0`，`hardResets=0`，`replays=107`（TAP 42 / LONG 65）
- fastbot：2000 次循环 = 1929 ok + 69 `SKIP_NO_WINDOW`（3.45%）+ 2 fail（0.1%，瞬态），`rewakes=0`，`hardResets=0`，`replays=149`（TAP 57 / LONG 77 / SWIPE 9 / BACK 6）

| 指标 | heuristic Stage 0 | heuristic PR #60 基线 | fastbot Stage 0 | fastbot PR #60 基线 |
|---|---|---|---|---|
| ok / empty / fail | 1967 / 33 / 0 | 1921 / 79 / 0 | 1929 / 69 / 2 | 1904 / 94 / 2 |
| 空窗口占比 | 1.65% | 3.95% | 3.45% | 4.70% |
| uniqueNodes 均值 | 18.25 | 17.75 | 19.00 | 16.75 |
| uniqueNodes 并集 | 19 | 19 | 19 | 19 |
| pages 均值 | 7.25 | 8.25 | 10.00 | 8.25 |
| 页面形态并集（page# 标签） | 8 | 10 | 8 | 9 |
| replays | 107 | 126 | 149 | 156 |

- 两组元素并集均为 19 且集合一致（无 `FrameLayout###` 非候选根容器）；页面标签并集 8/8（PR #60 为 10/9，差异来自 `nodes=N` 变体数量）。
- 等价性结论：由于 20 步逐步日志与旧 dex 完全一致，本轮 A/B 相比 PR #60 基线的数值差异归因于运行批次/设备状态波动；
  无覆盖或稳定性回归（并集 19/19、fail 0/2 瞬态、rewakes/hardResets 0；本轮空窗口更低、unique 均值略高）。
- 动作合计：heuristic `TAP_NODE 1099, GESTURE 334, LONG_NODE 272, ESCAPE_LONG 68, REPLAY_LONG 65, DLG_FORCE_DISMISS 58,
  REPLAY_TAP 42, SWIPE_NODE 22, BACK 4, TAP_RANDOM 3`；fastbot `TAP_NODE 475, FB_SCROLL_* 907（RL 338 / LR 246 / BU 193 / TD 130）,
  GESTURE 142, FB_CLICK 116, LONG_NODE 92, REPLAY_LONG 77, REPLAY_TAP 57, DLG_FORCE_DISMISS 20, ESCAPE_LONG 9, TAP_RANDOM 9,
  REPLAY_SWIPE 9, REPLAY_BACK 6, SWIPE_NODE 5, FB_BACK 4, BACK 3`。
- fastbot 2 次 fail 为 seed 31415926 step=132/133 连续 `FB_SCROLL_LR/FB_SCROLL_TD ok=0`（`nodes=5 unique=17 target=fb:scroll`），与基线同类窗口切换瞬态失败。
- 模式/自适应：heuristic mode `0/1/2 = 1840/57/70`，adapts 0；fastbot mode `1590/321/20`，adapts `(5,2,30)×2 + (4,2,40)×2 = 4`。
- 末轮（fastbot seed 27182818）`summary.json`：`steps=485 ok=485 fail=0 empty=15 uniqueNodes=19 pages=10 dialogs=4 dialogPages=1
  satEscapes=0 escapes=0 adapts=0 replays=40 transitions=16 thresholds={4,2,40,20,40}`，与 SUMMARY/日志一致；
  `transitions.txt` 16 行 4 列 TSV；`pages/` 10 个 XML。
- 稳定性：A/B 窗口（11:36–12:17）`logcat -b crash` 无新增 FATAL；`/data/tombstones` 无新增（最新 12-21）；无残留进程；
  `rear_display_sleep_timeout_sec=0`。（11:32 的 1 条 crash 为旧 smali dex 直跑命名参数时旧解析器 `parseInt("--steps=25")` 失败，属于旧二进制预期行为，
  不参与本轮回归。）

## PR #63 复核 P2 修复（第二轮）

- **P2-1 测试产物隔离**：`Artifacts` 基础目录改为包级可变 `sBaseDir`（默认仍 `/data/local/tmp/ControlMonkey`）；
  `DeviceSelfTest` 在 `/data/local/tmp/ControlMonkeyTest` 运行产物 I/O 测试并在 `finally` 递归清理、恢复默认目录；
  `SelfTestCore` 临时文件改用 `java.io.tmpdir`。实测跑完 `run_tests.sh device` 后正式目录 sentinel 保持不变、测试目录不存在。
- **P2-2 `run_tests.sh device` 不覆写 `bin/ControlMonkey.dex`**：改为将 `build/device_main_classes` 直接经 d8 输出到
  `build/device_main_dex/classes.dex` 推送；实测 device 测试前后 `bin/ControlMonkey.dex` md5 不变（`3d04f7ab…`）。
- **P2-3 `Config` 校验**：`--decider` 仅允许 `heuristic|fastbot`（位置与命名参数一致校验）；拒绝 >14 位置参数；
  空格取值拒绝以 `--` 开头的 token。设备端直跑验证：`--decider=fastbott` 输出 `invalid decider value` 且退出码 2；
  `--steps --depth=7` 输出 `missing value for --steps`；新增 3 项单测（212→215 checks）。
- **P2-4 工具链/CI**：`tools/toolchain.sh` 增补 `$HOME/Library/Android/sdk` 发现路径；新增
  `.github/workflows/stability-secondary-display-monkey.yml`（PR/push 路径过滤，JDK 17，`bash -n` + `./tools/run_tests.sh host`）。
- 修复后重建 `bin/ControlMonkey.dex`（47,552 B，md5 `3d04f7ab4b87ce6e4525ef988eeaba63`）；host 215 checks / device 231 checks 通过；
  15 步 heuristic 命名参数冒烟 `steps=15 ok=15 fail=0 empty=0 uniqueNodes=10 pages=3`；等价性与 4×500×2 A/B 结论沿用前面
  `816d3c9` 验证（P2 修复只涉及参数校验与测试目录/构建脚本，不改变有效参数路径行为）。

## 结论

1. ControlMonkey/NodeInfo 已从 4,510 行手写 Smali 迁至模块化 Java 源码并经 `javac+d8` 可复现构建；隐藏 API 集中反射桥、
   Fastbot 通过反射适配（无工件入库）；`tools/build_dex.sh` / `tools/toolchain.sh` / `tools/run_tests.sh` 可用。
2. 单测已入库：宿主 JVM 215 checks、设备端 231 checks 全绿；`--key=value` 命名参数在引擎与脚本均生效，14 位置参数保持兼容。
3. 旧/新 dex 同 seed 20 步日志逐字节一致；4×500×2 回归 A/B 无覆盖/稳定性回归（并集 19/19，`fail` 0/2 瞬态，`rewakes/hardResets` 0），
   阶段 0 验收通过；后续阶段 1 按 Issue #62 精简版 P2-M1（动态比率 `--replay=auto`）与 P2-M2（空窗口观测/安全滑动重试/硬复位 E2E）实施。
