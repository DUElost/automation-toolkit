# ControlMonkey P2 阶段 1 验证：精简版 P2（空窗口观测 / 安全滑动 / auto 回放 / 硬复位 E2E）（2026-12-28）

- 设备：`MLY-LX2`（Android 16 / API 36，root），副屏 logical display id = 2（296x240）
- 引擎：`bin/ControlMonkey.dex` 51,524 B，md5 `0f1a7d52b94bdbc6fae94da58d3c48e3`（Java 源码构建；含阶段 1 实现、PR #63 复核修复与 PR #64 复核 P2 修复）
- 基线：Stage 0 引擎（47,552 B，md5 `3d04f7ab…`）与 PR #61 `replay=0` 消融
- 依据：Issue #62 规划者裁决路线 A 阶段 1（精简版 P2：先观测后定点治理）

## 实现内容

### 1. 空窗口根因观测 + `waitRoot2()`（默认 `emptyRetry=2`）

- 新增纯逻辑 `Empty`：`classifyEmpty(displayOn, winCount)`：`!displayOn → off(1)`（优先）→ `winCount<=0 → no_win(2)` → 否则 `no_root(3)`；
  `reasonName`、`record(reason)` 维护 `sEmptyOff/sEmptyNoWin/sEmptyNoRoot`，`rawEmpty() = sEmptyTree + sEmptyRecovered`。
- `Engine` root==null 流程：
  1. 若 `sEmptyRetryLimit>0 && isDisplay2On()`：调用 `A11yTree.waitRoot2()`（最多 N 次，每次 `SystemClock.sleep(120)` 后重新 `getRoot2()`，`sEmptyRetries++`）；
  2. 恢复成功：`sEmptyRecovered++`、打印 `[ControlMonkey] EMPTY_RECOVERED step=.. tries=..`，**同一步**继续节点处理（不递增步号、不记 SKIP、不打印 EMPTY）；
  3. 仅最终失败进入 SKIP 时才重新调用 `classifyEmpty(isDisplay2On(), sWinCount)`，记录原因、打印
     `[ControlMonkey] EMPTY step=<n> reason=<off|no_win|no_root> wins=<n>`，随后原有 REWAKE/HARD_RESET/SKIP 流程。
- `summary.json` 新增：`emptyReasons:{off,noWin,noRoot}`、`emptyRetries`、`emptyRecovered`、`emptyRaw`（= final + recovered）。
- 结束前输出 `[ControlMonkey] EMPTY_STATS off=.. noWin=.. noRoot=.. retries=.. recovered=.. rawEmpty=.. finalEmpty=.. total=.. rawPct=.. finalPct=..`；
  其中 `total = steps + finalEmpty`，`rawPct = (finalEmpty+recovered)/total`，`finalPct = finalEmpty/total`。
- 默认值 `--empty-retry=2` 是在观测 A/B 之后根据根因数据启用（见下）。

### 2. `--replay=auto` 极简回放自适应

- 新增纯逻辑 `ReplayPolicy.allowAuto(mode, fastbot, pageMode, stepsDone, replays)`：
  - `mode != auto`（off/legacy）不改变原行为；
  - `auto + heuristic`：保留原触发（`mode==2` 或 `streak>=6`），动态比例预算
    `stepsDone >= 20 && replays*100 >= stepsDone*10` 时暂停回放（上限 10%，`runtimeMin` 长跑同样按步数滚动约束）；
  - `auto + fastbot`：仅 `pageMode==2`（调度 ESCAPE）才允许回放，且动态预算 `stepsDone >= 20 && replays*100 >= stepsDone*5`（5%）。
- `Replay.tryReplay` 触发与稳定键/转移图检查后调用该策略；`--replay=off|legacy|auto` 已有命名参数接入，默认仍为 `legacy` 保持兼容，`off` 完全关闭。

### 3. 安全 `swipe()` 重试/取消

- 新增纯逻辑 `Swipe.run(Sink, ...)`；`Input.swipe` 通过 `Swipe.Sink` 适配真实输入：
  - 首事件 `DOWN` 注入失败：安全重试整段滑动 **1 次**；
  - `DOWN` 成功后任意 MOVE/UP 注入失败：**不重试**，在当前点补发 `ACTION_CANCEL(3)` 后返回 false（避免半段手势二次误滑/残留按下态）；
  - 成功路径保持原事件顺序/坐标/时间/sleep 语义。
- 宿主单测 `FakeSwipeSink` 验证：成功、DOWN 失败一次重试成功、DOWN 连续两次失败不取消、MOVE 失败补 CANCEL 不重试、UP 失败补 CANCEL。

