---
name: mtk-offline-flash
description: >-
  同串号 / 占位串号 MTK 设备线下刷机 SOP（adb -t、SP Flash Tool V5、强制收尾跳 OOBE）。
  触发时机：用户要求不经 STP 平台刷机、552/MLD 线下刷机、占位串号
  0123456789ABCDEF、flash_runner / finish_oobe、或提到
  /data/apk-repo/incoming/OOBE.sh 作为刷后收尾。
---

# 同串号 MTK 线下刷机

适用条件：目标设备在 Agent host 上，且多机共享占位 ADB 串号
`0123456789ABCDEF`（或明确要求线下、不经 STP Plan）。

工作目录：`python-tools/stability_Offline-Flash/`（本 skill 同模块）。

> 警告：操作者不得对同串号机群使用 `adb -s <serial>`。必须用 `adb -t <transport_id>`，
> 物理身份以 sysfs USB 口为准。

> 警告：刷机结束不等于战役结束。操作者必须完成 OOBE 跳过（`finish_oobe.sh` /
> `oobe_runner.py` / 唯一串号下的 `OOBE.sh`）。刷机内嵌 provision 不得当作 OOBE 完成。

> 警告：host 锁文件必须放在产物目录（默认 `/home/android/stp-offline-flash/`），
> 不得放 sticky `/tmp`（`fs.protected_regular` 会导致 cross-uid `EACCES`）。

## 一、部署与前检

按顺序执行以下步骤，不得跳步：

1. 确认固件已解压到中心存储可读路径（含 DA 与 scatter）。
2. 把模块脚本同步到各目标 Agent host 的 `/home/android/stp-offline-flash/`，属主为 `android`。
3. 在目标 host 上以 `android` 用户执行 `adb start-server`，再执行 `adb devices -l`。
4. 如果 `adb devices` 为空但 `lsusb` 仍有 `0e8d`，执行 `adb kill-server && adb start-server` 后重查。
5. 执行 `python3 flash_runner.py --list`。
   预期：目标口 `verdict=eligible`；记录台数。

## 二、金丝雀与放量

以下各条均为对操作者的要求：

1. 先执行 `python3 flash_runner.py --canary 1`。
2. 核对 `outcome=flashed_ok`，且 `ro.build.version.incremental` 等于战役目标。
3. 金丝雀通过后，每台 host 串行执行  
   `python3 flash_runner.py --queue --with-oobe`。
4. 同一 Agent host 必须串行刷机（脚本 flock）；不得在同 host 并行起多个 `flash_runner`。
5. `--with-oobe` 时：操作者必须确认每台 `flashed_ok` 后立刻执行单口
   `oobe_runner.py --port <usb>`（刷机脚本已内嵌）；队列结束还会再起 catch-up
   `--watch` 补漏。不得再依赖「整队刷完才跳 OOBE」——OOBE 静置会自动关机
   （常变 `0e8d:2046`），晚跳会漏机。
6. 等待各 host `queue_finished`，且 `flashed_ledger.json` 台数等于应刷台数。
7. 如果出现非 `flashed_ok`，操作者必须停止该 host 队列并分诊，不得盲着重开全队。

## 三、跳过 OOBE（必做收尾）

按顺序执行：

1. 优先核对：带 `--with-oobe` 时，每台刷完应已有对应口的 `oobe_skipped`
   （见 `oobe_results.jsonl` / queue 日志中的 `OOBE immediate`）。
2. 检查 USB：仍停 `0e8d:2046` 的是自动关机未跳过的机。
3. 现场给仍停在 `2046` 的设备开机，直到 `adb devices -l` 出现 `device`。
4. 执行 `bash finish_oobe.sh --watch`（或 `python3 oobe_runner.py --watch`）补漏；
   队列结束的 catch-up watch 若已退出也必须重跑。
5. `finish_oobe.sh` 在同串号时必须走 `oobe_runner.py`；在唯一串号时走 `OOBE.sh`
   （步骤对齐 `/data/apk-repo/incoming/OOBE.sh`）。
6. 对照 `flashed_ledger.json` 与 `oobe_results.jsonl`：`oobe_skipped` 台数必须等于已刷台数。
7. 如果台数不等，操作者不得宣称 OOBE 完成；必须继续开机并重跑第 4 步。

## 四、回读抽检

1. 抽取若干口执行 `adb -t <tid> shell getprop ro.build.version.incremental`。
2. 执行 `adb -t <tid> shell settings get secure user_setup_complete`，预期为 `1`。
3. 两项都通过后，才可以结束本战役。

## 五、常用命令

```bash
cd /home/android/stp-offline-flash
python3 flash_runner.py --list
python3 flash_runner.py --canary 1
python3 flash_runner.py --queue --with-oobe
bash finish_oobe.sh --once
```

换包时设置 `STP_FLASH_FW_DIR`、`STP_FLASH_TARGET_INCREMENTAL`、
`STP_FLASH_TARGET_DISPLAY_PREFIX`（或等价 CLI）。
