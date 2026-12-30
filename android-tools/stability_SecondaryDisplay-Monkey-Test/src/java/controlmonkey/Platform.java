package controlmonkey;

import android.accessibilityservice.AccessibilityServiceInfo;
import android.content.Context;
import android.os.HandlerThread;
import android.os.Looper;
import android.os.SystemClock;
import android.util.DisplayMetrics;
import android.util.SparseArray;
import android.view.Display;
import android.view.InputEvent;
import android.view.KeyEvent;
import android.view.MotionEvent;

import java.lang.reflect.Constructor;
import java.lang.reflect.Method;

/**
 * Thin reflection bridge for Android hidden APIs used by the engine.
 * Keeping these calls in one place makes the rest of the code compile against the public SDK.
 */
final class Platform {
    private static Method sUaGetWindows;
    private static final Object sLock = new Object();
    private static Method sInjectInput;
    private static Object sInputManager;
    private static Method sGetRealDisplay;
    private static Object sDisplayManager;
    private static Method sMotionObtain;
    private static Constructor<?> sKeyEventCtor;
    private static Method sSetDisplayId;
    private static Context sWakeCtx;

    private Platform() {
    }

    static void connectUiAutomation() {
        try {
            Looper.prepareMainLooper();
            HandlerThread handlerThread = new HandlerThread("ControlMonkey");
            handlerThread.start();
            Class<?> connCls = Class.forName("android.app.UiAutomationConnection");
            Object conn = connCls.getDeclaredConstructor().newInstance();
            Class<?> connIface = Class.forName("android.app.IUiAutomationConnection");
            Class<?> uaCls = Class.forName("android.app.UiAutomation");
            Constructor<?> ctor = uaCls.getDeclaredConstructor(Looper.class, connIface);
            Object ua = ctor.newInstance(handlerThread.getLooper(), conn);
            uaCls.getMethod("connect").invoke(ua);
            SystemClock.sleep(500L);
            AccessibilityServiceInfo info =
                    (AccessibilityServiceInfo) uaCls.getMethod("getServiceInfo").invoke(ua);
            info.flags |= 0x42;
            uaCls.getMethod("setServiceInfo", AccessibilityServiceInfo.class).invoke(ua, info);
            SystemClock.sleep(500L);
            synchronized (sLock) {
                sUaGetWindows = uaCls.getMethod("getWindowsOnAllDisplays");
            }
            State.sUi = new UiAutomationHandle(ua);
        } catch (Exception e) {
            throw asRuntime(e);
        }
    }

    static SparseArray<?> getWindowsOnAllDisplays() {
        try {
            synchronized (sLock) {
                if (sUaGetWindows == null) {
                    Class<?> uaCls = Class.forName("android.app.UiAutomation");
                    sUaGetWindows = uaCls.getMethod("getWindowsOnAllDisplays");
                }
            }
            Object ua = State.sUi.automation;
            return (SparseArray<?>) sUaGetWindows.invoke(ua);
        } catch (Exception e) {
            throw asRuntime(e);
        }
    }

    static boolean isDisplayOn(int displayId) {
        try {
            ensureDisplayManager();
            Display display;
            synchronized (sLock) {
                display = (Display) sGetRealDisplay.invoke(sDisplayManager, Integer.valueOf(displayId));
            }
            return display != null && display.getState() == 2;
        } catch (Exception e) {
            throw asRuntime(e);
        }
    }

    /** Returns logical real display size (rotation applied), or null if unavailable. */
    static int[] detectDisplaySize(int displayId) {
        try {
            ensureDisplayManager();
            Display display;
            synchronized (sLock) {
                display = (Display) sGetRealDisplay.invoke(sDisplayManager, Integer.valueOf(displayId));
            }
            if (display == null) {
                return null;
            }
            DisplayMetrics dm = new DisplayMetrics();
            display.getRealMetrics(dm);
            if (dm.widthPixels > 0 && dm.heightPixels > 0) {
                return new int[]{dm.widthPixels, dm.heightPixels};
            }
        } catch (Exception e) {
            return null;
        }
        return null;
    }

    private static void ensureDisplayManager() throws Exception {
        synchronized (sLock) {
            if (sDisplayManager == null) {
                Class<?> cls = Class.forName("android.hardware.display.DisplayManagerGlobal");
                Object inst = cls.getMethod("getInstance").invoke(null);
                Method getReal = cls.getMethod("getRealDisplay", int.class);
                sGetRealDisplay = getReal;
                sDisplayManager = inst;
            }
        }
    }

