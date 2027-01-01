package controlmonkey;

import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;

/**
 * Thin per-page action state machine: UNVISITED > VALID(causal) > ATTEMPTED > SATURATED,
 * with attempts/effectCount/failCount and epoch decay so saturated loops keep a floor.
 */
final class PageActionState {
    static final int UNVISITED = 0;
    static final int VALID = 1;
    static final int ATTEMPTED = 2;
    static final int SATURATED = 3;
    static final int MAX_ENTRIES = 2000;
    static final int EPOCH_DECAY_STEPS = 100;
    private static final String SEP = "\u0001";

    static final class Entry {
        String page = "";
        String kind = "";
        String target = "";
        int attempts;
        int effectCount;
        int failCount;
        int firstStep = -1;
        int lastStep;
    }

    private static final class Agg {
        int attempts;
        int effects;
        int fails;
        int lastStep;
    }

    private static HashMap<String, Entry> sActions = new HashMap<String, Entry>();
    private static HashMap<String, Agg> sTargets = new HashMap<String, Agg>();
    private static String sPendingKey;
    private static String sPendingPage;
    private static boolean sPendingOk;
    private static boolean sPendingHasResult;

    private PageActionState() {
    }

    static void reset() {
        sActions = new HashMap<String, Entry>();
        sTargets = new HashMap<String, Agg>();
        clearPending();
    }

    private static String actionKey(String page, String kind, String target) {
        return (page == null ? "" : page) + SEP + (kind == null ? "" : kind)
                + SEP + (target == null ? "" : target);
    }

    private static String targetKey(String page, String target) {
        return (page == null ? "" : page) + SEP + (target == null ? "" : target);
    }

    private static Entry getOrCreate(String page, String kind, String target, int step) {
        String key = actionKey(page, kind, target);
        Entry e = sActions.get(key);
        if (e != null) {
            return e;
        }
        if (sActions.size() >= MAX_ENTRIES) {
            return null;
        }
        e = new Entry();
        e.page = page == null ? "" : page;
        e.kind = kind == null ? "" : kind;
        e.target = target == null ? "" : target;
        e.firstStep = step;
        e.lastStep = step;
        sActions.put(key, e);
        return e;
    }

    private static Agg agg(String page, String target, boolean create) {
        String key = targetKey(page, target);
        Agg a = sTargets.get(key);
        if (a == null && create) {
            a = new Agg();
            sTargets.put(key, a);
        }
        return a;
    }

    static Entry recordAttempt(String page, String kind, String target, int step) {
        Entry e = getOrCreate(page, kind, target, step);
        if (e == null) {
            return null;
        }
        e.attempts++;
        e.lastStep = step;
        if (e.firstStep < 0) {
            e.firstStep = step;
        }
        Agg a = agg(e.page, e.target, true);
        a.attempts++;
        a.lastStep = step;
        sPendingKey = actionKey(e.page, e.kind, e.target);
        sPendingPage = e.page;
        sPendingOk = false;
        sPendingHasResult = false;
        return e;
    }

    static void setPendingResult(boolean ok) {
        if (sPendingKey == null) {
            return;
        }
        sPendingOk = ok;
        sPendingHasResult = true;
    }

    /**
     * Resolves the previous step's last action: causal only when the action succeeded and
     * the observed normalized page key changed (sVisited must not be used as an oracle).
     */
    static void resolvePending(String newPageKey, int step) {
        if (sPendingKey == null) {
            return;
        }
        if (sPendingHasResult) {
            Entry e = sActions.get(sPendingKey);
            if (e != null) {
                boolean causal = sPendingOk && newPageKey != null
                        && !newPageKey.equals(sPendingPage);
                recordOutcomeEntry(e, sPendingOk, causal);
            }
        }
        clearPending();
    }

    static void recordOutcome(String page, String kind, String target, boolean ok, boolean causal) {
        Entry e = sActions.get(actionKey(page, kind, target));
        if (e != null) {
            recordOutcomeEntry(e, ok, causal);
        }
    }

