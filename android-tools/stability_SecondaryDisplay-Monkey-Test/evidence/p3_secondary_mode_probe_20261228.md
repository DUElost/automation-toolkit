# ControlMonkey P3 阶段 0：副屏外部事件能力只读/单次探测（2026-12-28）

- 设备：`MLY-LX2`（Android 16 / API 36，adb shell root），副屏 logical display id = 2
- 依据：Issue #65 评审意见 Step 0（先探测再写代码）；探测期间不修改引擎/脚本，仅使用临时宿主/设备探针并在结束后清理恢复
- 结论摘要：高可行入口为 `com.android.externaldisplay/.MainActivity` 的调试模拟按钮（通知/SMS/来电/音乐，需无障碍 `ACTION_CLICK`）、
  `CAMERA_PREVIEW_OPEN/CLOSE` 与 `WALLPAPER_PICKER_OPEN/CLOSE` 广播、`cmd battery set level`、`RearWake`/`REAR_GESTURE_KEY`；
  真实第三方通知需白名单 App 推送（当前 Facebook/Instagram/YouTube 通知权限均为 ignore，`cmd notification post` 以 shell 包发布会被
  `RearNotificationListener` 过滤）；真实来电/SMS 受无 SIM 限制；闹钟无独立 `SecondaryMode`/过滤规则，低可行。详见下文。

## 1. 显示与窗口事实（只读）

- `cmd display get-displays`：
  - Display 2：`real 296 x 240`，`DisplayMetrics width=296 height=240`，`rotation 3`；
    `supportedModes`/`appsSupportedModes` 物理模式为 `240 x 296 @30fps`；`FLAG_PRESENTATION`、`canHostTasks=false`。
  - 因此 DeviceProfile 读取尺寸必须使用 `Display.getRealMetrics()` 或 `getMode()` + `getRotation()`（rotation 1/3 交换宽高），
    不能直接用物理 mode 宽高；副屏 UI 只能由 `RearDisplayService`（uid 1000）的 Presentation 呈现，不能用 `am start --display 2` 启动普通 Activity。
- `A11yProbe2`（`getWindowsOnAllDisplays`）：Display 2 仅 1 个窗口，包名 `com.android.externaldisplay`，
  根树包含壁纸 `ImageView`（初始 `Corgi pet live wallpaper`）、状态栏 `Battery 100 percent` 等；无其他应用窗口。
- 副屏/休眠设置：`rear_connected_display_enabled=1`、`rear_connected_display_id=2`、`rear_display_sleep_timeout_sec=0`。

## 2. 探测方法与工具

- 窗口/树观测：`bin/A11yProbe2.dex`（`CLASSPATH=/data/local/tmp/A11yProbe2.dex app_process /system/bin A11yProbe2`），截取 `displayKey=2` 段；
  临时设备端输出/辅助 dex 仅用于单次探测，探测后已从 `/data/local/tmp` 删除。
- 调试按钮触发：`com.android.externaldisplay/.MainActivity`（`am start -n com.android.externaldisplay/.MainActivity`）在 debug/工厂布局中提供
  `SIMULATE NOTIFICATION (DEBUG)`、`SIMULATE SMS`、`SIMULATE INCOMING CALL`、`HANG UP`、`MUSIC MODE`、`CAMERA MODE`、
  `TP TOUCH TEST`、`EXIT FACTORY TEST` 等按钮。布局在 1600×720 横向时部分按钮 `bounds` 高度为 0，坐标点击不可靠，本次使用临时
  app_process 无障碍 `ACTION_CLICK(0x10)` 按精确文本点击（后续 P3-M1 需提供等效的无障碍点击辅助）。
- 日志核对：`logcat` 过滤 `SecondaryDisplayCtrl`/`MyPresentation`/`GestureRouter`/`RearNotificationListener`/`CameraPreviewReceiver`/
  `RearGestureKeyReceiver`/`ExtDisplayStatusBarDbg` 等；同时本地临时对 `HonorExternalDisplay.apk` 做静态核对（仅用于确认过滤/设置逻辑，APK 与反编译产物不入库）。

