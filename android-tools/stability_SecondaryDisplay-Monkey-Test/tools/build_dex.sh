#!/usr/bin/env bash
# 重新组装设备端 dex（需要 smali 2.5+，Debian 包名 smali）
# 用法: tools/build_dex.sh [all|control|wake|probe]
#
# 说明: bin/monkey_d2.dex 是对设备 /system/framework/monkey.jar 的补丁产物，
#       不由本脚本生成；重新生成步骤见 README「重新生成 monkey_d2.dex」。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
what="${1:-all}"

if [ "$what" = "all" ] || [ "$what" = "control" ]; then
  smali a -o bin/ControlMonkey.dex src/ControlMonkey.smali src/NodeInfo.smali
  echo "built bin/ControlMonkey.dex"
fi
if [ "$what" = "all" ] || [ "$what" = "wake" ]; then
  smali a -o bin/RearWake.dex src/RearWake.smali
  echo "built bin/RearWake.dex"
fi
if [ "$what" = "all" ] || [ "$what" = "probe" ]; then
  smali a -o bin/A11yProbe2.dex src/A11yProbe2.smali
  echo "built bin/A11yProbe2.dex"
fi
