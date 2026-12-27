# ControlMonkey P1-M2 验证：按页调度 + 阈值自适应（2026-12-26，PR #59 复核修复后最终版）

- 设备：`MLY-LX2`（Android 16 / API 36，root），副屏 logical display id = 2（296x240）
- 引擎：`bin/ControlMonkey.dex`（v3 + P0 + 复核修复 + P1-M1 + P1-M2 + PR #59 复核修复；
  27,564 B，md5 `c0f8bc0a82f203915f76529f4452a3e0`）
- 分支：`feat/stability-secondary-display-monkey-v3-p1-m2`（P1 三分拆第 2 个 PR：阶段 2 + 阶段 3）
- 对比基线：
  - **M1 基线（12-25 A/B，见 `p0_hybrid_ab_20261225.md`）**：heuristic `1946 ok + 54 empty`、unique 均值 17.75 / 并集 19、pages 均值 8.0 / 并集 10；
    fastbot `1949 ok + 49 empty + 2 fail`、unique 均值 17.75 / 并集 19、pages 均值 9.0 / 并集 8。
  - **M2 关闭对照（同引擎传 `satSteps=0 pageBudget=0`，2 seed × 500 fastbot）**：
    seed 20261225 `488 ok / 0 fail / empty 12 / unique 19 / pages 9`；seed 20261226 `470 ok / 0 fail / empty 30 / unique 19 / pages 8`。

## 实现内容

### 阶段 2：按页调度（per-page scheduling）

- 每页（按 pageId 索引，数组上限 256）维护：本次访问步数 `sPgSteps`、进页步号 `sPgEnter`（存 `sCurStep+1`）、
  最近发现新元素步号 `sPgLastNew`（仅当本次访问确有新元素被访问时非零）、饱和标记 `sPgDone`、未尝试候选数 `sPgUntried`。
- **按次访问（visit）统计**：页面切换（`sSamePageStreak==0`）时重置当前页 `sPgSteps=0`、`sPgEnter=curStep+1`、`sPgLastNew=0`；
  同一页内若全局 `sVisited` 增长（新元素被访问），更新该页 `sPgLastNew=curStep+1` 并清除 `sPgDone`；
  `stale = curStep+1 - (sPgLastNew != 0 ? sPgLastNew : sPgEnter)`（距最近新元素或进页的步数）。
- **模式判定**（每步 `updatePageStats`，仅非弹窗步骤；弹窗步骤 `sPageMode=0`）：
  1. 预算：`budget = sPageBudget`（默认 40），`sPgDone[page]!=0` 时为 `max(budget/4, 4)`；若 `sPageBudget>0 && steps>=budget` → **ESCAPE(2)**；
  2. 否则 `untried>0` → **CLICK(0)**；
  3. 否则 `hasScrollable(nodes)` → **SCROLL(1)**（当前为观测标记：不改变执行路径/权重，仅避免可滚动页因 stale 提前 ESCAPE）；
  4. 否则若 `sSatSteps>0 && stale>=sSatSteps`（默认 20）→ **ESCAPE(2)**；否则 CLICK(0)。
  - `sSatSteps<=0 && sPageBudget<=0` 时完全关闭按页调度与自适应。
  - ESCAPE：置 `sPgDone[page]=1`、`sSatEscapes++`；main 中令 `sSamePageStreak=6` 后调用既有 `chooseAndAct` 逃逸分支，跳过 fastbot/heuristic 常规决策。
- **日志/统计**：页面/模式变化时打印 `[ControlMonkey] PAGE page=<id> mode=<0|1|2> steps=<本次访问步数> untried=<n> stale=<n>`；
  每步日志末尾追加 `mode=<0|1|2>`；`sEscapes` 统计实际执行的 `ESCAPE_BACK`/`ESCAPE_LONG` 动作数（`:do_long_esc` 仅在候选存在时计入，
  无候选回退 GESTURE 不计）；`summary.json` 新增 `satEscapes`（调度 ESCAPE 步数，含该步走 GESTURE 的逃逸）、`escapes`、`adapts`。
- 弹窗步骤（`popupAct` 内部 `markVisited`）结束后同步 `sPrevVisitedSize = sVisited.size()`，避免弹窗按钮的新元素访问被归因到弹窗前的旧页。

### 阶段 3：阈值自适应（adaptive thresholds）

