#!/usr/bin/env bash
# 仅在副屏（logical display 2, 296x240）上运行打过补丁的 Monkey。
#
# 用法:
#   ./run_monkey_d2.sh [monkey 参数...]
# 示例:
#   ./run_monkey_d2.sh --pct-touch 60 --pct-motion 30 --pct-nav 10 --throttle 300 -v -v 200
#   ./run_monkey_d2.sh --pct-touch 100 -s 12345 -v 500
#
# 说明:
#  - 自动把 bin/*.dex 推到设备 /data/local/tmp（若不存在）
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
if [ -z "${ANDROID_SERIAL:-}" ]; then
  # 兼容 Bash 3.2（macOS 默认）：不用 mapfile
  _devs=$(adb devices | awk 'NR>1 && $2=="device"{print $1}')
  _n=$(printf '%s\n' "$_devs" | grep -c . || true)
  if [ "$_n" -eq 0 ]; then echo "未发现已连接设备" >&2; exit 1; fi
  if [ "$_n" -eq 1 ]; then
    ANDROID_SERIAL="$_devs"
  else
    for d in $_devs; do
      if adb -s "$d" shell "cmd display get-displays 2>/dev/null" 2>/dev/null | grep -q 'Display id 2'; then
        ANDROID_SERIAL="$d"; break
      fi
    done
    if [ -z "${ANDROID_SERIAL:-}" ]; then
      echo "检测到多台设备，但未找到带 display 2 的副屏设备；请用 ANDROID_SERIAL 指定" >&2
      exit 1
    fi
  fi
fi
ADB=(adb -s "$ANDROID_SERIAL")
D2=/data/local/tmp/monkey_d2.dex
WAKE=/data/local/tmp/RearWake.dex

"${ADB[@]}" get-state >/dev/null

# 推送运行所需的 dex（若设备上不存在）
for pair in "bin/monkey_d2.dex:$D2" "bin/RearWake.dex:$WAKE"; do
  src="$ROOT/${pair%%:*}"; dst="${pair##*:}"
  if ! "${ADB[@]}" shell "[ -f $dst ]" >/dev/null 2>&1; then
    "${ADB[@]}" push "$src" "$dst" >/dev/null
  fi
done

# 1) 测试期间副屏不自动休眠 (0 = keep awake)
"${ADB[@]}" shell settings put system rear_display_sleep_timeout_sec 0

# 2) 唤醒副屏（HonorExternalDisplay 的 REAR_GESTURE_KEY, KEYCODE_U）
"${ADB[@]}" shell "CLASSPATH=$WAKE app_process /system/bin RearWake" >/dev/null

# 3) 等待副屏进入 ON 状态
st=""
for _ in $(seq 1 20); do
  st=$("${ADB[@]}" shell "cmd display get-displays 2>/dev/null | grep 'Display id 2' | grep -oE 'state [A-Z]+' | head -1" | tr -d '\r')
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
"${ADB[@]}" shell "input -d 2 motionevent CANCEL 150 120" >/dev/null 2>&1 || true

# 5) 运行补丁版 monkey（参数按空格分词后传给设备端 shell，请勿包含空格/特殊字符）
echo "---- 副屏状态: $st；开始 Monkey: $* ----"
set +e
"${ADB[@]}" shell "CLASSPATH=$D2 app_process /system/bin com.android.commands.monkey.Monkey --pct-appswitch 0 $*"
rc=$?
set -e

# 6) 结束后再清理一次残留触点
"${ADB[@]}" shell "input -d 2 motionevent CANCEL 150 120" >/dev/null 2>&1 || true
exit $rc
