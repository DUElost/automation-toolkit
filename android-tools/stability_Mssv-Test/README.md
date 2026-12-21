# stability_Mssv-Test

展锐 Android 16 MSSV 执行包：Memory、Sleep Reboot、DFS。

在 P532AA（UMS9632）上验证过。DFS 主路径读取 `scene-frequency` 的 `ddrinfo_freq_table`，换展锐芯片不用改频率表。`lookat` 只访问当前 SoC 已登记的寄存器；UMS9632 等未登记平台跳过 `lookat`，避免对非法地址访问触发 SError。

## 目录

```
stability_Mssv-Test/
├── Mssv_A16V1_250520.apk    # com.unisoc.mssv，versionName=16
├── dfs-sprd.sh              # DFS 脚本
├── dfs.xml                  # DFS 12h，脚本路径
├── memory.xml               # Memory 24h，视频 /sdcard/Movies/test.mp4
├── global.xml               # 三项勾选，组合次数 100
├── setup_mssv.bat           # 安装、推送、写配置、拉起主界面
└── README.md
```

`test.mp4` 约 153MB，不入库。运行 `setup_mssv.bat` 前放到本目录，脚本会推到 `/sdcard/Movies/test.mp4`。

## 前置条件

| 项目 | 要求 |
|------|------|
| PC | `adb` 在 PATH |
| 设备 | Android 16、展锐 `userdebug`，`adb root` 可用 |
| DFS | 存在 `sprd-governor`、`ddrinfo_freq_table`、`scaling_force_ddr_freq` |
| SELinux | 部署脚本会执行 `setenforce 0` |

A17 项目不要用这个 APK。

## 部署

```bat
cd F:\automation-toolkit\android-tools\stability_Mssv-Test
setup_mssv.bat
```

脚本会安装 APK、推送 `dfs-sprd.sh` 和三项 SharedPreferences，并打开 MSSV 主界面。整轮测试在设备上点 **ORDER TEST**，顺序是 Memory → Sleep Reboot → DFS。Sleep Reboot 阶段设备会反复休眠重启。

## 跨项目

| 部分 | 行为 |
|------|------|
| Memory / Sleep Reboot | 不依赖具体寄存器，A16 展锐机可复用 |
| DFS 频率 | 从设备 sysfs 动态读取 |
| `lookat` | UMS9230 / UMS512 / SC9863A 使用各自地址；其他 SoC 跳过 |
