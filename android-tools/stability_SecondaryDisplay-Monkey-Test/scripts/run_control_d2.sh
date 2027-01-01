#!/usr/bin/env bash
# 副屏控件感知测试引擎 (ControlMonkey v3)：支持 DeviceProfile（默认 mly_lx2）
# 用法1(位置参数，向后兼容，最多 14 个):
#   ./run_control_d2.sh [steps] [throttleMs] [gesturePct] [seed] [runtimeMin] [depth] [decider] [clickVisit] [clickTried] [scrollGatePct] [satSteps] [pageBudget] [replay] [replayLoad]
# 用法2(推荐命名参数，--key=value，后续只扩展命名参数):
#   ./run_control_d2.sh --steps=200 --throttle-ms=500 --gesture-pct=20 --seed=0 --runtime-min=0 --depth=12 \
#     --decider=heuristic --click-visit=4 --click-tried=2 --scroll-gate-pct=40 --sat-steps=20 --page-budget=40 \
#     --replay=legacy --replay-load=0 [--empty-retry=2]
# 默认: steps=200 throttleMs=500 gesturePct=20 seed=0(随机) runtimeMin=0(不限) depth=12 decider=heuristic
#       clickVisit=4 clickTried=2 scrollGatePct=40 satSteps=20 pageBudget=40 replay=1(legacy) replayLoad=0
#       profile=mly_lx2（参数来自 profiles/mly_lx2.properties 与引擎内置默认）
#   --profile: 内置 mly_lx2 或本地 properties 文件（自动推送设备端；键见 profiles/mly_lx2.properties）
#   --display-id / --camera-pkg: 高频覆盖项（覆盖 profile 值）
#   --replay: off|legacy|auto（默认 legacy；auto: heuristic 保留现触发 + 动态 10% 比例预算，
#             fastbot 仅 mode==2 触发 + 5% 预算；兼容位置参数 0/1/非 0）
#   --empty-retry: 无窗口时步内重查次数（每次 120ms，默认 2；0=关闭；>0 启用 waitRoot2 并同时汇报 raw/final 空窗口率）
#   --scenarios / --scenario-ids / --scenario-interval-steps / --scenario-report: 模式 B 并发场景注入（本地 JSON 自动推送设备端）
#   --normalize=on|off / --blacklist=on|off: P4 归一化稳定键/Profile 黑名单开关（默认 on）
#   --coverage-load=on|off / --coverage-save=on|off: P4-M2 跨轮覆盖账本 coverage.json 加载/保存（默认 load 跟随 replay-load，save on）
#   --steps-log=on|off / --steps-log-sample=N / --steps-log-max-kb=N: P4-M3 流式 steps.jsonl（默认 on/采样1/上限8192KB）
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
if [ -f "$ROOT/tools/toolchain.sh" ]; then
  # shellcheck source=../tools/toolchain.sh
  source "$ROOT/tools/toolchain.sh"
fi
# shellcheck source=../tools/profile.sh
source "$ROOT/tools/profile.sh"
ADB_BIN="${ADB_BIN:-adb}"
CTL=/data/local/tmp/ControlMonkey.dex
STEPS=200; THROTTLE=500; GEST=20; SEED=0; RT=0; DEPTH=12; DECIDER=heuristic
PROFILE=mly_lx2
DISPLAY_ID=""; CAMERA_PKG=""; SHELL_PKG=""; SLEEP_SETTING=""; CANCEL_X=""; CANCEL_Y=""
DISPLAY_ID_CLI=""; CAMERA_PKG_CLI=""; PROFILE_LOCAL_SRC=""; PROFILE_ARG=mly_lx2
CLICK_VISIT=4; CLICK_TRIED=2; SCROLL_GATE=40; SAT_STEPS=20; PAGE_BUDGET=40
REPLAY=1; REPLAY_LOAD=0; EMPTY_RETRY=2
SCENARIOS_LOCAL_SRC=""; SCENARIOS_ARG=""; SCENARIO_IDS=""; SCENARIO_INTERVAL=20; SCENARIO_REPORT_DEV=""
NORMALIZE_OPT=""; BLACKLIST_OPT=""
COVERAGE_LOAD_OPT=""; COVERAGE_SAVE_OPT=""
STEPS_LOG_OPT=""; STEPS_LOG_SAMPLE_OPT=""; STEPS_LOG_MAX_KB_OPT=""
# 第一遍：位置参数（仅前 14 个，保持向后兼容）
_pos=0
for a in "$@"; do
  case "$a" in --*) continue ;; esac
  _pos=$((_pos + 1))
  case $_pos in
    1) STEPS="$a" ;; 2) THROTTLE="$a" ;; 3) GEST="$a" ;; 4) SEED="$a" ;; 5) RT="$a" ;;
    6) DEPTH="$a" ;; 7) DECIDER="$a" ;; 8) CLICK_VISIT="$a" ;; 9) CLICK_TRIED="$a" ;;
    10) SCROLL_GATE="$a" ;; 11) SAT_STEPS="$a" ;; 12) PAGE_BUDGET="$a" ;;
    13) REPLAY="$a" ;; 14) REPLAY_LOAD="$a" ;;
    *) echo "位置参数最多 14 个（多余：$a）；新选项请使用 --key=value" >&2; exit 2 ;;
  esac
