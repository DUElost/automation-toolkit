#!/bin/bash
# Mandatory post-flash OOBE skip for offline flash campaigns.
# - Duplicate / placeholder serials → oobe_runner.py (adb -t)
# - Unique serials → OOBE.sh (adb -s), same steps as /data/apk-repo/incoming/OOBE.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
export STP_OFFLINE_FLASH_OUT="${STP_OFFLINE_FLASH_OUT:-${STP552_OUT:-/home/android/stp-offline-flash}}"
mkdir -p "$STP_OFFLINE_FLASH_OUT"

MODE="--once"
if [ "${1:-}" = "--watch" ] || [ "${1:-}" = "--once" ]; then
  MODE="$1"
  shift
fi

adb start-server >/dev/null 2>&1 || true

dup=$(adb devices | awk 'NR>1 && $2=="device" {print $1}' | sort | uniq -c | awk '$1>1 {print; found=1} END{exit !found}')
if [ -n "${dup:-}" ]; then
  echo "same-serial fleet detected; using oobe_runner.py (adb -t) $MODE $*"
  exec python3 -u "$ROOT/oobe_runner.py" "$MODE" --out-dir "$STP_OFFLINE_FLASH_OUT" "$@"
fi

echo "unique serials; using OOBE.sh (adb -s)"
exec bash "$ROOT/OOBE.sh"
