#!/usr/bin/env bash
# 副屏异常现场采集与归因（P3-M3a）
# 采集 logcat(crash/events/main) / dumpsys(activity/display/input) / ps / display 状态 /
# tombstones 快照 / ControlMonkey 产物(summary、dialogs、pages、transitions、scenario_report) /
# 可选最近步骤日志，调用宿主 IncidentCli 生成 incident.json + report.md（原始日志留在 logs/）。
#
# 用法:
#   ./scripts/collect_incident_d2.sh [--trigger=manual] [--id=ID] [--out-dir=HOST_DIR]
#       [--profile=mly_lx2|FILE] [--display-id=N] [--camera-pkg=PKG]
#       [--artifact-dir=/data/local/tmp/ControlMonkey] [--steps-log=HOST_LOG]
#       [--tombstones-before=HOST_FILE] [--since-epoch=SEC] [--full-syslogs]
# 默认: out-dir=logs/incidents/<id>；id 自动为 incident-<YYYYmmdd-HHMMSS>
# 平台优先: 检测到 MTK AEE / SPRD Uniview 时只采集窗口内平台事件引用与 ControlMonkey 上下文/状态，
#           不重复 dump logcat main/events/dumpsys；平台未知或 --full-syslogs 时才采集原始 logcat/dumpsys。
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
TRIGGER=manual
PROFILE=mly_lx2
DISPLAY_ID_CLI=""; CAMERA_PKG_CLI=""
INCIDENT_ID=""; OUT_DIR=""
ARTIFACT_DIR=/data/local/tmp/ControlMonkey
STEPS_LOG=""; TOMB_BEFORE=""
FULL_SYSLOGS=0
SINCE_EPOCH=""
DISPLAY_ID=""; CAMERA_PKG=""; SHELL_PKG=""

for a in "$@"; do
  case "$a" in
    --trigger=*) TRIGGER="${a#*=}"; [ -n "$TRIGGER" ] || { echo "--trigger 不能为空" >&2; exit 2; }; case "$TRIGGER" in *[!A-Za-z0-9_.-]*) echo "无效 --trigger=$TRIGGER" >&2; exit 2 ;; esac ;;
    --id=*)
      INCIDENT_ID="${a#*=}"
      [ -n "$INCIDENT_ID" ] || { echo "--id 不能为空" >&2; exit 2; }
      case "$INCIDENT_ID" in *[!A-Za-z0-9_.-]*|*..*) echo "无效 --id=$INCIDENT_ID" >&2; exit 2 ;; esac
      ;;
    --out-dir=*) OUT_DIR="${a#*=}"; [ -n "$OUT_DIR" ] || { echo "--out-dir 不能为空" >&2; exit 2; } ;;
    --profile=*) PROFILE="${a#*=}"; [ -n "$PROFILE" ] || { echo "--profile 不能为空" >&2; exit 2; } ;;
    --display-id=*)
      DISPLAY_ID_CLI="${a#*=}"
      [ -n "$DISPLAY_ID_CLI" ] || { echo "--display-id 不能为空" >&2; exit 2; }
      case "$DISPLAY_ID_CLI" in *[!0-9]*) echo "无效 --display-id=$DISPLAY_ID_CLI" >&2; exit 2 ;; esac
      ;;
    --camera-pkg=*) CAMERA_PKG_CLI="${a#*=}"; [ -n "$CAMERA_PKG_CLI" ] || { echo "--camera-pkg 不能为空" >&2; exit 2; } ;;
    --artifact-dir=*) ARTIFACT_DIR="${a#*=}"; [ -n "$ARTIFACT_DIR" ] || { echo "--artifact-dir 不能为空" >&2; exit 2; } ;;
    --steps-log=*) STEPS_LOG="${a#*=}"; [ -f "$STEPS_LOG" ] || { echo "steps-log 文件不存在: $STEPS_LOG" >&2; exit 2; } ;;
    --tombstones-before=*) TOMB_BEFORE="${a#*=}"; [ -f "$TOMB_BEFORE" ] || { echo "tombstones-before 文件不存在: $TOMB_BEFORE" >&2; exit 2; } ;;
    --since-epoch=*)
      SINCE_EPOCH="${a#*=}"
      case "$SINCE_EPOCH" in ''|*[!0-9]*) echo "无效 --since-epoch=$SINCE_EPOCH" >&2; exit 2 ;; esac
      ;;
    --full-syslogs) FULL_SYSLOGS=1 ;;
    --full-syslogs=*) case "${a#*=}" in 1|true|on) FULL_SYSLOGS=1 ;; 0|false|off) FULL_SYSLOGS=0 ;; *) echo "无效 --full-syslogs=${a#*=}" >&2; exit 2 ;; esac ;;
    --help|-h)
      sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    --*) echo "未知参数: $a" >&2; exit 2 ;;
    *) echo "不支持位置参数: $a" >&2; exit 2 ;;
  esac
done

