# ControlMonkey v3 A/B 多种子长跑：启发式 vs Fastbot 决策层（2026-12-25，统一复核修复后重测）

- 设备：`MLY-LX2`（Android 16 / API 36，root），副屏 logical display id = 2（296x240）
- 引擎：`bin/ControlMonkey.dex`（v3：P0 + PR #57 评审 + PR #54/#55/#56 统一复核修复；
  20,212 B，md5 `bcff29e3a152731c721283a6f83f388d`）
- 公共参数：4 个种子（`20261225 / 20261226 / 31415926 / 27182818`）× 500 步，`throttle=200ms`、
  `gesturePct=15`、`depth=12`、`runtime=0`
- 每个种子开始前复位到封面屏（`am force-stop com.myos.camera`；壁纸选择器则 BACK；`RearWake` 唤醒）；
  Fastbot 组每个种子前删除 `/sdcard/fastbot_externaldisplay_d2.fbm`（冷启动公平对比）
- 原始日志（本地 `logs/`，gitignored）：
  - 启发式：`logs/ab_heur_500_seed*_20261225_16*.log` / `..._17*.log`、`logs/ab_summary_heur_20261225_165856.txt`
  - Fastbot：`logs/ab_fb_500_seed*_20261225_17*.log`、`logs/ab_summary_fb_20261225_171929.txt`
- 时间：启发式 16:58:56–17:19:29；Fastbot 17:19:30–17:40:18

> 说明：本文件原记录的“纯 Fastbot（无 P0 门控）”数据采集于含 PR #54/#56 复核缺陷的旧引擎（`norm`/`weight`/`tapNode`/
> `findNodeAt` 等），且与首版 P0（门控分支反转）数据一并作废。复核修复后重测时 fastbot 决策层已包含 P0 轻量混合门控，
> 因此本文件与 `evidence/p0_hybrid_ab_20261225.md` 为同一批运行数据（A/B 两组：heuristic 与 fastbot(P0)）。

## 每种子结果

| 组 | seed | steps(ok) | fail | empty | uniqueNodes | pages | rewakes | hardResets |
|---|---|---|---|---|---|---|---|---|
| heuristic | 20261225 | 485 | 0 | 15 | 16 | 7 | 0 | 0 |
| heuristic | 20261226 | 488 | 0 | 12 | 19 | 9 | 0 | 0 |
| heuristic | 31415926 | 494 | 0 | 6 | 18 | 9 | 0 | 0 |
| heuristic | 27182818 | 479 | 0 | 21 | 18 | 7 | 0 | 0 |
| fastbot | 20261225 | 478 | 0 | 22 | 19 | 8 | 0 | 0 |
| fastbot | 20261226 | 492 | 2 | 6 | 16 | 10 | 0 | 0 |
| fastbot | 31415926 | 488 | 0 | 12 | 17 | 9 | 0 | 0 |
| fastbot | 27182818 | 491 | 0 | 9 | 19 | 9 | 0 | 0 |

合计：
- heuristic：2000 次循环 = 1946 ok（97.3%）+ 54 `SKIP_NO_WINDOW`（2.7%），`fail=0`，`rewakes=0`，`hardResets=0`
- fastbot：2000 次循环 = 1949 ok（97.45%）+ 49 `SKIP_NO_WINDOW`（2.45%）+ 2 `ok=0`（0.1%，瞬态，见稳定性），
  `rewakes=0`，`hardResets=0`，`native get operate failed` 0 次

## 覆盖对比

| 指标 | heuristic | fastbot(P0) | fastbot（旧引擎历史，已作废） |
|---|---|---|---|
| 每种子 uniqueNodes | 16 / 19 / 18 / 18（均值 17.75） | 19 / 16 / 17 / 19（均值 17.75） | 10.75 |
| 并集 uniqueNodes | **19** | **19** | 15 |
| 每种子 pages | 7 / 9 / 9 / 7（均值 8.0） | 8 / 10 / 9 / 9（均值 **9.0**） | 9.0 |
| 并集页面形态 | **10** | 8 | 11 |
| 空窗口占比 | 2.7% | 2.45% | 6.55% |
| fail | 0 | 2（瞬态） | 0 |

