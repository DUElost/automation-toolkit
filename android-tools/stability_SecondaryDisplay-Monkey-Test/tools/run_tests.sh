#!/usr/bin/env bash
# 运行 ControlMonkey 测试：
#   tools/run_tests.sh host   —— 宿主 JVM 纯逻辑测试（无需 Android SDK，CI 可跑）
#   tools/run_tests.sh device —— 构建 dex 并在已连接设备上运行 DeviceSelfTest（需 adb + 副屏设备）
#   tools/run_tests.sh e2e    —— 拉起副屏相机后运行 hardReset 真机 E2E（需 adb + 副屏设备）
#   tools/run_tests.sh scenario —— 运行模式 A 外部事件场景回归（scenarios/mly_lx2.json，需 adb + 副屏设备）
#   tools/run_tests.sh paths  —— 运行 P4-M4 DSL 定向 UI 路径回归（scenarios/mly_lx2_paths.json，需 adb + 副屏设备）
#   tools/run_tests.sh all    —— host + device
# 环境变量: JAVAC / JAVA / D8 / ANDROID_JAR / ANDROID_HOME / ANDROID_SERIAL
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
# shellcheck source=tools/toolchain.sh
source "$ROOT/tools/toolchain.sh"
# shellcheck source=tools/profile.sh
source "$ROOT/tools/profile.sh"
CM_DISPLAY_ID=""; CM_WIDTH=""; CM_HEIGHT=""; CM_CAMERA_PKG=""; CM_SHELL_PKG=""
CM_SLEEP_SETTING=""; CM_CANCEL_X=""; CM_CANCEL_Y=""
cm_profile_apply_file "$ROOT/profiles/mly_lx2.properties" || true
mode="${1:-host}"
ADB_CMD="${ADB_BIN:-adb}"
PROFILE_DISPLAY_ID="${PROFILE_DISPLAY_ID:-$CM_DISPLAY_ID}"
E2E_CAMERA_PKG="${E2E_CAMERA_PKG:-$CM_CAMERA_PKG}"
E2E_CANCEL_X="${E2E_CANCEL_X:-$CM_CANCEL_X}"
E2E_CANCEL_Y="${E2E_CANCEL_Y:-$CM_CANCEL_Y}"
if [ -z "${CM_WIDTH:-}" ] || [ -z "${CM_HEIGHT:-}" ]; then
  echo "[run_tests] missing display.width/display.height in profiles/mly_lx2.properties" >&2
  exit 2
fi
E2E_SWIPE_X1="${E2E_SWIPE_X1:-$(( CM_WIDTH * 10 / 100 ))}"
E2E_SWIPE_Y1="${E2E_SWIPE_Y1:-$(( CM_HEIGHT / 2 ))}"
E2E_SWIPE_X2="${E2E_SWIPE_X2:-$(( CM_WIDTH * 88 / 100 ))}"
E2E_SWIPE_Y2="${E2E_SWIPE_Y2:-$(( CM_HEIGHT / 2 ))}"
E2E_SWIPE_MS="${E2E_SWIPE_MS:-200}"
SLEEP_SETTING="${SLEEP_TIMEOUT_SETTING:-$CM_SLEEP_SETTING}"

PURE_SOURCES=(
  src/java/controlmonkey/Bounds.java
  src/java/controlmonkey/NodeInfo.java
  src/java/controlmonkey/State.java
  src/java/controlmonkey/UiAutomationHandle.java
  src/java/controlmonkey/Util.java
  src/java/controlmonkey/Empty.java
  src/java/controlmonkey/ReplayPolicy.java
  src/java/controlmonkey/Swipe.java
  src/java/controlmonkey/PageActionState.java
  src/java/controlmonkey/NodeOps.java
  src/java/controlmonkey/Pages.java
  src/java/controlmonkey/CoverageLedger.java
  src/java/controlmonkey/StepLog.java
  src/java/controlmonkey/StepAnalyzer.java
  src/java/controlmonkey/StepSummaryCli.java
  src/java/controlmonkey/Dialogs.java
  src/java/controlmonkey/Artifacts.java
  src/java/controlmonkey/DeviceProfile.java
  src/java/controlmonkey/Config.java
  src/java/controlmonkey/Normalizer.java
  src/java/controlmonkey/Json.java
  src/java/controlmonkey/ScenarioObservation.java
  src/java/controlmonkey/ScenarioJudge.java
  src/java/controlmonkey/FastbotStats.java
  src/java/controlmonkey/ScenarioCatalog.java
  src/java/controlmonkey/ScenarioReport.java
  src/java/controlmonkey/IncidentInput.java
  src/java/controlmonkey/IncidentFinding.java
  src/java/controlmonkey/IncidentAnalyzer.java
  src/java/controlmonkey/IncidentReport.java
  src/java/controlmonkey/IncidentPackager.java
  src/java/controlmonkey/IncidentCli.java
)

