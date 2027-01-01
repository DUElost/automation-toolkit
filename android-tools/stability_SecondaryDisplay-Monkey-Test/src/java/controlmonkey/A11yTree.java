package controlmonkey;

import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.graphics.Rect;
import android.os.Looper;
import android.os.SystemClock;
import android.util.SparseArray;
import android.view.KeyEvent;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityWindowInfo;

import java.util.ArrayList;
import java.util.List;

import static controlmonkey.State.*;
import static controlmonkey.Util.*;

/** Accessibility tree access, window selection, page XML snapshots and display wake/reset. */
final class A11yTree {
    private A11yTree() {
    }

    static void connect() {
        Platform.connectUiAutomation();
    }

    static AccessibilityNodeInfo getRoot2() {
        SparseArray<?> all = Platform.getWindowsOnAllDisplays();
        List<?> windows = all == null ? null : (List<?>) all.get(sProfile.displayId);
        int winCount = 0;
        AccessibilityNodeInfo firstRoot = null;
        boolean firstFocused = false;
        AccessibilityNodeInfo overlayRoot = null;
        boolean overlayFocused = false;
        if (windows != null) {
            winCount = windows.size();
            for (int i = 0; i < winCount; i++) {
                AccessibilityWindowInfo win = (AccessibilityWindowInfo) windows.get(i);
                AccessibilityNodeInfo root = win.getRoot();
                if (root == null) {
                    continue;
                }
                String pkg = cs(root.getPackageName());
                boolean focused = win.isFocused();
                if (firstRoot == null) {
                    firstRoot = root;
                    firstFocused = focused;
                }
                if (isOverlayPkg(pkg, focused)) {
                    overlayRoot = root;
                    overlayFocused = focused;
                    break;
                }
            }
        }
        sWinCount = winCount;
        AccessibilityNodeInfo chosen;
        boolean chosenFocused;
        if (overlayRoot != null) {
            chosen = overlayRoot;
            chosenFocused = overlayFocused;
        } else {
            chosen = firstRoot;
            chosenFocused = firstFocused;
        }
        sFocused = chosenFocused;
        if (chosen != null) {
            sRootPkg = cs(chosen.getPackageName());
            return chosen;
        }
        sRootPkg = "";
        return null;
    }

    static boolean isOverlayPkg(String pkg, boolean focused) {
        if (pkg == null) {
            return false;
        }
        if (pkg.contains("permissioncontroller")) {
            return true;
        }
        if (pkg.contains("packageinstaller")) {
            return true;
        }
        if (!focused) {
            return false;
        }
        if (pkg.equals("android")) {
            return true;
        }
        return pkg.contains("systemui");
    }

    static void collectNodes(AccessibilityNodeInfo root, int depth, ArrayList<NodeInfo> out) {
        if (root == null || depth > sMaxDepth) {
            return;
        }
        Rect rect = new Rect();
        root.getBoundsInScreen(rect);
        if (rect.width() > 0 && rect.height() > 0) {
            NodeInfo node = new NodeInfo();
            node.cls = cs(root.getClassName());
            // Keep raw text/desc for dialogs, scenario assertions and XML snapshots.
            node.text = cs(root.getText());
            node.desc = cs(root.getContentDescription());
            String rid = root.getViewIdResourceName();
            node.rid = rid == null ? "" : rid;
            node.bounds = new Bounds(rect.left, rect.top, rect.right, rect.bottom);
            node.clickable = root.isClickable();
            node.scrollable = root.isScrollable();
            node.visible = true;
            Normalizer.fillNode(node, sProfile, sNormalizeEnabled);
            if (sBlacklistEnabled) {
                node.blocked = sProfile.isAllIgnored(node.rid, node.text, node.desc);
                node.tapBlocked = !node.blocked
                        && sProfile.isTapBlocked(node.rid, node.text, node.desc);
                if (node.blocked) {
                    sIgnoredAll++;
                } else if (node.tapBlocked) {
                    sIgnoredTap++;
                }
            }
            out.add(node);
        }
        int count = root.getChildCount();
        for (int i = 0; i < count; i++) {
            collectNodes(root.getChild(i), depth + 1, out);
        }
    }

    static String buildPageXml(AccessibilityNodeInfo root) {
        StringBuilder sb = new StringBuilder();
        nodeXml(root, 0, sb, 0, false);
        return sb.toString();
    }

    /** Normalized XML for Fastbot input; raw page snapshots still use buildPageXml. */
    static String buildNormalizedPageXml(AccessibilityNodeInfo root) {
        StringBuilder sb = new StringBuilder();
        nodeXml(root, 0, sb, 0, true);
        return sb.toString();
    }

