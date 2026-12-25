# ControlMonkey 多种子长跑验证（2026-12-25，统一复核修复后刷新）

- 设备：`MLY-LX2`（Android 16 / API 36，root），副屏 logical display id = 2（296x240）
- 引擎：`bin/ControlMonkey.dex`（v3 + PR #57 P0 + PR #54/#55/#56 统一复核修复；
  20,212 B，md5 `bcff29e3a152731c721283a6f83f388d`）
- 参数：4 个种子（`20261225 / 20261226 / 31415926 / 27182818`）× 500 步，`throttle=200ms`、`gesturePct=15`、
  `depth=12`、`runtime=0`（启发式默认 decider）
- 每次种子开始前复位到封面屏：`am force-stop com.myos.camera`；若在壁纸选择器则 `input -d 2 keyevent KEYCODE_BACK`；`RearWake` 唤醒
- 时间：2026-12-25 16:58:56 – 17:19:29（约 20.5 分钟）
- 原始日志（本地生成、`logs/` 被 `.gitignore` 忽略）：
  - `logs/ab_heur_500_seed20261225_20261225_165858.log`
  - `logs/ab_heur_500_seed20261226_20261225_170356.log`
  - `logs/ab_heur_500_seed31415926_20261225_170911.log`
  - `logs/ab_heur_500_seed27182818_20261225_171420.log`
  - `logs/ab_summary_heur_20261225_165856.txt`
- 协议说明：本次启发式组与 A/B 复测的 heuristic 组为同一批运行（4 seed × 500 步，协议与旧多种子验证完全一致），
  同时用于刷新 `evidence/ab_heuristic_vs_fastbot_20261225.md` 与 `evidence/p0_hybrid_ab_20261225.md`。

> 说明：旧版验证（1951 ok + 49 empty、并集 19 元素 / 9 页面形态）采集于含 PR #54/#56 复核缺陷的 v2 引擎
> （`norm` 缺陷使所有非空文本均变成 `#num`）。修复后本文件数据为准。

## 每个种子结果

| seed | steps(ok) | fail | empty | uniqueNodes | pages | rewakes | hardResets | 主要动作分布 |
|---|---|---|---|---|---|---|---|---|
| 20261225 | 485 | 0 | 15 | 16 | 7 | 0 | 0 | TAP_NODE 299, GESTURE 100, LONG_NODE 64, ESCAPE_LONG 13, SWIPE_NODE 5, TAP_RANDOM 2, BACK 2, SKIP 15 |
| 20261226 | 488 | 0 | 12 | 19 | 9 | 0 | 0 | TAP_NODE 276, GESTURE 111, LONG_NODE 65, ESCAPE_LONG 33, SWIPE_NODE 3, SKIP 12 |
| 31415926 | 494 | 0 | 6 | 18 | 9 | 0 | 0 | TAP_NODE 290, GESTURE 103, LONG_NODE 75, ESCAPE_LONG 19, SWIPE_NODE 4, TAP_RANDOM 2, BACK 1, SKIP 6 |
| 27182818 | 479 | 0 | 21 | 18 | 7 | 0 | 0 | TAP_NODE 276, GESTURE 102, LONG_NODE 69, ESCAPE_LONG 25, SWIPE_NODE 5, TAP_RANDOM 2, SKIP 21 |

合计：2000 次循环 = **1946 次成功注入 + 54 次 `SKIP_NO_WINDOW`**（2.7%，均为副屏 Activity 切换瞬间的窗口枚举空档）；
`fail=0`、`ok=0` 行 0、`rewakes=0`、`hardResets=0`。

## 覆盖率（4 种子并集）

- 每种子唯一元素数：16 / 19 / 18 / 18（均值 17.75）；**并集 19 个元素**
- 页面形态并集 10 种（每种子 7 / 9 / 9 / 7，均值 8.0）：
  - 封面屏：`Dark beach bioluminescent blue tears static wallpaper`（nodes=13）、
    `Corgi pet live wallpaper`（nodes=9，宠物壁纸）
  - 壁纸选择器：`ViewPager|||nodes=20`
  - 副屏相机：`Flash is on|nodes=12`、`Flash is on|nodes=13`
  - 删除确认/相册等：`FrameLayout|||nodes=7`、`nodes=8`、`nodes=11`、`nodes=12`
  - 过渡空页：`""`
- 并集元素清单（19）：

  1. `android.view.View##Battery 100 percent#`
  2. `android.widget.FrameLayout###com.android.externaldisplay:id/wallpaper_carousel_page_root`
  3. `android.widget.FrameLayout###com.myos.camera:id/sub_screen_delete_layer`
  4. `android.widget.FrameLayout###com.myos.camera:id/sub_screen_review_layer`
  5. `android.widget.ImageButton##Beauty mode#com.myos.camera:id/sub_screen_beauty_frosted`
  6. `android.widget.ImageButton##Delete photo#com.myos.camera:id/sub_screen_delete`
  7. `android.widget.ImageButton##Session photos#com.myos.camera:id/sub_screen_thumbnail`
  8. `android.widget.ImageButton##Take photo#com.myos.camera:id/sub_screen_shutter`
  9. `android.widget.ImageView##Corgi pet live wallpaper#com.android.externaldisplay:id/pet_wallpaper`
  10. `android.widget.ImageView##Dark beach bioluminescent blue tears static wallpaper#com.android.externaldisplay:id/home_static_wallpaper`
  11. `android.widget.ImageView##Flash is on#com.myos.camera:id/sub_screen_flash_tip`
  12. `android.widget.ImageView##Session photo preview#com.myos.camera:id/sub_screen_review_image`
  13. `android.widget.TextView##num##com.android.externaldisplay:id/home_time_image`
  14. `android.widget.TextView#Cancel##com.myos.camera:id/sub_screen_delete_cancel`
  15. `android.widget.TextView#Delete this photo?##com.myos.camera:id/sub_screen_delete_title`
  16. `android.widget.TextView#Delete##com.myos.camera:id/sub_screen_delete_confirm`
  17. `android.widget.TextView#Fri, Dec 25##com.android.externaldisplay:id/home_date`
  18. `androidx.recyclerview.widget.RecyclerView###`
  19. `androidx.viewpager.widget.ViewPager###com.android.externaldisplay:id/wallpaper_carousel`

- `norm` 修复生效：`home_date`（`"Fri, Dec 25"`）、`delete_title`（`"Delete this photo?"`）、`delete_confirm`（`"Delete"`）、
  `delete_cancel`（`"Cancel"`）保留原文；`home_time_image`（时间，纯数字/冒号组成）仍归一化为 `#num`。

## 跑后设备检查

- 副屏 `state ON`、`rear_display_sleep_timeout_sec=0`
- ControlMonkey 崩溃 0、残留进程 0、A/B 窗口内无新增 `FATAL EXCEPTION`
- `/data/tombstones` 无新增（仍只有 12-17 / 12-21 旧文件）
