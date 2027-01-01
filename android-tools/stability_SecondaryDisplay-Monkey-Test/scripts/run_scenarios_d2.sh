#!/usr/bin/env bash
# 副屏外部事件场景运行器（P3-M1）
# 模式 A(默认 solo): reset -> inject -> observe -> cleanup -> 恢复基线，逐场景独立运行并产出 scenario_report.json
# 模式 B(concurrent): 与 ControlMonkey 并发，在指定步数间隔注入场景（委托 run_control_d2.sh --scenarios）
#
# 用法:
#   ./scripts/run_scenarios_d2.sh [--catalog=FILE] [--scenario-ids=a,b] [--profile=mly_lx2|FILE]
#       [--display-id=N] [--camera-pkg=PKG] [--report=HOST_PATH]
#       [--mode=solo|concurrent] [--steps=N] [--throttle-ms=MS] [--seed=N]
#       [--decider=heuristic|fastbot] [--scenario-interval-steps=N]
#       [--runtime-min=MIN] [--gesture-pct=N] [--depth=N] [--replay=off|legacy|auto] [--empty-retry=N]
#       [--normalize=on|off] [--blacklist=on|off] [--coverage-load=on|off] [--coverage-save=on|off]
#       [--steps-log=on|off] [--steps-log-sample=N] [--steps-log-max-kb=N]
# 默认: catalog=scenarios/mly_lx2.json profile=mly_lx2 mode=solo report=logs/scenario_report.json
#       concurrent 默认 steps=85 throttle=500 seed=0 decider=heuristic interval=10（覆盖全部 8 场景）
# 说明:
#  - 引擎/dex 与 catalog 自动推送设备端；scenario_report.json 拉取到 --report（logs/ 已 gitignore）
#  - 场景 cleanup 必须包含恢复操作；脚本退出时额外执行电池 reset / 触点 CANCEL / 预览与壁纸选择器 close 兜底
#  - concurrent + heuristic 默认向 run_control_d2.sh 追加 --replay=off（如需回放请直接调 run_control_d2.sh）
#  - 原始日志与报告不入库，仓库仅保存脱敏证据摘要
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
CAT_DEV=/data/local/tmp/ControlMonkey-scenarios.json
REPORT_DEV=/data/local/tmp/ControlMonkey/scenario_report.json

CATALOG="$ROOT/scenarios/mly_lx2.json"
PROFILE=mly_lx2
DISPLAY_ID_CLI=""; CAMERA_PKG_CLI=""
SCENARIO_IDS=""
MODE=solo
REPORT="$ROOT/logs/scenario_report.json"
STEPS=85; THROTTLE=500; SEED=0; DECIDER=heuristic; INTERVAL=10
RUNTIME_MIN=0; GEST=20; DEPTH=12; REPLAY_OPT=""; EMPTY_RETRY=2
NORMALIZE_OPT=""; BLACKLIST_OPT=""
COVERAGE_LOAD_OPT=""; COVERAGE_SAVE_OPT=""
STEPS_LOG_OPT=""; STEPS_LOG_SAMPLE_OPT=""; STEPS_LOG_MAX_KB_OPT=""
PROFILE_LOCAL_SRC=""; PROFILE_ARG=mly_lx2
DISPLAY_ID=""; CAMERA_PKG=""; SHELL_PKG=""; SLEEP_SETTING=""; CANCEL_X=""; CANCEL_Y=""