run_host() {
  if [ -z "$JAVAC" ] || [ -z "$JAVA" ]; then
    echo "缺少 JDK（JAVAC/JAVA）" >&2
    exit 1
  fi
  local out="$ROOT/build/host_tests"
  rm -rf "$out"
  mkdir -p "$out"
  "$JAVAC" -d "$out" "${PURE_SOURCES[@]}" tests/java/controlmonkey/SelfTestCore.java tests/java/controlmonkey/HostTests.java
  "$JAVA" -cp "$out" controlmonkey.HostTests
  # STP wrapper dry-run mapping regression (no device/JDK dependency beyond bash)
  "$ROOT/scripts/monkey_d2_stp.sh" --dry-run --steps=12 --seed=7 \
    --events=default --events-mode=concurrent --scenario-ids=debug_notify \
    --report-dir="$out/stp_dry_run" > "$out/stp_dryrun.txt"
  grep -q "STP_DRY_RUN .*steps=12 .*seed=7" "$out/stp_dryrun.txt"
  grep -q -- "--steps=12" "$out/stp_dryrun.txt"
  grep -q -- "--mode=concurrent" "$out/stp_dryrun.txt"
  "$ROOT/stp/aimonkey/run.sh" --dry-run --steps=5 --report-dir="$out/stp_dry_run2" > "$out/stp_dryrun2.txt"
  grep -q "STP_RESULT .*exit_code=0" "$out/stp_dryrun2.txt"
  STP_SCENARIO_IDS=debug_notify STP_SCENARIO_INTERVAL=7 "$ROOT/scripts/monkey_d2_stp.sh" \
    --dry-run --events=default --report-dir="$out/stp_dry_run3" > "$out/stp_dryrun3.txt"
  grep -q "scenario_ids=debug_notify" "$out/stp_dryrun3.txt"
  grep -q -- "--scenario-ids=debug_notify --replay" "$out/stp_dryrun3.txt" || grep -q -- "--scenario-ids=debug_notify" "$out/stp_dryrun3.txt"
  grep -q -- "--scenario-interval-steps=7" "$out/stp_dryrun3.txt"
  STP_DURATION_MIN=0 "$ROOT/scripts/monkey_d2_stp.sh" --dry-run --report-dir="$out/stp_dry_run4" > "$out/stp_dryrun4.txt"
  grep -q "steps=200 runtime_min=0" "$out/stp_dryrun4.txt"
  "$ROOT/scripts/monkey_d2_stp.sh" --dry-run --duration-min=5 --report-dir="$out/stp_dry_run5" > "$out/stp_dryrun5.txt"
  grep -q "steps=0 runtime_min=5" "$out/stp_dryrun5.txt"
  "$ROOT/scripts/monkey_d2_stp.sh" --dry-run --events=default --events-mode=solo --steps=0 \
    --report-dir="$out/stp_dry_run6" > "$out/stp_dryrun6.txt"
  grep -q "events_mode=solo steps=0" "$out/stp_dryrun6.txt"
  if "$ROOT/scripts/monkey_d2_stp.sh" --dry-run --steps=0 >/dev/null 2>&1; then
    echo "STP_DRYRUN_INVALID_ARGS_NOT_REJECTED" >&2
    exit 1
  fi
  if "$ROOT/scripts/monkey_d2_stp.sh" --dry-run --display-id=abc >/dev/null 2>&1; then
    echo "STP_DRYRUN_INVALID_DISPLAY_NOT_REJECTED" >&2
    exit 1
  fi
  if "$ROOT/scripts/monkey_d2_stp.sh" --dry-run --seed=- >/dev/null 2>&1; then
    echo "STP_DRYRUN_INVALID_SEED_NOT_REJECTED" >&2
    exit 1
  fi
  echo "STP_DRYRUN_OK"
  # Offline step summary CLI regression (pure JSON on stdout, space-safe path, invalid format rejected)
  mkdir -p "$out/steps dir"
  printf '%s\n' '{"step":0,"action":"TAP_NODE","ok":1,"target":"R:x","pageStableKey":"pkA","pageId":1,"nodeCount":9,"unique":1,"newElements":1,"emptyReason":"","mode":0}' > "$out/steps dir/steps.jsonl"
  "$ROOT/scripts/summarize_steps_d2.sh" --steps="$out/steps dir/steps.jsonl" --format=json > "$out/steps_stdout.json"
  if grep -q "STEP_SUMMARY_OK" "$out/steps_stdout.json"; then
    echo "STEP_SUMMARY_CLI_STDOUT_POLLUTED" >&2
    exit 1
  fi
  if command -v python3 >/dev/null 2>&1; then
    python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); assert d["total"]==1' "$out/steps_stdout.json"
  else
    grep -q '"total":1' "$out/steps_stdout.json"
  fi
  if "$ROOT/scripts/summarize_steps_d2.sh" --steps="$out/steps dir/steps.jsonl" --format=yaml >/dev/null 2>&1; then
    echo "STEP_SUMMARY_CLI_INVALID_FORMAT_NOT_REJECTED" >&2
    exit 1
  fi
  echo "STEP_SUMMARY_CLI_OK"
  # P4-M4 A/B runner dry-run regression (plan output only, no device/adb call)
  "$ROOT/scripts/run_ab_d2.sh" --dry-run --steps=12 --seeds=1,2 --modes=heuristic,fastbot \
    --out-dir="$out/ab_dry" > "$out/ab_dryrun.txt"
  grep -q "AB_DRY_RUN .*steps=12 .*normalize=on" "$out/ab_dryrun.txt"
  grep -q "AB_RUN mode=heuristic seed=1" "$out/ab_dryrun.txt"
  grep -q "AB_RUN mode=fastbot seed=2" "$out/ab_dryrun.txt"
  if "$ROOT/scripts/run_ab_d2.sh" --dry-run --seeds=bad >/dev/null 2>&1; then
    echo "AB_DRYRUN_INVALID_SEEDS_NOT_REJECTED" >&2
    exit 1
  fi
  if "$ROOT/scripts/run_ab_d2.sh" --dry-run --modes=nope >/dev/null 2>&1; then
    echo "AB_DRYRUN_INVALID_MODES_NOT_REJECTED" >&2
    exit 1
  fi
  # Sparse custom profile must merge over default mly_lx2.properties; custom fastbot.model falls back/overrides properly.
  printf 'display.width=320\n' > "$out/sparse_profile.properties"
  "$ROOT/scripts/run_ab_d2.sh" --dry-run --profile="$out/sparse_profile.properties" --seeds=1 \
    --modes=heuristic --out-dir="$out/ab_dry_sparse" > "$out/ab_dryrun_sparse.txt"
  grep -q "AB_DRY_RUN .*display_id=2 .*camera_pkg=com.myos.camera .*shell_pkg=com.android.externaldisplay .*cancel=150,120 .*fastbot_model=externaldisplay_d2" \
    "$out/ab_dryrun_sparse.txt"
  printf 'fastbot.model=custom_model\n' > "$out/custom_model.properties"
  "$ROOT/scripts/run_ab_d2.sh" --dry-run --profile="$out/custom_model.properties" --seeds=1 \
    --modes=heuristic --out-dir="$out/ab_dry_model" > "$out/ab_dryrun_model.txt"
  grep -q "fastbot_model=custom_model" "$out/ab_dryrun_model.txt"
  "$ROOT/scripts/run_ab_d2.sh" --dry-run --profile="$out/custom_model.properties" --fastbot-model=cli_model \
    --seeds=1 --modes=heuristic --out-dir="$out/ab_dry_model2" > "$out/ab_dryrun_model2.txt"
  grep -q "fastbot_model=cli_model" "$out/ab_dryrun_model2.txt"
  printf 'fastbot.model=bad/model\n' > "$out/bad_model.properties"
  if "$ROOT/scripts/run_ab_d2.sh" --dry-run --profile="$out/bad_model.properties" >/dev/null 2>&1; then
    echo "AB_DRYRUN_INVALID_PROFILE_MODEL_NOT_REJECTED" >&2
    exit 1
  fi
  echo "AB_DRYRUN_OK"
}

