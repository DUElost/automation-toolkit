#!/usr/bin/env bash
# 重新组装设备端 dex（ControlMonkey 由 Java 源码经 javac + d8 构建；RearWake / A11yProbe2 仍用 smali）
# 用法: tools/build_dex.sh [all|control|wake|probe]
#
# 环境变量可覆盖工具路径: JAVAC / D8 / ANDROID_JAR / ANDROID_HOME
# 说明: bin/monkey_d2.dex 是对设备 /system/framework/monkey.jar 的补丁产物，
#       不由本脚本生成；重新生成步骤见 README「重新生成 monkey_d2.dex」。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
# shellcheck source=tools/toolchain.sh
source "$ROOT/tools/toolchain.sh"
what="${1:-all}"

build_control() {
  if [ -z "$JAVAC" ] || [ -z "$D8" ] || [ -z "$ANDROID_JAR" ]; then
    echo "缺少构建工具：JAVAC=${JAVAC:-<none>} D8=${D8:-<none>} ANDROID_JAR=${ANDROID_JAR:-<none>}" >&2
    echo "请安装 JDK / Android build-tools 或设置 JAVAC/D8/ANDROID_JAR/ANDROID_HOME" >&2
    exit 1
  fi
  local out="$ROOT/build/control_classes"
  local dexdir="$ROOT/build/control_dex"
  rm -rf "$out" "$dexdir"
  mkdir -p "$out" "$dexdir"
  # shellcheck disable=SC2046
  "$JAVAC" -source 8 -target 8 -bootclasspath "$ANDROID_JAR" -d "$out" $(find "$ROOT/src/java" -name '*.java' | sort)
  # shellcheck disable=SC2046
  "$D8" --min-api 26 --lib "$ANDROID_JAR" --output "$dexdir" $(find "$out" -name '*.class' | sort)
  cp "$dexdir/classes.dex" "$ROOT/bin/ControlMonkey.dex"
  echo "built bin/ControlMonkey.dex (Java via javac+d8)"
}

if [ "$what" = "all" ] || [ "$what" = "control" ]; then
  build_control
fi
if [ "$what" = "all" ] || [ "$what" = "wake" ]; then
  smali a -o bin/RearWake.dex src/RearWake.smali
  echo "built bin/RearWake.dex"
fi
if [ "$what" = "all" ] || [ "$what" = "probe" ]; then
  smali a -o bin/A11yProbe2.dex src/A11yProbe2.smali
  echo "built bin/A11yProbe2.dex"
fi