## 3. 探测结果

| 场景 | 注入方式 | 副屏表现/观测 | 清理/恢复 | 可行性/限制 |
|---|---|---|---|---|
| 调试通知 | MainActivity `SIMULATE NOTIFICATION (DEBUG)` | 进入 NOTIFY 模式；树出现 `ImageView desc=App icon`、`TextView text=调试通知`、`TextView text=这是一条模拟通知（真实通知需第三方 App 推送）`、时钟/电量栏；日志 `MyPresentation applyMode=NORMAL previous=NOTIFY` | 约 5s 无交互自动回 NORMAL；`RearWake` 唤醒后回壁纸 | 高（调试/工厂入口；非真实第三方推送） |
| 真实通知 | `cmd notification post [-S bigtext/inbox/messaging/media]` | root(uid 0) 执行报 `NameNotFoundException: root`（NotificationService 日志）；以 uid 2000（`com.android.shell`）执行可生成通知记录，但 `RearNotificationListener` 因包不在 SMS/社交白名单（含 `com.android.shell` 排除）不转发；安卓 16 的 `cmd notification` 无 `cancel` 子命令 | 通知清理已验证：app_process 以 uid 2000 调 `INotificationManager.cancelNotificationWithTag(pkg,pkg,tag,id,0)` 移除测试通知 | 高可行前提：由白名单 App（`SocialNotifyWhitelist` 中的 Facebook/Instagram/YouTube 等，当前三者在设备上 `POST_NOTIFICATIONS: ignore`）真实推送或临时开启对应权限；`RearNotificationListener` 已处于 Live 绑定 |
| SMS/消息样式 | `cmd notification post -S messaging/ inbox`；MainActivity `SIMULATE SMS` | 语法支持 `-S messaging --conversation .. --message ..`；shell 包会被上述白名单过滤；调试 `SIMULATE SMS` 进入 SMS 卡片：`TextView text=Notification title`、占位英文正文 `This is just an example text...` | 约 5s idle 软灭屏/回 NORMAL；`RearWake` 恢复 | 调试入口高；真实 SMS：`gsm.sim.state=ABSENT,ABSENT`，SMS 白名单包未安装，受限 |
| 来电 | MainActivity `SIMULATE INCOMING CALL` | 树出现 `TextView text=Incoming call`、`text=Unknown`、`ImageButton desc=Hang up call`、`desc=Answer call`；`HANG UP` 后日志 `mode=NORMAL`、树回壁纸 | MainActivity `HANG UP` 或 `SIMULATE END CALL` | 调试入口高；真实来电：无 SIM 且 Android 16 `cmd telecom` 无来电注入子命令（`RearInCallService` 依赖 Telecom），不可直接 shell 伪造 |
| 音乐 | MainActivity `MUSIC MODE` | 树出现 `ImageView desc=Album artwork`、`TextView text=Unknown Track`、`text=Unknown Artist`、`ImageButton desc=Previous/Play/Pause/Next`；日志/状态 `mode=MUSIC` | `TP TOUCH TEST` → `EXIT FACTORY TEST`（`prepareFactoryTestSession` 请求 NORMAL）后回壁纸；`RearWake` 可恢复显示 | `cmd media_session list-sessions` 为空，单纯 `media_session dispatch` 无会话；真实音乐需主屏存在活跃 MediaSession（MainActivity 提示“主屏播放音乐会自动切到副屏音乐页”），调试入口可作为 UI 代理 |
| 闹钟 | 检查 `com.google.android.deskclock` 与 `SET_ALARM` | 包已安装；`cmd package resolve-activity -a android.intent.action.SET_ALARM` 解析到 `com.android.deskclock/com.android.deskclock.HandleSetApiCalls`；但 `SecondaryMode` 枚举无 ALARM，`NotifyTextOnlyFilter` 过滤 `alarm`/`reminder` 类别，DeskClock 不在通知白名单 | 未触发实际响铃（避免打扰/副作用） | 低：不建议作为 P3-M1 首批场景；如需可后续用真实闹钟 + 主屏验证 |
| 相机预览广播 | `am broadcast -a com.android.externaldisplay.action.CAMERA_PREVIEW_OPEN/CLOSE -p com.android.externaldisplay` | Manifest `CameraPreviewReceiver` `exported=true`；open 日志 `CameraPreviewReceiver: camera preview open`、`GestureRouter mode=CAMERA`、`presentation alpha 0 for camera preview`；A11y 树仍为外屏壁纸节点（预览 Surface 不经无障碍暴露）；close 日志 `camera preview close`/`camera preview closed`/`defer camera preview close 1200ms`，随后回 NORMAL | 发送 `CAMERA_PREVIEW_CLOSE`；必要时 `RearWake`；已确认树/窗口恢复 | 高；可稳定触发/退出 CAMERA 模式 |
| 壁纸选择器广播 | `am broadcast -a ...WALLPAPER_PICKER_OPEN/CLOSE` | open 日志 `SecondaryDisplayCtrl: presentation hidden for wallpaper picker`，Display 2 窗口数变 0；close 日志 `presentation restored after wallpaper picker`，窗口/树恢复壁纸 | 发送 `WALLPAPER_PICKER_CLOSE`；已确认恢复 | 高；注意清理时务必 close，否则 Presentation 保持隐藏 |
| 手势/唤醒广播 | `RearWake.dex`（app_process 系统上下文）发 `REAR_GESTURE_KEY` + KeyEvent(KEYCODE_U=49)；`am broadcast ...REAR_GESTURE_KEY`；`...REAR_DOUBLE_TAP` | `RearWake` 可唤醒副屏；无 extra 的 shell 广播被 `RearGestureKeyReceiver` 记录 `ignore invalid rear gesture key event=null`（Receiver 受 `DEVICE_POWER` 保护）；`REAR_DOUBLE_TAP` 记录 `ignore global double tap: local gestures only`（无操作） | 无需清理；`RearWake` 已是现有唤醒路径 | `REAR_GESTURE_KEY` 需正确 KeyEvent extra/权限，建议复用 `RearWake`/引擎 `tryWake`；`REAR_DOUBLE_TAP` 无效果 |
| 宠物壁纸变更广播 | `am broadcast -a ...PET_WALLPAPER_CHANGED`（无 extra） | 广播送达，`SecondaryDisplayCtrl` keep-awake/NORMAL；无 `pet_id` extra 时仅刷新壁纸，无状态变更 | 无 | 低（需按 `pet_id` 才会切换；若测试需快照/恢复 wallpaper 设置） |
| 电池广播 | `cmd battery set level <n>`（触发系统 `BATTERY_CHANGED`） | level 15：触发 `setLowBatterySoftOff(i <= 15)`，Display 2 窗口隐藏（windows=0）、`wakeRearDisplay` 被低电量拒绝；level 16：Display 2 保持/恢复，树状态栏变为 `desc=Battery 16 percent`；`cmd battery reset` 后树恢复 `Battery 100 percent` | 必须执行 `cmd battery reset`；已验证恢复 100%、窗口恢复 | 高；适合做低电量/电量变化场景，注意 ≤15 会软灭屏需真实恢复 |
| 省电模式广播 | `PowerSaveUiGate` / `PowerSaveMode` receiver 已注册；`cmd power set-mode 1/0` 可用 | 本次未切换系统省电模式（避免全局副作用）；仅确认 Receiver/命令存在 | 若后续测试需 `set-mode 0` 恢复 | 中；待受控单次验证 |
| 时间变更广播 | `am broadcast -a android.intent.action.TIME_SET` | 广播返回 result=0，但 `MyPresentation` 注册 `TIME_SET` 仅用于界面刷新；未观察到副屏页面变化，且系统时间广播语义敏感 | 不建议注入 | 低；不推荐作为场景注入 |