- **仅 fastbot 模式执行**：`adaptThresholds()` 入口检查 `sUseFastbot`，heuristic 模式直接返回（不打印 ADAPT、不修改阈值/`sAdapts`）。
- 以启动参数（clickVisit/clickTried/scrollGatePct）为基线 `sBase*`；仅影响 fastbot 门控。
- 触发时机：页面切换（`sSamePageStreak==0`）或每 10 步（`sCurStep % 10 == 0`），且未双 0 关闭：
  令 `half = (sSatSteps>0 ? sSatSteps/2 : 10)`：
  - **高产页**（本次访问确有新元素 `sPgLastNew!=0`、steps>=5 且 `stale < half`）→ `visit=base+1`（夹 2..8）、`tried` 不变、
    `scrollPct=base-10`（夹 0..70）；
  - **停滞页**（`sSatSteps>0` 且 `stale >= half` 且 `untried>0`，与高产条件互斥）→ `visit=base-1`（夹 1..8）、`tried=base-1`（夹 1..4）、
    `scrollPct=base+20`（夹 0..70）；
  - 其余为基线值；`base<=0` 的项保持禁用。
- 阈值变化时 `sAdapts++` 并打印 `[ControlMonkey] ADAPT page=<id> visit=<v> tried=<t> scroll=<s>`；`summary.json` 的 `thresholds` 为当前生效值。

### PR #59 复核修复（3 项 P1 中 2 项 + 4 项 P2，全部核实成立）

1. **P1-1 零产出误判高产 / stale==10 边界重叠**：引入 `sPgEnter`（进页步号）与“本次访问确有新元素才置 `sPgLastNew`”；
   高产条件收紧为 `sPgLastNew!=0 && steps>=5 && stale < half`；停滞条件 `stale >= half`（互斥）；`half = satSteps>0 ? satSteps/2 : 10`。
2. **P1-2 heuristic 也跑自适应**：`adaptThresholds` 入口增加 `sUseFastbot` 判断；heuristic 组 `ADAPT` 日志与 `adapts` 归零。
3. **P2-1 `sEscapes` 口径**：`:do_long_esc` 计数移至 `:esc_long_ok`（候选存在后），`escapes` 严格为执行的 ESCAPE_BACK/ESCAPE_LONG 数。
4. **P2-2 弹窗元素归因**：`:dlg_popup` 后同步 `sPrevVisitedSize`。
5. **P2-3 收紧夹紧下限**：tighten 的 `visit-1` 下限由 2 改为 1（`clickVisit=1` 不再被放大）。
6. **P2-4 文档**：README/工作流程注明 `SCROLL(1)` 当前仅作为观测标记；`escapes`/`satEscapes` 口径说明。

## 单元测试与冒烟（最终 dex）

- 反射单测（`TestM2`，设备端 `rc=0`）：
  - `countUntried` 2→1；`hasScrollable` 0→1；
  - 调度：新页 mode=0（steps=1, untried=2, stale=0）；同页 untried=0 可滚动 → mode=1（stale=15）；
    不可滚动 stale=25≥20 → mode=2（`satEscapes=1`、`done=1`）；DONE 页预算 40/4=10 达到 → mode=2；
  - 按次访问重置：DONE 页回访（streak=0）→ `mode=0, steps=1, sPgEnter=61`（不再一进入就 ESCAPE）；
  - 自适应（`sUseFastbot=1`）：DONE/停滞页 → `ADAPT 3/1/60`（`adapts` 1→3）；高产页（本次确有新元素、steps=6、stale=9<10）→
    `ADAPT 5/2/30`（`adapts=2`）；回访页恢复基线 `4/2/40`；
  - heuristic 模式（`sUseFastbot=0`）：`H_adapts=0`、阈值保持基线（P1-2 验证）；
  - P1-1 验证：高产分支要求 `sPgLastNew!=0` 且 `stale < half`（测试 E 用 lastNew=curStep+1-9 才触发；无新元素不触发）。
- 冒烟：5 步启发式 `ok=5 fail=0`（`adapts=0`）；此前 30/60/120 步 fastbot/启发式冒烟与 TestM2 均 `fail=0`。

## 最终 A/B 复测（PR #59 复核修复后，4 seed × 500 步 × 2 组）

- 时间：18:38:29–19:20:32（启发式 18:38:29–18:59:45；Fastbot 18:59:47–19:20:32）
- 原始日志（本地 `logs/`，gitignored）：
  - 启发式：`logs/ab_heur_500_seed*_20261226_18*.log`、`logs/ab_summary_heur_20261226_183829.txt`
  - Fastbot：`logs/ab_fb_500_seed*_20261226_18*/19*.log`、`logs/ab_summary_fb_20261226_185945.txt`

### 每种子结果