done
# 第二遍：命名参数（--key=value），覆盖同名位置参数
for a in "$@"; do
  case "$a" in
    --steps=*) STEPS="${a#*=}" ;;
    --throttle-ms=*|--throttle=*) THROTTLE="${a#*=}" ;;
    --gesture-pct=*) GEST="${a#*=}" ;;
    --seed=*) SEED="${a#*=}" ;;
    --runtime-min=*) RT="${a#*=}" ;;
    --depth=*) DEPTH="${a#*=}" ;;
    --decider=*) DECIDER="${a#*=}" ;;
    --click-visit=*) CLICK_VISIT="${a#*=}" ;;
    --click-tried=*) CLICK_TRIED="${a#*=}" ;;
    --scroll-gate-pct=*) SCROLL_GATE="${a#*=}" ;;
    --sat-steps=*) SAT_STEPS="${a#*=}" ;;
    --page-budget=*) PAGE_BUDGET="${a#*=}" ;;
    --replay=*)
      v="${a#*=}"
      case "$v" in
        off|0) REPLAY=0 ;;
        legacy|1) REPLAY=1 ;;
        auto) REPLAY=auto ;;
        *) echo "无效 --replay=$v（可选 off|legacy|auto）" >&2; exit 2 ;;
      esac
      ;;
    --replay-load=*)
      v="${a#*=}"
      case "$v" in
        0|false|off) REPLAY_LOAD=0 ;;
        1|true|on) REPLAY_LOAD=1 ;;
        *) echo "无效 --replay-load=$v（可选 0|1|true|false）" >&2; exit 2 ;;
      esac
      ;;
    --empty-retry=*) EMPTY_RETRY="${a#*=}" ;;
    --normalize=*) NORMALIZE_OPT="${a#*=}"; case "$NORMALIZE_OPT" in on|off|1|0|true|false|ON|OFF|TRUE|FALSE) ;; *) echo "无效 --normalize=$NORMALIZE_OPT" >&2; exit 2 ;; esac ;;
    --blacklist=*) BLACKLIST_OPT="${a#*=}"; case "$BLACKLIST_OPT" in on|off|1|0|true|false|ON|OFF|TRUE|FALSE) ;; *) echo "无效 --blacklist=$BLACKLIST_OPT" >&2; exit 2 ;; esac ;;
    --coverage-load=*)
      v="${a#*=}"
      case "$v" in on|1|true|ON|TRUE) COVERAGE_LOAD_OPT=1 ;; off|0|false|OFF|FALSE) COVERAGE_LOAD_OPT=0 ;; *) echo "无效 --coverage-load=$v" >&2; exit 2 ;; esac
      ;;
    --coverage-save=*)
      v="${a#*=}"
      case "$v" in on|1|true|ON|TRUE) COVERAGE_SAVE_OPT=1 ;; off|0|false|OFF|FALSE) COVERAGE_SAVE_OPT=0 ;; *) echo "无效 --coverage-save=$v" >&2; exit 2 ;; esac
      ;;
    --steps-log=*) STEPS_LOG_OPT="${a#*=}"; case "$STEPS_LOG_OPT" in on|off|1|0|true|false|ON|OFF|TRUE|FALSE) ;; *) echo "无效 --steps-log=$STEPS_LOG_OPT" >&2; exit 2 ;; esac ;;
    --steps-log-sample=*)
      STEPS_LOG_SAMPLE_OPT="${a#*=}"
      case "$STEPS_LOG_SAMPLE_OPT" in ''|*[!0-9]*|0) echo "无效 --steps-log-sample=$STEPS_LOG_SAMPLE_OPT" >&2; exit 2 ;; esac
      ;;
    --steps-log-max-kb=*)
      STEPS_LOG_MAX_KB_OPT="${a#*=}"
      case "$STEPS_LOG_MAX_KB_OPT" in ''|*[!0-9]*|0) echo "无效 --steps-log-max-kb=$STEPS_LOG_MAX_KB_OPT" >&2; exit 2 ;; esac
      ;;
    --scenarios=*)
      SCENARIOS_LOCAL_SRC="${a#*=}"
      [ -n "$SCENARIOS_LOCAL_SRC" ] || { echo "--scenarios 不能为空" >&2; exit 2; }
      [ -f "$SCENARIOS_LOCAL_SRC" ] || { echo "scenarios 文件不存在: $SCENARIOS_LOCAL_SRC" >&2; exit 2; }
      SCENARIOS_ARG="/data/local/tmp/ControlMonkey-scenarios.json"
      ;;
    --scenario-ids=*)
      SCENARIO_IDS="${a#*=}"
      [ -n "$SCENARIO_IDS" ] || { echo "--scenario-ids 不能为空" >&2; exit 2; }
      case "$SCENARIO_IDS" in *[!A-Za-z0-9_,.-]*) echo "无效 --scenario-ids=$SCENARIO_IDS" >&2; exit 2 ;; esac
      ;;
    --scenario-report=*)
      SCENARIO_REPORT_DEV="${a#*=}"
      [ -n "$SCENARIO_REPORT_DEV" ] || { echo "--scenario-report 不能为空" >&2; exit 2; }
      case "$SCENARIO_REPORT_DEV" in *[!A-Za-z0-9_./-]*) echo "无效 --scenario-report=$SCENARIO_REPORT_DEV（仅允许字母数字 _ . / -）" >&2; exit 2 ;; esac
      ;;
    --scenario-interval-steps=*)
      SCENARIO_INTERVAL="${a#*=}"
      case "$SCENARIO_INTERVAL" in ''|*[!0-9]*) echo "无效 --scenario-interval-steps=$SCENARIO_INTERVAL" >&2; exit 2 ;; esac
      [ "$SCENARIO_INTERVAL" -gt 0 ] || { echo "--scenario-interval-steps 需 > 0" >&2; exit 2; }
      ;;
    --profile=*) PROFILE="${a#*=}" ;;
    --display-id=*)
      DISPLAY_ID_CLI="${a#*=}"
      [ -n "$DISPLAY_ID_CLI" ] || { echo "--display-id 不能为空" >&2; exit 2; }
      case "$DISPLAY_ID_CLI" in *[!0-9]*) echo "无效 --display-id=$DISPLAY_ID_CLI（需非负整数）" >&2; exit 2 ;; esac
      ;;
    --camera-pkg=*)
      CAMERA_PKG_CLI="${a#*=}"
      [ -n "$CAMERA_PKG_CLI" ] || { echo "--camera-pkg 不能为空" >&2; exit 2; }
      ;;
    --*=*) echo "未知命名参数: $a" >&2; exit 2 ;;
    --*) echo "命名参数请使用 --key=value 形式: $a" >&2; exit 2 ;;
  esac
