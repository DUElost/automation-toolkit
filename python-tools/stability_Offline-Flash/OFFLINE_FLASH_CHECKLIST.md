# 同串号线下刷机清单（adb -t）

适用：主机上多台设备共享占位串号 `0123456789ABCDEF`，平台 Plan / `adb -s` 不可用。

模块目录：`python-tools/stability_Offline-Flash/`

## 必须按序

1. **刷机**：`python3 flash_runner.py --queue`（先 `--canary 1`，通过后再全队）。
2. **等台账齐**：`flashed_ledger.json` / `state.jsonl` 全 `flashed_ok`（目录见 `STP_OFFLINE_FLASH_OUT`，默认 `/home/android/stp-offline-flash`）。
3. **开机**：刷后常掉到 `0e8d:2046`（OOBE 静置关机）。现场开机后确认 `adb devices -l`。
4. **跳过 OOBE（必做）**：`python3 oobe_runner.py --once`  
   刷机内嵌的 `provision_after_flash` **不够**；关机再开机后仍须跑本步。
5. **回读抽检**：`adb -t <tid> shell getprop ro.build.version.incremental`。

## 禁止

- 不得对同串号机群只用 `adb -s <serial>` 或平台 `oobe_skip` 默认路径。
- 不得在邻机仍 `2046`/未开机时宣称「OOBE 已全员完成」。

## 战役参数

默认钉 V876 LX2。换包时用 CLI 或环境变量覆盖，例如：

```bash
export STP_FLASH_FW_DIR=/mnt/stp-aee/firmware/MLD/<VER>
export STP_FLASH_TARGET_INCREMENTAL=<VER>
export STP_FLASH_TARGET_DISPLAY_PREFIX=MLD-LX2-16-<SUFFIX>
```
