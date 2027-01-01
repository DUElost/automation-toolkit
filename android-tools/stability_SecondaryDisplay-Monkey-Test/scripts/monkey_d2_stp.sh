#!/usr/bin/env bash
# STP / AIMonkey 兼容包装入口（P3-M3b）：映射 STP 参数 -> ControlMonkey 命名参数
# 自动推送 dex/profile/scenarios、预授权、运行、拉取产物、平台优先 incident 报告，统一退出码/日志/result.json
#
# 用法:
#   ./scripts/monkey_d2_stp.sh [--dry-run] [--run-id=ID] [--out-dir=HOST_DIR]
#       [--steps=N|-s N] [--duration-min=N|--runtime-min=N] [--seed=N] [--decider=heuristic|fastbot]
#       [--profile=mly_lx2|FILE] [--events=none|default|FILE] [--events-mode=solo|concurrent]
#       [--scenario-ids=a,b] [--scenario-interval-steps=N]
#       [--throttle-ms=N] [--gesture-pct=N] [--depth=N] [--replay=off|legacy|auto] [--empty-retry=N]
#       [--device=SERIAL] [--full-syslogs] [--no-incident]
# 环境变量默认: STP_STEPS STP_DURATION_MIN STP_SEED STP_DECIDER STP_PROFILE STP_EVENTS
#              STP_EVENTS_MODE STP_THROTTLE_MS STP_GESTURE_PCT STP_DEPTH STP_REPLAY
#              STP_EMPTY_RETRY STP_SCENARIO_IDS STP_SCENARIO_INTERVAL STP_REPORT_DIR STP_DEVICE
# 默认: steps=200; 显式 --duration-min=N 且未指定 steps 时 steps=0（按时间跑）；
#       events=none；events 启用时 events-mode 默认 concurrent（可显式 solo 固定场景集）
# 退出码: 0=pass/no_issue/expected_transition; 1=controlmonkey_anomaly/candidate 或引擎失败；
#         2=参数/配置错误; 3=设备/adb/采集环境错误; 4=confirmed_platform_defect/confirmed_defect
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
# shellcheck source=../tools/toolchain.sh
source "$ROOT/tools/toolchain.sh"
# shellcheck source=../tools/profile.sh
source "$ROOT/tools/profile.sh"
ADB_BIN="${ADB_BIN:-adb}"
ARTIFACT_DIR=/data/local/tmp/ControlMonkey

RUN_ID="stp-$(date +%Y%m%d-%H%M%S)-$$"
OUT_DIR="${STP_REPORT_DIR:-}"
DRY_RUN=0
FULL_SYSLOGS=0
INCIDENT_ENABLED=1
DEVICE="${STP_DEVICE:-${ANDROID_SERIAL:-}}"
PROFILE="${STP_PROFILE:-mly_lx2}"
STEPS="${STP_STEPS:-200}"; STEPS_SET=0; [ -n "${STP_STEPS:-}" ] && STEPS_SET=1
RUNTIME_MIN="${STP_DURATION_MIN:-0}"; RUNTIME_SET=0; [ -n "${STP_DURATION_MIN:-}" ] && RUNTIME_SET=1
THROTTLE="${STP_THROTTLE_MS:-500}"
GEST="${STP_GESTURE_PCT:-20}"
DEPTH="${STP_DEPTH:-12}"
SEED="${STP_SEED:-0}"
DECIDER="${STP_DECIDER:-heuristic}"
REPLAY_OPT="${STP_REPLAY:-}"
EMPTY_RETRY="${STP_EMPTY_RETRY:-2}"
EVENTS_IN="${STP_EVENTS:-none}"
EVENTS_MODE_IN="${STP_EVENTS_MODE:-}"
SCENARIO_IDS="${STP_SCENARIO_IDS:-}"
SCENARIO_INTERVAL="${STP_SCENARIO_INTERVAL:-10}"
DISPLAY_ID_CLI=""; CAMERA_PKG_CLI=""

