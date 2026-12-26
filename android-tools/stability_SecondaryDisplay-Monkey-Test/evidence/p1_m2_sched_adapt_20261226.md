# ControlMonkey P1-M2 验证：按页调度 + 阈值自适应（2026-12-26）

- 设备：`MLY-LX2`（Android 16 / API 36，root），副屏 logical display id = 2（296x240）
- 引擎：`bin/ControlMonkey.dex`（v3 + P0 + 复核修复 + P1-M1 + P1-M2；27,448 B，md5 `36cfc0a4cf5353f2e8f76718218feb80`）
- 分支：`feat/stability-secondary-display-monkey-v3-p1-m2`（P1 三分拆第 2 个 PR：阶段 2 + 阶段 3）
- 对比基线：
  - **M1 基线（dec 25 A/B，见 `p0_hybrid_ab_20261225.md`）**：heuristic `1946 ok + 54 empty`、unique 均值 17.75 / 并集 19、pages 均值 8.0 / 并集 10；
    fastbot `1949 ok + 49 empty + 2 fail`、unique 均值 17.75 / 并集 19、pages 均值 9.0 / 并集 8。
  - **M2 关闭对照（同引擎传 `satSteps=0 pageBudget=0`，2 seed × 500 fastbot）**：
    seed 20261225 `488 ok / 0 fail / empty 12 / unique 19 / pages 9`；seed 20261226 `470 ok / 0 fail / empty 30 / unique 19 / pages 8`。

## 实现内容

### 阶段 2：按页调度（per-page scheduling）

- 每页（按 pageId 索引，数组上限 256）维护：本次访问步数 `sPgSteps`、最近发现新元素的步号（存 `sCurStep+1`，0 表示未设）`sPgLastNew`、
  饱和标记 `sPgDone`、未尝试候选数 `sPgUntried`。
- **按次访问（visit）统计**：页面切换（`sSamePageStreak==0`）时重置当前页 `sPgSteps=0`、`sPgLastNew=curStep+1`；
  同一页内若全局 `sVisited` 增长（新元素被访问），更新该页 `sPgLastNew=curStep+1` 并清除 `sPgDone`（允许重新获得完整预算）；
  `stale = sCurStep+1 - sPgLastNew[page]`。
  （设计修正：初版按“页面生命周期累计步数/stale”，回访频繁的封面屏/相机页很快耗尽预算并永久 ESCAPE；
  已改为按次访问统计并经单测与冒烟验证。）
- **模式判定**（每步 `updatePageStats`，仅在非弹窗步骤执行；弹窗步骤 `sPageMode=0`）：
  1. 预算：`budget = sPageBudget`（默认 40），`sPgDone[page]!=0` 时为 `max(budget/4, 4)`；若 `sPageBudget>0 && steps>=budget` → **ESCAPE(2)**；
  2. 否则 `untried>0` → **CLICK(0)**（沿用现有混合门控/启发式权重）；
  3. 否则 `hasScrollable(nodes)` → **SCROLL(1)**；
  4. 否则若 `sSatSteps>0 && stale>=sSatSteps`（默认 20）→ **ESCAPE(2)**；否则 CLICK(0)。
  - `sSatSteps<=0 && sPageBudget<=0` 时完全关闭按页调度（mode 恒 0）与自适应（便于对照）。
  - ESCAPE：置 `sPgDone[page]=1`、`sSatEscapes++`；main 中令 `sSamePageStreak=6` 后调用既有 `chooseAndAct` 逃逸分支
    （有焦点 35% BACK / 45% ESCAPE_LONG / 20% GESTURE；无焦点 35% ESCAPE_LONG / 65% GESTURE），跳过 fastbot/heuristic 常规决策；
  - SCROLL 模式不再对启发式施加额外手势/滚动权重偏置（初版偏置导致空窗口与页面切换增多，已移除）；
    `scrollGate` 保持原逻辑（`untried==0` 时本来就放行滚动）。
- **日志/统计**：页面/模式变化时打印 `[ControlMonkey] PAGE page=<id> mode=<0|1|2> steps=<本次访问步数> untried=<n> stale=<n>`；
  每步日志末尾追加 ` mode=<0|1|2>`；`sEscapes` 统计 ESCAPE_BACK/ESCAPE_LONG 动作数；`summary.json` 新增
  `satEscapes`（调度触发的 ESCAPE 步数）、`escapes`、`adapts`。

