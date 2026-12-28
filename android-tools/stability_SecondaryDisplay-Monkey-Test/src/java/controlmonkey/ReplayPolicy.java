package controlmonkey;

/** Pure replay policy for --replay=auto (legacy/off are handled by state and tryReplay). */
final class ReplayPolicy {
    static final int MODE_OFF = 0;
    static final int MODE_LEGACY = 1;
    static final int MODE_AUTO = 2;
    static final int AUTO_MIN_STEPS = 20;
    static final int AUTO_HEURISTIC_MAX_PCT = 10;
    static final int AUTO_FASTBOT_MAX_PCT = 5;

    private ReplayPolicy() {
    }

    /**
     * Auto policy: heuristic keeps the legacy trigger with a dynamic ratio budget; fastbot only
     * replays on scheduler ESCAPE (mode == 2) and has a tighter ratio budget. All limits scale
     * with stepsDone, so runtimeMin-only long runs are covered as well.
     */
    static boolean allowAuto(int mode, boolean fastbot, int pageMode, int stepsDone, int replays) {
        if (mode != MODE_AUTO) {
            return true;
        }
        if (fastbot && pageMode != 2) {
            return false;
        }
        int maxPct = fastbot ? AUTO_FASTBOT_MAX_PCT : AUTO_HEURISTIC_MAX_PCT;
        if (stepsDone >= AUTO_MIN_STEPS && replays * 100 >= stepsDone * maxPct) {
            return false;
        }
        return true;
    }
}
