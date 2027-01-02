#!/usr/bin/env bash
# P4-M4 归一化 heuristic vs fastbot 长跑 A/B 运行器
# 每轮先复位副屏到封面屏（关闭相机/预览/壁纸选择器、恢复电池、清触点、唤醒由 run_control 完成）；
# fastbot 组默认每轮前删除 /sdcard/fastbot_<model>.fbm 做冷启动公平对比（--fastbot-model-reset=off 可复用模型）。
# 原始日志与 summary 保存在 gitignored logs/ 或指定主机目录；Fastbot 工件只在本地/设备，不入库。
#
# 用法:
#   ./scripts/run_ab_d2.sh [--steps=500] [--throttle-ms=200] [--seeds=20261225,20261226,31415926,27182818]
#       [--modes=heuristic,fastbot] [--out-dir=logs/ab_p4m4_TIMESTAMP] [--gesture-pct=15] [--depth=12]
#       [--replay=legacy|off|auto] [--normalize=on|off] [--blacklist=on|off]
#       [--coverage-load=on|off] [--coverage-save=on|off]
#       [--steps-log=on|off] [--steps-log-sample=N] [--steps-log-max-kb=N]
#       [--fastbot-model-reset=on|off] [--fastbot-model=MODEL]
#       [--profile=mly_lx2|FILE] [--display-id=N] [--camera-pkg=PKG] [--dry-run]
# 说明: --fastbot-model 仅用于指定 reset_device 清理的 /sdcard/fastbot_<MODEL>.fbm 模型名；
#       引擎决策仍读取 profile 的 fastbot.model（默认 mly_lx2.properties，自定义 profile 可覆盖）。
# 输出:
#   <out-dir>/<mode>_seed<seed>.log        每轮完整引擎输出（含 SUMMARY/PAGES/elem）
#   <out-dir>/summary-<mode>-seed<seed>.json  从设备拉取的 summary.json
#   <out-dir>/runs.tsv                     每轮指标汇总
#   <out-dir>/unions.tsv                   每组跨种子元素/页面标签并集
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

STEPS=500; THROTTLE=200; GESTURE=15; DEPTH=12; SEED_LIST="20261225,20261226,31415926,27182818"
MODES="heuristic,fastbot"; OUT_DIR=""; DRY_RUN=0
REPLAY=legacy; NORMALIZE=on; BLACKLIST=on; COVERAGE_LOAD=off; COVERAGE_SAVE=on
STEPS_LOG=on; STEPS_LOG_SAMPLE=1; STEPS_LOG_MAX_KB=8192
FB_MODEL_RESET=on; FB_MODEL=""; PROFILE=mly_lx2
DISPLAY_ID_CLI=""; CAMERA_PKG_CLI=""