    private static void recordOutcomeEntry(Entry e, boolean ok, boolean causal) {
        Agg a = agg(e.page, e.target, true);
        if (causal) {
            e.effectCount++;
            a.effects++;
        } else if (!ok) {
            e.failCount++;
            a.fails++;
        }
    }

    static void clearPending() {
        sPendingKey = null;
        sPendingPage = null;
        sPendingOk = false;
        sPendingHasResult = false;
    }

    static Entry get(String page, String kind, String target) {
        return sActions.get(actionKey(page, kind, target));
    }

    static int attempts(String page, String kind, String target) {
        Entry e = get(page, kind, target);
        return e == null ? 0 : e.attempts;
    }

    static int attemptsForTarget(String page, String target) {
        Agg a = agg(page, target, false);
        return a == null ? 0 : a.attempts;
    }

    static int stateOf(Entry e) {
        if (e == null || e.attempts == 0) {
            return UNVISITED;
        }
        if (e.effectCount > 0) {
            return VALID;
        }
        int threshold = State.sThrTried > 0 ? State.sThrTried : 2;
        if (e.attempts >= threshold) {
            return SATURATED;
        }
        return ATTEMPTED;
    }

    static String stateName(int state) {
        switch (state) {
            case UNVISITED: return "unvisited";
            case VALID: return "valid";
            case ATTEMPTED: return "attempted";
            case SATURATED: return "saturated";
            default: return "unknown";
        }
    }

    /**
     * Sampled weight: clamp decay first, then add status floor so VALID stays clearly above
     * decayed SATURATED (>=3), which stays above fresh SATURATED (1); UNVISITED keeps +8.
     */
    static int weighted(String page, String target, int base) {
        Agg a = agg(page, target, false);
        if (a == null || a.attempts == 0) {
            return base + 8;
        }
        int floor = base - a.attempts * 3;
        if (floor < 1) {
            floor = 1;
        }
        if (a.effects > 0) {
            return Math.max(4, floor + 2);
        }
        int threshold = State.sThrTried > 0 ? State.sThrTried : 2;
        if (a.attempts < threshold) {
            return Math.max(2, floor);
        }
        boolean historical = State.sCurStep < a.lastStep;
        boolean decayed = historical || State.sCurStep - a.lastStep >= EPOCH_DECAY_STEPS;
        if (decayed) {
            return Math.max(3, floor + 1);
        }
        return 1;
    }

    static void mergeEntry(String page, String kind, String target,
                           int attempts, int effects, int fails, int firstStep, int lastStep) {
        if (attempts <= 0) {
            return;
        }
        Entry e = getOrCreate(page, kind, target, firstStep);
        if (e == null) {
            return;
        }
        if (e.attempts == 0) {
            e.firstStep = firstStep;
            e.lastStep = lastStep;
            e.attempts = attempts;
            e.effectCount = effects;
            e.failCount = fails;
        } else {
            e.attempts += attempts;
            e.effectCount += effects;
            e.failCount += fails;
            if (firstStep >= 0 && (e.firstStep < 0 || firstStep < e.firstStep)) {
                e.firstStep = firstStep;
            }
            if (lastStep > e.lastStep) {
                e.lastStep = lastStep;
            }
        }
        Agg a = agg(e.page, e.target, true);
        a.attempts += attempts;
        a.effects += effects;
        a.fails += fails;
        if (lastStep > a.lastStep) {
            a.lastStep = lastStep;
        }
    }

    static Collection<Entry> entries() {
        return new ArrayList<Entry>(sActions.values());
    }

    static int actionCount() {
        return sActions.size();
    }

    static int countState(int state) {
        int n = 0;
        for (Entry e : sActions.values()) {
            if (stateOf(e) == state) {
                n++;
            }
        }
        return n;
    }
}
