package controlmonkey;

import android.view.accessibility.AccessibilityNodeInfo;

import java.util.ArrayList;

import static controlmonkey.State.*;

/** Heuristic action selection and dialog popup actions. */
final class Actions {
    private Actions() {
    }

    static void chooseAndAct(ArrayList<NodeInfo> nodes) {
        int r = sRandom.nextInt(100);
        if (sSamePageStreak < 6) {
            if (r < sGesturePct) {
                doGesture();
                return;
            }
            if (sFocused && r < sGesturePct + 10) {
                int ok = Input.backKey() ? 1 : 0;
                NodeOps.addTried("BACK");
                NodeOps.setRes("BACK", "back", ok);
                return;
            }
            NodeInfo node = NodeOps.pickCandidate(nodes);
            if (node == null) {
                int ok = Input.randTap() ? 1 : 0;
                NodeOps.setRes("TAP_RANDOM", "-", ok);
                return;
            }
            int r2 = sRandom.nextInt(100);
            String label;
            String kind;
            int ok;
            if (node.scrollable && r2 < 50) {
                label = "SWIPE_NODE";
                kind = "SWIPE";
                NodeOps.markElemAction(node, kind);
                NodeOps.markVisited(node);
                ok = Input.swipeInNode(node) ? 1 : 0;
            } else if (r2 >= 20) {
                label = "TAP_NODE";
                kind = "TAP";
                NodeOps.markElemAction(node, kind);
                NodeOps.markVisited(node);
                ok = Input.tapNode(node) ? 1 : 0;
            } else {
                label = "LONG_NODE";
                kind = "LONG";
                NodeOps.markElemAction(node, kind);
                NodeOps.markVisited(node);
                ok = Input.longPressNode(node) ? 1 : 0;
            }
            NodeOps.setRes(label, NodeOps.nodeTarget(node), ok);
            return;
        }
        if (sFocused) {
            if (r < 35) {
                sEscapes++;
                int ok = Input.backKey() ? 1 : 0;
                NodeOps.addTried("BACK");
                NodeOps.setRes("ESCAPE_BACK", "back", ok);
                return;
            }
            if (r < 80) {
                NodeInfo node = NodeOps.pickCandidate(nodes);
                if (node != null) {
                    sEscapes++;
                    NodeOps.markElemAction(node, "LONG");
                    NodeOps.markVisited(node);
                    int ok = Input.longPressNode(node) ? 1 : 0;
                    NodeOps.setRes("ESCAPE_LONG", NodeOps.nodeTarget(node), ok);
                    return;
                }
            }
        } else if (r < 35) {
            NodeInfo node = NodeOps.pickCandidate(nodes);
            if (node != null) {
                sEscapes++;
                NodeOps.markElemAction(node, "LONG");
                NodeOps.markVisited(node);
                int ok = Input.longPressNode(node) ? 1 : 0;
                NodeOps.setRes("ESCAPE_LONG", NodeOps.nodeTarget(node), ok);
                return;
            }
        }
        doGesture();
    }

    private static void doGesture() {
        int ok = Input.globalGesture() ? 1 : 0;
        NodeOps.addTried("G");
        NodeOps.setRes("GESTURE", "-", ok);
    }

    static void popupAct(AccessibilityNodeInfo root, ArrayList<NodeInfo> nodes, int type) {
        NodeInfo target = null;
        String[] kw = null;
        String label;
        int count = sDlgCount;
        if (count >= 4) {
            label = "DLG_FORCE_DISMISS";
            doBack(type, label);
            return;
        }
        if (count == 3) {
            label = "DLG_FORCE_DISMISS";
            kw = sKwCancel;
            target = NodeOps.findNodeByTexts(nodes, kw);
        } else {
            if (type == 1) {
                label = "DLG_ALLOW";
                kw = sKwAllow;
                target = NodeOps.findNodeByTexts(nodes, kw);
                if (target == null) {
                    label = "DLG_DISMISS";
                }
            } else if (type == 3) {
                label = "DLG_DISMISS";
                kw = sKwWait;
                target = NodeOps.findNodeByTexts(nodes, kw);
                if (target == null) {
                    kw = sKwClose;
                    target = NodeOps.findNodeByTexts(nodes, kw);
                }
            } else if (type == 4) {
                label = "DLG_DISMISS";
                kw = sKwCancel;
                target = NodeOps.findNodeByTexts(nodes, kw);
                if (target == null) {
                    kw = sKwOk;
                    target = NodeOps.findNodeByTexts(nodes, kw);
                }
            } else {
                label = "DLG_FORCE_DISMISS";
                kw = sKwCancel;
                target = NodeOps.findNodeByTexts(nodes, kw);
            }
        }
        if (target == null) {
            doBack(type, label);
            return;
        }
        NodeOps.markElemAction(target, "TAP");
        NodeOps.markVisited(target);
        int ok;
        String targetStr;
        if (root != null && kw != null) {
            ok = A11yTree.a11yClickByTexts(root, kw) ? 1 : 0;
            if (ok != 0) {
                targetStr = NodeOps.nodeTarget(target);
                finishDialog(type, label, ok, targetStr);
                return;
            }
        }
        ok = Input.tapNode(target) ? 1 : 0;
        if (ok == 0) {
            doBack(type, label);
            return;
        }
        targetStr = NodeOps.nodeTarget(target);
        finishDialog(type, label, ok, targetStr);
    }

    private static void doBack(int type, String label) {
        int ok = Input.backKey() ? 1 : 0;
        finishDialog(type, label, ok, "back");
    }

    private static void finishDialog(int type, String label, int ok, String target) {
        sDialogs++;
        Dialogs.appendDialogEvent(type, label, ok);
        NodeOps.setRes(label, target, ok);
    }
}