### 阶段 3：阈值自适应（adaptive thresholds）

- 启动参数（clickVisit/clickTried/scrollGatePct）除写入 `sThr*` 外另存为基线 `sBase*`；自适应只影响 fastbot 门控阈值（启发式权重不受影响）。
- 触发时机：页面切换（`sSamePageStreak==0`）或每 10 步（`sCurStep % 10 == 0`），且未双 0 关闭：
  - **高产页**（本次访问 `steps>=5` 且 `stale<=10`）：放宽 `visit=base+1`（夹在 2..8）、`tried` 保持基线、`scrollPct=base-10`（夹在 0..70）；
  - **停滞页**（`sSatSteps>0` 且 `stale>=sSatSteps/2` 且 `untried>0`）：收紧 `visit=base-1`（2..8）、`tried=base-1`（1..4）、
    `scrollPct=base+20`（0..70）；
  - 其余为基线值；`base<=0` 的项保持禁用（不参与调整）。
  - 与初版（放宽为 `visit+2/tried+1/scroll-20`，即 6/3/20）相比，调优后不再放宽 `tried`（保留防重复点击门控强度），
    调整幅度更温和。
- 阈值发生变化时 `sAdapts++` 并打印 `[ControlMonkey] ADAPT page=<id> visit=<v> tried=<t> scroll=<s>`；`summary.json` 的
  `thresholds` 反映当前生效值。

## 单元测试与冒烟（最终 dex）

- 反射单测（`TestM2`，设备端 `rc=0`）：
  - `countUntried` 2→1（标记已试后）；`hasScrollable` 0→1；
  - 调度：新页面 mode=0（steps=1, untried=2, lastNew=1）；同页 untried=0 且可滚动 → mode=1（stale=15）；
    不可滚动且 stale=25≥20 → mode=2、`satEscapes=1`、`done=1`；DONE 页预算 40/4=10 达到 → mode=2；
  - 按次访问重置：DONE 页回访（`sSamePageStreak=0`）→ `mode=0, steps=1, lastNew=curStep+1`（不再一进入就 ESCAPE）；
  - 自适应：高产页 → `ADAPT visit=5 tried=2 scroll=30`（`adapts=1→2`）；停滞页 → `ADAPT visit=3 tried=1 scroll=60`（`adapts=3`）；
    阈值变化时按预期记录/计数；`sThr*` 与日志数值一致。
- 冒烟：5 步与 60/120 步启发式 `fail=0`（120 步 `ok=120 empty=0 unique 18 pages 7`，模式以 0 为主、偶发 1）；
  30 步 fastbot（冷启动）`steps=30 ok=30 fail=0 empty=0 uniqueNodes=10 pages=7`；`summary.json` 新字段/规范正常。

## 正式 A/B 复测（最终保守调优版，4 seed × 500 步 × 2 组）

- 时间：16:34:27–17:16:16（启发式 16:34:27–16:55:26；Fastbot 16:55:27–17:16:16）
- 原始日志（本地 `logs/`，gitignored）：
  - 启发式：`logs/ab_heur_500_seed*_20261226_16*.log`、`logs/ab_summary_heur_20261226_163427.txt`
  - Fastbot：`logs/ab_fb_500_seed*_20261226_16*/17*.log`、`logs/ab_summary_fb_20261226_165526.txt`

### 每种子结果

| 组 | seed | steps(ok) | fail | empty | uniqueNodes | pages | rewakes | hardResets |
|---|---|---|---|---|---|---|---|---|
| heuristic | 20261225 | 488 | 0 | 12 | 18 | 7 | 0 | 0 |
| heuristic | 20261226 | 485 | 0 | 15 | 18 | 7 | 0 | 0 |
| heuristic | 31415926 | 491 | 0 | 9 | 18 | 8 | 0 | 0 |
| heuristic | 27182818 | 479 | 0 | 21 | 18 | 7 | 0 | 0 |
| fastbot(P0+M2) | 20261225 | 457 | 0 | 43 | 19 | 9 | 0 | 0 |
| fastbot(P0+M2) | 20261226 | 472 | 0 | 28 | 18 | 10 | 0 | 0 |
| fastbot(P0+M2) | 31415926 | 479 | 0 | 21 | 19 | 8 | 0 | 0 |
| fastbot(P0+M2) | 27182818 | 485 | 0 | 15 | 19 | 10 | 0 | 0 |

