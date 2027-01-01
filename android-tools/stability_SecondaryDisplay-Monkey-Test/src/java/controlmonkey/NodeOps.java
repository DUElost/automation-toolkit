package controlmonkey;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.Random;

import static controlmonkey.State.*;
import static controlmonkey.Util.*;

/** Pure node-list logic: candidate selection, visit counters, scoring and key lookup. */
final class NodeOps {
    private NodeOps() {
    }

    static boolean replayAllowed(NodeInfo n) {
        return n != null && isSelectable(n);
    }

    static String coverSig(NodeInfo n) {
        if (n.stableSig != null && n.stableSig.length() > 0) {
            return n.stableSig;
        }
        return n.sig == null ? "" : n.sig;
    }

    static String legacySig(NodeInfo n) {
        if (n.legacySig != null && n.legacySig.length() > 0) {
            return n.legacySig;
        }
        return n.sig == null ? "" : n.sig;
    }

    static boolean isCandidate(NodeInfo n) {
        if (n.blocked) {
            return false;
        }
        return n.text.length() > 0 || n.desc.length() > 0 || n.clickable || n.scrollable;
    }

    static int visitCount(NodeInfo n) {
        Integer v = sVisited.get(coverSig(n));
        return v == null ? 0 : v.intValue();
    }

    static int triedElem(NodeInfo n) {
        Integer v = sTried.get(sCurPageId + "::E:" + coverSig(n));
        return v == null ? 0 : v.intValue();
    }

    static void markVisited(NodeInfo n) {
        String key = coverSig(n);
        Integer v = sVisited.get(key);
        sVisited.put(key, v == null ? 1 : v.intValue() + 1);
        if (sRawVisited != null) {
            sRawVisited.add(legacySig(n));
        }
    }

    static void addTried(String key) {
        String k = sCurPageId + "::" + key;
        Integer v = sTried.get(k);
        sTried.put(k, v == null ? 1 : v.intValue() + 1);
    }

    static void markElemTried(NodeInfo n) {
        addTried("E:" + coverSig(n));
    }

    static int weight(NodeInfo n) {
        int w = 10;
        if (n.clickable) {
            w += 8;
        }
        if (n.scrollable) {
            w += 3;
        }
        if (n.text.length() > 0 || n.desc.length() > 0) {
            w += 4;
        }
        int te = triedElem(n);
        if (te == 0) {
            return w + 8;
        }
        w -= te * 3;
        if (w <= 0) {
            w = 1;
        }
        return w;
    }

    static boolean isSelectable(NodeInfo n) {
        return isCandidate(n) && !n.tapBlocked;
    }

    static NodeInfo pickCandidate(ArrayList<NodeInfo> nodes) {
        return pickCandidate(nodes, true);
    }

    static NodeInfo pickCandidate(ArrayList<NodeInfo> nodes, boolean skipTapBlocked) {
        int n = nodes.size();
        int total = 0;
        for (int i = 0; i < n; i++) {
            NodeInfo node = nodes.get(i);
            if (eligibleCandidate(node, skipTapBlocked)) {
                int w = weight(node) - visitCount(node) * 3;
                if (w <= 0) {
                    w = 1;
                }
                total += w;
            }
        }
        if (total <= 0) {
            return null;
        }
        Random rnd = sRandom;
        int r = rnd.nextInt(total);
        int acc = 0;
        for (int i = 0; i < n; i++) {
            NodeInfo node = nodes.get(i);
            if (eligibleCandidate(node, skipTapBlocked)) {
                int w = weight(node) - visitCount(node) * 3;
                if (w <= 0) {
                    w = 1;
                }
                acc += w;
                if (r < acc) {
                    return node;
                }
            }
        }
        return null;
    }

    private static boolean eligibleCandidate(NodeInfo node, boolean skipTapBlocked) {
        if (!isCandidate(node)) {
            return false;
        }
        return !(skipTapBlocked && node.tapBlocked);
    }

    static String nodeTarget(NodeInfo n) {
        String key = null;
        if (n.rid != null && n.rid.length() > 0) {
            key = "R:".concat(n.rid);
        } else if (n.desc != null && n.desc.length() > 0) {
            key = "D:".concat(n.desc);
        } else if (n.cls != null && n.cls.length() > 0) {
            key = "C:".concat(n.cls);
        }
        key = sanitizeKey(key);
        sLastTargetKey = key;
        return n.cls + "|" + n.text + "|" + n.desc + "|" + n.bounds;
    }

    static NodeInfo findNodeAt(ArrayList<NodeInfo> nodes, int x, int y) {
        int n = nodes.size();
        NodeInfo best = null;
        int bestArea = 0;
        for (int i = 0; i < n; i++) {
            NodeInfo node = nodes.get(i);
            if (!isCandidate(node)) {
                continue;
            }
            if (!node.bounds.contains(x, y)) {
                continue;
            }
            int area = node.bounds.width() * node.bounds.height();
            if (best == null || area <= bestArea) {
                best = node;
                bestArea = area;
            }
        }
        return best;
    }