| 组 | seed | steps(ok) | fail | empty | uniqueNodes | pages | rewakes | hardResets |
|---|---|---|---|---|---|---|---|---|
| heuristic | 20261225 | 488 | 0 | 12 | 18 | 7 | 0 | 0 |
| heuristic | 20261226 | 488 | 0 | 12 | 18 | 7 | 0 | 0 |
| heuristic | 31415926 | 473 | 0 | 27 | 18 | 7 | 0 | 0 |
| heuristic | 27182818 | 491 | 0 | 9 | 18 | 7 | 0 | 0 |
| fastbot(P0+M2) | 20261225 | 461 | 0 | 39 | 18 | 9 | 0 | 0 |
| fastbot(P0+M2) | 20261226 | 476 | 0 | 24 | 18 | 11 | 0 | 0 |
| fastbot(P0+M2) | 31415926 | 477 | 2 | 21 | 17 | 10 | 0 | 0 |
| fastbot(P0+M2) | 27182818 | 485 | 0 | 15 | 18 | 10 | 0 | 0 |

合计：
- heuristic：2000 次循环 = 1940 ok（97.0%）+ 60 `SKIP_NO_WINDOW`（3.0%），`fail=0`，`rewakes=0`，`hardResets=0`，`adapts=0`
- fastbot：2000 次循环 = 1899 ok（94.95%）+ 99 `SKIP_NO_WINDOW`（4.95%）+ 2 `ok=0`（0.1%），`rewakes=0`，`hardResets=0`，
  native 失败 0 次
  - 2 次失败：seed 31415926 的 step 350 `FB_SCROLL_LR`、step 351 `FB_CLICK`（连续两步 nodes=5 过渡窗口，step 352 恢复），
    与 M1 基线的 2 次瞬态失败模式相同。

### 覆盖对比

| 指标 | heuristic（最终 M2） | fastbot（最终 M2） | M1 基线 heuristic | M1 基线 fastbot | M2 关闭对照 fastbot（2 seed） |
|---|---|---|---|---|---|
| 每种子 uniqueNodes | 18 / 18 / 18 / 18（均值 **18.0**） | 18 / 18 / 17 / 18（均值 **17.75**） | 16 / 19 / 18 / 18（17.75） | 19 / 16 / 17 / 19（17.75） | 19 / 19 |
| 并集 uniqueNodes | 18 | **19** | 19 | 19 | — |
| 每种子 pages（summary 计数） | 7 / 7 / 7 / 7（7.0） | 9 / 11 / 10 / 10（均值 **10.0**） | 7 / 9 / 9 / 7（8.0） | 8 / 10 / 9 / 9（9.0） | 9 / 8 |
| 页面形态并集（page# 标签去重） | 8 | 8 | 10 | 8 | — |
| 空窗口占比 | 3.0% | 4.95% | 2.7% | 2.45% | 12/488、30/470 |
| fail | 0 | 2（瞬态） | 0 | 2（瞬态） | 0 |

- fastbot(M2) 并集 19 元素，独有 `Corgi pet live wallpaper`（`pet_wallpaper`）与页面 `Corgi pet live wallpaper nodes=9`；
  heuristic 独有页面 `Dark beach ... nodes=14`；两组元素并集关系为 heuristic ⊂ fastbot（heuristic 18 个元素全部被 fastbot 覆盖）。
- fastbot 每种子 `summary pages` 均值 10.0（最高，M1 基线 9.0；对照 9/8），但去重后的 page# 标签并集仍为 8（与 M1 基线 fastbot 相同，
  每 seed 的 9~11 个 page 中包含近似形态的独立 page key）；页面形态覆盖属持平~略优，未出现新的页面类型。
- 覆盖增长（unique 元素数，按步数抽样）：

| 组 | seed | 50 | 100 | 200 | 300 | 400 | end |
|---|---|---|---|---|---|---|---|
| heuristic | 20261225 | 17 | 17 | 18 | 18 | 18 | 18 |
| heuristic | 20261226 | 10 | 13 | 16 | 16 | 16 | 18 |
| heuristic | 31415926 | 12 | 16 | 16 | 16 | 18 | 18 |
| heuristic | 27182818 | 14 | 16 | 18 | 18 | 18 | 18 |
| fastbot | 20261225 | 12 | 15 | 17 | 18 | 18 | 18 |
| fastbot | 20261226 | 7 | 9 | 9 | 15 | 18 | 18 |
| fastbot | 31415926 | 11 | 13 | 17 | 17 | 17 | 17 |
| fastbot | 27182818 | 10 | 11 | 17 | 17 | 18 | 18 |

## 动作 / 模式 / 自适应统计

- 动作（4 种子合计）：
  - heuristic：`TAP_NODE 1014, GESTURE 481, LONG_NODE 255, ESCAPE_LONG 139, DLG_FORCE_DISMISS 36, SWIPE_NODE 9, BACK 4, TAP_RANDOM 2`
  - fastbot：`TAP_NODE 456, FB_SCROLL_* 817（RL 308 / TD 196 / BU 173 / LR 140）, GESTURE 250, FB_CLICK 155, LONG_NODE 121, ESCAPE_LONG 69, DLG_FORCE_DISMISS 11, SWIPE_NODE 10, FB_BACK 7, TAP_RANDOM 4, BACK 1`