done
# 位置参数 replay/replayLoad 兼容：任意非 0 等价开启
case "$REPLAY" in
  auto) REPLAY_ARG=auto ;;
  0|off) REPLAY=0; REPLAY_ARG=off ;;
  *) REPLAY_ARG=legacy ;;
esac
case "$REPLAY_LOAD" in
  0|false|off) REPLAY_LOAD=0 ;;
  1|true|on) REPLAY_LOAD=1 ;;
  *) if [ "$REPLAY_LOAD" -ne 0 ] 2>/dev/null; then REPLAY_LOAD=1; else REPLAY_LOAD=0; fi ;;
esac
COVERAGE_LOAD="${COVERAGE_LOAD_OPT:-$REPLAY_LOAD}"
COVERAGE_SAVE="${COVERAGE_SAVE_OPT:-1}"
# profile 解析（默认读取 profiles/mly_lx2.properties；本地文件自动推送；CLI 覆盖 display/camera）
CM_DISPLAY_ID=""; CM_WIDTH=""; CM_HEIGHT=""; CM_CAMERA_PKG=""; CM_SHELL_PKG=""
CM_SLEEP_SETTING=""; CM_CANCEL_X=""; CM_CANCEL_Y=""
if ! cm_profile_apply_file "$ROOT/profiles/mly_lx2.properties"; then
  echo "缺少默认 profile 文件: $ROOT/profiles/mly_lx2.properties" >&2
  exit 2
