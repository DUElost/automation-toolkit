#!/usr/bin/env bash
# 副屏控件感知测试引擎 (ControlMonkey v2)：只针对 display 2（296x240）
# 用法: ./run_control_d2.sh [steps] [throttleMs] [gesturePct] [seed] [runtimeMin] [depth]
# 默认: steps=200 throttleMs=500 gesturePct=20 seed=0(随机) runtimeMin=0(不限) depth=12
#
# 行为: 推 dex -> 设副屏不休眠 -> 唤醒副屏 -> 清残留触点 -> 运行 ControlMonkey -> 清残留触点
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
if [ -z "${ANDROID_SERIAL:-}" ]; then
  mapfile -t _devs < <(adb devices | awk 'NR>1 && $2=="device"{print $1}')
  if [ "${#_devs[@]}" -eq 0 ]; then echo "未发现已连接设备" >&2; exit 1; fi
  if [ "${#_devs[@]}" -eq 1 ]; then
    ANDROID_SERIAL="${_devs[0]}"
  else
    for d in "${_devs[@]}"; do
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
CTL=/data/local/tmp/ControlMonkey.dex
WAKE=/data/local/tmp/RearWake.dex
STEPS="${1:-200}"; THROTTLE="${2:-500}"; GEST="${3:-20}"; SEED="${4:-0}"; RT="${5:-0}"; DEPTH="${6:-12}"

"${ADB[@]}" get-state >/dev/null

for pair in "bin/ControlMonkey.dex:$CTL" "bin/RearWake.dex:$WAKE"; do
  src="$ROOT/${pair%%:*}"; dst="${pair##*:}"
  if ! "${ADB[@]}" shell "[ -f $dst ]" >/dev/null 2>&1; then
    "${ADB[@]}" push "$src" "$dst" >/dev/null
  fi
done

# 副屏测试期间不自动休眠
"${ADB[@]}" shell settings put system rear_display_sleep_timeout_sec 0

# 唤醒副屏（HonorExternalDisplay REAR_GESTURE_KEY / KEYCODE_U）
"${ADB[@]}" shell "CLASSPATH=$WAKE app_process /system/bin RearWake" >/dev/null

st=""
for _ in $(seq 1 20); do
  st=$("${ADB[@]}" shell "cmd display get-displays 2>/dev/null | grep 'Display id 2' | grep -oE 'state [A-Z]+' | head -1" | tr -d '\r')
  [ "$st" = "state ON" ] && break
  sleep 0.5
done
if [ "$st" != "state ON" ]; then
  echo "副屏未能唤醒（state=$st）" >&2
  exit 1
fi

# 清理上次可能残留的注入触点
"${ADB[@]}" shell "input -d 2 motionevent CANCEL 150 120" >/dev/null 2>&1 || true

echo "---- 副屏 $st; ControlMonkey steps=$STEPS throttle=${THROTTLE}ms gesture=${GEST}% seed=$SEED runtime=${RT}min depth=$DEPTH ----"
set +e
"${ADB[@]}" shell "CLASSPATH=$CTL app_process /system/bin ControlMonkey $STEPS $THROTTLE $GEST $SEED $RT $DEPTH"
rc=$?
set -e

# 结束再清理一次残留触点
"${ADB[@]}" shell "input -d 2 motionevent CANCEL 150 120" >/dev/null 2>&1 || true
exit $rc
