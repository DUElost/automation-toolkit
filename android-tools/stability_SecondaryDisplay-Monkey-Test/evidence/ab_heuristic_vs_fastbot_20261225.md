# ControlMonkey v3 A/B 多种子长跑：启发式 vs Fastbot 决策层（2026-12-25）

- 设备：`MLY-LX2`（Android 16 / API 36，root），副屏 logical display id = 2（296x240）
- 引擎：`bin/ControlMonkey.dex`（v3）
- 公共参数：4 个种子（`20261225 / 20261226 31415926 / 27182818`）× 500 步，`throttle=200ms`、
  `gesturePct=15`、`depth=12`、`runtime=0`
- 每个种子开始前复位到封面屏（`am force-stop com.myos.camera`；壁纸选择器则 BACK；`RearWake` 唤醒）；
  Fastbot 组每个种子前删除 `/sdcard/fastbot_externaldisplay_d2.fbm`（保证冷启动公平对比）
- 原始日志（本地 `logs/`，gitignored）：
  - 启发式：`logs/ab_heur_500_seed*.log`、`logs/ab_summary_heur_20261225_120946.txt`
  - Fastbot：`logs/ab_fb_500_seed*.log`、`logs/ab_summary_fb_20261225_123135.txt`
- 时间：启发式 12:09:46–12:30:59；Fastbot 12:31:35–12:49:36

## 每种子结果

| 组 | seed | steps(ok) | fail | empty | uniqueNodes | pages | rewakes |
|---|---|---|---|---|---|---|---|
| heuristic | 20261225 | 478 | 0 | 22 | 18 | 8 | 0 |
| heuristic | 20261226 | 500 | 0 | 0 | 11 | 6 | 0 |
| heuristic | 31415926 | 491 | 0 | 9 | 18 | 7 | 0 |
| heuristic | 27182818 | 500 | 0 | 0 | 13 | 6 | 0 |
| fastbot | 20261225 | 455 | 0 | 45 | 10 | 7 | 0 |
| fastbot | 20261226 | 469 | 0 | 31 | 12 | 8 | 0 |
| fastbot | 31415926 | 466 | 0 | 34 | 10 | 11 | 0 |
| fastbot | 27182818 | 479 | 0 | 21 | 11 | 10 | 0 |

合计（每组 4 × 500 = 2000 次循环）：
- heuristic：1969 ok（98.45%）+ 31 `SKIP_NO_WINDOW`（1.55%），`fail=0`，`rewakes=0`
- fastbot：1869 ok（93.45%）+ 131 `SKIP_NO_WINDOW`（6.55%），`fail=0`，`rewakes=0`，`native get operate failed` 0 次

## 覆盖对比

| 指标 | heuristic | fastbot |
|---|---|---|
| 每种子 uniqueNodes | 18 / 11 / 18 / 13（均值 15.0） | 10 / 12 / 10 / 11（均值 10.75） |
| 每种子 pages | 8 / 6 / 7 / 6（均值 6.75） | 7 / 8 / 11 / 10（均值 9.0） |
| 并集 uniqueNodes | **18** | 15 |
| 并集页面形态 | 9 | **11** |
| 并集独有元素 | 4 个（`wallpaper_carousel_page_root`、`RecyclerView`、`sub_screen_delete_title/cancel`） | 1 个（`ImageView "Corgi pet live wallpaper" (id=pet_wallpaper)`） |
| 并集独有页面 | `Dark beach ... nodes=14`、`... nodes=7` | `Corgi pet live wallpaper nodes=7/9/10`、`Dark beach ... nodes=12` |

覆盖增长（unique 元素数，按步数抽样）：

| 组 | seed | 50 | 100 | 200 | 300 | 400 | end |
|---|---|---|---|---|---|---|---|
| heuristic | 20261225 | 11 | 18 | 18 | 18 | 18 | 18 |
| heuristic | 20261226 | 10 | 11 | 11 | 11 | 11 | 11 |
| heuristic | 31415926 | 11 | 18 | 18 | 18 | 18 | 18 |
| heuristic | 27182818 | 10 | 13 | 13 | 13 | 13 | 13 |
| fastbot | 20261225 | 5 | 5 | 5 | 10 | 10 | 10 |
| fastbot | 20261226 | 7 | 7 | 8 | 11 | 11 | 12 |
| fastbot | 31415926 | 7 | 7 | 10 | 10 | 10 | 10 |
| fastbot | 27182818 | 8 | 8 | 8 | 10 | 11 | 11 |

## 动作分布（4 种子合计）

| 动作 | heuristic | fastbot |
|---|---|---|
| TAP_NODE | 1104 | 124（回退） |
| GESTURE | 468 | 46（回退） |
| LONG_NODE | 250 | 22（回退） |
| ESCAPE_LONG | 138 | 19（回退） |
| SWIPE_NODE | 6 | - |
| BACK | 1 | - |
| TAP_RANDOM | 2 | 3（回退） |
| FB_CLICK | - | 915 |
| FB_SCROLL_BU / LR / RL / TD | - | 207 / 196 / 175 / 160（合计 738） |
| FB_BACK | - | 2 |

- heuristic 动作仅作用于候选元素（`TAP_NODE`/`LONG_NODE`/`SWIPE_NODE`）或全屏手势/逃逸；
- fastbot 以 `FB_CLICK`（49%）和四方向 `FB_SCROLL_*`（39%）为主，`FB_BACK` 仅在焦点窗口成功；
  约 11% 步数为回退启发式（模型返回副屏不适用的 `START/RESTART/CLEAN_RESTART/ACTIVATE/SHELL_EVENT` 等动作或非焦点 `BACK`）。

## 结论

1. **稳定性**：两组均 `fail=0`、`rewakes=0`、无 ControlMonkey 崩溃/残留进程；副屏最终 `state ON`、`sleep=0`，
   `/data/tombstones` 无新增（仅 12-17 / 12-21 旧文件），副屏应用无 crash/ANR。
   （crash 缓冲里 2 条 ControlMonkey 记录为 12:01 调试期旧记录，不属于本次 A/B。）
2. **元素覆盖**：启发式更高（并集 18 vs 15；均值 15.0 vs 10.75），且饱和度快（多数种子 100 步内达到最终值，之后基本不再增长）。
3. **页面形态覆盖**：Fastbot 更高（并集 11 vs 9；均值 9.0 vs 6.75），并首次覆盖宠物壁纸页（`Corgi pet live wallpaper`），
   且增长持续到约 300 步——模型在逐步探索新页面/滚动（大量 `FB_SCROLL_*`），但点击仍集中在少数控件（`FB_CLICK` 重复）。
4. **空窗口步**（副屏 Activity 切换瞬间）：fastbot 组明显偏高（6.55% vs 1.55%），原因是更多滚动/手势触发副屏界面切换。
5. **建议**：
   - 若目标是“多控件/元素覆盖”→ 启发式更优（或启发式为主）；
   - 若目标是“多页面/状态探索”→ Fastbot 有价值，可考虑“启发式 + Fastbot 混合”（例如按页面覆盖率动态切换、
     限制对同一控件/动作的重复、保留启发式的元素遍历能力），并对模型做跨轮次 `.fbm` 复用训练后再评估；
   - 后续可增加 Fastbot `allowFuzzing` 利用、动作去重/冷却与按页面调度，以缩小与启发式在元素覆盖上的差距。