fi
if [ "$PROFILE" != "mly_lx2" ]; then
  if [ ! -f "$PROFILE" ]; then
    echo "profile 需为内置 mly_lx2 或本地 properties 文件: $PROFILE" >&2
    exit 2
  fi
  cm_profile_apply_file "$PROFILE" || true
  PROFILE_LOCAL_SRC="$PROFILE"
  PROFILE_ARG="/data/local/tmp/ControlMonkey-profile.properties"
fi
DISPLAY_ID="${DISPLAY_ID_CLI:-$CM_DISPLAY_ID}"
CAMERA_PKG="${CAMERA_PKG_CLI:-$CM_CAMERA_PKG}"
SHELL_PKG="$CM_SHELL_PKG"
SLEEP_SETTING="$CM_SLEEP_SETTING"
CANCEL_X="$CM_CANCEL_X"
CANCEL_Y="$CM_CANCEL_Y"
# 设备选择（按 profile/CLI display id 探测）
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
for pair in "bin/ControlMonkey.dex:$CTL"; do
  src="$ROOT/${pair%%:*}"; dst="${pair##*:}"
  if [ ! -f "$src" ]; then echo "缺少本地 dex: $src" >&2; exit 1; fi
  lh=$(_md5_local "$src" || true)
  rh=$("${ADB[@]}" shell "if command -v md5sum >/dev/null 2>&1; then md5sum $dst 2>/dev/null | awk '{print \$1}'; elif command -v md5 >/dev/null 2>&1; then md5 $dst 2>/dev/null | awk '{print \$1}'; fi" 2>/dev/null | tr -d '\r' || true)
  if [ -z "$lh" ] || [ "$lh" != "$rh" ]; then
    "${ADB[@]}" push "$src" "$dst" >/dev/null
  fi
done
if [ -n "$PROFILE_LOCAL_SRC" ]; then
  "${ADB[@]}" push "$PROFILE_LOCAL_SRC" "$PROFILE_ARG" >/dev/null
fi
if [ -n "$SCENARIOS_LOCAL_SRC" ]; then
  "${ADB[@]}" push "$SCENARIOS_LOCAL_SRC" "$SCENARIOS_ARG" >/dev/null
fi
NORM_OPTS=""
[ -n "$NORMALIZE_OPT" ] && NORM_OPTS="$NORM_OPTS --normalize=$NORMALIZE_OPT"
[ -n "$BLACKLIST_OPT" ] && NORM_OPTS="$NORM_OPTS --blacklist=$BLACKLIST_OPT"
[ -n "$STEPS_LOG_OPT" ] && NORM_OPTS="$NORM_OPTS --steps-log=$STEPS_LOG_OPT"
[ -n "$STEPS_LOG_SAMPLE_OPT" ] && NORM_OPTS="$NORM_OPTS --steps-log-sample=$STEPS_LOG_SAMPLE_OPT"
[ -n "$STEPS_LOG_MAX_KB_OPT" ] && NORM_OPTS="$NORM_OPTS --steps-log-max-kb=$STEPS_LOG_MAX_KB_OPT"
SCENARIO_OPTS=""
if [ -n "$SCENARIOS_LOCAL_SRC" ]; then
  SCENARIO_OPTS=" --scenarios=$SCENARIOS_ARG --scenario-interval-steps=$SCENARIO_INTERVAL"
  if [ -n "$SCENARIO_IDS" ]; then
    SCENARIO_OPTS="$SCENARIO_OPTS --scenario-ids=$SCENARIO_IDS"
  fi
  if [ -n "$SCENARIO_REPORT_DEV" ]; then
    SCENARIO_OPTS="$SCENARIO_OPTS --scenario-report=$SCENARIO_REPORT_DEV"
  fi
fi