# profile 解析
CM_DISPLAY_ID=""; CM_WIDTH=""; CM_HEIGHT=""; CM_CAMERA_PKG=""; CM_SHELL_PKG=""
CM_SLEEP_SETTING=""; CM_CANCEL_X=""; CM_CANCEL_Y=""
if ! cm_profile_apply_file "$ROOT/profiles/mly_lx2.properties"; then
  echo "缺少默认 profile 文件: $ROOT/profiles/mly_lx2.properties" >&2
  exit 2
fi
PROFILE_SRC="$ROOT/profiles/mly_lx2.properties"
PROFILE_NAME=mly_lx2
if [ "$PROFILE" != "mly_lx2" ]; then
  if [ ! -f "$PROFILE" ]; then
    echo "profile 需为内置 mly_lx2 或本地 properties 文件: $PROFILE" >&2
    exit 2
  fi
  cm_profile_apply_file "$PROFILE" || true
  PROFILE_SRC="$PROFILE"
  PROFILE_NAME="$(basename "$PROFILE")"
fi
DISPLAY_ID="${DISPLAY_ID_CLI:-$CM_DISPLAY_ID}"
CAMERA_PKG="${CAMERA_PKG_CLI:-$CM_CAMERA_PKG}"
SHELL_PKG="$CM_SHELL_PKG"

# 设备选择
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
"${ADB[@]}" get-state >/dev/null

if [ -z "$INCIDENT_ID" ]; then
  INCIDENT_ID="incident-$(date +%Y%m%d-%H%M%S)"
fi
if [ -z "$OUT_DIR" ]; then
  OUT_DIR="$ROOT/logs/incidents/$INCIDENT_ID"
fi
if [ -e "$OUT_DIR" ]; then
  echo "输出目录已存在: $OUT_DIR" >&2
  exit 2
fi
RAW="$OUT_DIR/raw"
mkdir -p "$RAW/controlmonkey/pages"

# 平台探测 + 测试窗口（用于筛选平台事件与 fallback 日志）
NOW_DEV=$("${ADB[@]}" shell "date +%s" 2>/dev/null | tr -d '\r')
case "$NOW_DEV" in ''|*[!0-9]*) NOW_DEV=$(date +%s) ;; esac
if [ -z "$SINCE_EPOCH" ]; then
  SINCE_EPOCH=$(( NOW_DEV - 3600 ))
  [ "$SINCE_EPOCH" -ge 0 ] || SINCE_EPOCH=0
fi
PLATFORM=unknown
if "${ADB[@]}" shell "[ -d /data/ylog/uniview_exception ]" >/dev/null 2>&1; then
  PLATFORM=sprd_uniview
elif "${ADB[@]}" shell "[ -d /data/aee_exp ] || [ -d /data/vendor/aee_exp ] || [ -d /data/vendor/mtklog/aee_exp ] || [ -d /data/mtklog/aee_exp ]" >/dev/null 2>&1; then
  PLATFORM=mtk_aee
fi
printf 'platform=%s\nsince_epoch=%s\n' "$PLATFORM" "$SINCE_EPOCH" > "$RAW/platform.txt"

# 平台事件引用（只取窗口内 mtime 的元数据行：mtime|size|path，不复制大文件）
PLATFORM_PATHS="/data/anr /data/tombstones"
if [ "$PLATFORM" = "sprd_uniview" ]; then
  PLATFORM_PATHS="$PLATFORM_PATHS /data/ylog/uniview_exception /data/ylog/uniview_event"
elif [ "$PLATFORM" = "mtk_aee" ]; then
  PLATFORM_PATHS="$PLATFORM_PATHS /data/aee_exp /data/vendor/aee_exp /data/vendor/mtklog/aee_exp /data/mtklog/aee_exp"
fi
MINS=$(( (NOW_DEV - SINCE_EPOCH) / 60 + 1 ))
[ "$MINS" -lt 1 ] && MINS=1
"${ADB[@]}" shell "for d in $PLATFORM_PATHS; do [ -d \"\$d\" ] && find \"\$d\" -maxdepth 2 -type f -mmin -$MINS -exec stat -c '%Y|%s|%n' {} + 2>/dev/null; done | sort -t'|' -k1,1nr | head -100" > "$RAW/platform_events.txt" || true

# 平台优先：平台已知时不重复采集大体积 logcat/dumpsys；平台未知或 --full-syslogs 才采集 fallback
if [ "$PLATFORM" = "unknown" ] || [ "$FULL_SYSLOGS" = "1" ]; then
  "${ADB[@]}" shell "logcat -d -b crash -v threadtime 2>/dev/null" > "$RAW/logcat_crash.txt" || true
  "${ADB[@]}" shell "logcat -d -b events -v threadtime -t 800 2>/dev/null" > "$RAW/logcat_events.txt" || true
  "${ADB[@]}" shell "logcat -d -b main -v threadtime -t 800 2>/dev/null" > "$RAW/logcat_main.txt" || true
  "${ADB[@]}" shell "dumpsys activity activities 2>/dev/null" > "$RAW/dumpsys_activity.txt" || true
  "${ADB[@]}" shell "dumpsys display 2>/dev/null" > "$RAW/dumpsys_display.txt" || true
  "${ADB[@]}" shell "dumpsys input 2>/dev/null" > "$RAW/dumpsys_input.txt" || true