usage() {
  sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'
}

die() {
  echo "[StpWrapper] ERROR: $*" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  a="$1"
  case "$a" in
    --dry-run) DRY_RUN=1 ;;
    --full-syslogs) FULL_SYSLOGS=1 ;;
    --no-incident) INCIDENT_ENABLED=0 ;;
    --run-id=*) RUN_ID="${a#*=}"; [ -n "$RUN_ID" ] || die "--run-id 不能为空" ;;
    --run-id) [ $# -ge 2 ] || die "--run-id 缺少值"; RUN_ID="$2"; shift ;;
    --out-dir=*|--report-dir=*) OUT_DIR="${a#*=}" ;;
    --out-dir|--report-dir) [ $# -ge 2 ] || die "$a 缺少值"; OUT_DIR="$2"; shift ;;
    --steps=*|--monkey-steps=*|--total-steps=*) STEPS="${a#*=}"; STEPS_SET=1 ;;
    --steps|-s|--monkey-steps|--total-steps) [ $# -ge 2 ] || die "$a 缺少值"; STEPS="$2"; STEPS_SET=1; shift ;;
    --duration-min=*|--runtime-min=*|--minutes=*|--monkey-duration=*) RUNTIME_MIN="${a#*=}"; RUNTIME_SET=1 ;;
    --duration-min|--runtime-min|--minutes|--monkey-duration) [ $# -ge 2 ] || die "$a 缺少值"; RUNTIME_MIN="$2"; RUNTIME_SET=1; shift ;;
    --seed=*|-r) if [ "$a" = "-r" ]; then [ $# -ge 2 ] || die "-r 缺少值"; SEED="$2"; shift; else SEED="${a#*=}"; fi ;;
    --seed) [ $# -ge 2 ] || die "--seed 缺少值"; SEED="$2"; shift ;;
    --decider=*|--ai=*) DECIDER="${a#*=}" ;;
    --decider|--ai) [ $# -ge 2 ] || die "$a 缺少值"; DECIDER="$2"; shift ;;
    --profile=*) PROFILE="${a#*=}"; [ -n "$PROFILE" ] || die "--profile 不能为空" ;;
    --profile) [ $# -ge 2 ] || die "--profile 缺少值"; PROFILE="$2"; [ -n "$PROFILE" ] || die "--profile 不能为空"; shift ;;
    --events=*|--scenarios=*) EVENTS_IN="${a#*=}" ;;
    --events|--scenarios) [ $# -ge 2 ] || die "$a 缺少值"; EVENTS_IN="$2"; shift ;;
    --events-mode=*) EVENTS_MODE_IN="${a#*=}" ;;
    --events-mode) [ $# -ge 2 ] || die "--events-mode 缺少值"; EVENTS_MODE_IN="$2"; shift ;;
    --scenario-ids=*) SCENARIO_IDS="${a#*=}" ;;
    --scenario-ids) [ $# -ge 2 ] || die "--scenario-ids 缺少值"; SCENARIO_IDS="$2"; shift ;;
    --scenario-interval-steps=*) SCENARIO_INTERVAL="${a#*=}" ;;
    --scenario-interval-steps) [ $# -ge 2 ] || die "--scenario-interval-steps 缺少值"; SCENARIO_INTERVAL="$2"; shift ;;
    --throttle-ms=*|--throttle=*) THROTTLE="${a#*=}" ;;
    --throttle-ms|--throttle|-t) [ $# -ge 2 ] || die "$a 缺少值"; THROTTLE="$2"; shift ;;
    --gesture-pct=*) GEST="${a#*=}" ;;
    --gesture-pct) [ $# -ge 2 ] || die "--gesture-pct 缺少值"; GEST="$2"; shift ;;
    --depth=*) DEPTH="${a#*=}" ;;
    --depth) [ $# -ge 2 ] || die "--depth 缺少值"; DEPTH="$2"; shift ;;
    --replay=*) REPLAY_OPT="${a#*=}" ;;
    --replay) [ $# -ge 2 ] || die "--replay 缺少值"; REPLAY_OPT="$2"; shift ;;
    --empty-retry=*) EMPTY_RETRY="${a#*=}" ;;
    --empty-retry) [ $# -ge 2 ] || die "--empty-retry 缺少值"; EMPTY_RETRY="$2"; shift ;;
    --device=*|--serial=*) DEVICE="${a#*=}" ;;
    --device|--serial|-d) [ $# -ge 2 ] || die "$a 缺少值"; DEVICE="$2"; shift ;;
    --display-id=*) DISPLAY_ID_CLI="${a#*=}"; [ -n "$DISPLAY_ID_CLI" ] || die "--display-id 不能为空" ;;
    --display-id) [ $# -ge 2 ] || die "--display-id 缺少值"; DISPLAY_ID_CLI="$2"; [ -n "$DISPLAY_ID_CLI" ] || die "--display-id 不能为空"; shift ;;
    --camera-pkg=*) CAMERA_PKG_CLI="${a#*=}"; [ -n "$CAMERA_PKG_CLI" ] || die "--camera-pkg 不能为空" ;;
    --camera-pkg) [ $# -ge 2 ] || die "--camera-pkg 缺少值"; CAMERA_PKG_CLI="$2"; [ -n "$CAMERA_PKG_CLI" ] || die "--camera-pkg 不能为空"; shift ;;
    --help|-h) usage; exit 0 ;;
    --*) die "未知参数: $a" ;;
    *) die "不支持位置参数: $a（请使用 --key=value 或 STP_* 环境变量）" ;;
  esac
  shift