    private static void nodeXml(AccessibilityNodeInfo node, int index, StringBuilder sb,
                                int depth, boolean normalized) {
        if (node == null || depth > 25) {
            return;
        }
        String rawText = cs(node.getText());
        String rawDesc = cs(node.getContentDescription());
        String rid = node.getViewIdResourceName();
        String ridStr = rid == null ? "" : rid;
        String text = rawText;
        String desc = rawDesc;
        if (normalized) {
            if (sBlacklistEnabled && sProfile.isAllIgnored(ridStr, rawText, rawDesc)) {
                return;
            }
            if (sNormalizeEnabled) {
                text = Normalizer.normalizeText(rawText);
                desc = Normalizer.normalizeText(rawDesc);
                if (sProfile.shouldNormalizeRid(ridStr)) {
                    if (rawText.length() > 0) {
                        text = "#dynamic";
                    }
                    if (rawDesc.length() > 0) {
                        desc = "#dynamic";
                    }
                }
            } else {
                text = Util.norm(rawText);
            }
        }
        sb.append("<node index=\"").append(index)
                .append("\" text=\"").append(esc(text))
                .append("\" resource-id=\"").append(esc(ridStr))
                .append("\" class=\"").append(esc(cs(node.getClassName())))
                .append("\" package=\"").append(esc(cs(node.getPackageName())))
                .append("\" content-desc=\"").append(esc(desc))
                .append("\" checkable=\"").append(node.isCheckable())
                .append("\" checked=\"").append(node.isChecked())
                .append("\" clickable=\"").append(node.isClickable())
                .append("\" enabled=\"").append(node.isEnabled())
                .append("\" focusable=\"").append(node.isFocusable())
                .append("\" focused=\"").append(node.isFocused())
                .append("\" scrollable=\"").append(node.isScrollable())
                .append("\" long-clickable=\"").append(node.isLongClickable())
                .append("\" password=\"").append(node.isPassword())
                .append("\" selected=\"").append(node.isSelected())
                .append("\" bounds=\"[");
        Rect r = new Rect();
        node.getBoundsInScreen(r);
        sb.append(r.left).append(',').append(r.top).append("][").append(r.right).append(',').append(r.bottom).append("]\">");
        int count = node.getChildCount();
        for (int i = 0; i < count; i++) {
            nodeXml(node.getChild(i), i, sb, depth + 1, normalized);
        }
        sb.append("</node>");
    }

    static boolean a11yClickByTexts(AccessibilityNodeInfo root, String[] keywords) {
        if (root == null) {
            return false;
        }
        for (int k = 0; k < keywords.length; k++) {
            String kw = keywords[k];
            List<AccessibilityNodeInfo> found = root.findAccessibilityNodeInfosByText(kw);
            if (found == null) {
                continue;
            }
            int n = found.size();
            for (int i = 0; i < n; i++) {
                AccessibilityNodeInfo node = found.get(i);
                if (node == null) {
                    continue;
                }
                boolean eligible = node.isClickable() || cs(node.getClassName()).contains("Button");
                if (!eligible) {
                    continue;
                }
                String text = cs(node.getText());
                String desc = cs(node.getContentDescription());
                if ((text.equalsIgnoreCase(kw) || desc.equalsIgnoreCase(kw)) && node.performAction(0x10)) {
                    return true;
                }
            }
        }
        return false;
    }

    static boolean isDisplayOn() {
        return Platform.isDisplayOn(sProfile.displayId);
    }

    static AccessibilityNodeInfo waitRoot2() {
        for (int i = 0; i < sEmptyRetryLimit; i++) {
            sEmptyRetries++;
            SystemClock.sleep(120L);
            AccessibilityNodeInfo root = getRoot2();
            if (root != null) {
                return root;
            }
        }
        return null;
    }

    static void tryWake() {
        Context ctx = Platform.getSystemContext();
        KeyEvent keyEvent = new KeyEvent(0, sProfile.wakeKeyCode);
        Intent intent = new Intent(sProfile.wakeAction);
        intent.putExtra("android.intent.extra.KEY_EVENT", keyEvent);
        intent.addFlags(sProfile.wakeFlags);
        intent.setComponent(new ComponentName(sProfile.wakeComponentPkg, sProfile.wakeComponentClass));
        ctx.sendBroadcast(intent);
        NodeOps.clearPending();
    }

    static void wakeOnly() {
        Looper.prepareMainLooper();
        tryWake();
    }

    static void hardReset() {
        try {
            String cmd = "(am force-stop " + sProfile.cameraPkg
                    + "; input -d " + sProfile.displayId + " motionevent CANCEL "
                    + sProfile.cancelX + " " + sProfile.cancelY + ") >/dev/null 2>&1";
            Runtime.getRuntime().exec(new String[]{"sh", "-c", cmd}).waitFor();
        } catch (Exception e) {
            p("[ControlMonkey] hardReset failed: " + e);
        }
        if (!isDisplayOn()) {
            tryWake();
        }
        SystemClock.sleep(800L);
        NodeOps.clearPending();
    }
}
