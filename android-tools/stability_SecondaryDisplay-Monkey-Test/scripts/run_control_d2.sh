#!/usr/bin/env bash
# 副屏控件感知测试引擎 (ControlMonkey v3)：只针对 display 2（296x240）
# 用法: ./run_control_d2.sh [steps] [throttleMs] [gesturePct] [seed] [runtimeMin] [depth] [decider] [clickVisit] [clickTried] [scrollGatePct] [satSteps] [pageBudget] [replay] [replayLoad]
# 默认: steps=200 throttleMs=500 gesturePct=20 seed=0(随机) runtimeMin=0(不限) depth=12 decider=heuristic
#       clickVisit=4 clickTried=2 scrollGatePct=40 satSteps=20 pageBudget=40 replay=1 replayLoad=0
#   decider=heuristic  使用内置启发式选点（默认）
#   decider=fastbot    使用 Fastbot 开源原生决策引擎（AiClient + libfastbot_native.so）
#                      Fastbot 工件受 Fastbot Revised License（仅内部使用，不得对外分发）约束，
#                      不入库；需已放到设备 /data/local/tmp/{monkeyq.jar,fastbot-thirdpart.jar,arm64-v8a/libfastbot_native.so}
#                      （若设置 FASTBOT_LOCAL_DIR 且设备缺失，会自动从该本地目录推送）
#   clickVisit/clickTried/scrollGatePct  fastbot 混合门控阈值（P1 阶段 0 参数化）
#   satSteps/pageBudget                  按页调度/自适应参数（M2 生效）
#   replay                               1=启用卡页转移回放（默认 1）；0=关闭
#   replayLoad                           非 0=启动时加载上一轮 transitions.txt（跨轮次复用，默认 0/关闭）
#                                        （replayLoad=0 时脚本运行前会清空 ControlMonkey 目录含旧 transitions.txt）
#
# 行为: 推 dex(md5 比较) -> 预授权权限 -> 设副屏不休眠 -> 唤醒副屏 -> 清残留触点 -> 清产物 -> 运行 ControlMonkey -> 清残留触点
# 产物(设备端): /data/local/tmp/ControlMonkey/{summary.json,dialogs.json,pages/page-<id>.xml,transitions.txt}
#   （transitions.txt 为稳定页面键转移图 TSV；replayLoad=1 时保留并加载，否则每次运行重建）
# 注: steps<=0 表示不限步数（仅受 runtimeMin 限制，需 runtimeMin>0；rt 与 steps 同为 0 时脚本报错退出）
set -euo pipefail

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
CTL=/data/local/tmp/ControlMonkey.dex
WAKE=/data/local/tmp/RearWake.dex
STEPS="${1:-200}"; THROTTLE="${2:-500}"; GEST="${3:-20}"; SEED="${4:-0}"; RT="${5:-0}"; DEPTH="${6:-12}"; DECIDER="${7:-heuristic}"
CLICK_VISIT="${8:-4}"; CLICK_TRIED="${9:-2}"; SCROLL_GATE="${10:-40}"; SAT_STEPS="${11:-20}"; PAGE_BUDGET="${12:-40}"
REPLAY="${13:-1}"; REPLAY_LOAD="${14:-0}"
FB_LOCAL="${FASTBOT_LOCAL_DIR:-$HOME/fastbot_local}"
if [ "$STEPS" -le 0 ] && [ "$RT" -le 0 ]; then
  echo "steps<=0 表示不限步数，需同时指定 runtimeMin>0（当前 steps=$STEPS runtimeMin=$RT 会无限运行）" >&2
  exit 2
fi

"${ADB[@]}" get-state >/dev/null

# 设备端 dex 与本地 md5 不一致时重新推送（避免设备残留旧 dex；兼容 GNU/BSD macOS 与 Android md5sum/md5）
_md5_local() {
  if command -v md5sum >/dev/null 2>&1; then md5sum "$1" | awk '{print $1}'
  elif command -v md5 >/dev/null 2>&1; then md5 -q "$1"
  fi
}
for pair in "bin/ControlMonkey.dex:$CTL" "bin/RearWake.dex:$WAKE"; do
  src="$ROOT/${pair%%:*}"; dst="${pair##*:}"
  if [ ! -f "$src" ]; then echo "缺少本地 dex: $src" >&2; exit 1; fi
  lh=$(_md5_local "$src" || true)
  rh=$("${ADB[@]}" shell "if command -v md5sum >/dev/null 2>&1; then md5sum $dst 2>/dev/null | awk '{print \$1}'; elif command -v md5 >/dev/null 2>&1; then md5 $dst 2>/dev/null | awk '{print \$1}'; fi" 2>/dev/null | tr -d '\r' || true)
  if [ -z "$lh" ] || [ "$lh" != "$rh" ]; then
    "${ADB[@]}" push "$src" "$dst" >/dev/null
  fi