done

# 参数校验与规范化
case "$RUN_ID" in *[!A-Za-z0-9_.-]*|*..*) die "无效 --run-id=$RUN_ID" ;; esac
case "$STEPS" in ''|*[!0-9]*) die "无效 --steps=$STEPS" ;; esac
case "$RUNTIME_MIN" in ''|*[!0-9]*) die "无效 --duration-min=$RUNTIME_MIN" ;; esac
case "$THROTTLE" in ''|*[!0-9]*) die "无效 --throttle-ms=$THROTTLE" ;; esac
case "$GEST" in ''|*[!0-9]*) die "无效 --gesture-pct=$GEST" ;; esac
case "$DEPTH" in ''|*[!0-9]*) die "无效 --depth=$DEPTH" ;; esac
case "$SEED" in
  ''|-) die "无效 --seed=$SEED" ;;
  -*) _seed_num="${SEED#-}" ;;
  *) _seed_num="$SEED" ;;
esac
case "$_seed_num" in ''|*[!0-9]*) die "无效 --seed=$SEED" ;; esac
if [ -n "$DISPLAY_ID_CLI" ]; then
  case "$DISPLAY_ID_CLI" in *[!0-9]*) die "无效 --display-id=$DISPLAY_ID_CLI（需非负整数）" ;; esac
fi
case "$EMPTY_RETRY" in ''|*[!0-9]*) die "无效 --empty-retry=$EMPTY_RETRY" ;; esac
case "$SCENARIO_INTERVAL" in ''|*[!0-9]*) die "无效 --scenario-interval-steps=$SCENARIO_INTERVAL" ;; esac
[ "$SCENARIO_INTERVAL" -gt 0 ] || die "--scenario-interval-steps 需 > 0"
case "$DECIDER" in heuristic|fastbot) ;; *) die "无效 --decider=$DECIDER（heuristic|fastbot）" ;; esac
if [ -n "$REPLAY_OPT" ]; then
  case "$REPLAY_OPT" in off|legacy|auto) ;; *) die "无效 --replay=$REPLAY_OPT（off|legacy|auto）" ;; esac