for a in "$@"; do
  case "$a" in
    --catalog=*) CATALOG="${a#*=}"; [ -n "$CATALOG" ] || { echo "--catalog 不能为空" >&2; exit 2; } ;;
    --scenario-ids=*)
      SCENARIO_IDS="${a#*=}"
      [ -n "$SCENARIO_IDS" ] || { echo "--scenario-ids 不能为空" >&2; exit 2; }
      case "$SCENARIO_IDS" in *[!A-Za-z0-9_,.-]*) echo "无效 --scenario-ids=$SCENARIO_IDS" >&2; exit 2 ;; esac
      ;;
    --profile=*) PROFILE="${a#*=}"; [ -n "$PROFILE" ] || { echo "--profile 不能为空" >&2; exit 2; } ;;
    --display-id=*)
      DISPLAY_ID_CLI="${a#*=}"
      [ -n "$DISPLAY_ID_CLI" ] || { echo "--display-id 不能为空" >&2; exit 2; }
      case "$DISPLAY_ID_CLI" in *[!0-9]*) echo "无效 --display-id=$DISPLAY_ID_CLI（需非负整数）" >&2; exit 2 ;; esac
      ;;
    --camera-pkg=*) CAMERA_PKG_CLI="${a#*=}"; [ -n "$CAMERA_PKG_CLI" ] || { echo "--camera-pkg 不能为空" >&2; exit 2; } ;;
    --report=*) REPORT="${a#*=}"; [ -n "$REPORT" ] || { echo "--report 不能为空" >&2; exit 2; } ;;
    --mode=*) MODE="${a#*=}"; ;;
    --steps=*) STEPS="${a#*=}" ;;
    --throttle-ms=*) THROTTLE="${a#*=}" ;;
    --seed=*) SEED="${a#*=}" ;;
    --decider=*) DECIDER="${a#*=}" ;;
    --scenario-interval-steps=*) INTERVAL="${a#*=}" ;;
    --runtime-min=*)
      RUNTIME_MIN="${a#*=}"
      case "$RUNTIME_MIN" in ''|*[!0-9]*) echo "无效 --runtime-min=$RUNTIME_MIN" >&2; exit 2 ;; esac
      ;;
    --gesture-pct=*) GEST="${a#*=}" ;;
    --depth=*) DEPTH="${a#*=}" ;;
    --replay=*)
      REPLAY_OPT="${a#*=}"
      case "$REPLAY_OPT" in off|legacy|auto) ;; *) echo "无效 --replay=$REPLAY_OPT（可选 off|legacy|auto）" >&2; exit 2 ;; esac
      ;;
    --empty-retry=*) EMPTY_RETRY="${a#*=}" ;;
    --normalize=*) NORMALIZE_OPT="${a#*=}"; case "$NORMALIZE_OPT" in on|off|1|0|true|false|ON|OFF|TRUE|FALSE) ;; *) echo "无效 --normalize=$NORMALIZE_OPT" >&2; exit 2 ;; esac ;;
    --blacklist=*) BLACKLIST_OPT="${a#*=}"; case "$BLACKLIST_OPT" in on|off|1|0|true|false|ON|OFF|TRUE|FALSE) ;; *) echo "无效 --blacklist=$BLACKLIST_OPT" >&2; exit 2 ;; esac ;;
    --coverage-load=*) COVERAGE_LOAD_OPT="${a#*=}"; case "$COVERAGE_LOAD_OPT" in on|off|1|0|true|false|ON|OFF|TRUE|FALSE) ;; *) echo "无效 --coverage-load=$COVERAGE_LOAD_OPT" >&2; exit 2 ;; esac ;;
    --coverage-save=*) COVERAGE_SAVE_OPT="${a#*=}"; case "$COVERAGE_SAVE_OPT" in on|off|1|0|true|false|ON|OFF|TRUE|FALSE) ;; *) echo "无效 --coverage-save=$COVERAGE_SAVE_OPT" >&2; exit 2 ;; esac ;;
    --steps-log=*) STEPS_LOG_OPT="${a#*=}"; case "$STEPS_LOG_OPT" in on|off|1|0|true|false|ON|OFF|TRUE|FALSE) ;; *) echo "无效 --steps-log=$STEPS_LOG_OPT" >&2; exit 2 ;; esac ;;
    --steps-log-sample=*) STEPS_LOG_SAMPLE_OPT="${a#*=}"; case "$STEPS_LOG_SAMPLE_OPT" in ''|*[!0-9]*|0) echo "无效 --steps-log-sample=$STEPS_LOG_SAMPLE_OPT" >&2; exit 2 ;; esac ;;
    --steps-log-max-kb=*) STEPS_LOG_MAX_KB_OPT="${a#*=}"; case "$STEPS_LOG_MAX_KB_OPT" in ''|*[!0-9]*|0) echo "无效 --steps-log-max-kb=$STEPS_LOG_MAX_KB_OPT" >&2; exit 2 ;; esac ;;
    --help|-h)
      sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    --*) echo "未知参数: $a" >&2; exit 2 ;;
    *) echo "不支持位置参数: $a（请使用 --key=value）" >&2; exit 2 ;;
  esac
done
case "$MODE" in solo|concurrent) ;; *) echo "无效 --mode=$MODE（可选 solo|concurrent）" >&2; exit 2 ;; esac
case "$INTERVAL" in ''|*[!0-9]*) echo "无效 --scenario-interval-steps=$INTERVAL" >&2; exit 2 ;; esac
[ "$INTERVAL" -gt 0 ] || { echo "--scenario-interval-steps 需 > 0" >&2; exit 2; }
[ -f "$CATALOG" ] || { echo "catalog 文件不存在: $CATALOG" >&2; exit 2; }