### 4. `clearPending()` 下沉与 `hardReset()` 真机 E2E

- `A11yTree.tryWake()` 与 `A11yTree.hardReset()` 内部调用 `NodeOps.clearPending()`；`Engine` 中重复调用已移除。
- `DeviceSelfTest` 新增 `hardreset` 模式与 `tools/run_tests.sh e2e`：拉起副屏相机（`input -d 2 swipe` 右滑）→ 校验 `pidof com.myos.camera` 非空 →
  `A11yTree.connect()`/`hardReset()` → 校验 `sPending*` 清空、相机进程退出、`isDisplay2On`、`getRoot2` 恢复非空且根包不再是 `com.myos.camera`、
  `tryWake()` 亦清空 `pending`。
- 实测输出：`HARD_RESET_E2E camera_before=19329 camera_after= pkg_before=com.myos.camera pkg_after=com.android.externaldisplay display2_on=true`，`HARD_RESET_E2E_OK checks=7`（最终 dex 复跑；`run_e2e` 先经 RearWake 唤醒副屏）。

### 5. 单测与脚本

- `SelfTestCore` 新增 `Empty`、`ReplayPolicy`、`Swipe`、summary JSON 新字段测试；`tools/run_tests.sh host` → `HOST_TESTS_OK checks=256`。
- `tools/run_tests.sh device` → `DEVICE_TESTS_OK checks=272`（纯逻辑 + 隐藏 API 桥 + 产物 I/O 于 `/data/local/tmp/ControlMonkeyTest` 并清理）。
- `tools/run_tests.sh e2e` 真机 hardReset E2E 通过。

## 空窗口根因观测 A/B（`replay=legacy`, `--empty-retry=0`，4×500×2）

- 时间：2026-12-28 14:37:52–15:19:12（heuristic 14:37:52–14:58:30；fastbot 14:58:32–15:19:12）。
- 日志（本地 `logs/`，gitignored）：`ab_heur_500_seed*_20261228_14*.log`（`ab_summary_heur_20261228_143752.txt`）；
  `ab_fb_500_seed*_20261228_14*/15*.log`（`ab_summary_fb_20261228_145830.txt`）。
  （注：heuristic 首 seed 的 master `rc=2` 是运行期间编辑脚本注释导致 Bash 读取错位，仅脚本收尾清理受影响，引擎输出完整；其余 seed `rc=0`。）
- 每种子结果：

| 组 | seed | steps(ok) | fail | empty | uniqueNodes | pages | 空窗口原因 |
|---|---|---|---|---|---|---|---|
| heuristic | 20261225 | 494 | 0 | 6 | 18 | 7 | no_root 6 |
| heuristic | 20261226 | 497 | 0 | 3 | 14 | 5 | no_win 3 |
| heuristic | 31415926 | 494 | 0 | 6 | 18 | 7 | no_root 6 |
| heuristic | 27182818 | 491 | 0 | 9 | 18 | 9 | no_root 9 |
| fastbot | 20261225 | 470 | 0 | 30 | 18 | 10 | no_root 21 / no_win 9 |
| fastbot | 20261226 | 463 | 0 | 37 | 18 | 9 | no_root 31 / no_win 6 |
| fastbot | 31415926 | 482 | 0 | 18 | 19 | 10 | no_root 12 / no_win 6 |
| fastbot | 27182818 | 476 | 0 | 24 | 12 | 7 | no_root 21 / no_win 3 |

- 合计：heuristic `1976 ok + 24 empty`（1.20%）、fastbot `1891 ok + 109 empty`（5.45%）；两组合计 133 次空窗口：
  **`no_root` 106（79.7%）、`no_win` 27（20.3%）、`off` 0（0%）**（heuristic 21/3/0，fastbot 85/24/0）。
- 结论：空窗口 100% 为窗口过渡期的 `no_root`/`no_win`（无显示关闭），满足开启步内有限重查的前提；据此启用 `waitRoot2()`（`emptyRetry=2`）。

## 验证 A/B（`--replay=auto`, `--empty-retry=2`，4×500×2）

- 时间：2026-12-28 15:19:58–16:01:42（heuristic 15:19:58–15:40:30；fastbot 15:40:31–16:01:42）。
- 日志：`ab_heur_500_seed*_20261228_15*.log`（`ab_summary_heur_20261228_151958.txt`）；`ab_fb_500_seed*_20261228_15*/16*.log`（`ab_summary_fb_20261228_154030.txt`）。
- 验证所用 dex md5 `d67a3c53af988f1bc9cb051e34f4385c`（与最终 `0f1a7d52…` 仅差 Config usage 文案与 DOWN 重试 80ms 退避，成功路径行为一致）。

