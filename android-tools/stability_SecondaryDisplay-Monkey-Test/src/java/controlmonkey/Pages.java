package controlmonkey;

import java.util.ArrayList;
import java.util.HashMap;

import static controlmonkey.State.*;
import static controlmonkey.Util.*;

/** Pure page identity, per-visit scheduling, adaptive thresholds and transition recording. */
final class Pages {
    private Pages() {
    }

    static int beginPage(ArrayList<NodeInfo> nodes) {
        StringBuilder sb = new StringBuilder();
        int n = nodes.size();
        for (int i = 0; i < n; i++) {
            sb.append(nodes.get(i).sig).append(';');
        }
        String key = sb.toString();
        String last = sLastPage;
        boolean same = last != null && key.equals(last);
        if (!same) {
            sSamePageStreak = 0;
            sLastPage = key;
        } else {
            sSamePageStreak++;
        }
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
        for (int i = 0; i < n; i++) {
            NodeInfo node = nodes.get(i);
            if (NodeOps.isCandidate(node)) {
                label = node.cls + "|" + node.text + "|" + node.desc + "|nodes=" + n;
                break;
            }
        }
        sPageLabels.add(label);
        sCurPageId = id;
        return id;
    }

    static void computeStableKey(ArrayList<NodeInfo> nodes) {
        StringBuilder sb = new StringBuilder();
        int n = nodes.size();
        for (int i = 0; i < n; i++) {
            NodeInfo node = nodes.get(i);
            sb.append(node.cls).append('|').append(node.desc).append('|').append(node.rid).append(';');
        }
        sCurStableKey = Integer.toHexString(sb.toString().hashCode());
    }

    static void updatePageStats(ArrayList<NodeInfo> nodes) {
        int pid = sCurPageId;
        if (pid <= 0 || pid >= 256) {
            sPageMode = 0;
            return;
        }
        int visitedSize = sVisited.size();
        if (visitedSize > sPrevVisitedSize) {
            int lastAct = sLastActPageId;
            if (lastAct > 0 && lastAct < 256) {
                sPgLastNew[lastAct] = sCurStep + 1;
                sPgDone[lastAct] = 0;
            }
            sPrevVisitedSize = visitedSize;
        }
        if (sSamePageStreak == 0) {
            sPgSteps[pid] = 0;
            sPgEnter[pid] = sCurStep + 1;
            sPgLastNew[pid] = 0;
            sReplayPage = null;
            sReplayCnt = 0;
        }
        sPgSteps[pid]++;
        int untried = NodeOps.countUntried(nodes);
        sPgUntried[pid] = untried;
        int marker = sPgLastNew[pid];
        if (marker == 0) {
            marker = sPgEnter[pid];
        }
        int stale = (sCurStep + 1) - marker;
        int budget = sPageBudget;
        if (budget > 0 && sPgDone[pid] != 0) {
            budget = budget / 4;
            if (budget < 4) {
                budget = 4;
            }
        }
        int mode = 0;
        if (sSatSteps > 0 || sPageBudget > 0) {
            if (budget > 0 && sPgSteps[pid] >= budget) {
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
            sPgDone[pid] = 1;
            sSatEscapes++;
        }
        sLastActPageId = pid;
        if (pid != sLogPage || mode != sLogMode) {
            sLogPage = pid;
            sLogMode = mode;
            p("[ControlMonkey] PAGE page=" + pid + " mode=" + mode
                    + " steps=" + sPgSteps[pid] + " untried=" + untried + " stale=" + stale);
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
        int pid = sCurPageId;
        if (pid <= 0 || pid >= 256) {
            return;
        }
        int visit = sBaseVisit;
        int tried = sBaseTried;
        int scroll = sBaseScrollPct;
        int steps = sPgSteps[pid];
        int lastNew = sPgLastNew[pid];
        boolean productive = lastNew != 0;
        int marker = productive ? lastNew : sPgEnter[pid];
        int stale = (sCurStep + 1) - marker;
        int half = sSatSteps <= 0 ? 10 : sSatSteps / 2;
        int untried = sPgUntried[pid];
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
            p("[ControlMonkey] ADAPT page=" + pid + " visit=" + visit + " tried=" + tried + " scroll=" + scroll);
        }
    }

    static void setPendingAction() {
        if (sLastOk == 0) {
            NodeOps.clearPending();
            return;
        }
        String src = sCurStableKey;
        if (src == null) {
            return;
        }
        String kind = kindForLabel(sLastLabel);
        if (kind == null) {
            NodeOps.clearPending();
            return;
        }
        String target = "-";
        if (kind.equals("TAP") || kind.equals("LONG") || kind.equals("SWIPE")) {
            if (!validNodeTarget(sLastTarget)) {
                NodeOps.clearPending();
                return;
            }
            target = sLastTargetKey;
            if (target == null) {
                NodeOps.clearPending();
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
        NodeOps.clearPending();
    }
}