合计：
- heuristic：2000 次循环 = 1943 ok（97.15%）+ 57 `SKIP_NO_WINDOW`（2.85%），`fail=0`，`rewakes=0`，`hardResets=0`
- fastbot：2000 次循环 = 1893 ok（94.65%）+ 107 `SKIP_NO_WINDOW`（5.35%），`fail=0`，`rewakes=0`，`hardResets=0`，
  native 失败 0 次

### 覆盖对比

| 指标 | heuristic（M2） | fastbot（M2） | M1 基线 heuristic | M1 基线 fastbot | M2 关闭对照 fastbot（2 seed） |
|---|---|---|---|---|---|
| 每种子 uniqueNodes | 18 / 18 / 18 / 18（均值 **18.0**） | 19 / 18 / 19 / 19（均值 **18.75**） | 16 / 19 / 18 / 18（17.75） | 19 / 16 / 17 / 19（17.75） | 19 / 19 |
| 并集 uniqueNodes | 18 | **19** | 19 | 19 | — |
| 每种子 pages | 7 / 7 / 8 / 7（7.25） | 9 / 10 / 8 / 10（均值 **9.25**） | 7 / 9 / 9 / 7（8.0） | 8 / 10 / 9 / 9（9.0） | 9 / 8 |
| 并集页面形态 | 8 | **10** | 10 | 8 | — |
| 空窗口占比 | 2.85% | 5.35% | 2.7% | 2.45% | 12/488、30/470 |
| fail | 0 | 0 | 0 | 2（瞬态） | 0 |

- fastbot(M2) 并集 19 元素 / 10 页面形态，为本次各组最高；独有元素 `Corgi pet live wallpaper`（`pet_wallpaper`）与独有页面
  `Corgi pet live wallpaper nodes=9/10`、`FrameLayout nodes=8`；heuristic 独有页面 `TextView|Sat, Dec 26||nodes=10`。
- 覆盖增长（unique 元素数，按步数抽样）：

| 组 | seed | 50 | 100 | 200 | 300 | 400 | end |
|---|---|---|---|---|---|---|---|
| heuristic | 20261225 | 17 | 18 | 18 | 18 | 18 | 18 |
| heuristic | 20261226 | 10 | 11 | 18 | 18 | 18 | 18 |
| heuristic | 31415926 | 13 | 15 | 16 | 16 | 18 | 18 |
| heuristic | 27182818 | 16 | 17 | 18 | 18 | 18 | 18 |
| fastbot | 20261225 | 13 | 14 | 15 | 16 | 17 | 19 |
| fastbot | 20261226 | 12 | 13 | 14 | 15 | 18 | 18 |
| fastbot | 31415926 | 10 | 15 | 17 | 18 | 18 | 19 |
| fastbot | 27182818 | 11 | 12 | 14 | 19 | 19 | 19 |

## 动作 / 模式 / 自适应统计

- 动作（4 种子合计）：
  - heuristic：`TAP_NODE 1086, GESTURE 407, LONG_NODE 284, ESCAPE_LONG 100, DLG_FORCE_DISMISS 46, SWIPE_NODE 13, BACK 4, TAP_RANDOM 3`
  - fastbot：`TAP_NODE 531, FB_SCROLL_* 775（RL 262 / BU 183 / LR 182 / TD 148）, GESTURE 224, LONG_NODE 139, FB_CLICK 117, ESCAPE_LONG 67, DLG_FORCE_DISMISS 23, SWIPE_NODE 7, FB_BACK 4, BACK 3, TAP_RANDOM 2, ESCAPE_BACK 1`
- 模式步数（每步日志 `mode=`）：heuristic `0/1/2 = 1832 / 34 / 77`；fastbot `0/1/2 = 1676 / 213 / 4`；
  `satEscapes` 各 seed：heuristic `8/45/0/24`（合计 77，与 mode=2 步数一致），fastbot `0/0/0/4`（合计 4）。