| 组 | seed | steps(ok) | fail | empty | uniqueNodes | pages | replays | raw/final empty（recovered） |
|---|---|---|---|---|---|---|---|---|
| heuristic | 20261225 | 496 | 0 | 4 | 16 | 7 | 30 | 4 / 4（0） |
| heuristic | 20261226 | 494 | 0 | 6 | 16 | 8 | 28 | 6 / 6（0） |
| heuristic | 31415926 | 496 | 0 | 4 | 13 | 5 | 32 | 4 / 4（0） |
| heuristic | 27182818 | 494 | 0 | 6 | 16 | 6 | 27 | 6 / 6（0） |
| fastbot | 20261225 | 486 | 0 | 14 | 18 | 10 | 3 | 14 / 14（0） |
| fastbot | 20261226 | 479 | 3 | 18 | 18 | 8 | 11 | 20 / 18（2） |
| fastbot | 31415926 | 480 | 0 | 20 | 18 | 9 | 5 | 21 / 20（1） |
| fastbot | 27182818 | 484 | 0 | 16 | 19 | 9 | 0 | 16 / 16（0） |

- 合计：
  - heuristic：`1980 ok + 20 empty`（1.00%），`fail=0`，replays 117（TAP 50 / LONG 67，占 ok 步数 5.9%，未触达 auto 10% 预算），unique 均值 15.25 / 并集 16，pages 均值 6.5 / 标签并集 7；
  - fastbot：`1929 ok + 68 empty`（3.4%）+ 3 fail，replays 19（TAP 15 / LONG 4，占 ok 步数 0.98%，相对观测 legacy 143 次下降 86.7%；
    4 seed 均有 `mode==2` 触发，仅 `mode==2` 才回放，auto 5% 预算未触达），unique 均值 18.25 / 并集 19，pages 均值 9.0 / 标签并集 8。
- 空窗口恢复（`waitRoot2`，2×120ms）：heuristic `retries=40, recovered=0, raw=final=20`（raw/final 均 1.00%）；
  fastbot `retries=140, recovered=3, raw=71 / final=68`（raw 3.55% → final 3.40%；seed 20261226 recovered=2、seed 31415926 recovered=1）；
  两组合计 raw 91 / final 88（recovered 3，0.08% 量级改善，240ms 步内等待仅能捞回部分过渡窗口）。
- 3 次 fail 为 fastbot seed 20261226 step 458–460 连续 `FB_CLICK ok=0`（`nodes=5 unique=18 target=fb:rect`），发生在页面切换过渡期（随后 step461 页面恢复），
  非 swipe / replay 失败；本轮 `fail==0` 未达成（观测组 fail=0，该失败类型为既有瞬态注入失败）。
- heuristic 本轮并集 16（缺少封面屏 `Dark beach`/`home_date`/`home_time_image` 3 元素；seed 覆盖较少），属运行批次/设备状态波动；
  fastbot 并集 19；两组并集在后续 2000 步长跑中均达到 19。
- 稳定性：验证 A/B 窗口 crash 缓冲无新增 FATAL，`/data/tombstones` 无新增（最新 12-21），`rewakes=0`/`hardResets=0`，结束后无残留进程。

## 2000 步长跑验证（`--replay=auto`, `--empty-retry=2`）

- 时间：2026-12-28 16:03:05–（heuristic seed 31415926；fastbot seed 31415926）
- 日志：`logs/ab_long_heur_2000_seed31415926_20261228_160305.log`、`logs/ab_long_fb_2000_seed31415926_20261228_162326.log`
- heuristic（2000 步）：`SUMMARY steps=1958 ok=1958 fail=0 empty=42 uniqueNodes=19 pages=8 rewakes=0 hardResets=0`；
  `EMPTY_STATS off=0 noWin=0 noRoot=42 retries=84 recovered=0 rawEmpty=42 finalEmpty=42 total=2000 rawPct=2.10 finalPct=2.10`；
  动作 `TAP_NODE 1110, GESTURE 336, LONG_NODE 262, REPLAY_LONG 67, DLG_FORCE_DISMISS 63, ESCAPE_LONG 50, REPLAY_TAP 48,
  SKIP_NO_WINDOW 42, SWIPE_NODE 15, BACK 6, TAP_RANDOM 1`；replays 115（5.9%，未触达 10% 预算）；覆盖 19 元素/8 页面形态。