find_serial() {
  if [ -n "${ANDROID_SERIAL:-}" ]; then printf '%s\n' "$ANDROID_SERIAL"; return 0; fi
  local d
  for d in $("$ADB_CMD" devices | awk 'NR>1 && $2=="device"{print $1}'); do
    if "$ADB_CMD" -s "$d" shell "cmd display get-displays 2>/dev/null" 2>/dev/null | grep -qE "Display id ${PROFILE_DISPLAY_ID}([^0-9]|\$)"; then
      printf '%s\n' "$d"
      return 0
    fi
  done
  return 1
}

build_and_push_test_dex() {
  local serial="$1"
  if [ -z "$JAVAC" ] || [ -z "$D8" ] || [ -z "$ANDROID_JAR" ]; then
    echo "缺少构建工具（JAVAC/D8/ANDROID_JAR）" >&2
    exit 1
  fi
  local main_out="$ROOT/build/device_main_classes"
  local main_dex="$ROOT/build/device_main_dex"
  local test_out="$ROOT/build/device_test_classes"
  local test_dex="$ROOT/build/device_test_dex"
  rm -rf "$main_out" "$main_dex" "$test_out" "$test_dex"
  mkdir -p "$main_out" "$main_dex" "$test_out" "$test_dex"
  # shellcheck disable=SC2046
  "$JAVAC" -source 8 -target 8 -bootclasspath "$ANDROID_JAR" -d "$main_out" $(find "$ROOT/src/java" -name '*.java' | sort)
  # shellcheck disable=SC2046
  "$D8" --min-api 26 --lib "$ANDROID_JAR" --output "$main_dex" $(find "$main_out" -name '*.class' | sort)
  "$JAVAC" -source 8 -target 8 -bootclasspath "$ANDROID_JAR" -classpath "$main_out" -d "$test_out" \
    tests/java/controlmonkey/SelfTestCore.java tests/java/controlmonkey/DeviceSelfTest.java
  # shellcheck disable=SC2046
  "$D8" --min-api 26 --lib "$ANDROID_JAR" --output "$test_dex" $(find "$test_out" -name '*.class' | sort)
  "$ADB_CMD" -s "$serial" push "$main_dex/classes.dex" /data/local/tmp/ControlMonkey.dex >/dev/null
  "$ADB_CMD" -s "$serial" push "$test_dex/classes.dex" /data/local/tmp/ControlMonkeyTests.dex >/dev/null
}