fi
if [ -n "$SCENARIO_IDS" ]; then
  case "$SCENARIO_IDS" in *[!A-Za-z0-9_,.-]*|*..*) die "无效 --scenario-ids=$SCENARIO_IDS" ;; esac
fi
if [ "$RUNTIME_SET" = "1" ] && [ "$RUNTIME_MIN" -gt 0 ] && [ "$STEPS_SET" = "0" ]; then
  STEPS=0
fi
EVENTS=none
EVENTS_REPORT=none
case "$EVENTS_IN" in
  ""|none|off|0) EVENTS=none ;;
  default) EVENTS="$ROOT/scenarios/mly_lx2.json"; EVENTS_REPORT="scenarios/mly_lx2.json" ;;
  *) EVENTS="$EVENTS_IN"; EVENTS_REPORT="$EVENTS_IN" ;;
esac
if [ "$EVENTS" != "none" ]; then
  [ -f "$EVENTS" ] || die "events 文件不存在: $EVENTS"
  if [ -z "$EVENTS_MODE_IN" ]; then
    EVENTS_MODE=concurrent
  else
    EVENTS_MODE="$EVENTS_MODE_IN"
  fi
  case "$EVENTS_MODE" in solo|concurrent) ;; *) die "无效 --events-mode=$EVENTS_MODE（solo|concurrent）" ;; esac
  EVENTS_KIND="scenarios"
else
  EVENTS_MODE="none"
  EVENTS_KIND="engine"
fi
if [ "$EVENTS" = "none" ] || [ "$EVENTS_MODE" != "solo" ]; then
  if [ "$STEPS" -le 0 ] && [ "$RUNTIME_MIN" -le 0 ]; then
    die "steps<=0 时必须提供 --duration-min>0"
  fi
fi

# profile 解析（与 run_control/run_scenarios 一致）
CM_DISPLAY_ID=""; CM_WIDTH=""; CM_HEIGHT=""; CM_CAMERA_PKG=""; CM_SHELL_PKG=""
CM_SLEEP_SETTING=""; CM_CANCEL_X=""; CM_CANCEL_Y=""
if ! cm_profile_apply_file "$ROOT/profiles/mly_lx2.properties"; then
  die "缺少默认 profile 文件: $ROOT/profiles/mly_lx2.properties"
fi
PROFILE_NAME=mly_lx2
if [ "$PROFILE" != "mly_lx2" ]; then
  [ -f "$PROFILE" ] || die "profile 需为内置 mly_lx2 或本地 properties 文件: $PROFILE"
  cm_profile_apply_file "$PROFILE" || die "无法读取 profile: $PROFILE"
  PROFILE_NAME="$(basename "$PROFILE")"
fi
DISPLAY_ID="${DISPLAY_ID_CLI:-$CM_DISPLAY_ID}"
CAMERA_PKG="${CAMERA_PKG_CLI:-$CM_CAMERA_PKG}"
SHELL_PKG="$CM_SHELL_PKG"
if [ -z "$DISPLAY_ID" ] || [ -z "$CAMERA_PKG" ]; then
  die "profile 缺少 display.id 或 camera.pkg"
fi
if [ -z "$OUT_DIR" ]; then
  OUT_DIR="$ROOT/logs/stp/$RUN_ID"
fi
case "$OUT_DIR" in "/"|"") die "无效 out-dir: $OUT_DIR" ;; esac
RUN_LOG="$OUT_DIR/run.log"

# 构造子脚本命令（dry-run 与实跑共用）
if [ "$EVENTS" = "none" ]; then
  RUN_CMD=("$ROOT/scripts/run_control_d2.sh" "--profile=$PROFILE"
    "--display-id=$DISPLAY_ID" "--camera-pkg=$CAMERA_PKG"
    "--steps=$STEPS" "--runtime-min=$RUNTIME_MIN" "--throttle-ms=$THROTTLE"
    "--gesture-pct=$GEST" "--depth=$DEPTH" "--seed=$SEED"
    "--decider=$DECIDER" "--empty-retry=$EMPTY_RETRY")
  [ -n "$REPLAY_OPT" ] && RUN_CMD+=("--replay=$REPLAY_OPT")
