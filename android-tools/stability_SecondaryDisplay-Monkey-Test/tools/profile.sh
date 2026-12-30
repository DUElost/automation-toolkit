#!/usr/bin/env bash
# Host-side DeviceProfile property reader shared by run/test scripts (source, Bash 3.2 compatible).
# Populates CM_DISPLAY_ID / CM_WIDTH / CM_HEIGHT / CM_CAMERA_PKG / CM_SHELL_PKG /
# CM_SLEEP_SETTING / CM_CANCEL_X / CM_CANCEL_Y from a properties file.
cm_profile_apply_file() {
  local file="$1"
  [ -f "$file" ] || return 1
  local _k _v
  while IFS='=' read -r _k _v || [ -n "${_k:-}" ]; do
    _k=$(printf '%s' "${_k:-}" | tr -d ' \t\r')
    _v=$(printf '%s' "${_v:-}" | tr -d ' \t\r')
    [ -z "$_k" ] && continue
    case "$_k" in \#*) continue ;; esac
    case "$_k" in
      display.id) CM_DISPLAY_ID="$_v" ;;
      display.width) CM_WIDTH="$_v" ;;
      display.height) CM_HEIGHT="$_v" ;;
      camera.pkg) CM_CAMERA_PKG="$_v" ;;
      shell.pkg) CM_SHELL_PKG="$_v" ;;
      sleep.timeout.setting) CM_SLEEP_SETTING="$_v" ;;
      cancel.x) CM_CANCEL_X="$_v" ;;
      cancel.y) CM_CANCEL_Y="$_v" ;;
    esac
  done < "$file"
}