fi
# 轻量状态始终采集（ControlMonkey 功能判定所需）
"${ADB[@]}" shell "ps -A 2>/dev/null" > "$RAW/ps.txt" || true
"${ADB[@]}" shell "cmd display get-displays 2>/dev/null" > "$RAW/display_state.txt" || true
"${ADB[@]}" shell "ls -l /data/tombstones 2>/dev/null" > "$RAW/tombstones.txt" || true

# ControlMonkey 产物（不覆盖设备文件；按固定文件名拉取）
for f in summary.json dialogs.json transitions.txt scenario_report.json coverage.json steps.jsonl; do
  if "${ADB[@]}" shell "[ -f $ARTIFACT_DIR/$f ]" >/dev/null 2>&1; then
    "${ADB[@]}" pull "$ARTIFACT_DIR/$f" "$RAW/controlmonkey/$f" >/dev/null 2>&1 || true
  fi
done
_page_names=$("${ADB[@]}" shell "ls $ARTIFACT_DIR/pages 2>/dev/null" | tr -d '\r' || true)
for p in $_page_names; do
  case "$p" in *[!A-Za-z0-9_.-]*) continue ;; esac
  "${ADB[@]}" pull "$ARTIFACT_DIR/pages/$p" "$RAW/controlmonkey/pages/$p" >/dev/null 2>&1 || true
done
cp "$PROFILE_SRC" "$RAW/profile.properties" 2>/dev/null || true

if [ -n "$STEPS_LOG" ]; then
  tail -n 200 "$STEPS_LOG" > "$RAW/recent_steps.log" || true
fi

# tombstones 基线：按设备+profile 隔离；首次采集建立基线不误报旧文件，后续或 --tombstones-before 做增量比对
SAFE_KEY=$(printf '%s_%s' "$ANDROID_SERIAL" "$PROFILE_NAME" | tr -cd 'A-Za-z0-9_.-')
BASELINE="$ROOT/logs/incidents/.tombstones_baseline_${SAFE_KEY}.txt"
mkdir -p "$ROOT/logs/incidents"
if [ -n "$TOMB_BEFORE" ]; then
  cp "$TOMB_BEFORE" "$RAW/tombstones_before.txt"
else
  if [ -f "$BASELINE" ]; then
    cp "$BASELINE" "$RAW/tombstones_before.txt"
  else
    cp "$RAW/tombstones.txt" "$RAW/tombstones_before.txt"
  fi
  cp "$RAW/tombstones.txt" "$BASELINE"
fi

# 编译并运行纯 Java 归因 CLI（仅依赖 Json + Incident* 纯逻辑类）
if [ -z "${JAVAC:-}" ] || [ -z "${JAVA:-}" ]; then
  echo "缺少 JDK（JAVAC/JAVA），无法运行归因分析" >&2
  exit 1
fi
CLASSES="$(mktemp -d "${TMPDIR:-/tmp}/controlmonkey_incident.XXXXXX")"
cleanup_classes() {
  rm -rf "$CLASSES"
}
trap cleanup_classes EXIT
"$JAVAC" -d "$CLASSES" \
  "$ROOT/src/java/controlmonkey/Json.java" \
  "$ROOT/src/java/controlmonkey/IncidentInput.java" \
  "$ROOT/src/java/controlmonkey/IncidentFinding.java" \
  "$ROOT/src/java/controlmonkey/IncidentAnalyzer.java" \
  "$ROOT/src/java/controlmonkey/IncidentReport.java" \
  "$ROOT/src/java/controlmonkey/IncidentPackager.java" \
  "$ROOT/src/java/controlmonkey/IncidentCli.java" \
  "$ROOT/src/java/controlmonkey/StepAnalyzer.java" \
  "$ROOT/src/java/controlmonkey/StepSummaryCli.java"

"$JAVA" -cp "$CLASSES" controlmonkey.IncidentCli \
  --raw="$RAW" --out="$OUT_DIR" --id="$INCIDENT_ID" --trigger="$TRIGGER" \
  --profile="$PROFILE_NAME" --display-id="$DISPLAY_ID" \
  --camera-pkg="$CAMERA_PKG" --shell-pkg="$SHELL_PKG" --since-epoch="$SINCE_EPOCH"

if [ -f "$RAW/controlmonkey/steps.jsonl" ]; then
  "$JAVA" -cp "$CLASSES" controlmonkey.StepSummaryCli \
    --steps="$RAW/controlmonkey/steps.jsonl" --coverage="$RAW/controlmonkey/coverage.json" \
    --out="$OUT_DIR/step_summary.json" --format=json --limit=50 || \
    echo "[incident] step_summary.json generation failed" >&2
  "$JAVA" -cp "$CLASSES" controlmonkey.StepSummaryCli \
    --steps="$RAW/controlmonkey/steps.jsonl" --coverage="$RAW/controlmonkey/coverage.json" \
    --out="$OUT_DIR/step_summary.txt" --format=text --limit=50 || \
    echo "[incident] step_summary.txt generation failed" >&2
fi

echo "[incident] dir: $OUT_DIR"
