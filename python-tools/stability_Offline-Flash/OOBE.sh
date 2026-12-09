#!/bin/bash
# Unique-serial OOBE skip (reference: /data/apk-repo/incoming/OOBE.sh).
# Same-serial fleets (placeholder 0123456789ABCDEF) must use finish_oobe.sh /
# oobe_runner.py instead — adb -s is ambiguous there.
set -euo pipefail

adb devices

mapfile -t devices < <(adb devices | awk 'NR>1 && $2=="device" {print $1}')

if [ "${#devices[@]}" -eq 0 ]; then
  echo "no adb device state units; power on devices first" >&2
  exit 2
fi

for device in "${devices[@]}"; do
  echo "正在处理: $device"
  adb -s "$device" root </dev/null
  adb -s "$device" shell settings put secure user_setup_complete 1 </dev/null
  adb -s "$device" shell settings put global device_provisioned 1 </dev/null
  adb -s "$device" shell settings put system system_locales en-US </dev/null
  adb -s "$device" shell input keyevent 4 </dev/null
  adb -s "$device" shell am start -a android.intent.action.MAIN -c android.intent.category.HOME </dev/null
done
