#!/usr/bin/env bash
# 运行 ControlMonkey 测试：
#   tools/run_tests.sh host   —— 宿主 JVM 纯逻辑测试（无需 Android SDK，CI 可跑）
#   tools/run_tests.sh device —— 构建 dex 并在已连接设备上运行 DeviceSelfTest（需 adb + 副屏设备）
#   tools/run_tests.sh all    —— host + device
# 环境变量: JAVAC / JAVA / D8 / ANDROID_JAR / ANDROID_HOME / ANDROID_SERIAL
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
# shellcheck source=tools/toolchain.sh
source "$ROOT/tools/toolchain.sh"
mode="${1:-host}"

PURE_SOURCES=(
  src/java/controlmonkey/Bounds.java
  src/java/controlmonkey/NodeInfo.java
  src/java/controlmonkey/State.java
  src/java/controlmonkey/UiAutomationHandle.java
  src/java/controlmonkey/Util.java
  src/java/controlmonkey/NodeOps.java
  src/java/controlmonkey/Pages.java
  src/java/controlmonkey/Dialogs.java
  src/java/controlmonkey/Artifacts.java
  src/java/controlmonkey/Config.java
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
}

find_serial() {
  if [ -n "${ANDROID_SERIAL:-}" ]; then printf '%s\n' "$ANDROID_SERIAL"; return 0; fi
  local d
  for d in $(adb devices | awk 'NR>1 && $2=="device"{print $1}'); do
    if adb -s "$d" shell "cmd display get-displays 2>/dev/null" 2>/dev/null | grep -q 'Display id 2'; then
      printf '%s\n' "$d"
      return 0
    fi
  done
  return 1
}

run_device() {
  if [ -z "$JAVAC" ] || [ -z "$D8" ] || [ -z "$ANDROID_JAR" ]; then
    echo "缺少构建工具（JAVAC/D8/ANDROID_JAR）" >&2
    exit 1
  fi
  local serial
  serial="$(find_serial || true)"
  if [ -z "$serial" ]; then echo "未发现带 Display 2 的设备" >&2; exit 1; fi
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
  adb -s "$serial" push "$main_dex/classes.dex" /data/local/tmp/ControlMonkey.dex >/dev/null
  adb -s "$serial" push "$test_dex/classes.dex" /data/local/tmp/ControlMonkeyTests.dex >/dev/null
  local rc=0
  adb -s "$serial" shell "CLASSPATH=/data/local/tmp/ControlMonkey.dex:/data/local/tmp/ControlMonkeyTests.dex app_process /system/bin controlmonkey.DeviceSelfTest" || rc=$?
  if [ "$rc" -ne 0 ]; then echo "device tests failed rc=$rc" >&2; exit "$rc"; fi
}

case "$mode" in
  host) run_host ;;
  device) run_device ;;
  all) run_host; run_device ;;
  *) echo "用法: tools/run_tests.sh [host|device|all]" >&2; exit 2 ;;
esac
