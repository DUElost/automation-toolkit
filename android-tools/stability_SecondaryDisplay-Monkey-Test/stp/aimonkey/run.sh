#!/usr/bin/env bash
# STP/aimonkey bundle 入口：转发到模块统一包装脚本 scripts/monkey_d2_stp.sh
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
exec "$ROOT/scripts/monkey_d2_stp.sh" "$@"