    static String markPointTried(ArrayList<NodeInfo> nodes, int x, int y) {
        NodeInfo node = findNodeAt(nodes, x, y);
        if (node != null) {
            markVisited(node);
            markElemTried(node);
            return nodeTarget(node);
        }
        return "fb:rect";
    }

    static boolean hasUntried(ArrayList<NodeInfo> nodes) {
        int n = nodes.size();
        for (int i = 0; i < n; i++) {
            NodeInfo node = nodes.get(i);
            if (isSelectable(node) && triedElem(node) == 0) {
                return true;
            }
        }
        return false;
    }

    static boolean scrollGate(ArrayList<NodeInfo> nodes) {
        if (!hasUntried(nodes)) {
            return false;
        }
        return sRandom.nextInt(100) < sThrScrollPct;
    }

    static boolean hasExactText(ArrayList<NodeInfo> nodes, String s) {
        int n = nodes.size();
        for (int i = 0; i < n; i++) {
            NodeInfo node = nodes.get(i);
            if (node.text.equalsIgnoreCase(s)) {
                return true;
            }
            if (node.desc.equalsIgnoreCase(s)) {
                return true;
            }
        }
        return false;
    }

    static boolean hasTextContains(ArrayList<NodeInfo> nodes, String s) {
        int n = nodes.size();
        for (int i = 0; i < n; i++) {
            NodeInfo node = nodes.get(i);
            if (node.text.contains(s)) {
                return true;
            }
            if (node.desc.contains(s)) {
                return true;
            }
        }
        return false;
    }

    static boolean hasRidContaining(ArrayList<NodeInfo> nodes, String s) {
        int n = nodes.size();
        for (int i = 0; i < n; i++) {
            NodeInfo node = nodes.get(i);
            if (node.rid.contains(s)) {
                return true;
            }
        }
        return false;
    }

    static NodeInfo findNodeByTexts(ArrayList<NodeInfo> nodes, String[] kws) {
        int nk = kws.length;
        int n = nodes.size();
        for (int k = 0; k < nk; k++) {
            String kw = kws[k];
            for (int i = 0; i < n; i++) {
                NodeInfo node = nodes.get(i);
                if (!node.clickable && !node.cls.contains("Button")) {
                    continue;
                }
                if (node.text.equalsIgnoreCase(kw)) {
                    return node;
                }
                if (node.desc.equalsIgnoreCase(kw)) {
                    return node;
                }
            }
        }
        return null;
    }

    static boolean hasScrollable(ArrayList<NodeInfo> nodes) {
        int n = nodes.size();
        for (int i = 0; i < n; i++) {
            if (nodes.get(i).scrollable) {
                return true;
            }
        }
        return false;
    }

    static int countUntried(ArrayList<NodeInfo> nodes) {
        int n = nodes.size();
        int count = 0;
        for (int i = 0; i < n; i++) {
            NodeInfo node = nodes.get(i);
            if (isSelectable(node) && triedElem(node) == 0) {
                count++;
            }
        }
        return count;
    }

    static NodeInfo findNodeByKey(ArrayList<NodeInfo> nodes, String key) {
        if (key == null || key.length() < 2) {
            return null;
        }
        int n = nodes.size();
        if (key.startsWith("R:")) {
            String want = key.substring(2);
            for (int i = 0; i < n; i++) {
                NodeInfo node = nodes.get(i);
                if (node.rid.equals(want) && isCandidate(node)) {
                    return node;
                }
            }
            return null;
        }
        if (key.startsWith("D:")) {
            String want = key.substring(2);
            for (int i = 0; i < n; i++) {
                NodeInfo node = nodes.get(i);
                if (node.desc.equals(want) && isCandidate(node)) {
                    return node;
                }
            }
            return null;
        }
        if (key.startsWith("C:")) {
            String want = key.substring(2);
            for (int i = 0; i < n; i++) {
                NodeInfo node = nodes.get(i);
                if (node.cls.equals(want) && isCandidate(node)) {
                    return node;
                }
            }
            return null;
        }
        return null;
    }

    static void setRes(String label, String target, int ok) {
        sLastLabel = label;
        sLastTarget = target;
        sLastOk = ok;
    }

    static void clearPending() {
        sPendingSrc = null;
        sPendingKind = null;
        sPendingTarget = null;
    }

    static boolean fbClickBlocked(NodeInfo node) {
        if (node == null) {
            return false;
        }
        if (node.tapBlocked) {
            return true;
        }
        if (sThrVisit > 0 && visitCount(node) >= sThrVisit) {
            return true;
        }
        return sThrTried > 0 && triedElem(node) >= sThrTried;
    }
}