else
  RUN_CMD=("$ROOT/scripts/run_scenarios_d2.sh" "--profile=$PROFILE"
    "--display-id=$DISPLAY_ID" "--camera-pkg=$CAMERA_PKG"
    "--catalog=$EVENTS" "--mode=$EVENTS_MODE" "--report=$OUT_DIR/scenario_report.json"
    "--steps=$STEPS" "--runtime-min=$RUNTIME_MIN" "--throttle-ms=$THROTTLE"
    "--gesture-pct=$GEST" "--depth=$DEPTH" "--seed=$SEED"
    "--decider=$DECIDER" "--empty-retry=$EMPTY_RETRY"
    "--scenario-interval-steps=$SCENARIO_INTERVAL")
  [ -n "$SCENARIO_IDS" ] && RUN_CMD+=("--scenario-ids=$SCENARIO_IDS")
  [ -n "$REPLAY_OPT" ] && RUN_CMD+=("--replay=$REPLAY_OPT")
fi

cmd_text() {
  printf '%q ' "$@"
}

if [ "$DRY_RUN" = "1" ]; then
  echo "[StpWrapper] dry_run=1 run_id=$RUN_ID profile=$PROFILE profile_name=$PROFILE_NAME display_id=$DISPLAY_ID camera_pkg=$CAMERA_PKG"
  echo "[StpWrapper] mapped steps=$STEPS runtime_min=$RUNTIME_MIN throttle_ms=$THROTTLE gesture_pct=$GEST depth=$DEPTH seed=$SEED decider=$DECIDER replay=${REPLAY_OPT:-<default>} empty_retry=$EMPTY_RETRY"
  echo "[StpWrapper] events=$EVENTS events_mode=$EVENTS_MODE scenario_ids=${SCENARIO_IDS:-<all>} interval_steps=$SCENARIO_INTERVAL out_dir=$OUT_DIR incident=$INCIDENT_ENABLED full_syslogs=$FULL_SYSLOGS"
  echo "[StpWrapper] command=$(cmd_text "${RUN_CMD[@]}")"
  if [ "$EVENTS" != "none" ] && [ "$EVENTS_MODE" = "solo" ]; then
    echo "[StpWrapper] note: events_mode=solo runs fixed scenarios; steps/runtime-min/seed/decider are not used in solo mode"
  fi
  echo "STP_DRY_RUN run_id=$RUN_ID profile=$PROFILE events=$EVENTS events_mode=$EVENTS_MODE steps=$STEPS runtime_min=$RUNTIME_MIN seed=$SEED decider=$DECIDER"
  echo "STP_RESULT run_id=$RUN_ID status=dry_run verdict=none exit_code=0 report_dir=$OUT_DIR"
  exit 0
fi

# 设备选择（export 供子脚本与采集器复用）
if [ -n "$DEVICE" ]; then
  ANDROID_SERIAL="$DEVICE"
else
  _devs=$("$ADB_BIN" devices | awk 'NR>1 && $2=="device"{print $1}')
  _n=$(printf '%s\n' "$_devs" | grep -c . || true)
  if [ "$_n" -eq 0 ]; then echo "[StpWrapper] ERROR: 未发现已连接设备" >&2; exit 3; fi
  if [ "$_n" -eq 1 ]; then
    ANDROID_SERIAL="$_devs"
  else
    for d in $_devs; do
      if "$ADB_BIN" -s "$d" shell "cmd display get-displays 2>/dev/null" 2>/dev/null | grep -qE "Display id ${DISPLAY_ID}([^0-9]|\$)"; then
        ANDROID_SERIAL="$d"; break
      fi
    done
    if [ -z "${ANDROID_SERIAL:-}" ]; then
      echo "[StpWrapper] ERROR: 未找到带 Display $DISPLAY_ID 的设备（可用 --device 或 ANDROID_SERIAL 指定）" >&2
      exit 3
    fi
  fi
