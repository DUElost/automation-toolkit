# 同串号线下刷机清单（adb -t）

适用：主机上多台设备共享占位串号 `0123456789ABCDEF`，平台 Plan / `adb -s` 不可用。

模块目录：`python-tools/stability_Offline-Flash/`

## 必须按序

1. 部署本目录脚本到 Agent host 的 `/home/android/stp-offline-flash/`（`android` 用户可写）。
2. 执行 `python3 flash_runner.py --list`，确认 `eligible` 台数。
3. 执行 `python3 flash_runner.py --canary 1`，核对 `flashed_ok` 与目标 incremental。
4. 金丝雀通过后执行 `python3 flash_runner.py --queue --with-oobe`（或先 `--queue` 再第 6 步）。
5. 等待 `flashed_ledger.json` / `state.jsonl` 全为 `flashed_ok`。
6. **跳过 OOBE（必做）**：刷后设备常落在 `0e8d:2046`。现场开机后执行  
   `bash finish_oobe.sh --once`  
   （同串号走 `oobe_runner.py`；唯一串号走同目录 `OOBE.sh`，步骤对齐 `/data/apk-repo/incoming/OOBE.sh`）。  
   刷机内嵌的 `provision_after_flash` **不够**；关机再开机后仍须跑本步。  
   若第 4 步已带 `--with-oobe`，则 `oobe_runner --watch` 已在等开机，现场只需开机。
7. 回读抽检：`adb -t <tid> shell getprop ro.build.version.incremental`，并确认 `user_setup_complete=1`。

## 禁止

- 操作者不得对同串号机群只用 `adb -s <serial>` 或平台 `oobe_skip` 默认路径。
- 操作者不得在邻机仍 `2046`/未开机时宣称「OOBE 已全员完成」。
- 操作者不得跳过第 6 步结束战役。

## 战役参数

默认钉 V876 LX2。换包时用 CLI 或环境变量覆盖，例如：

```bash
export STP_FLASH_FW_DIR=/mnt/stp-aee/firmware/MLD/<VER>
export STP_FLASH_TARGET_INCREMENTAL=<VER>
export STP_FLASH_TARGET_DISPLAY_PREFIX=MLD-LX2-16-<SUFFIX>
```
