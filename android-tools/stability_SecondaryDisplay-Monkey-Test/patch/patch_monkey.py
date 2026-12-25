#!/usr/bin/env python3
"""Create a copy of disassembled monkey smali patched to target display 2."""
import os, shutil, sys

# 用法: python3 patch_monkey.py [baksmali 出来的 monkey smali 目录] [输出目录]
#   默认: /tmp/disp/monkey_smali -> /tmp/disp/monkey_d2_smali
SRC = sys.argv[1] if len(sys.argv) > 1 else '/tmp/disp/monkey_smali'
DST = sys.argv[2] if len(sys.argv) > 2 else '/tmp/disp/monkey_d2_smali'

if os.path.exists(DST):
    shutil.rmtree(DST)
shutil.copytree(SRC, DST)
base = os.path.join(DST, 'com/android/commands/monkey')

def patch(fname, old, new, count=1):
    p = os.path.join(base, fname)
    s = open(p).read()
    n = s.count(old)
    if n != count:
        sys.exit('FAIL %s: expected %d occurrences, found %d for %r' % (fname, count, n, old))
    open(p, 'w').write(s.replace(old, new))
    print('patched %s' % fname)

# 1. Touch events -> display 2
patch('MonkeyTouchEvent.smali',
      '    const/4 v1, 0x0\n\n    const/4 v2, 0x1\n\n    invoke-direct {p0, v2, v0, p1, v1}, Lcom/android/commands/monkey/MonkeyMotionEvent;-><init>(IIII)V',
      '    const/4 v1, 0x2\n\n    const/4 v2, 0x1\n\n    invoke-direct {p0, v2, v0, p1, v1}, Lcom/android/commands/monkey/MonkeyMotionEvent;-><init>(IIII)V')

# 2. Trackball events -> display 2 (was -1)
patch('MonkeyTrackballEvent.smali',
      '    const/4 v1, -0x1\n\n    const/4 v2, 0x2\n\n    invoke-direct {p0, v2, v0, p1, v1}, Lcom/android/commands/monkey/MonkeyMotionEvent;-><init>(IIII)V',
      '    const/4 v1, 0x2\n\n    const/4 v2, 0x2\n\n    invoke-direct {p0, v2, v0, p1, v1}, Lcom/android/commands/monkey/MonkeyMotionEvent;-><init>(IIII)V')

# 3. Random pointer event generation: use display 2 metrics.
#    NOTE: v4 is a shared zero constant (also action DOWN / pointer id / intermediateNote).
#    Use a dead temp register (v12) for the display id instead of changing v4.
patch('MonkeySourceRandom.smali',
      '    const/4 v4, 0x0\n\n    invoke-virtual {v3, v4}, Landroid/hardware/display/DisplayManagerGlobal;->getRealDisplay(I)Landroid/view/Display;',
      '    const/4 v4, 0x0\n\n    const/4 v12, 0x2\n\n    invoke-virtual {v3, v12}, Landroid/hardware/display/DisplayManagerGlobal;->getRealDisplay(I)Landroid/view/Display;')

# 4. Network monkey service display metrics -> display 2
patch('Monkey.smali',
      '    const/4 v1, 0x0\n\n    invoke-virtual {v0, v1}, Landroid/hardware/display/DisplayManagerGlobal;->getRealDisplay(I)Landroid/view/Display;',
      '    const/4 v1, 0x2\n\n    invoke-virtual {v0, v1}, Landroid/hardware/display/DisplayManagerGlobal;->getRealDisplay(I)Landroid/view/Display;')

# 5. Network monkey vars (display.width/height/density) -> display 2
patch('MonkeySourceNetworkVars.smali',
      '    const/4 v1, 0x0\n\n    invoke-virtual {v0, v1}, Landroid/hardware/display/DisplayManagerGlobal;->getRealDisplay(I)Landroid/view/Display;',
      '    const/4 v1, 0x2\n\n    invoke-virtual {v0, v1}, Landroid/hardware/display/DisplayManagerGlobal;->getRealDisplay(I)Landroid/view/Display;')

# 6. Key events: set display id 2 before injecting
patch('MonkeyKeyEvent.smali',
      '    :cond_a7\n    invoke-static {}, Landroid/hardware/input/InputManagerGlobal;->getInstance()Landroid/hardware/input/InputManagerGlobal;',
      '    :cond_a7\n    const/4 v1, 0x2\n    invoke-virtual {v0, v1}, Landroid/view/InputEvent;->setDisplayId(I)V\n    invoke-static {}, Landroid/hardware/input/InputManagerGlobal;->getInstance()Landroid/hardware/input/InputManagerGlobal;')


# 7. Skip loading libmonkey_jni (not loadable from /data/local/tmp dex namespace)
patch('Monkey.smali',
      '    invoke-static {v0}, Ljava/lang/System;->loadLibrary(Ljava/lang/String;)V',
      '    # loadLibrary(monkey_jni) skipped: using InputManager injection path')

# 8. Do not create the native monkey service (not needed for injection)
patch('Monkey.smali',
      '    invoke-static {}, Lcom/android/commands/monkey/Monkey;->createMonkeyService()Lcom/android/commands/monkey/IMonkey;\n\n    move-result-object v4',
      '    const/4 v4, 0x0')

# 9. Route touch events through InputManagerGlobal.injectInputEvent (honours displayId=2)
#    instead of the native uinput "Monkey touch" device (which maps to display 0).
patch('Monkey.smali',
      '    if-eqz v2, :cond_18',
      '    goto :cond_18')

# 10. Suppress app-switch launching (activities would start on default display 0)
patch('MonkeyActivityEvent.smali',
      '    invoke-interface/range {v2 .. v14}, Landroid/app/IActivityManager;->startActivityAsUserWithFeature(Landroid/app/IApplicationThread;Ljava/lang/String;Ljava/lang/String;Landroid/content/Intent;Ljava/lang/String;Landroid/os/IBinder;Ljava/lang/String;IILandroid/app/ProfilerInfo;Landroid/os/Bundle;I)I',
      '    # app switch suppressed for display-2-only monkey')

print('done')