for a in "$@"; do
  case "$a" in
    --steps=*) STEPS="${a#*=}" ;;
    --throttle-ms=*|--throttle=*) THROTTLE="${a#*=}" ;;
    --gesture-pct=*) GESTURE="${a#*=}" ;;
    --depth=*) DEPTH="${a#*=}" ;;
    --seeds=*) SEED_LIST="${a#*=}" ;;
    --modes=*) MODES="${a#*=}" ;;
    --out-dir=*) OUT_DIR="${a#*=}"; [ -n "$OUT_DIR" ] || { echo "--out-dir 不能为空" >&2; exit 2; } ;;
    --replay=*) REPLAY="${a#*=}"; case "$REPLAY" in off|legacy|auto) ;; *) echo "无效 --replay=$REPLAY（off|legacy|auto）" >&2; exit 2 ;; esac ;;
    --normalize=*) NORMALIZE="${a#*=}"; case "$NORMALIZE" in on|off|1|0|true|false) ;; *) echo "无效 --normalize=$NORMALIZE" >&2; exit 2 ;; esac ;;
    --blacklist=*) BLACKLIST="${a#*=}"; case "$BLACKLIST" in on|off|1|0|true|false) ;; *) echo "无效 --blacklist=$BLACKLIST" >&2; exit 2 ;; esac ;;
    --coverage-load=*) COVERAGE_LOAD="${a#*=}"; case "$COVERAGE_LOAD" in on|off|1|0|true|false) ;; *) echo "无效 --coverage-load=$COVERAGE_LOAD" >&2; exit 2 ;; esac ;;
    --coverage-save=*) COVERAGE_SAVE="${a#*=}"; case "$COVERAGE_SAVE" in on|off|1|0|true|false) ;; *) echo "无效 --coverage-save=$COVERAGE_SAVE" >&2; exit 2 ;; esac ;;
    --steps-log=*) STEPS_LOG="${a#*=}"; case "$STEPS_LOG" in on|off|1|0|true|false) ;; *) echo "无效 --steps-log=$STEPS_LOG" >&2; exit 2 ;; esac ;;
    --steps-log-sample=*) STEPS_LOG_SAMPLE="${a#*=}"; case "$STEPS_LOG_SAMPLE" in ''|*[!0-9]*|0) echo "无效 --steps-log-sample=$STEPS_LOG_SAMPLE" >&2; exit 2 ;; esac ;;
    --steps-log-max-kb=*) STEPS_LOG_MAX_KB="${a#*=}"; case "$STEPS_LOG_MAX_KB" in ''|*[!0-9]*|0) echo "无效 --steps-log-max-kb=$STEPS_LOG_MAX_KB" >&2; exit 2 ;; esac ;;
    --fastbot-model-reset=*) FB_MODEL_RESET="${a#*=}"; case "$FB_MODEL_RESET" in on|off|1|0|true|false) ;; *) echo "无效 --fastbot-model-reset=$FB_MODEL_RESET" >&2; exit 2 ;; esac ;;
    --fastbot-model=*) FB_MODEL="${a#*=}"; [ -n "$FB_MODEL" ] || { echo "--fastbot-model 不能为空" >&2; exit 2; }; case "$FB_MODEL" in *[!A-Za-z0-9_.-]*) echo "无效 --fastbot-model=$FB_MODEL" >&2; exit 2 ;; esac ;;
    --profile=*) PROFILE="${a#*=}"; [ -n "$PROFILE" ] || { echo "--profile 不能为空" >&2; exit 2; } ;;
    --display-id=*) DISPLAY_ID_CLI="${a#*=}"; case "$DISPLAY_ID_CLI" in ''|*[!0-9]*) echo "无效 --display-id=$DISPLAY_ID_CLI" >&2; exit 2 ;; esac ;;
    --camera-pkg=*) CAMERA_PKG_CLI="${a#*=}"; [ -n "$CAMERA_PKG_CLI" ] || { echo "--camera-pkg 不能为空" >&2; exit 2; } ;;
    --dry-run) DRY_RUN=1 ;;
    --help|-h) sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
    --*=*) echo "未知命名参数: $a" >&2; exit 2 ;;
    *) echo "不支持位置参数: $a（请使用 --key=value）" >&2; exit 2 ;;
  esac
done

case "$STEPS" in ''|*[!0-9]*|0) echo "无效 --steps=$STEPS（需 >0）" >&2; exit 2 ;; esac
case "$THROTTLE" in ''|*[!0-9]*) echo "无效 --throttle-ms=$THROTTLE" >&2; exit 2 ;; esac
case "$GESTURE" in ''|*[!0-9]*) echo "无效 --gesture-pct=$GESTURE" >&2; exit 2 ;; esac
case "$DEPTH" in ''|*[!0-9]*) echo "无效 --depth=$DEPTH" >&2; exit 2 ;; esac
[ -n "$SEED_LIST" ] || { echo "--seeds 不能为空" >&2; exit 2; }
case "$SEED_LIST" in *[!0-9,-]*) echo "无效 --seeds=$SEED_LIST" >&2; exit 2 ;; esac
case "$MODES" in *heuristic*|*fastbot*) ;; *) echo "无效 --modes=$MODES（heuristic|fastbot）" >&2; exit 2 ;; esac
case "$MODES" in *[!a-z,]*) echo "无效 --modes=$MODES（heuristic|fastbot）" >&2; exit 2 ;; esac

IFS=',' read -r -a _modes <<< "$MODES"
SEEN_MODES=","
for m in "${_modes[@]}"; do
  case "$m" in heuristic|fastbot) ;; *) echo "无效 --modes 项: $m" >&2; exit 2 ;; esac
  case "$SEEN_MODES" in *",$m,"*) echo "重复 --modes 项: $m" >&2; exit 2 ;; esac
  SEEN_MODES="$SEEN_MODES$m,"
done
IFS=',' read -r -a _seeds <<< "$SEED_LIST"
[ "${#_seeds[@]}" -gt 0 ] || { echo "--seeds 不能为空" >&2; exit 2; }
for sd in "${_seeds[@]}"; do
  if ! printf '%s' "$sd" | grep -Eq '^-?[0-9]+$'; then
    echo "无效 seed: $sd" >&2
    exit 2
  fi
done

