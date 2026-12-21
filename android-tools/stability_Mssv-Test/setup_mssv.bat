@echo off
setlocal

set "SCRIPT_DIR=%~dp0"
set "APK=%SCRIPT_DIR%Mssv_A16V1_250520.apk"
set "DFS_SH=%SCRIPT_DIR%dfs-sprd.sh"
set "DFS_XML=%SCRIPT_DIR%dfs.xml"
set "MEMORY_XML=%SCRIPT_DIR%memory.xml"
set "GLOBAL_XML=%SCRIPT_DIR%global.xml"
set "TEST_MP4=%SCRIPT_DIR%test.mp4"
set "PKG=com.unisoc.mssv"
set "MAIN_ACT=%PKG%/.view.MainActivity"

echo ============================================
echo   MSSV One-Click Setup Script
echo ============================================
echo.

REM ==========================================
REM Check adb
REM ==========================================
adb version >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] adb not found, please add adb to PATH
    pause
    exit /b 1
)

REM ==========================================
REM Collect device serials to temp file
REM ==========================================
set "DEVLIST=%TEMP%\mssv_devlist.txt"
adb devices 2>nul | findstr /v "List" | findstr /r "." > "%DEVLIST%"

set "DEV_COUNT=0"
for /f "tokens=1" %%s in ('type "%DEVLIST%"') do set /a "DEV_COUNT+=1"

if %DEV_COUNT%==0 (
    echo [ERROR] No device connected
    del "%DEVLIST%" 2>nul
    pause
    exit /b 1
)
echo [INFO] %DEV_COUNT% device(s) found:
type "%DEVLIST%"
echo.

REM ==========================================
REM Execute for each device (serial)
REM ==========================================
for /f "tokens=1" %%s in ('type "%DEVLIST%"') do (
    call :setup_device "%%s"
)

del "%DEVLIST%" 2>nul

echo ============================================
echo   All devices completed
echo ============================================
echo.
pause
exit /b 0

REM ==========================================
REM Subroutine: setup one device
REM   %1 = device serial
REM   Uses %SERIAL% instead of !SERIAL! to avoid
REM   delayed expansion pitfalls in for loops
REM ==========================================
:setup_device
set "SERIAL=%~1"

echo ============================================
echo   Device: %SERIAL%
echo ============================================
echo.

REM Get device info
for /f "delims=" %%i in ('adb -s %SERIAL% shell getprop ro.product.model') do set "MODEL=%%i"
for /f "delims=" %%i in ('adb -s %SERIAL% shell getprop ro.board.platform') do set "PLATFORM=%%i"
echo [Device] Model: %MODEL%  Platform: %PLATFORM%
echo.

REM ---- Step 1: Install APK ----
echo [1/5] Installing MSSV APK ...
adb -s %SERIAL% install -r "%APK%" 2>nul
if %errorlevel% neq 0 (
    echo        Retry with downgrade flag ...
    adb -s %SERIAL% install -r -d "%APK%"
)
echo [1/5] Done
echo.

REM ---- Step 2: Push DFS script + Disable SELinux ----
echo [2/5] Pushing DFS script + Disabling SELinux ...
adb -s %SERIAL% shell "mkdir -p /data/system/mssv/dfs"
adb -s %SERIAL% push "%DFS_SH%" //data/system/mssv/dfs/dfs-sprd.sh
adb -s %SERIAL% shell "chmod 777 /data/system/mssv/dfs/dfs-sprd.sh"
adb -s %SERIAL% shell "setenforce 0"
for /f "delims=" %%e in ('adb -s %SERIAL% shell getenforce') do echo        SELinux: %%e
echo [2/5] Done
echo.

REM ---- Step 3: Push test video ----
echo [3/5] Pushing test.mp4 to /sdcard/Movies/ (153MB) ...
adb -s %SERIAL% shell "mkdir -p /sdcard/Movies"
adb -s %SERIAL% push "%TEST_MP4%" //sdcard/Movies/test.mp4
echo [3/5] Done
echo.

REM ---- Step 4: Configure SharedPreferences ----
echo [4/5] Configuring SharedPreferences ...

REM Stop APK
adb -s %SERIAL% shell "am force-stop %PKG%"
ping -n 4 127.0.0.1 >nul 2>&1

REM Start once to initialize SharedPrefs directory
adb -s %SERIAL% shell "am start -n %MAIN_ACT%" >nul 2>&1
ping -n 6 127.0.0.1 >nul 2>&1

REM Stop again, wait for flush to disk
adb -s %SERIAL% shell "am force-stop %PKG%"
ping -n 4 127.0.0.1 >nul 2>&1

REM Push xml files (//data prefix avoids msys2 path conversion)
adb -s %SERIAL% push "%DFS_XML%" //data/user/0/com.unisoc.mssv/shared_prefs/dfs.xml
adb -s %SERIAL% push "%MEMORY_XML%" //data/user/0/com.unisoc.mssv/shared_prefs/memory.xml
adb -s %SERIAL% push "%GLOBAL_XML%" //data/user/0/com.unisoc.mssv/shared_prefs/global.xml

REM Fix permissions (adb push writes as root, APK runs as system)
adb -s %SERIAL% shell "chown system:system /data/user/0/com.unisoc.mssv/shared_prefs/dfs.xml /data/user/0/com.unisoc.mssv/shared_prefs/memory.xml /data/user/0/com.unisoc.mssv/shared_prefs/global.xml"
adb -s %SERIAL% shell "chmod 660 /data/user/0/com.unisoc.mssv/shared_prefs/dfs.xml /data/user/0/com.unisoc.mssv/shared_prefs/memory.xml /data/user/0/com.unisoc.mssv/shared_prefs/global.xml"
echo [4/5] Done
echo.

REM ---- Step 5: Launch MSSV ----
echo [5/5] Launching MSSV ...
adb -s %SERIAL% shell "am start -n com.unisoc.mssv/.view.MainActivity" >nul 2>&1
echo        Click "Order Test" to start all 3 tests (Memory -^> SleepReboot -^> DFS)
echo [5/5] Done
echo.

REM ---- Verification ----
echo --- Verification for %SERIAL% ---
adb -s %SERIAL% shell "ls -la /data/system/mssv/dfs/dfs-sprd.sh" 2>nul
adb -s %SERIAL% shell "ls -la /sdcard/Movies/test.mp4" 2>nul
adb -s %SERIAL% shell "grep path /data/user/0/com.unisoc.mssv/shared_prefs/memory.xml" 2>nul
adb -s %SERIAL% shell "grep time /data/user/0/com.unisoc.mssv/shared_prefs/dfs.xml" 2>nul
adb -s %SERIAL% shell "grep checked /data/user/0/com.unisoc.mssv/shared_prefs/global.xml" 2>nul
adb -s %SERIAL% shell getenforce 2>nul
echo.

exit /b 0
