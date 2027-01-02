package controlmonkey;

import android.os.SystemClock;
import android.view.accessibility.AccessibilityNodeInfo;

import java.lang.reflect.Field;
import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import java.util.ArrayList;
import java.util.List;

import static controlmonkey.State.*;
import static controlmonkey.Util.p;

/**
 * Optional Fastbot decision layer, accessed only through reflection so the public repo
 * contains no Fastbot API artifact and the engine builds without the local Fastbot jars.
 */
final class Fastbot {
    private static Class<?> sAiClient;
    private static Class<?> sAlgType;
    private static Object sAlgReuse;
    private static Method sInitAgent;
    private static Method sGetAction;
    private static Field sOperateAct;
    private static Field sOperatePos;
    private static Field sOperateTarget;
    private static Field sOperateAid;

    private Fastbot() {
    }

    private static void ensureLoaded() throws Exception {
        if (sAiClient != null) {
            return;
        }
        Class<?> ai = Class.forName("com.bytedance.fastbot.AiClient");
        Class<?> alg = Class.forName("com.bytedance.fastbot.AiClient$AlgorithmType");
        Object reuse = alg.getField("Reuse").get(null);
        Method init = ai.getMethod("InitAgent", alg, String.class);
        Class<?> operate = Class.forName("com.android.commands.monkey.fastbot.client.Operate");
        Field act = operate.getField("act");
        Field pos = operate.getField("pos");
        Method getAction = ai.getMethod("getAction", String.class, String.class);
        sAlgType = alg;
        sAlgReuse = reuse;
        sInitAgent = init;
        sOperateAct = act;
        sOperatePos = pos;
        sOperateTarget = optionalField(operate, "target");
        sOperateAid = optionalField(operate, "aid");
        sGetAction = getAction;
        sAiClient = ai;
    }

    private static Field optionalField(Class<?> cls, String name) {
        try {
            return cls.getField(name);
        } catch (Exception e) {
            return null;
        }
    }

    private static String fieldString(Object obj, Field f) {
        if (obj == null || f == null) {
            return "";
        }
        try {
            Object v = f.get(obj);
            return v instanceof String ? (String) v : "";
        } catch (Exception e) {
            return "";
        }
    }

    static void fbInit() {
        String model = sProfile.fastbotModel;
        p("[ControlMonkey] fastbot decider: InitAgent(Reuse, " + model + ")");
        try {
            ensureLoaded();
            sInitAgent.invoke(null, sAlgReuse, model);
        } catch (Exception e) {
            sUseFastbot = false;
            p("[ControlMonkey] fastbot InitAgent failed, fallback heuristic: " + unwrap(e));
        }
    }

    static String pageActId() {
        return pageActIdFor(sProfile.fastbotPagePrefix,
                sCurStableKey != null ? sCurStableKey : sLastPage);
    }

    static String pageActIdFor(String prefix, String stableKey) {
        return Util.fastbotActId(prefix, stableKey);
    }

    static int listInt(List<?> list, int idx) {
        return ((Number) list.get(idx)).intValue();
    }

    static boolean fastbotAct(AccessibilityNodeInfo root, ArrayList<NodeInfo> nodes) {
        FastbotStats.recordCall();
        try {
            boolean handled = fastbotActInner(root, nodes);
            if (handled) {
                FastbotStats.recordHandled();
            }
            return handled;
        } catch (Exception e) {
            FastbotStats.recordError();
            p("[ControlMonkey] fastbotAct exception, fallback heuristic: " + unwrap(e));
            return false;
        }
    }

    private static Throwable unwrap(Exception e) {
        if (e instanceof InvocationTargetException && e.getCause() != null) {
            return e.getCause();
        }
        return e;
    }