# profile 解析（与 run_control 一致：先加载默认 mly_lx2.properties，再叠加自定义稀疏 profile）
CM_DISPLAY_ID=""; CM_WIDTH=""; CM_HEIGHT=""; CM_CAMERA_PKG=""; CM_SHELL_PKG=""
CM_SLEEP_SETTING=""; CM_CANCEL_X=""; CM_CANCEL_Y=""
_DEFAULT_PROFILE_FILE="$ROOT/profiles/mly_lx2.properties"
if ! cm_profile_apply_file "$_DEFAULT_PROFILE_FILE"; then
  echo "缺少默认 profile 文件: $_DEFAULT_PROFILE_FILE" >&2
  exit 2
fi
if [ "$PROFILE" != "mly_lx2" ]; then
  if [ ! -f "$PROFILE" ]; then
    echo "profile 需为内置 mly_lx2 或本地 properties 文件: $PROFILE" >&2
    exit 2
  fi
  cm_profile_apply_file "$PROFILE" || true
fi
DISPLAY_ID="${DISPLAY_ID_CLI:-$CM_DISPLAY_ID}"
CAMERA_PKG="${CAMERA_PKG_CLI:-$CM_CAMERA_PKG}"
SHELL_PKG="$CM_SHELL_PKG"
CANCEL_X="$CM_CANCEL_X"; CANCEL_Y="$CM_CANCEL_Y"
if [ -z "$FB_MODEL" ]; then
  FB_MODEL="$(sed -n 's/^[[:space:]]*fastbot\.model[[:space:]]*=[[:space:]]*//p' "$_DEFAULT_PROFILE_FILE" | tr -d ' \t\r' | tail -1)"
  [ -n "$FB_MODEL" ] || FB_MODEL="externaldisplay_d2"
  if [ "$PROFILE" != "mly_lx2" ]; then
    _CUSTOM_MODEL="$(sed -n 's/^[[:space:]]*fastbot\.model[[:space:]]*=[[:space:]]*//p' "$PROFILE" | tr -d ' \t\r' | tail -1)"
    if [ -n "$_CUSTOM_MODEL" ]; then
      FB_MODEL="$_CUSTOM_MODEL"
    fi
  fi
fi
case "$FB_MODEL" in
  ''|*[!A-Za-z0-9_.-]*) echo "无效 fastbot model: $FB_MODEL（来自 profile/--fastbot-model）" >&2; exit 2 ;;
esac
if [ -z "$OUT_DIR" ]; then
  OUT_DIR="$ROOT/logs/ab_p4m4_$(date +%Y%m%d_%H%M%S)"
fi

if [ "$DRY_RUN" = "1" ]; then
  echo "AB_DRY_RUN steps=$STEPS throttle_ms=$THROTTLE gesture_pct=$GESTURE depth=$DEPTH replay=$REPLAY normalize=$NORMALIZE blacklist=$BLACKLIST"
  echo "AB_DRY_RUN out_dir=$OUT_DIR display_id=$DISPLAY_ID camera_pkg=$CAMERA_PKG shell_pkg=$SHELL_PKG cancel=${CANCEL_X},${CANCEL_Y} fastbot_model=$FB_MODEL fastbot_model_reset=$FB_MODEL_RESET"
  for m in "${_modes[@]}"; do
    for sd in "${_seeds[@]}"; do
      echo "AB_RUN mode=$m seed=$sd log=$OUT_DIR/${m}_seed${sd}.log summary=$OUT_DIR/summary-${m}-seed${sd}.json"
    done
  done
  exit 0
fi

# 设备选择（与 run_control 相同的 display id 数字边界匹配）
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

mkdir -p "$OUT_DIR"

reset_device() {
  local clear_model="$1"
  "${ADB[@]}" shell "am force-stop $CAMERA_PKG; am broadcast -a com.android.externaldisplay.action.CAMERA_PREVIEW_CLOSE -p $SHELL_PKG >/dev/null 2>&1; am broadcast -a com.android.externaldisplay.action.WALLPAPER_PICKER_CLOSE -p $SHELL_PKG >/dev/null 2>&1; cmd battery reset; input -d $DISPLAY_ID keyevent KEYCODE_BACK; input -d $DISPLAY_ID motionevent CANCEL $CANCEL_X $CANCEL_Y; true" >/dev/null 2>&1 || true
  if [ "$clear_model" = "1" ]; then
    "${ADB[@]}" shell "rm -f /sdcard/fastbot_${FB_MODEL}.fbm" >/dev/null 2>&1 || true
  fi
  sleep 1
}

jget() {
  local file="$1" key="$2"
  grep -Eo "\"${key}\":-?[0-9]+" "$file" 2>/dev/null | head -1 | cut -d: -f2 || true
}

