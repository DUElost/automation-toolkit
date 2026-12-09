同串号 MTK 线下刷机（adb -t）
================================

它解决什么问题
--------------
主机上多台设备共享占位串号 `0123456789ABCDEF` 时，`adb -s <serial>` 与平台
Plan 默认路径不可用。本模块用 `adb -t <transport_id>` 寻址，物理身份以
sysfs USB 口（如 `1-5.3.4`）为准，串行调用 SP Flash Tool V5 刷机，并强制
收尾跳过 OOBE。

目录与入口
----------
flash_runner.py            同串号 V5 刷机（门控邻口、host flock、刷后回读）
oobe_runner.py             同串号 OOBE 跳过（每步带 -t，按口重解析 transport）
OOBE.sh                    唯一串号 OOBE（对齐 /data/apk-repo/incoming/OOBE.sh）
finish_oobe.sh             收尾入口：同串号→oobe_runner；唯一串号→OOBE.sh
OFFLINE_FLASH_CHECKLIST.md 操作顺序清单

默认目标（可用环境变量 / CLI 覆盖）
----------------------------------
固件目录：/mnt/stp-aee/firmware/MLD/V552AA-HONOR-LX2-16-261208V876
目标 incremental：V552AA-HONOR-LX2-16-261208V876
工具目录：优先本机 tools_cache/flashtool/1.2444.00.100，否则 NFS
          /mnt/stp-aee/packages/flashtool
产物目录：/home/android/stp-offline-flash（STP552_OUT / STP_OFFLINE_FLASH_OUT）
锁文件：产物目录内（不得放 sticky /tmp，否则 cross-uid 会 EACCES）

使用
----
# 枚举与门控分类
python3 flash_runner.py --list

# 金丝雀 1 台 → 核对版本 → 全队串行（建议带 --with-oobe）
python3 flash_runner.py --canary 1
python3 flash_runner.py --queue --with-oobe

# 刷后开机再跳 OOBE（必做；未带 --with-oobe 时）
bash finish_oobe.sh --once
# 或等待开机：bash finish_oobe.sh --watch

常用环境变量
------------
STP_FLASH_TOOL_DIR / STP_FLASH_FW_DIR / STP_FLASH_TARGET_INCREMENTAL
STP_FLASH_TARGET_DISPLAY_PREFIX / STP_FLASH_ALLOWED_PRODUCTS
STP_FLASH_REQUIRE_LX2_MODEL（默认 0；历史 V143 战役曾要求 model 含 LX2）
STP_OFFLINE_FLASH_OUT 或 STP552_OUT（台账与日志目录）

禁止
----
- 不得对同串号机群只用 `adb -s <serial>` 或平台 oobe_skip 默认路径。
- 不得在邻机仍 0e8d:2046 / 未开机时宣称「OOBE 已全员完成」。
- 不得跳过 OOBE 收尾结束战役。
- 不得把本目录当作战役运行态仓库；host 产物写到 STP_OFFLINE_FLASH_OUT。

来源
----
由 ~/stp552-lx2-v143 的线下脚本归化而来；战役 run 目录与 patch 产物不入库。
OOBE.sh 对齐 /data/apk-repo/incoming/OOBE.sh。