- fastbot（2000 步）：`SUMMARY steps=1934 ok=1928 fail=6 empty=66 uniqueNodes=19 pages=12 rewakes=0 hardResets=0`；
  `EMPTY_STATS off=0 noWin=10 noRoot=56 retries=135 recovered=2 rawEmpty=68 finalEmpty=66 total=2000 rawPct=3.40 finalPct=3.30`；
  动作 `TAP_NODE 539, FB_SCROLL_BU 232, FB_SCROLL_LR 228, FB_SCROLL_RL 210, GESTURE 197, FB_SCROLL_TD 181, LONG_NODE 127,
  FB_CLICK 104, SKIP_NO_WINDOW 66, ESCAPE_LONG 51, DLG_FORCE_DISMISS 22, REPLAY_TAP 12, REPLAY_LONG 6, TAP_RANDOM 10, FB_BACK 9`（其余略）；
  replays 18（TAP 12 / LONG 6，占 ok 步数 0.93%，auto 5% 预算未触顶）；覆盖 19 元素 / 12 个 page# 标签；
  6 次 fail 为既有瞬态（两次 3 连败：step 476–478 `FB_CLICK ok=0`、step 686–688 `FB_SCROLL_RL/TD + FB_CLICK ok=0`，均发生在
  `nodes=5` 的 `com.android.externaldisplay:id/mode_camera` 过场页，下一动作即恢复相机/封面屏；同类瞬态在 Stage0/PR #60 基线亦有出现）。

## PR #64 复核 P2 修复（第二轮）

- **合并冲突（P1）**：rebase `origin/main`（`a0ca08c`），解决 `docs/project-guide.md` 冲突并保留 Tinno 与 SecondaryDisplay 两侧变更记录。
- **`run_e2e` 退出码 bug**：改为 `if [ "$rc" -ne 0 ]; then exit "$rc"; else exit 1; fi`（`rc=0` 但缺 `HARD_RESET_E2E_OK` 时不再误返回 0）；
  并在滑屏拉起相机前设置 `rear_display_sleep_timeout_sec=0`、推送/运行 `RearWake.dex` 唤醒副屏并等待 `Display id 2 state ON`。
- **`Swipe.run` DOWN 重试退避**：`ACTION_DOWN` 首次失败后先 `sink.sleep(80L)` 再重试，避免立即撞上同一窗口瞬态；`SelfTestCore.testSwipe` 断言重试成功 sleeps=3、连续两败 sleeps=1（checks 255→256）。
- **日志/证据小瑕疵**：`run_control_d2.sh` 启动横幅补充 `emptyRetry=$EMPTY_RETRY`；证据结论改为“两组合计 raw 91→final 88，其中 fastbot 单组 71→68”。
- 修复后重建 `bin/ControlMonkey.dex`（51,524 B，md5 `0f1a7d52b94bdbc6fae94da58d3c48e3`）；host 256 / device 272 checks + e2e 7 checks 通过。

## 结论

- 空窗口观测：133 次空窗口全为 `no_root`/`no_win`（off=0）；启用 `waitRoot2()` 后同时保留 raw/final 口径，验证 A/B 恢复 3 次（两组合计 raw 91→final 88，其中 fastbot 单组 71→68）；
  240ms 步内重查收益有限，后续可评估更长等待或保留默认 2 次的权衡。
- 回放 auto：heuristic 行为保持（replays 117，动态预算生效但未触顶）；fastbot 回放由 legacy 143 降至 19（仅 mode==2，-86.7%），覆盖并集 19，符合“fastbot 仅 mode==2 触发”的裁决。
- 安全滑动：`swipe()` 已区分 DOWN/中段失败（DOWN 仅重试 1 次、中段/UP 补 ACTION_CANCEL），单测覆盖；
  `clearPending()` 已下沉并完成真机 hardReset E2E（`HARD_RESET_E2E_OK checks=7`）。
- 2000 步长跑：heuristic `1958 ok + 42 empty`、`fail=0`、unique 19、pages 8、replays 115（5.9%）；fastbot `1928 ok + 66 empty + 6 fail`、
  unique 19、pages 12、replays 18（0.93%）；两组长跑 `unique 并集 19`、`rewakes=0`、`hardResets=0`、无 crash/tombstone、无残留进程。
- 遗留说明：验证 A/B fastbot `fail=3`、fastbot 2000 步长跑 `fail=6` 均来自既有 `nodes=5` 的 `com.android.externaldisplay:id/mode_camera`
  过场页瞬态注入失败（非 swipe/replay；Stage0/PR #60 基线同样存在该类瞬态），因此本轮 A/B `fail==0` 未完全达成；
  安全滑动本身在单测覆盖的 DOWN 重试/MOVE/UP CANCEL 分支均通过。
