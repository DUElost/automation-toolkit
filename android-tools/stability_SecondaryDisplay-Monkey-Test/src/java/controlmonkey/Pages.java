package controlmonkey;

import java.util.ArrayList;
import java.util.HashMap;

import static controlmonkey.State.*;
import static controlmonkey.Util.*;

/** Pure page identity, per-visit scheduling, adaptive thresholds and transition recording. */
final class Pages {
    private Pages() {
    }

    static String stablePageKey(ArrayList<NodeInfo> nodes) {
        StringBuilder sb = new StringBuilder();
        int n = nodes.size();
        for (int i = 0; i < n; i++) {
            NodeInfo node = nodes.get(i);
            if (node.blocked) {
                continue;
            }
            sb.append(NodeOps.coverSig(node)).append(';');
        }
        return Integer.toHexString(sb.toString().hashCode());
    }

    static String rawPageKey(ArrayList<NodeInfo> nodes) {
        StringBuilder sb = new StringBuilder();
        int n = nodes.size();
        for (int i = 0; i < n; i++) {
            sb.append(NodeOps.legacySig(nodes.get(i))).append(';');
        }
        return Integer.toHexString(sb.toString().hashCode());
    }

    static int beginPage(ArrayList<NodeInfo> nodes) {
        String key = stablePageKey(nodes);
        if (sRawPages != null) {
            sRawPages.add(rawPageKey(nodes));
        }
        String last = sLastPage;
        boolean same = last != null && key.equals(last);
        if (!same) {
            sSamePageStreak = 0;
            sLastPage = key;
        } else {
            sSamePageStreak++;
        }
        sCurStableKey = key;
        HashMap<String, Integer> pages = sPages;
        Integer existing = pages.get(key);
        if (existing != null) {
            int id = existing.intValue();
            sCurPageId = id;
            return id;
        }
        int id = pages.size() + 1;
        pages.put(key, Integer.valueOf(id));
        String label = "";
        for (int i = 0; i < nodes.size(); i++) {
            NodeInfo node = nodes.get(i);
            if (NodeOps.isCandidate(node)) {
                label = node.cls + "|" + node.text + "|" + node.desc + "|nodes=" + nodes.size();
                break;
            }
        }
        sPageLabels.add(label);
        sCurPageId = id;
        return id;
    }

    static void computeStableKey(ArrayList<NodeInfo> nodes) {
        sCurStableKey = stablePageKey(nodes);
    }

    private static int mapGet(HashMap<String, Integer> m, String key) {
        if (m == null) {
            return 0;
        }
        Integer v = m.get(key);
        return v == null ? 0 : v.intValue();
    }

    private static void mapPut(HashMap<String, Integer> m, String key, int value) {
        if (m != null) {
            m.put(key, Integer.valueOf(value));
        }
    }

    static void updatePageStats(ArrayList<NodeInfo> nodes) {
        String key = sCurStableKey;
        if (key == null || key.length() == 0) {
            sPageMode = 0;
            return;
        }
        int visitedSize = sVisited.size();
        if (visitedSize > sPrevVisitedSize) {
            String lastAct = sLastActPageKey;
            if (lastAct != null && lastAct.length() > 0) {
                mapPut(sPgLastNew, lastAct, sCurStep + 1);
                mapPut(sPgDone, lastAct, 0);
            }
            sPrevVisitedSize = visitedSize;
        }
        if (sSamePageStreak == 0) {
            mapPut(sPgSteps, key, 0);
            mapPut(sPgEnter, key, sCurStep + 1);
            mapPut(sPgLastNew, key, 0);
            sReplayPage = null;
            sReplayCnt = 0;
        }
        int steps = mapGet(sPgSteps, key) + 1;
        mapPut(sPgSteps, key, steps);
        int untried = NodeOps.countUntried(nodes);
        mapPut(sPgUntried, key, untried);
        int marker = mapGet(sPgLastNew, key);
        if (marker == 0) {
            marker = mapGet(sPgEnter, key);
        }
        int stale = (sCurStep + 1) - marker;
        int budget = sPageBudget;
        if (budget > 0 && mapGet(sPgDone, key) != 0) {
            budget = budget / 4;
            if (budget < 4) {
                budget = 4;
            }
        }
        int mode = 0;
        if (sSatSteps > 0 || sPageBudget > 0) {
            if (budget > 0 && steps >= budget) {
                mode = 2;
            } else if (untried <= 0) {
                if (NodeOps.hasScrollable(nodes)) {
                    mode = 1;
                } else if (sSatSteps > 0 && stale >= sSatSteps) {
                    mode = 2;
                }
            }
        }
        sPageMode = mode;
        if (mode == 2) {
            mapPut(sPgDone, key, 1);
            sSatEscapes++;
        }
        sLastActPageKey = key;
        if (!key.equals(sLogPageKey) || mode != sLogMode) {
            sLogPageKey = key;
            sLogMode = mode;
            p("[ControlMonkey] PAGE page=" + sCurPageId + " mode=" + mode
                    + " steps=" + steps + " untried=" + untried + " stale=" + stale);
        }
        adaptThresholds();
    }

