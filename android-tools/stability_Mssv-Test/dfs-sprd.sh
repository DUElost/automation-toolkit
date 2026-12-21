#!/system/bin/sh
# SPDX-License-Identifier: LicenseRef-Unisoc-General-1.0
#
# DFS test script for SPRD platform (universal)
# Freq array is dynamically read from ddrinfo_freq_table,
# no need to modify this script when switching to a different SoC.
#
# Time control: DfsService in APK controls total duration (mTime = time * 3600s).
# This script runs with a long fallback timer (46800s = 13h).
# No time parameter is passed to this script.
#
# Exit detection: APK stop() writes state=false to SharedPreferences.
# This script polls dfs.xml every second to detect APK exit signal
# and performs cleanup (release wake_lock, restore auto_dfs).
#
# Debug: DFS_DEBUG=1 enables per-lookat logging for kernel panic triage.
# Set via: adb shell "echo 1 > /data/system/mssv/dfs/dfs_debug_flag"

echo dfslock > /sys/power/wake_lock
sleep 0

# --- Debug logging ---
DFS_DEBUG_LOG="/data/system/mssv/dfs/dfs_debug.log"
DFS_DEBUG_FLAG="/data/system/mssv/dfs/dfs_debug_flag"

dfs_log() {
    # Write to file (survives reboot) + kmsg (survives panic via pstore, if available)
    local msg="$(date +%s).$(date +%N | head -c3) DFS: $1"
    echo "$msg" >> "$DFS_DEBUG_LOG"
    echo "$msg" > /dev/kmsg 2>/dev/null
}

dfs_log_sync() {
    dfs_log "$1"
    sync  # force flush before a potentially fatal operation
}

is_debug_enabled() {
    [ -f "$DFS_DEBUG_FLAG" ] && [ "$(cat "$DFS_DEBUG_FLAG" 2>/dev/null)" = "1" ]
}

# Exit detection: path to APK SharedPreferences
DFS_PREFS="/data/user/0/com.unisoc.mssv/shared_prefs/dfs.xml"
DFS_STATE_RUNNING=true

# Cleanup function: release wake_lock, re-enable auto_dfs
dfs_cleanup() {
    echo dfslock > /sys/power/wake_unlock
    if [ -f "$FREQ_DIR/auto_dfs_on_off" ]; then
        echo 1 > "$FREQ_DIR/auto_dfs_on_off"
    fi
    is_debug_enabled && dfs_log "cleanup: script exiting"
    echo "DFS cleanup done, script exiting"
    exit 0
}

# Check if APK still considers DFS as running
# APK stop() calls DfsViewModel.setState(false) which writes state=false
check_apk_state() {
    if [ -f "$DFS_PREFS" ]; then
        state=$(grep 'name="state"' "$DFS_PREFS" 2>/dev/null | grep -o 'value="[^"]*"' | head -1 | cut -d'"' -f2)
        if [ "$state" != "true" ]; then
            DFS_STATE_RUNNING=false
        fi
    fi
}

# Look for lookat binary and DDR monitor register (optional)
# lookat on an unmapped MMIO address can raise SError and panic the kernel.
# P532AA/UMS9632 crashed on 0x640208d0 (UMS9230). Only probe the register
# that belongs to the current SoC; skip lookat when the SoC is unknown.
if command -v lookat >/dev/null 2>&1; then
    PLATFORM=$(getprop ro.board.platform 2>/dev/null)
    SOC=$(getprop ro.soc.model 2>/dev/null)
    DDR_REG=""
    case "${PLATFORM} ${SOC}" in
        *ums9230*|*UMS9230*) DDR_REG=0x640208d0 ;;
        *ums512*|*UMS512*) DDR_REG=0x327e00c8 ;;
        *sc9863a*|*SC9863A*|*sc9863*) DDR_REG=0x402b00c8 ;;
    esac
    is_debug_enabled && dfs_log_sync "probe_start: platform=$PLATFORM soc=$SOC DDR_REG=$DDR_REG"
    if [ -n "$DDR_REG" ]; then
        is_debug_enabled && dfs_log "probe: trying lookat $DDR_REG"
        result=$(lookat $DDR_REG 2>/dev/null)
        if [ -n "$result" ] && [ "$result" != "0x00000000" ]; then
            is_debug_enabled && dfs_log "probe: matched DDR_REG=$DDR_REG, testing lookat -s + lookat"
            lookat -s 0x0 $DDR_REG >/dev/null 2>&1
            lookat $DDR_REG >/dev/null 2>&1
        else
            DDR_REG=""
        fi
    fi
    is_debug_enabled && dfs_log "probe_done: DDR_REG=$DDR_REG"