# profile 解析（与 run_control_d2.sh 一致：默认读取 mly_lx2.properties；本地文件推送）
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

# 设备选择（按 display id 数字边界匹配，兼容多设备）
if [ -z "${ANDROID_SERIAL:-}" ]; then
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
export ANDROID_SERIAL
ADB=("$ADB_BIN" -s "$ANDROID_SERIAL")

cleanup_safety() {
  "${ADB[@]}" shell "input -d $DISPLAY_ID motionevent CANCEL $CANCEL_X $CANCEL_Y; cmd battery reset; am broadcast -a com.android.externaldisplay.action.CAMERA_PREVIEW_CLOSE -p $SHELL_PKG >/dev/null 2>&1; am broadcast -a com.android.externaldisplay.action.WALLPAPER_PICKER_CLOSE -p $SHELL_PKG >/dev/null 2>&1" >/dev/null 2>&1 || true
}
trap cleanup_safety EXIT

"${ADB[@]}" get-state >/dev/null
REPORT_DIR="$(dirname "$REPORT")"
mkdir -p "$REPORT_DIR"
RUN_LOG="$ROOT/logs/scenarios_last.log"
mkdir -p "$ROOT/logs"

_md5_local() {
  if command -v md5sum >/dev/null 2>&1; then md5sum "$1" | awk '{print $1}'
  elif command -v md5 >/dev/null 2>&1; then md5 -q "$1"
  fi
}
src="$ROOT/bin/ControlMonkey.dex"
[ -f "$src" ] || { echo "缺少本地 dex: $src" >&2; exit 1; }
lh=$(_md5_local "$src" || true)
rh=$("${ADB[@]}" shell "if command -v md5sum >/dev/null 2>&1; then md5sum $CTL 2>/dev/null | awk '{print \$1}'; elif command -v md5 >/dev/null 2>&1; then md5 $CTL 2>/dev/null | awk '{print \$1}'; fi" 2>/dev/null | tr -d '\r' || true)
if [ -z "$lh" ] || [ "$lh" != "$rh" ]; then
  "${ADB[@]}" push "$src" "$CTL" >/dev/null
fi
"${ADB[@]}" push "$CATALOG" "$CAT_DEV" >/dev/null
if [ -n "$PROFILE_LOCAL_SRC" ]; then
  "${ADB[@]}" push "$PROFILE_LOCAL_SRC" "$PROFILE_ARG" >/dev/null
fi
if [ -n "$SLEEP_SETTING" ]; then
  "${ADB[@]}" shell settings put system "$SLEEP_SETTING" 0 >/dev/null
fi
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
"${ADB[@]}" shell "input -d $DISPLAY_ID motionevent CANCEL $CANCEL_X $CANCEL_Y" >/dev/null 2>&1 || true
# 预授权副屏相关应用运行权限（与 run_control_d2.sh 一致）
"${ADB[@]}" shell "for pkg in $CAMERA_PKG $SHELL_PKG; do for perm in android.permission.CAMERA android.permission.RECORD_AUDIO android.permission.READ_MEDIA_IMAGES android.permission.READ_MEDIA_VIDEO android.permission.READ_EXTERNAL_STORAGE android.permission.WRITE_EXTERNAL_STORAGE android.permission.ACCESS_FINE_LOCATION android.permission.POST_NOTIFICATIONS; do pm grant \$pkg \$perm 2>/dev/null; done; done; true" >/dev/null 2>&1 || true
NORM_OPTS=""
[ -n "$NORMALIZE_OPT" ] && NORM_OPTS="$NORM_OPTS --normalize=$NORMALIZE_OPT"
[ -n "$BLACKLIST_OPT" ] && NORM_OPTS="$NORM_OPTS --blacklist=$BLACKLIST_OPT"