    static boolean injectInput(InputEvent event, int mode) {
        try {
            synchronized (sLock) {
                if (sInputManager == null) {
                    Class<?> cls = Class.forName("android.hardware.input.InputManagerGlobal");
                    Object inst = cls.getMethod("getInstance").invoke(null);
                    Method inject = cls.getMethod("injectInputEvent", InputEvent.class, int.class);
                    sInjectInput = inject;
                    sInputManager = inst;
                }
            }
            Object result;
            synchronized (sLock) {
                result = sInjectInput.invoke(sInputManager, event, Integer.valueOf(mode));
            }
            return ((Boolean) result).booleanValue();
        } catch (Exception e) {
            throw asRuntime(e);
        }
    }

    static MotionEvent makeMotionEvent(long downTime, long eventTime, int action, float x, float y) {
        try {
            synchronized (sLock) {
                if (sMotionObtain == null) {
                    Class<?> me = Class.forName("android.view.MotionEvent");
                    Class<?> pp = Class.forName("android.view.MotionEvent$PointerProperties");
                    Class<?> pc = Class.forName("android.view.MotionEvent$PointerCoords");
                    Class<?> ppa = java.lang.reflect.Array.newInstance(pp, 0).getClass();
                    Class<?> pca = java.lang.reflect.Array.newInstance(pc, 0).getClass();
                    sMotionObtain = me.getDeclaredMethod("obtain",
                            long.class, long.class, int.class, int.class, ppa, pca,
                            int.class, int.class, float.class, float.class,
                            int.class, int.class, int.class, int.class, int.class);
                }
            }
            MotionEvent.PointerProperties[] props = new MotionEvent.PointerProperties[1];
            props[0] = new MotionEvent.PointerProperties();
            props[0].id = 0;
            MotionEvent.PointerCoords[] coords = new MotionEvent.PointerCoords[1];
            coords[0] = new MotionEvent.PointerCoords();
            coords[0].x = x;
            coords[0].y = y;
            Object ev;
            synchronized (sLock) {
                ev = sMotionObtain.invoke(null,
                        Long.valueOf(downTime), Long.valueOf(eventTime), Integer.valueOf(action),
                        Integer.valueOf(1), props, coords,
                        Integer.valueOf(0), Integer.valueOf(0),
                        Float.valueOf(1.0f), Float.valueOf(1.0f),
                        Integer.valueOf(0), Integer.valueOf(0),
                        Integer.valueOf(0x1002), Integer.valueOf(State.sProfile.displayId),
                        Integer.valueOf(0));
            }
            return (MotionEvent) ev;
        } catch (Exception e) {
            throw asRuntime(e);
        }
    }

    static KeyEvent makeKeyEvent(long downTime, long eventTime, int action, int keyCode,
                                 int repeat, int metaState, int deviceId, int scanCode,
                                 int flags, int source) {
        try {
            synchronized (sLock) {
                if (sKeyEventCtor == null) {
                    Class<?> ke = Class.forName("android.view.KeyEvent");
                    sKeyEventCtor = ke.getDeclaredConstructor(
                            long.class, long.class, int.class, int.class, int.class,
                            int.class, int.class, int.class, int.class, int.class);
                }
            }
            Object ev;
            synchronized (sLock) {
                ev = sKeyEventCtor.newInstance(
                        Long.valueOf(downTime), Long.valueOf(eventTime), Integer.valueOf(action),
                        Integer.valueOf(keyCode), Integer.valueOf(repeat), Integer.valueOf(metaState),
                        Integer.valueOf(deviceId), Integer.valueOf(scanCode), Integer.valueOf(flags),
                        Integer.valueOf(source));
            }
            return (KeyEvent) ev;
        } catch (Exception e) {
            throw asRuntime(e);
        }
    }

    static void setDisplayId(KeyEvent event, int displayId) {
        try {
            synchronized (sLock) {
                if (sSetDisplayId == null) {
                    Class<?> ke = Class.forName("android.view.KeyEvent");
                    sSetDisplayId = ke.getMethod("setDisplayId", int.class);
                }
            }
            synchronized (sLock) {
                sSetDisplayId.invoke(event, Integer.valueOf(displayId));
            }
        } catch (Exception e) {
            throw asRuntime(e);
        }
    }

    static Context getSystemContext() {
        try {
            if (sWakeCtx == null) {
                Class<?> at = Class.forName("android.app.ActivityThread");
                Object main = at.getMethod("systemMain").invoke(null);
                Object ctx = at.getMethod("getSystemContext").invoke(main);
                sWakeCtx = (Context) ctx;
            }
            return sWakeCtx;
        } catch (Exception e) {
            throw asRuntime(e);
        }
    }

    static RuntimeException asRuntime(Exception e) {
        Throwable cause = e;
        if (e instanceof java.lang.reflect.InvocationTargetException && e.getCause() != null) {
            cause = e.getCause();
        }
        if (cause instanceof RuntimeException) {
            return (RuntimeException) cause;
        }
        return new RuntimeException(cause);
    }
}