## 4. 清理与设备状态恢复验证

探测结束后确认：
- 测试通知已移除（`cmd notification list` 无 `com.android.shell` 记录，使用 uid 2000 binder 取消已验证）；
- 电池 `cmd battery reset` 后 `cmd battery get level=100`；
- 壁纸设置恢复为原始值 `rear_display_wallpaper_src=2`、`rear_display_wallpaper_idx=1`、`rear_display_pet_wallpaper_id=cat`，副屏树恢复 `Corgi pet live wallpaper`；
- DND `settings get global zen_mode=2`（探测中临时 `set_dnd off` 后已 `set_dnd on` 恢复）；
- 相机未运行（`pidof com.myos.camera` 为空），Display 2 `state ON` 且窗口树为正常壁纸页，MainActivity 已退出；
- 临时辅助 dex/文件已从 `/data/local/tmp` 清理；探测窗口内 crash 缓冲无新增 FATAL、`/data/tombstones` 无新增（最新 12-21）；无 ControlMonkey 残留进程。

## 5. 对 P3-M1 场景设计的结论

1. **首批高可行、可确定性串行（模式 A）场景**：
   - `debug_notify`（MainActivity 调试通知）、`debug_sms`、`debug_call`/`debug_hangup`、`debug_music`（须用无障碍 `ACTION_CLICK` 触发 MainActivity 按钮，
     可封装为 app_process 点击 helper 或 P3-M1 的场景适配器）；
   - `camera_preview_open/close`、`wallpaper_picker_open/close`（广播 + 日志/窗口观测 + 对应 close 清理）；
   - `battery_level_16`（状态栏电量变化）、`battery_low_15`（低电量软灭屏，需 `cmd battery reset` 恢复）；
   - `wake_rear`（复用 `RearWake`/`REAR_GESTURE_KEY`）。
