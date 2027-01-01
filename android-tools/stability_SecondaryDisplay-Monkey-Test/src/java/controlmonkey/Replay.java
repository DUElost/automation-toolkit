package controlmonkey;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Iterator;
import java.util.Map;

import static controlmonkey.State.*;

/** Stuck-page edge replay: execution and untried-edge selection. */
final class Replay {
    private Replay() {
    }

    static int execReplay(ArrayList<NodeInfo> nodes, String edgeKey, String dst) {
        String[] parts = edgeKey.split("\\|", 3);
        if (parts.length < 3) {
            return 0;
        }
        String kind = parts[1];
        String targetKey = parts[2];
        String label;
        String target;
        int ok;
        if ("BACK".equals(kind)) {
            if (!sFocused) {
                return 2;
            }
            ok = Input.backKey() ? 1 : 0;
            label = "REPLAY_BACK";
            target = "back";
        } else if ("TAP".equals(kind)) {
            NodeInfo node = NodeOps.findNodeByKey(nodes, targetKey);
            if (!NodeOps.replayAllowed(node)) {
                return 0;
            }
            NodeOps.markElemAction(node, "TAP");
            NodeOps.markVisited(node);
            ok = Input.tapNode(node) ? 1 : 0;
            target = NodeOps.nodeTarget(node);
            label = "REPLAY_TAP";
        } else if ("LONG".equals(kind)) {
            NodeInfo node = NodeOps.findNodeByKey(nodes, targetKey);
            if (!NodeOps.replayAllowed(node)) {
                return 0;
            }
            NodeOps.markElemAction(node, "LONG");
            NodeOps.markVisited(node);
            ok = Input.longPressNode(node) ? 1 : 0;
            target = NodeOps.nodeTarget(node);
            label = "REPLAY_LONG";
        } else if ("SWIPE".equals(kind)) {
            NodeInfo node = NodeOps.findNodeByKey(nodes, targetKey);
            if (!NodeOps.replayAllowed(node)) {
                return 0;
            }
            NodeOps.markElemAction(node, "SWIPE");
            NodeOps.markVisited(node);
            ok = Input.swipeInNode(node) ? 1 : 0;
            target = NodeOps.nodeTarget(node);
            label = "REPLAY_SWIPE";
        } else {
            return 0;
        }
        sReplays++;
        String page = sReplayPage;
        if (page == null || !page.equals(sCurStableKey)) {
            sReplayPage = sCurStableKey;
            sReplayCnt = 1;
        } else {
            sReplayCnt++;
        }
        NodeOps.setRes(label, target, ok);
        return 1;
    }

    static boolean tryReplay(ArrayList<NodeInfo> nodes) {
        if (!sReplayOn || (sPageMode != 2 && sSamePageStreak < 6) || sCurStableKey == null
                || sTrans == null || sTrans.size() <= 0) {
            return false;
        }
        if (!ReplayPolicy.allowAuto(sReplayMode, sUseFastbot, sPageMode, sStepsDone, sReplays)) {
            return false;
        }
        String cur = sCurStableKey;
        String replayPage = sReplayPage;
        if (replayPage != null && replayPage.equals(cur) && sReplayCnt >= 2) {
            return false;
        }
        String prefix = cur + "|";
        HashMap<String, String> trans = sTrans;
        HashSet<String> tried = sTransTried;
        boolean hasUntried = false;
        for (Map.Entry<String, String> entry : trans.entrySet()) {
            String key = entry.getKey();
            if (key.startsWith(prefix) && !tried.contains(key)
                    && entry.getValue() != null && !entry.getValue().equals(cur)) {
                hasUntried = true;
                break;
            }
        }
        if (!hasUntried) {
            Iterator<String> it = tried.iterator();
            while (it.hasNext()) {
                if (it.next().startsWith(prefix)) {
                    it.remove();
                }
            }
        }
        for (Map.Entry<String, String> entry : trans.entrySet()) {
            String key = entry.getKey();
            if (!key.startsWith(prefix) || tried.contains(key)) {
                continue;
            }
            String value = entry.getValue();
            if (value == null || value.equals(cur)) {
                continue;
            }
            tried.add(key);
            int result = execReplay(nodes, key, value);
            if (result == 1) {
                return true;
            }
            if (result == 2) {
                tried.remove(key);
            }
        }
        return false;
    }
}