TSV="$OUT_DIR/runs.tsv"
printf 'mode\tseed\tsteps\tok\tfail\tempty\tuniqueNodes\tpages\trawUniqueNodes\trawPages\tactions\tvalid\tsaturated\tfbCalls\tfbHandled\tfbFallback\tfbClick\tfbLong\tfbScroll\tfbBack\tfbHitRid\tfbHitDesc\tfbHitCls\tfbMiss\trc\n' > "$TSV"
ANY_FAIL=0
for m in "${_modes[@]}"; do
  for sd in "${_seeds[@]}"; do
    log="$OUT_DIR/${m}_seed${sd}.log"
    sj="$OUT_DIR/summary-${m}-seed${sd}.json"
    rm -f "$sj"
    clear_model=0
    if [ "$m" = "fastbot" ]; then
      case "$FB_MODEL_RESET" in on|1|true) clear_model=1 ;; esac
    fi
    echo "==== AB run mode=$m seed=$sd steps=$STEPS ===="
    reset_device "$clear_model"
    set +e
    "$ROOT/scripts/run_control_d2.sh" "--profile=$PROFILE" "--display-id=$DISPLAY_ID" \
      "--camera-pkg=$CAMERA_PKG" "--steps=$STEPS" "--throttle-ms=$THROTTLE" \
      "--gesture-pct=$GESTURE" "--depth=$DEPTH" "--seed=$sd" "--decider=$m" \
      "--replay=$REPLAY" "--replay-load=0" "--coverage-load=$COVERAGE_LOAD" \
      "--coverage-save=$COVERAGE_SAVE" "--normalize=$NORMALIZE" "--blacklist=$BLACKLIST" \
      "--steps-log=$STEPS_LOG" "--steps-log-sample=$STEPS_LOG_SAMPLE" \
      "--steps-log-max-kb=$STEPS_LOG_MAX_KB" > "$log" 2>&1
    rc=$?
    set -e
    if ! "${ADB[@]}" pull /data/local/tmp/ControlMonkey/summary.json "$sj" >/dev/null 2>&1; then
      echo "AB warning: summary pull failed mode=$m seed=$sd rc=$rc" >&2
      ANY_FAIL=1
    fi
    if [ "$rc" -ne 0 ]; then ANY_FAIL=1; fi
    echo "AB done mode=$m seed=$sd rc=$rc summary=$sj"
    if [ -f "$sj" ]; then
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$m" "$sd" "$(jget "$sj" steps)" "$(jget "$sj" ok)" "$(jget "$sj" fail)" "$(jget "$sj" empty)" \
        "$(jget "$sj" uniqueNodes)" "$(jget "$sj" pages)" "$(jget "$sj" rawUniqueNodes)" "$(jget "$sj" rawPages)" \
        "$(jget "$sj" actions)" "$(jget "$sj" valid)" "$(jget "$sj" saturated)" \
        "$(jget "$sj" calls)" "$(jget "$sj" handled)" "$(jget "$sj" fallback)" \
        "$(jget "$sj" click)" "$(jget "$sj" longClick)" "$(jget "$sj" scroll)" "$(jget "$sj" back)" \
        "$(jget "$sj" rid)" "$(jget "$sj" desc)" "$(jget "$sj" cls)" "$(jget "$sj" miss)" "$rc" >> "$TSV"
    fi
  done
done

UNIONS="$OUT_DIR/unions.tsv"
printf 'mode\tunionElements\tunionPages\n' > "$UNIONS"
for m in "${_modes[@]}"; do
  all_el="$(mktemp)"
  all_pg="$(mktemp)"
  for sd in "${_seeds[@]}"; do
    f="$OUT_DIR/${m}_seed${sd}.log"
    [ -f "$f" ] || continue
    tr -d '\r' < "$f" | sed -n 's/^  elem: //p' | sed 's/ x[0-9]*$//' >> "$all_el"
    tr -d '\r' < "$f" | sed -n 's/^  page#[0-9]*: //p' >> "$all_pg"
  done
  ue=$(sort -u "$all_el" | wc -l | tr -d ' ')
  up=$(sort -u "$all_pg" | wc -l | tr -d ' ')
  rm -f "$all_el" "$all_pg"
  printf '%s\t%s\t%s\n' "$m" "$ue" "$up" >> "$UNIONS"
done

echo "---- AB runs ($TSV) ----"
cat "$TSV"
echo "---- AB unions ($UNIONS) ----"
cat "$UNIONS"
exit "$ANY_FAIL"
