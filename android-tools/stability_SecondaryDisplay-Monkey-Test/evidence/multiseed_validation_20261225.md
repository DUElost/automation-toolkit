# ControlMonkey v2 多种子长跑验证（2026-12-25）

- 设备：`MLY-LX2`（Android 16 / API 36，root），副屏 logical display id = 2（296x240）
- 引擎：`bin/ControlMonkey.dex`（v2）
- 参数：4 个种子 × 500 步，`throttle=200ms`、`gesturePct=15`、`depth=12`、`runtime=0`
- 每次种子开始前复位到封面屏：`am force-stop com.myos.camera`；若在壁纸选择器则 `input -d 2 keyevent KEYCODE_BACK`；`RearWake` 唤醒
- 时间：2026-12-25 10:53:20 – 11:14:26（约 21 分钟）
- 原始日志（本地生成、`logs/` 被 `.gitignore` 忽略）：
  `logs/control_v2_500_seed<seed>_<ts>.log`、`logs/multiseed_summary_20261225_105320.txt`

## 每个种子结果

| seed | steps(ok) | fail | empty | uniqueNodes | pages | rewakes | 主要动作分布 |
|---|---|---|---|---|---|---|---|
| 20261225 | 490 | 0 | 10 | 18 | 7 | 0 | TAP_NODE 263, GESTURE 133, LONG_NODE 63, ESCAPE_LONG 31, SKIP 10 |
| 20261226 | 485 | 0 | 15 | 18 | 8 | 0 | TAP_NODE 251, GESTURE 120, LONG_NODE 65, ESCAPE_LONG 38, SWIPE_NODE 6, TAP_RANDOM 5, SKIP 15 |
| 31415926 | 488 | 0 | 12 | 18 | 7 | 0 | TAP_NODE 313, GESTURE 84, LONG_NODE 71, ESCAPE_LONG 17, SWIPE_NODE 1, BACK 1, TAP_RANDOM 1, SKIP 12 |
| 27182818 | 488 | 0 | 12 | 19 | 8 | 0 | TAP_NODE 260, GESTURE 115, LONG_NODE 59, ESCAPE_LONG 38, SWIPE_NODE 13, TAP_RANDOM 3, SKIP 12 |

合计：2000 次循环 = 1951 次成功注入 + 49 次 `SKIP_NO_WINDOW`（2.45%，均为副屏 Activity 切换瞬间的窗口枚举空档）；
`fail=0`、`ok=0` 行 0、`rewakes=0`（无副屏 OFF、无双击灭屏）。

## 覆盖率（4 种子并集）

- 每种子唯一元素数：18 / 18 / 18 / 19；**并集 19 个元素**
- 页面形态并集 9 种（含 1 个过渡空页）：
  - 封面屏：`Dark beach bioluminescent blue tears static wallpaper`（nodes=13/14 两种形态）、
    `Corgi pet live wallpaper`（nodes=9，宠物壁纸）
  - 壁纸选择器：`ViewPager|||nodes=20`
  - 副屏相机：`Flash is on|nodes=12`、`Flash is on|nodes=13`
  - 删除确认/相册等：`FrameLayout|||nodes=7`、`FrameLayout|||nodes=12`
  - 过渡空页：`""`
- 新增覆盖（仅 seed 27182818 命中）：壁纸选择器轮播选中宠物壁纸卡片 → 封面屏出现
  `ImageView "Corgi pet live wallpaper" (id=pet_wallpaper)` 新页面与新元素。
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
  13. `android.widget.TextView##num##com.android.externaldisplay:id/home_date`
  14. `android.widget.TextView##num##com.android.externaldisplay:id/home_time_image`
  15. `android.widget.TextView##num##com.myos.camera:id/sub_screen_delete_confirm`
  16. `android.widget.TextView##num##com.myos.camera:id/sub_screen_delete_title`
  17. `android.widget.TextView##num##com.myos.camera:id/sub_screen_delete_cancel`
  18. `androidx.recyclerview.widget.RecyclerView###`
  19. `androidx.viewpager.widget.ViewPager###com.android.externaldisplay:id/wallpaper_carousel`

## 跑后设备检查

- 副屏 `state ON`、`rear_display_sleep_timeout_sec=0`
- ControlMonkey 崩溃 0、残留进程 0
- `/data/tombstones` 无新增（仍只有 12-17 / 12-21 旧文件）
- events 缓冲内 `com.android.externaldisplay` / `com.myos.camera` 无 crash/ANR
