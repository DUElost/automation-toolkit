#!/usr/bin/env bash
# 在副屏（默认 logical display 2 / mly_lx2 profile；补丁版 monkey 坐标固定 296x240）上运行 Monkey。
#
# 用法:
#   ./run_monkey_d2.sh [monkey 参数...]
# 示例:
#   ./run_monkey_d2.sh --pct-touch 60 --pct-motion 30 --pct-nav 10 --throttle 300 -v -v 200
#   ./run_monkey_d2.sh --pct-touch 100 -s 12345 -v 500
#
# 说明:
#  - 自动把 bin/*.dex 推到设备 /data/local/tmp（md5 不一致时重推）
#  - 自动设置 rear_display_sleep_timeout_sec=0，测试期间副屏不自动休眠
#    （原值未设置；恢复命令: adb shell settings delete system rear_display_sleep_timeout_sec）
#  - 通过发送 REAR_GESTURE_KEY(KEYCODE_U) 唤醒副屏
#  - 自动追加 --pct-appswitch 0（补丁版 monkey 已不会真正拉起 Activity）
set -euo pipefail

if [ $# -eq 0 ]; then
  echo "用法: $0 [monkey 参数...]  (至少给出事件数 COUNT，例如: $0 --pct-touch 100 -v 50)" >&2
  exit 2
fi

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
if [ -f "$ROOT/tools/toolchain.sh" ]; then
  # shellcheck source=../tools/toolchain.sh
  source "$ROOT/tools/toolchain.sh"
fi
# shellcheck source=../tools/profile.sh
source "$ROOT/tools/profile.sh"
ADB_BIN="${ADB_BIN:-adb}"
CM_DISPLAY_ID=""; CM_WIDTH=""; CM_HEIGHT=""; CM_CAMERA_PKG=""; CM_SHELL_PKG=""
CM_SLEEP_SETTING=""; CM_CANCEL_X=""; CM_CANCEL_Y=""
cm_profile_apply_file "$ROOT/profiles/mly_lx2.properties" || true
DISPLAY_ID="${DISPLAY_ID:-$CM_DISPLAY_ID}"
SLEEP_SETTING="${SLEEP_TIMEOUT_SETTING:-$CM_SLEEP_SETTING}"
CANCEL_X="${CANCEL_X:-$CM_CANCEL_X}"; CANCEL_Y="${CANCEL_Y:-$CM_CANCEL_Y}"
if [ -z "${ANDROID_SERIAL:-}" ]; then
  # 兼容 Bash 3.2（macOS 默认）：不用 mapfile
  _devs=$("$ADB_BIN" devices | awk 'NR>1 && $2=="device"{print $1}')
  _n=$(printf '%s\n' "$_devs" | grep -c . || true)
  if [ "$_n" -eq 0 ]; then echo "未发现已连接设备" >&2; exit 1; fi
  if [ "$_n" -eq 1 ]; then
    ANDROID_SERIAL="$_devs"
  else
    for d in $_devs; do
      if "$ADB_BIN" -s "$d" shell "cmd display get-displays 2>/dev/null" 2>/dev/null | grep -qE "Display id ${DISPLAY_ID}([^0-9]|\$)"; then
        ANDROID_SERIAL="$d"; break
      fi
    done
    if [ -z "${ANDROID_SERIAL:-}" ]; then
      echo "检测到多台设备，但未找到带 Display $DISPLAY_ID 的副屏设备；请用 ANDROID_SERIAL 指定" >&2
      exit 1
    fi
  fi
fi
ADB=("$ADB_BIN" -s "$ANDROID_SERIAL")
D2=/data/local/tmp/monkey_d2.dex
CTL=/data/local/tmp/ControlMonkey.dex

"${ADB[@]}" get-state >/dev/null

# 推送运行所需的 dex（md5 不一致时重推，避免设备残留旧版 dex）
_md5_local() {
  if command -v md5sum >/dev/null 2>&1; then md5sum "$1" | awk '{print $1}'
  elif command -v md5 >/dev/null 2>&1; then md5 -q "$1"
  fi
}
for pair in "bin/monkey_d2.dex:$D2" "bin/ControlMonkey.dex:$CTL"; do
  src="$ROOT/${pair%%:*}"; dst="${pair##*:}"
  if [ ! -f "$src" ]; then echo "缺少本地 dex: $src" >&2; exit 1; fi
  lh=$(_md5_local "$src" || true)
  rh=$("${ADB[@]}" shell "if command -v md5sum >/dev/null 2>&1; then md5sum $dst 2>/dev/null | awk '{print \$1}'; elif command -v md5 >/dev/null 2>&1; then md5 $dst 2>/dev/null | awk '{print \$1}'; fi" 2>/dev/null | tr -d '\r' || true)
  if [ -z "$lh" ] || [ "$lh" != "$rh" ]; then
    "${ADB[@]}" push "$src" "$dst" >/dev/null
  fi
done

# 1) 测试期间副屏不自动休眠 (0 = keep awake)
if [ -n "$SLEEP_SETTING" ]; then
  "${ADB[@]}" shell settings put system "$SLEEP_SETTING" 0
fi

# 2) 唤醒副屏（ControlMonkey --wake-only，按 DeviceProfile 发送 REAR_GESTURE_KEY）
"${ADB[@]}" shell "CLASSPATH=$CTL app_process /system/bin ControlMonkey --wake-only --display-id=$DISPLAY_ID" >/dev/null

# 3) 等待副屏进入 ON 状态
st=""
for _ in $(seq 1 20); do
  st=$("${ADB[@]}" shell "cmd display get-displays 2>/dev/null | grep -E 'Display id $DISPLAY_ID([^0-9]|$)' | grep -oE 'state [A-Z]+' | head -1" | tr -d '\r')
  [ "$st" = "state ON" ] && break
  sleep 0.5
done
if [ "$st" != "state ON" ]; then
  echo "副屏未能唤醒（state=$st）。请确认系统设置中副屏开关已开启后重试。" >&2
  exit 1
fi

# 4) 清理副屏上可能残留的注入触点状态
#    （Monkey 可能在一次手势中途结束，留下未抬起的 DOWN，导致下一次注入报
#     "Inconsistent event: pointers already down" 而被拒）
"${ADB[@]}" shell "input -d $DISPLAY_ID motionevent CANCEL $CANCEL_X $CANCEL_Y" >/dev/null 2>&1 || true

# 5) 运行补丁版 monkey（参数按空格分词后传给设备端 shell，请勿包含空格/特殊字符）
echo "---- 副屏状态: $st；开始 Monkey: $* ----"
set +e
"${ADB[@]}" shell "CLASSPATH=$D2 app_process /system/bin com.android.commands.monkey.Monkey --pct-appswitch 0 $*"
rc=$?
set -e

# 6) 结束后再清理一次残留触点
"${ADB[@]}" shell "input -d $DISPLAY_ID motionevent CANCEL $CANCEL_X $CANCEL_Y" >/dev/null 2>&1 || true
exit $rc