# 预授权副屏相关应用的可运行时权限（避免权限弹窗阻塞遍历；不支持/已固定权限的项忽略）
"${ADB[@]}" shell "for pkg in $CAMERA_PKG $SHELL_PKG; do for perm in android.permission.CAMERA android.permission.RECORD_AUDIO android.permission.READ_MEDIA_IMAGES android.permission.READ_MEDIA_VIDEO android.permission.READ_EXTERNAL_STORAGE android.permission.WRITE_EXTERNAL_STORAGE android.permission.ACCESS_FINE_LOCATION android.permission.POST_NOTIFICATIONS; do pm grant \$pkg \$perm 2>/dev/null; done; done; true" >/dev/null 2>&1 || true

CP="$CTL"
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
if [ -n "$SLEEP_SETTING" ]; then
  "${ADB[@]}" shell settings put system "$SLEEP_SETTING" 0
fi

# 唤醒副屏（HonorExternalDisplay REAR_GESTURE_KEY / KEYCODE_U）
"${ADB[@]}" shell "CLASSPATH=$CTL app_process /system/bin ControlMonkey --wake-only --profile=$PROFILE_ARG --display-id=$DISPLAY_ID --camera-pkg=$CAMERA_PKG" >/dev/null

st=""
for _ in $(seq 1 20); do
  st=$("${ADB[@]}" shell "cmd display get-displays 2>/dev/null | grep -E 'Display id $DISPLAY_ID([^0-9]|$)' | grep -oE 'state [A-Z]+' | head -1" | tr -d '\r')
  [ "$st" = "state ON" ] && break
  sleep 0.5
done
if [ "$st" != "state ON" ]; then
  echo "副屏未能唤醒（state=$st）" >&2
  exit 1
fi

# 清理上次可能残留的注入触点
"${ADB[@]}" shell "input -d $DISPLAY_ID motionevent CANCEL $CANCEL_X $CANCEL_Y" >/dev/null 2>&1 || true

# 清理本轮一次性产物；按参数分别保留 transitions.txt / coverage.json（兼容 replay-load 与 coverage-load 独立组合）
"${ADB[@]}" shell "mkdir -p /data/local/tmp/ControlMonkey; rm -rf /data/local/tmp/ControlMonkey/pages; rm -f /data/local/tmp/ControlMonkey/summary.json /data/local/tmp/ControlMonkey/dialogs.json /data/local/tmp/ControlMonkey/steps.jsonl /data/local/tmp/ControlMonkey/scenario_report.json; [ $REPLAY_LOAD = 0 ] && rm -f /data/local/tmp/ControlMonkey/transitions.txt; [ $COVERAGE_LOAD = 0 ] && rm -f /data/local/tmp/ControlMonkey/coverage.json; true" >/dev/null 2>&1 || true

echo "---- 副屏 $st; ControlMonkey steps=$STEPS throttle=${THROTTLE}ms gesture=${GEST}% seed=$SEED runtime=${RT}min depth=$DEPTH decider=$DECIDER thr=${CLICK_VISIT}/${CLICK_TRIED}/${SCROLL_GATE} sat=$SAT_STEPS budget=$PAGE_BUDGET replay=$REPLAY load=$REPLAY_LOAD emptyRetry=$EMPTY_RETRY covLoad=$COVERAGE_LOAD covSave=$COVERAGE_SAVE$NORM_OPTS$SCENARIO_OPTS ----"
set +e
"${ADB[@]}" shell "CLASSPATH=$CP app_process /system/bin ControlMonkey --profile=$PROFILE_ARG --display-id=$DISPLAY_ID --camera-pkg=$CAMERA_PKG --steps=$STEPS --throttle-ms=$THROTTLE --gesture-pct=$GEST --seed=$SEED --runtime-min=$RT --depth=$DEPTH --decider=$DECIDER --click-visit=$CLICK_VISIT --click-tried=$CLICK_TRIED --scroll-gate-pct=$SCROLL_GATE --sat-steps=$SAT_STEPS --page-budget=$PAGE_BUDGET --replay=$REPLAY_ARG --replay-load=$REPLAY_LOAD --empty-retry=$EMPTY_RETRY --coverage-load=$COVERAGE_LOAD --coverage-save=$COVERAGE_SAVE$NORM_OPTS$SCENARIO_OPTS"
rc=$?
set -e

# 结束再清理一次残留触点
"${ADB[@]}" shell "input -d $DISPLAY_ID motionevent CANCEL $CANCEL_X $CANCEL_Y" >/dev/null 2>&1 || true
exit $rc