if [ "$MODE" = "solo" ]; then
  rm -f "$REPORT"
  "${ADB[@]}" shell "rm -f $REPORT_DEV" >/dev/null 2>&1 || true
  IDS_OPT=""
  if [ -n "$SCENARIO_IDS" ]; then
    IDS_OPT=" --scenario-ids=$SCENARIO_IDS"
  fi
  echo "---- Scenario mode=A catalog=$(basename "$CATALOG") profile=$PROFILE_ARG display=$DISPLAY_ID ----"
  _dev_now=$("${ADB[@]}" shell "date +%s" 2>/dev/null | tr -d '\r')
  case "$_dev_now" in ''|*[!0-9]*) RUN_START_EPOCH=$(date +%s) ;; *) RUN_START_EPOCH="$_dev_now" ;; esac
  set +e
  "${ADB[@]}" shell "CLASSPATH=$CTL app_process /system/bin controlmonkey.ScenarioDevice --profile=$PROFILE_ARG --display-id=$DISPLAY_ID --camera-pkg=$CAMERA_PKG --scenarios=$CAT_DEV --scenario-report=$REPORT_DEV$NORM_OPTS$IDS_OPT" 2>&1 | tee "$RUN_LOG"
  rc=${PIPESTATUS[0]}
  set -e
else
  RUN_ARGS=("$ROOT/scripts/run_control_d2.sh" "--profile=$PROFILE" "--display-id=$DISPLAY_ID"
    "--camera-pkg=$CAMERA_PKG" "--steps=$STEPS" "--runtime-min=$RUNTIME_MIN"
    "--throttle-ms=$THROTTLE" "--gesture-pct=$GEST" "--depth=$DEPTH" "--seed=$SEED"
    "--decider=$DECIDER" "--empty-retry=$EMPTY_RETRY"
    "--scenarios=$CATALOG" "--scenario-interval-steps=$INTERVAL")
  if [ -n "$SCENARIO_IDS" ]; then
    RUN_ARGS+=("--scenario-ids=$SCENARIO_IDS")
  fi
  if [ -n "$REPLAY_OPT" ]; then
    RUN_ARGS+=("--replay=$REPLAY_OPT")
  elif [ "$DECIDER" = "heuristic" ]; then
    RUN_ARGS+=("--replay=off")
  fi
  [ -n "$NORMALIZE_OPT" ] && RUN_ARGS+=("--normalize=$NORMALIZE_OPT")
  [ -n "$BLACKLIST_OPT" ] && RUN_ARGS+=("--blacklist=$BLACKLIST_OPT")
  [ -n "$COVERAGE_LOAD_OPT" ] && RUN_ARGS+=("--coverage-load=$COVERAGE_LOAD_OPT")
  [ -n "$COVERAGE_SAVE_OPT" ] && RUN_ARGS+=("--coverage-save=$COVERAGE_SAVE_OPT")
  [ -n "$STEPS_LOG_OPT" ] && RUN_ARGS+=("--steps-log=$STEPS_LOG_OPT")
  [ -n "$STEPS_LOG_SAMPLE_OPT" ] && RUN_ARGS+=("--steps-log-sample=$STEPS_LOG_SAMPLE_OPT")
  [ -n "$STEPS_LOG_MAX_KB_OPT" ] && RUN_ARGS+=("--steps-log-max-kb=$STEPS_LOG_MAX_KB_OPT")
  echo "---- Scenario mode=B catalog=$(basename "$CATALOG") interval=$INTERVAL steps=$STEPS ----"
  rm -f "$REPORT"
  _dev_now=$("${ADB[@]}" shell "date +%s" 2>/dev/null | tr -d '\r')
  case "$_dev_now" in ''|*[!0-9]*) RUN_START_EPOCH=$(date +%s) ;; *) RUN_START_EPOCH="$_dev_now" ;; esac
  set +e
  "${RUN_ARGS[@]}" 2>&1 | tee "$RUN_LOG"
  rc=${PIPESTATUS[0]}
  set -e
fi

if "${ADB[@]}" shell "[ -f $REPORT_DEV ]" >/dev/null 2>&1; then
  "${ADB[@]}" pull "$REPORT_DEV" "$REPORT" >/dev/null
  echo "[scenarios] report: $REPORT"
else
  echo "[scenarios] device report not found: $REPORT_DEV" >&2
  if [ "$rc" -eq 0 ]; then rc=1; fi
fi
if [ "$rc" -ne 0 ] && [ "${CM_AUTO_INCIDENT:-1}" != "0" ]; then
  echo "[scenarios] failure detected (rc=$rc); collecting incident..."
  set +e
  "$ROOT/scripts/collect_incident_d2.sh" --trigger=scenario_failure \
    --profile="$PROFILE" --display-id="$DISPLAY_ID" --camera-pkg="$CAMERA_PKG" \
    --steps-log="$RUN_LOG" --since-epoch="${RUN_START_EPOCH:-0}" || true
  set -e
fi
exit $rc