- 自适应（`ADAPT` 日志计数）：heuristic `(5,2,30) 40 次 / (4,2,40) 40 次`；fastbot `(5,2,30) 64 次 / (4,2,40) 64 次`；
  调优后未出现 `(3,1,60)` 收紧事件（停滞页条件在 A/B 中未同时满足 `stale>=10 && untried>0`）。

## 调优过程（诚实记录）

1. **初版实现（累计页统计）**：A/B 首次运行暴露页面回访导致累计步数/预算耗尽、持续 mode=2 →
   heuristic seed1 出现 `empty=88`、mode=2 占 296/412 步；**已废弃该次运行**并改为按次访问（visit）统计（见上）。
2. **初版调度/自适应（第一轮完整 A/B，m2b）**：heuristic `1949 ok + 51 empty`，unique 均值 18.0、pages 7.5；
   fastbot `1886 ok + 2 fail + 112 empty`，unique 均值 17.0、pages 8.75。分析：
   - fastbot 回退主要来自 SCROLL 模式对启发式回退的 gesture/滚动偏置（`GESTURE 242`、`ESCAPE_LONG 82`）以及
     DLG 强制取消步骤占用（24 步）；
   - M2 关闭对照（同 M1 引擎，`satSteps=0 pageBudget=0`，2 seed fastbot）：unique 19/19、pages 9/8、empty 12/30，说明 M1 本身无损，
     回归来自 M2 初版参数过激（relax 6/3/20 削弱了防重复点击门控）。
3. **保守调优（最终版）**：移除 SCROLL 模式启发式偏置与 `scrollGate` 旁路；模式顺序改为
   `untried>0→CLICK；untried=0&可滚动→SCROLL；否则停留够久→ESCAPE`；自适应放宽调为 `visit+1 / tried 不变 / scroll-10`。
   最终 A/B（m2c）即本文件数据。

## 稳定性与产物校验

- `fail=0`（两组共 4000 次循环）、`rewakes=0`、`hardResets=0`、`native get operate failed` 0 次；
  A/B 窗口（16:34:27–17:16:16）无新增 `FATAL EXCEPTION`、`/data/tombstones` 无新增（仍只有 12-17 / 12-21 旧文件）；
  结束后副屏 `state ON`、`rear_display_sleep_timeout_sec=0`、无残留 ControlMonkey 进程。
- 末轮（fastbot seed 27182818）`summary.json`：
  `{"decider":"fastbot","seed":27182818,"steps":485,"ok":485,"fail":0,"empty":15,"uniqueNodes":19,"pages":10,"rewakes":0,"hardResets":0,"dialogs":6,"dialogPages":1,"satEscapes":4,"escapes":21,"adapts":26,"thresholds":{"visit":4,"tried":2,"scrollPct":40,"satSteps":20,"pageBudget":40}}`，
  与日志 `SUMMARY` 一致；`pages=10` 对应 10 个 `page-*.xml`。

## 结论

1. P1-M2（按页调度 + 阈值自适应）已实现并通过单测/冒烟；最终保守版 A/B：
   - **fastbot**：uniqueNodes 均值 18.75（基线 17.75）、并集 19（持平），pages 均值 9.25（基线 9.0）、并集 10（基线 8，**最高**），
     `fail=0`；空窗口占比 5.35%（基线 2.45%；M2 关闭对照 2 seed 为 12/488、30/470，存在波动）。
   - **heuristic**：uniqueNodes 全部 18（均值 18.0，基线 17.75），pages 均值 7.25（基线 8.0）、并集 8（基线 10），空窗口 2.85% 持平。
2. 页面调度在 fastbot 组体现为页面形态覆盖提升（多覆盖宠物壁纸页 2 种节点形态 + FrameLayout nodes=8），同时空窗口略有增加，
   建议后续在 M3/后续迭代中评估 ESCAPE 手势策略对过渡窗口的影响。
3. M2 可通过 `satSteps=0 pageBudget=0` 完全关闭（调度+自适应），便于回退/对照；阈值自适应默认仅轻微调整 fastbot 门控（visit/scrollPct），
   不再放宽 tried 防重复门控。