2. **需要权限/真实数据源的场景**：
   - 真实通知需要白名单 App（Facebook/Instagram/YouTube 等）具备 `POST_NOTIFICATIONS` 并实际推送；当前为 `ignore`；
     若 P3-M1 要测真实通知路径，应在场景前置步骤检查/临时开启并按需恢复 appops，或仅用调试通知作为 UI 代理；
   - 真实音乐需要主屏活跃 MediaSession（`cmd media_session list-sessions` 空），后续可启动本机播放器/MediaSession 验证；
   - 真实来电/SMS 受无 SIM（`gsm.sim.state=ABSENT,ABSENT`）与 `cmd telecom` 无注入子命令限制，不作为首批硬依赖；
   - 闹钟无独立副屏模式且被通知过滤规则排除，低优先。
3. **场景运行器必须内置的清理/安全操作**：
   - 通知取消：无 `cmd notification cancel`，需小工具以 uid 2000 调 `INotificationManager.cancelNotificationWithTag`；
   - `cmd battery reset`（务必在 finally 执行）、`CAMERA_PREVIEW_CLOSE`、`WALLPAPER_PICKER_CLOSE`；
   - 壁纸设置快照/恢复（`rear_display_wallpaper_src/idx/pet_wallpaper_id`）；DND 状态快照/恢复；
   - 所有原始 logcat/dumpsys/通知文本不写入仓库（仅写 gitignored `logs/`，证据仅保留脱敏摘要）。
4. **下一步建议**：按 Issue #65 评审顺序，先做 P3-M2（DeviceProfile + 硬编码收口 + `--wake-only` 淘汰 `RearWake.smali`），
   再实现 P3-M1 场景配置/运行器（模式 A 为主），最后 P3-M3a 异常采集归因与 P3-M3b STP 薄封装。