    static void adaptThresholds() {
        if (!sUseFastbot) {
            return;
        }
        if (sSamePageStreak != 0 && (sCurStep % 10) != 0) {
            return;
        }
        if (sSatSteps <= 0 && sPageBudget <= 0) {
            return;
        }
        String key = sCurStableKey;
        if (key == null || key.length() == 0) {
            return;
        }
        int visit = sBaseVisit;
        int tried = sBaseTried;
        int scroll = sBaseScrollPct;
        int steps = mapGet(sPgSteps, key);
        int lastNew = mapGet(sPgLastNew, key);
        boolean productive = lastNew != 0;
        int marker = productive ? lastNew : mapGet(sPgEnter, key);
        int stale = (sCurStep + 1) - marker;
        int half = sSatSteps <= 0 ? 10 : sSatSteps / 2;
        int untried = mapGet(sPgUntried, key);
        if (steps >= 5 && productive && stale < half) {
            if (visit > 0) {
                visit = clampInt(visit + 1, 2, 8);
            }
            if (scroll > 0) {
                scroll = clampInt(scroll - 10, 0, 70);
            }
        } else if (sSatSteps > 0 && stale >= half && untried > 0) {
            if (visit > 0) {
                visit = clampInt(visit - 1, 1, 8);
            }
            if (tried > 0) {
                tried = clampInt(tried - 1, 1, 4);
            }
            if (scroll > 0) {
                scroll = clampInt(scroll + 20, 0, 70);
            }
        }
        boolean changed = false;
        if (visit != sThrVisit) {
            sThrVisit = visit;
            changed = true;
        }
        if (tried != sThrTried) {
            sThrTried = tried;
            changed = true;
        }
        if (scroll != sThrScrollPct) {
            sThrScrollPct = scroll;
            changed = true;
        }
        if (changed) {
            sAdapts++;
            p("[ControlMonkey] ADAPT page=" + sCurPageId + " visit=" + visit + " tried=" + tried + " scroll=" + scroll);
        }
    }

    static void setPendingAction() {
        if (sLastOk == 0) {
            NodeOps.clearTransitionPending();
            return;
        }
        String src = sCurStableKey;
        if (src == null) {
            return;
        }
        String kind = kindForLabel(sLastLabel);
        if (kind == null) {
            NodeOps.clearTransitionPending();
            return;
        }
        String target = "-";
        if (kind.equals("TAP") || kind.equals("LONG") || kind.equals("SWIPE")) {
            if (!validNodeTarget(sLastTarget)) {
                NodeOps.clearTransitionPending();
                return;
            }
            target = sLastTargetKey;
            if (target == null) {
                NodeOps.clearTransitionPending();
                return;
            }
        }
        sPendingSrc = src;
        sPendingKind = kind;
        sPendingTarget = target;
    }

    static void recordTransition() {
        String src = sPendingSrc;
        if (src == null) {
            return;
        }
        String kind = sPendingKind;
        if (kind == null) {
            return;
        }
        String dst = sCurStableKey;
        if (dst == null) {
            return;
        }
        if (!dst.equals(src)) {
            String key = src + "|" + kind + "|" + sPendingTarget;
            HashMap<String, String> trans = sTrans;
            if (trans.containsKey(key) || trans.size() < 200) {
                trans.put(key, dst);
            }
        }
        NodeOps.clearTransitionPending();
    }
}