- 两组元素并集完全一致（19/19，全部元素共享）；均覆盖宠物壁纸页 `Corgi pet live wallpaper`（`id=pet_wallpaper`）。
- 页面形态：fastbot 均值更高（9.0 vs 8.0）；启发式并集更多（10 vs 8，独有 `FrameLayout|||nodes=11`、`FrameLayout|||nodes=8`）。
- 覆盖增长（unique 元素数，按步数抽样）：

| 组 | seed | 50 | 100 | 200 | 300 | 400 | end |
|---|---|---|---|---|---|---|---|
| heuristic | 20261225 | 15 | 16 | 16 | 16 | 16 | 16 |
| heuristic | 20261226 | 10 | 13 | 16 | 19 | 19 | 19 |
| heuristic | 31415926 | 13 | 17 | 18 | 18 | 18 | 18 |
| heuristic | 27182818 | 13 | 15 | 17 | 18 | 18 | 18 |
| fastbot | 20261225 | 13 | 15 | 17 | 17 | 18 | 19 |
| fastbot | 20261226 | 11 | 12 | 12 | 14 | 16 | 16 |
| fastbot | 31415926 | 8 | 12 | 12 | 12 | 12 | 17 |
| fastbot | 27182818 | 6 | 12 | 13 | 16 | 16 | 19 |

## 动作分布（4 种子合计）

| 动作 | heuristic | fastbot(P0) |
|---|---|---|
| TAP_NODE | 1141 | 508（回退） |
| GESTURE | 416 | 213（回退） |
| LONG_NODE | 273 | 106（回退） |
| ESCAPE_LONG | 90 | 66（回退） |
| SWIPE_NODE | 17 | 7（回退） |
| TAP_RANDOM | 6 | 4（回退） |
| BACK | 3 | 1（回退） |
| FB_CLICK | - | 152 |
| FB_SCROLL_LR / RL / BU / TD | - | 265 / 262 / 185 / 178（合计 890） |
| FB_BACK | - | 4 |

- fastbot 组 1951 步中 Fastbot 自身动作 1046 步（53.6%：`FB_SCROLL_*` 890、`FB_CLICK` 152、`FB_BACK` 4），
  回退启发式 905 步（46.4%）；`FB_SCROLL_*` 仅记手势（target=`fb:scroll`），不污染元素覆盖。

## 稳定性与产物

1. **注入失败**：仅 fastbot seed 20261226 有 2 次 `ok=0`（step 431 `FB_SCROLL_LR`、step 432 `FB_CLICK`，均为 nodes=5 的过渡窗口，
   target=`fb:scroll`/`fb:rect`；step 433 恢复，该种子其余步骤与另 7 个种子全部 `fail=0`），为窗口切换瞬间的瞬态失败。
2. **稳定性**：`rewakes=0`、`hardResets=0`、native 失败 0；A/B 窗口（16:58:56–17:40:18）无新增 `FATAL EXCEPTION`、
   `/data/tombstones` 无新增；结束后副屏 `state ON`、`rear_display_sleep_timeout_sec=0`、无残留 ControlMonkey 进程。
3. **JSON / XML**：末轮（fastbot seed 27182818）`summary.json` 与日志 `SUMMARY` 一致（steps=491 ok=491 fail=0 empty=9
   uniqueNodes=19 pages=9 rewakes=0 hardResets=0），`pages=9` 对应 9 个 `page-*.xml`。
4. **冒烟与单测**：5 步启发式 `ok=5 fail=0`；20 步 fastbot `ok=20 fail=0 uniqueNodes=10 pages=5`；
   反射单测 `norm`/`weight`/`findNodeAt` 与 `writeText`/`hardReset` 冒烟均通过（详见 `p0_hybrid_ab_20261225.md`）。

## 结论

1. 修复后启发式与 fastbot(P0) 的元素覆盖持平（每种子均值均 17.75、并集均 19，元素并集完全一致），
   fastbot 不再出现“只重复点少数控件”导致的元素覆盖落后。
2. 页面形态上 fastbot(P0) 每种子均值略高（9.0 vs 8.0），启发式并集略高（10 vs 8）；两者均覆盖宠物壁纸页。
3. fastbot 约 46.4% 步数回退启发式（门控拦截重复点击/部分滚动后由启发式接管）；后续 P1 可做阈值自适应与按页面调度。
4. 稳定性总体良好：除 fastbot 2 次瞬态注入失败外全部 `fail=0`，无 rewake/hardReset 自然触发。