done

# 预授权副屏相关应用的可运行时权限（避免权限弹窗阻塞遍历；不支持/已固定权限的项忽略）
"${ADB[@]}" shell 'for pkg in com.myos.camera com.android.externaldisplay; do for perm in android.permission.CAMERA android.permission.RECORD_AUDIO android.permission.READ_MEDIA_IMAGES android.permission.READ_MEDIA_VIDEO android.permission.READ_EXTERNAL_STORAGE android.permission.WRITE_EXTERNAL_STORAGE android.permission.ACCESS_FINE_LOCATION android.permission.POST_NOTIFICATIONS; do pm grant $pkg $perm 2>/dev/null; done; done; true' >/dev/null 2>&1 || true

CP="$CTL"
EXTRA_ARG="$DECIDER"
if [ "$DECIDER" = "fastbot" ]; then
  FB_JARS_REMOTE="/data/local/tmp/monkeyq.jar:/data/local/tmp/fastbot-thirdpart.jar"
  # 设备缺失时尝试从本地（不入库）推送
  for f in /data/local/tmp/monkeyq.jar /data/local/tmp/fastbot-thirdpart.jar /data/local/tmp/arm64-v8a/libfastbot_native.so; do
    if ! "${ADB[@]}" shell "[ -s $f ]" >/dev/null 2>&1; then
      case "$f" in
        /data/local/tmp/monkeyq.jar)          l="$FB_LOCAL/monkeyq.jar" ;;
        /data/local/tmp/fastbot-thirdpart.jar) l="$FB_LOCAL/fastbot-thirdpart.jar" ;;
        /data/local/tmp/arm64-v8a/libfastbot_native.so) l="$FB_LOCAL/arm64-v8a/libfastbot_native.so" ;;
      esac
      if [ -f "$l" ]; then
        "${ADB[@]}" shell "mkdir -p /data/local/tmp/arm64-v8a" >/dev/null 2>&1 || true
        "${ADB[@]}" push "$l" "$f" >/dev/null
      else
        echo "fastbot 模式需要设备端 $f；未找到本地副本 $l（可用 FASTBOT_LOCAL_DIR 指定）。Fastbot 工件受内部使用许可约束，未随仓库分发。" >&2
        exit 1
      fi
    fi
  done
  CP="$FB_JARS_REMOTE:$CTL"
elif [ "$DECIDER" != "heuristic" ]; then
  echo "decider 仅支持 heuristic 或 fastbot：$DECIDER" >&2
  exit 2
fi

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

# 清理上一轮运行产物，保证 summary.json / pages 只反映本轮；replayLoad=1 时保留 transitions.txt 供跨轮次加载
if [ "$REPLAY_LOAD" != "0" ]; then
  "${ADB[@]}" shell "rm -rf /data/local/tmp/ControlMonkey/pages; rm -f /data/local/tmp/ControlMonkey/summary.json /data/local/tmp/ControlMonkey/dialogs.json" >/dev/null 2>&1 || true
else
  "${ADB[@]}" shell "rm -rf /data/local/tmp/ControlMonkey" >/dev/null 2>&1 || true
fi

echo "---- 副屏 $st; ControlMonkey steps=$STEPS throttle=${THROTTLE}ms gesture=${GEST}% seed=$SEED runtime=${RT}min depth=$DEPTH decider=$DECIDER thr=${CLICK_VISIT}/${CLICK_TRIED}/${SCROLL_GATE} sat=$SAT_STEPS budget=$PAGE_BUDGET replay=$REPLAY load=$REPLAY_LOAD ----"
set +e
"${ADB[@]}" shell "CLASSPATH=$CP app_process /system/bin ControlMonkey $STEPS $THROTTLE $GEST $SEED $RT $DEPTH $EXTRA_ARG $CLICK_VISIT $CLICK_TRIED $SCROLL_GATE $SAT_STEPS $PAGE_BUDGET $REPLAY $REPLAY_LOAD"
rc=$?
set -e

# 结束再清理一次残留触点
"${ADB[@]}" shell "input -d 2 motionevent CANCEL 150 120" >/dev/null 2>&1 || true
exit $rc