- 模式步数（每步日志 `mode=`）：heuristic `0/1/2 = 1807 / 28 / 105`；fastbot `0/1/2 = 1633 / 253 / 15`；
  mode=2 步数即 `satEscapes`（heuristic 105，fastbot 15）。
- 自适应（修复后）：heuristic `ADAPT` 0 次（`adapts=0`，P1-2 修复生效）；fastbot 仅 `(5,2,30)` 6 次 / `(4,2,40)` 6 次
  （P1-1 修复后仅在本次访问确有新元素且 `stale<half` 时放宽；收紧 `(3,1,60)` 在 A/B 中仍为 0 次，条件已互斥并由单测覆盖）。

## 调优与评审过程（诚实记录）

1. **初版（累计页统计）**：页面回访导致累积步数/预算耗尽，持续 mode=2；首次运行 heuristic seed1 `empty=88`、mode=2 占 296/412 步 →
   改为按次访问统计。
2. **初版调度/自适应（第一轮完整 A/B）**：heuristic `1949 ok + 51 empty`（unique 18.0、pages 7.5）；fastbot `1886 ok + 2 fail + 112 empty`
   （unique 17.0、pages 8.75）。M2 关闭对照（`4 2 40 0 0`，2 seed）unique 19/19、pages 9/8、empty 12/30 → 回归来自过激 SCROLL 偏置与 relax 6/3/20。
3. **保守调优（第二轮 A/B，m2c）**：移除 SCROLL 启发式偏置与 scrollGate 旁路；relax 收敛为 5/2/30；
   heuristic `1943 ok + 57 empty`（18.0 / 7.25），fastbot `1893 ok + 107 empty`（unique 18.75 / pages 9.25，union 19 elems / 10 labels）。
4. **PR #59 复核修复（本轮 m2d，最终）**：修复 P1-1/P1-2 及 P2 后重跑 A/B（本文件上方数据）：
   heuristic `1940 ok + 60 empty`（18.0 / 7.0，adapts=0），fastbot `1899 ok + 2 fail + 99 empty`（unique 17.75 / pages 10.0，union 19 elems，标签并集 8）；
   `ADAPT` 从 64/64 对降至 6/6 对（仅真实新元素触发）。

## 稳定性与产物校验

- `fail=0`（heuristic）与 2 次瞬态 `ok=0`（fastbot seed31415926 step350-351，nodes=5 过渡窗口）；`rewakes=0`、`hardResets=0`、native 失败 0；
  A/B 窗口（18:38:29–19:20:32）无新增 `FATAL EXCEPTION`、`/data/tombstones` 无新增（仍只有 12-17 / 12-21 旧文件）；
  结束后副屏 `state ON`、`rear_display_sleep_timeout_sec=0`、无残留 ControlMonkey 进程。
- 末轮（fastbot seed 27182818）`summary.json`：
  `{"decider":"fastbot","seed":27182818,"steps":485,"ok":485,"fail":0,"empty":15,"uniqueNodes":18,"pages":10,"rewakes":0,"hardResets":0,"dialogs":6,"dialogPages":1,"satEscapes":8,"escapes":15,"adapts":2,"thresholds":{"visit":4,"tried":2,"scrollPct":40,"satSteps":20,"pageBudget":40}}`，
  与 `SUMMARY` 一致；`pages=10` 对应 10 个 `page-*.xml`。

## 结论

1. PR #59 复核的 2 项 P1 与 4 项 P2 均已修复并复测；M2 功能正确性由 `TestM2` 与端到端 A/B 确认。
2. 最终保守版 M2 的 A/B：
   - fastbot：unique 均值 17.75（与 M1 基线持平）、并集 19；`summary pages` 均值 10.0（M1 基线 9.0），page# 标签并集 8（持平）；
     空窗口 4.95%（基线 2.45%），2 次瞬态注入失败（与基线相同模式）；
   - heuristic：unique 全部 18（均值 18.0），pages 7.0（基线 8.0），空窗口 3.0% 持平；`adapts=0`（自适应仅 fastbot）。
3. M2 的主要收益有限：fastbot 的页面实例计数提升与自适应日志噪声下降，但去重页面形态、元素覆盖与基线相当；空窗口略增。
   按页调度与自适应为后续 M3（转移图/回放）与参数调优提供了可观测指标与开关（`satSteps=0 pageBudget=0` 可完整关闭）。