fi
export ANDROID_SERIAL
ADB=("$ADB_BIN" -s "$ANDROID_SERIAL")
if ! "${ADB[@]}" get-state >/dev/null 2>&1; then
  echo "[StpWrapper] ERROR: 设备不可用: $ANDROID_SERIAL" >&2
  exit 3
fi
mkdir -p "$OUT_DIR" "$ROOT/logs"
rm -rf "$OUT_DIR/incident" "$OUT_DIR/artifacts" "$OUT_DIR/scenario_report.json" "$OUT_DIR/result.json"
: > "$RUN_LOG"
log() { printf '[StpWrapper] %s\n' "$*" | tee -a "$RUN_LOG"; }

NOW_DEV=$("${ADB[@]}" shell "date +%s" 2>/dev/null | tr -d '\r')
case "$NOW_DEV" in ''|*[!0-9]*) RUN_START_EPOCH=$(date +%s) ;; *) RUN_START_EPOCH="$NOW_DEV" ;; esac

log "run_id=$RUN_ID profile=$PROFILE($PROFILE_NAME) display_id=$DISPLAY_ID device=$ANDROID_SERIAL"
log "mapped steps=$STEPS runtime_min=$RUNTIME_MIN throttle_ms=$THROTTLE gesture_pct=$GEST depth=$DEPTH seed=$SEED decider=$DECIDER replay=${REPLAY_OPT:-<default>} empty_retry=$EMPTY_RETRY"
log "events=$EVENTS events_mode=$EVENTS_MODE scenario_ids=${SCENARIO_IDS:-<all>} interval_steps=$SCENARIO_INTERVAL out_dir=$OUT_DIR"
log "command=$(cmd_text "${RUN_CMD[@]}")"

set +e
CM_AUTO_INCIDENT=0 "${RUN_CMD[@]}" 2>&1 | tee -a "$RUN_LOG"
RUN_RC=${PIPESTATUS[0]}
set -e
log "child_exit=$RUN_RC"

# 拉取 ControlMonkey 产物到 out/artifacts
ARTIFACTS_DIR="$OUT_DIR/artifacts"
mkdir -p "$ARTIFACTS_DIR/pages"
for f in summary.json dialogs.json transitions.txt scenario_report.json coverage.json steps.jsonl; do
  if "${ADB[@]}" shell "[ -f $ARTIFACT_DIR/$f ]" >/dev/null 2>&1; then
    "${ADB[@]}" pull "$ARTIFACT_DIR/$f" "$ARTIFACTS_DIR/$f" >/dev/null 2>&1 || true
  fi
done
_page_names=$("${ADB[@]}" shell "ls $ARTIFACT_DIR/pages 2>/dev/null" | tr -d '\r' || true)
for p in $_page_names; do
  case "$p" in *[!A-Za-z0-9_.-]*) continue ;; esac
  "${ADB[@]}" pull "$ARTIFACT_DIR/pages/$p" "$ARTIFACTS_DIR/pages/$p" >/dev/null 2>&1 || true
done