run_device() {
  local serial
  serial="$(find_serial || true)"
  if [ -z "$serial" ]; then echo "未发现带 Display $PROFILE_DISPLAY_ID 的设备" >&2; exit 1; fi
  build_and_push_test_dex "$serial"
  local rc=0
  "$ADB_CMD" -s "$serial" shell "CLASSPATH=/data/local/tmp/ControlMonkey.dex:/data/local/tmp/ControlMonkeyTests.dex app_process /system/bin controlmonkey.DeviceSelfTest $PROFILE_DISPLAY_ID" || rc=$?
  if [ "$rc" -ne 0 ]; then echo "device tests failed rc=$rc" >&2; exit "$rc"; fi
}

run_e2e() {
  local serial
  serial="$(find_serial || true)"
  if [ -z "$serial" ]; then echo "未发现带 Display $PROFILE_DISPLAY_ID 的设备" >&2; exit 1; fi
  build_and_push_test_dex "$serial"
  "$ADB_CMD" -s "$serial" shell "am force-stop $E2E_CAMERA_PKG; input -d $PROFILE_DISPLAY_ID keyevent KEYCODE_BACK; input -d $PROFILE_DISPLAY_ID motionevent CANCEL $E2E_CANCEL_X $E2E_CANCEL_Y" >/dev/null 2>&1 || true
  # 先唤醒副屏（ControlMonkey --wake-only），避免息屏时 input swipe 无法拉起相机
  if [ -n "$SLEEP_SETTING" ]; then
    "$ADB_CMD" -s "$serial" shell "settings put system $SLEEP_SETTING 0" >/dev/null 2>&1 || true
  fi
  "$ADB_CMD" -s "$serial" shell "CLASSPATH=/data/local/tmp/ControlMonkey.dex app_process /system/bin ControlMonkey --wake-only --display-id=$PROFILE_DISPLAY_ID --camera-pkg=$E2E_CAMERA_PKG" >/dev/null 2>&1 || true
  for i in 1 2 3 4 5 6 7 8 9 10; do
    "$ADB_CMD" -s "$serial" shell "cmd display get-displays 2>/dev/null | grep -E 'Display id $PROFILE_DISPLAY_ID([^0-9]|$)' | grep -q 'state ON'" >/dev/null 2>&1 && break
    sleep 0.5
  done
  sleep 1
  "$ADB_CMD" -s "$serial" shell "input -d $PROFILE_DISPLAY_ID swipe $E2E_SWIPE_X1 $E2E_SWIPE_Y1 $E2E_SWIPE_X2 $E2E_SWIPE_Y2 $E2E_SWIPE_MS" >/dev/null 2>&1 || true
  local i pid=""
  for i in 1 2 3 4 5 6 7 8 9 10; do
    pid="$("$ADB_CMD" -s "$serial" shell "pidof $E2E_CAMERA_PKG 2>/dev/null" 2>/dev/null | tr -d '\r\n ' || true)"
    [ -n "$pid" ] && break
    sleep 0.5
  done
  if [ -z "$pid" ]; then
    echo "E2E 未能拉起副屏相机（pidof $E2E_CAMERA_PKG 为空）" >&2
    exit 1
  fi
  local rc=0
  local out
  out="$("$ADB_CMD" -s "$serial" shell "CLASSPATH=/data/local/tmp/ControlMonkey.dex:/data/local/tmp/ControlMonkeyTests.dex app_process /system/bin controlmonkey.DeviceSelfTest hardreset $PROFILE_DISPLAY_ID $E2E_CAMERA_PKG" 2>&1)" || rc=$?
  printf '%s\n' "$out"
  if [ "$rc" -ne 0 ] || ! printf '%s\n' "$out" | grep -q "HARD_RESET_E2E_OK"; then
    echo "hardReset E2E failed rc=$rc" >&2
    if [ "$rc" -ne 0 ]; then exit "$rc"; else exit 1; fi
  fi
  local after
  after="$("$ADB_CMD" -s "$serial" shell "pidof $E2E_CAMERA_PKG 2>/dev/null" 2>/dev/null | tr -d '\r\n ' || true)"
  if [ -n "$after" ]; then
    echo "hardReset E2E failed: camera still running pid=$after" >&2
    exit 1
  fi
}

case "$mode" in
  host) run_host ;;
  device) run_device ;;
  e2e) run_e2e ;;
  scenario) "$ROOT/scripts/run_scenarios_d2.sh" --report="${SCENARIO_REPORT:-$ROOT/build/scenario_report.json}" ;;
  paths)
    "$ROOT/scripts/run_scenarios_d2.sh" --catalog="$ROOT/scenarios/mly_lx2_paths.json" \
      --report="${SCENARIO_REPORT:-$ROOT/build/scenario_paths_report.json}"
    ;;
  all) run_host; run_device ;;
  *) echo "用法: tools/run_tests.sh [host|device|e2e|scenario|paths|all]" >&2; exit 2 ;;
esac