    private static boolean fastbotActInner(AccessibilityNodeInfo root, ArrayList<NodeInfo> nodes) throws Exception {
        ensureLoaded();
        String xml = A11yTree.buildFastbotPageXml(root);
        String actId = pageActId();
        Object action;
        try {
            action = sGetAction.invoke(null, actId, xml);
        } catch (InvocationTargetException e) {
            Throwable cause = e.getCause();
            if (cause instanceof Exception) {
                throw (Exception) cause;
            }
            throw e;
        }
        if (action == null) {
            FastbotStats.recordNoAction();
            return false;
        }
        Object actObj = sOperateAct.get(action);
        if (actObj == null) {
            FastbotStats.recordNoAction();
            return false;
        }
        String name = ((Enum<?>) actObj).name();
        FastbotStats.recordReturned(name);
        FastbotStats.recordOperate(fieldString(action, sOperateTarget), fieldString(action, sOperateAid));
        int x1 = 0;
        int y1 = 0;
        int x2 = sProfile.width;
        int y2 = sProfile.height;
        Object posObj = sOperatePos.get(action);
        if (posObj != null) {
            List<?> pos = (List<?>) posObj;
            if (pos.size() >= 4) {
                x1 = listInt(pos, 0);
                y1 = listInt(pos, 1);
                x2 = listInt(pos, 2);
                y2 = listInt(pos, 3);
            }
        }
        int cx = (x1 + x2) / 2;
        int cy = (y1 + y2) / 2;
        String target;
        String label;
        int ok;
        if ("CLICK".equals(name) || "FEED".equals(name)) {
            NodeInfo clickNode = NodeOps.findNodeAt(nodes, cx, cy);
            if (NodeOps.fbClickBlocked(clickNode)) {
                FastbotStats.recordBlocked();
                return false;
            }
            target = NodeOps.markPointAction(nodes, cx, cy, "TAP");
            FastbotStats.recordPointTarget(clickNode);
            ok = Input.tapRect(x1, y1, x2, y2) ? 1 : 0;
            label = "FB_CLICK";
        } else if ("LONG_CLICK".equals(name)) {
            NodeInfo longNode = NodeOps.findNodeAt(nodes, cx, cy);
            if (longNode != null && longNode.tapBlocked) {
                FastbotStats.recordBlocked();
                return false;
            }
            target = NodeOps.markPointAction(nodes, cx, cy, "LONG");
            FastbotStats.recordPointTarget(longNode);
            ok = Input.longPress(cx, cy) ? 1 : 0;
            label = "FB_LONG_CLICK";
        } else if ("SCROLL_TOP_DOWN".equals(name)) {
            if (NodeOps.scrollGate(nodes)) {
                FastbotStats.recordBlocked();
                return false;
            }
            ok = Input.fbSwipeRect(x1, y1, x2, y2, 0) ? 1 : 0;
            target = "fb:scroll";
            label = "FB_SCROLL_TD";
        } else if ("SCROLL_BOTTOM_UP".equals(name)) {
            if (NodeOps.scrollGate(nodes)) {
                FastbotStats.recordBlocked();
                return false;
            }
            ok = Input.fbSwipeRect(x1, y1, x2, y2, 1) ? 1 : 0;
            target = "fb:scroll";
            label = "FB_SCROLL_BU";
        } else if ("SCROLL_LEFT_RIGHT".equals(name)) {
            if (NodeOps.scrollGate(nodes)) {
                FastbotStats.recordBlocked();
                return false;
            }
            ok = Input.fbSwipeRect(x1, y1, x2, y2, 2) ? 1 : 0;
            target = "fb:scroll";
            label = "FB_SCROLL_LR";
        } else if ("SCROLL_RIGHT_LEFT".equals(name)) {
            if (NodeOps.scrollGate(nodes)) {
                FastbotStats.recordBlocked();
                return false;
            }
            ok = Input.fbSwipeRect(x1, y1, x2, y2, 3) ? 1 : 0;
            target = "fb:scroll";
            label = "FB_SCROLL_RL";
        } else if ("SCROLL_BOTTOM_UP_N".equals(name)) {
            if (NodeOps.scrollGate(nodes)) {
                FastbotStats.recordBlocked();
                return false;
            }
            int first = Input.fbSwipeRect(x1, y1, x2, y2, 1) ? 1 : 0;
            int second = Input.fbSwipeRect(x1, y1, x2, y2, 1) ? 1 : 0;
            ok = first & second;
            target = "fb:scroll";
            label = "FB_SCROLL_BUN";
        } else if ("BACK".equals(name)) {
            if (!sFocused) {
                FastbotStats.recordBlocked();
                return false;
            }
            ok = Input.backKey() ? 1 : 0;
            NodeOps.addTried("BACK");
            target = "back";
            label = "FB_BACK";
        } else if ("NOP".equals(name)) {
            target = "-";
            label = "FB_NOP";
            ok = 1;
        } else if ("FUZZ".equals(name)) {
            ok = 1;
            int repeat = sRandom.nextInt(2) + 2;
            for (int i = 0; i < repeat; i++) {
                boolean stepOk = (i & 1) == 0 ? Input.globalGesture() : Input.randTap();
                ok &= stepOk ? 1 : 0;
                SystemClock.sleep(400L);
            }
            target = "-";
            label = "FB_FUZZ";
        } else {
            FastbotStats.recordUnsupported();
            return false;
        }
        NodeOps.setRes(label, target, ok);
        return true;
    }
}