fi

# Path: use find to locate the DFS sysfs directory (compatible with both
# sprd-governor and sprd_governor naming conventions across SoCs)
FREQ_DIR=$(find /sys -path "*/scene-frequency/sprd*gov*DDR" -prune -o -path "*/scene-frequency/sprd*gov*" -type d -print 2>/dev/null | head -1)
if [ -z "$FREQ_DIR" ]; then
    # Fallback: locate via ddrinfo_freq_table file
    FREQ_FILE=$(find /sys -type f -name ddrinfo_freq_table 2>/dev/null | head -1)
    if [ -n "$FREQ_FILE" ]; then
        FREQ_DIR=$(dirname "$FREQ_FILE")
    fi
fi

if [ -z "$FREQ_DIR" ] || [ ! -f "$FREQ_DIR/ddrinfo_freq_table" ]; then
    echo "No ddrinfo_freq_table found"
    is_debug_enabled && dfs_log "ERROR: No ddrinfo_freq_table found"
    exit 1
fi

FORCE_NODE="$FREQ_DIR/scaling_force_ddr_freq"
CUR_FREQ_NODE="$FREQ_DIR/ddrinfo_cur_freq"

if [ ! -f "$FORCE_NODE" ]; then
    echo "No scaling_force_ddr_freq found in $FREQ_DIR"
    is_debug_enabled && dfs_log "ERROR: No scaling_force_ddr_freq"
    exit 1
fi

# Turn off automatic DFS if the node exists
if [ -f "$FREQ_DIR/auto_dfs_on_off" ]; then
    echo 0 > "$FREQ_DIR/auto_dfs_on_off"
fi

# Dynamically read freq table
FREQ_RAW=$(cat "$FREQ_DIR/ddrinfo_freq_table" | tr -d '\r')
array=($FREQ_RAW)
num=${#array[@]}

if [ "$num" -eq 0 ]; then
    echo "Empty freq table"
    exit 1
fi

nowdate=$(date +%s)
echo $nowdate
echo "Freq count: $num, values: ${array[*]}"
is_debug_enabled && dfs_log "init: freq_count=$num freq_values=${array[*]} FORCE_NODE=$FORCE_NODE DDR_REG=$DDR_REG"

POLL_COUNT=0
ITER=0
for i in ${array[@]}
do
enddate=$(date +%s)
time_count=$(($enddate - $nowdate))
echo $time_count
while [ $time_count -lt 46800 ]
do
    enddate=$(date +%s)
    freqindex=$(($RANDOM%num))
    freq=${array[$freqindex]}
    ITER=$((ITER + 1))

    if [ $freq -lt 400 ]
    then
        echo ${array[$freqindex]}
        echo ${array[$freqindex]} > "$FORCE_NODE"
        if [ -n "$DDR_REG" ]; then
            is_debug_enabled && dfs_log "lookat reg=$DDR_REG freq=$freq iter=$ITER"
            lookat $DDR_REG >/dev/null 2>&1
        fi
        sleep 0.01
    else
        echo ${array[$freqindex]}
        echo ${array[$freqindex]} > "$FORCE_NODE"
        if [ -n "$DDR_REG" ]; then
            is_debug_enabled && dfs_log "lookat reg=$DDR_REG freq=$freq iter=$ITER"
            lookat $DDR_REG >/dev/null 2>&1
        fi
        sleep 0.05
    fi
    time_count=$(($enddate - $nowdate))

    # Periodic sync: flush log every 500 iterations (~5-25s) without debug flag,
    # or every iteration when debug is enabled
    if is_debug_enabled; then
        [ $((ITER % 10)) -eq 0 ] && sync
    fi

    # Poll APK state every ~20 loops (roughly every 1 second)
    POLL_COUNT=$(($POLL_COUNT + 1))
    if [ $(($POLL_COUNT % 20)) -eq 0 ]; then
        check_apk_state
        if [ "$DFS_STATE_RUNNING" = "false" ]; then
            dfs_cleanup
        fi
    fi
done
done

# Fallback timer expired, cleanup
dfs_cleanup