# 平台优先 incident 采集（默认开启；失败不覆盖原始错误，最终按 verdict 统一退出码）
INCIDENT_RC=0
if [ "$INCIDENT_ENABLED" = "1" ]; then
  TRIGGER="stp_${EVENTS_KIND}"
  [ "$RUN_RC" -ne 0 ] && TRIGGER="stp_${EVENTS_KIND}_failure"
  COLLECT_ARGS=("$ROOT/scripts/collect_incident_d2.sh" "--trigger=$TRIGGER" "--id=$RUN_ID"
    "--out-dir=$OUT_DIR/incident" "--profile=$PROFILE" "--display-id=$DISPLAY_ID"
    "--camera-pkg=$CAMERA_PKG" "--artifact-dir=$ARTIFACT_DIR"
    "--steps-log=$RUN_LOG" "--since-epoch=$RUN_START_EPOCH")
  [ "$FULL_SYSLOGS" = "1" ] && COLLECT_ARGS+=("--full-syslogs")
  log "collecting_incident trigger=$TRIGGER"
  set +e
  "${COLLECT_ARGS[@]}" 2>&1 | tee -a "$RUN_LOG"
  INCIDENT_RC=${PIPESTATUS[0]}
  set -e
  log "incident_exit=$INCIDENT_RC"
fi

VERDICT="none"
if [ "$INCIDENT_ENABLED" = "1" ] && [ "$INCIDENT_RC" -eq 0 ] && [ -f "$OUT_DIR/incident/incident.json" ]; then
  VERDICT=$(sed -n 's/.*"verdict":"\([^"]*\)".*/\1/p' "$OUT_DIR/incident/incident.json" | head -1)
  [ -n "$VERDICT" ] || VERDICT="none"
fi

if [ "$RUN_RC" -eq 2 ]; then
  EXIT_CODE=2; STATUS=config_error
elif [ "$INCIDENT_ENABLED" = "1" ] && { [ "$INCIDENT_RC" -ne 0 ] || [ ! -f "$OUT_DIR/incident/incident.json" ]; }; then
  EXIT_CODE=3; STATUS=incident_error
elif [ "$VERDICT" = "confirmed_platform_defect" ] || [ "$VERDICT" = "confirmed_defect" ]; then
  EXIT_CODE=4; STATUS=defect
elif [ "$RUN_RC" -ne 0 ] || [ "$VERDICT" = "controlmonkey_anomaly" ] || [ "$VERDICT" = "anomaly_candidate" ]; then
  EXIT_CODE=1; STATUS=fail
else
  EXIT_CODE=0; STATUS=pass
fi

jesc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr '\n' ' '; }
EVENTS_JSON="$EVENTS_REPORT"
cat > "$OUT_DIR/result.json" <<JSON
{
  "schema": 1,
  "run_id": "$(jesc "$RUN_ID")",
  "status": "$(jesc "$STATUS")",
  "exit_code": $EXIT_CODE,
  "profile": "$(jesc "$PROFILE_NAME")",
  "display_id": $DISPLAY_ID,
  "decider": "$(jesc "$DECIDER")",
  "steps": $STEPS,
  "runtime_min": $RUNTIME_MIN,
  "throttle_ms": $THROTTLE,
  "gesture_pct": $GEST,
  "depth": $DEPTH,
  "seed": $SEED,
  "events": "$(jesc "$EVENTS_JSON")",
  "events_mode": "$(jesc "$EVENTS_MODE")",
  "scenario_ids": "$(jesc "$SCENARIO_IDS")",
  "scenario_interval_steps": $SCENARIO_INTERVAL,
  "run_rc": $RUN_RC,
  "incident_rc": $INCIDENT_RC,
  "verdict": "$(jesc "$VERDICT")",
  "run_log": "run.log",
  "artifacts_dir": "artifacts",
  "incident_dir": "$( [ "$INCIDENT_ENABLED" = "1" ] && printf 'incident' || printf '' )",
  "incident_report": "$( [ "$INCIDENT_ENABLED" = "1" ] && printf 'incident/report.md' || printf '' )",
  "out_dir": "$(jesc "$OUT_DIR")"
}
JSON

log "verdict=$VERDICT status=$STATUS exit_code=$EXIT_CODE artifacts=$ARTIFACTS_DIR incident=$OUT_DIR/incident"
log "STP_RESULT run_id=$RUN_ID status=$STATUS verdict=$VERDICT exit_code=$EXIT_CODE report_dir=$OUT_DIR"
exit $EXIT_CODE
