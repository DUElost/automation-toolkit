package controlmonkey;

import static controlmonkey.State.*;

/** Empty-window classification and counters (Stage 1 observation). */
final class Empty {
    static final int OFF = 1;
    static final int NO_WIN = 2;
    static final int NO_ROOT = 3;

    private Empty() {
    }

    static int classifyEmpty(boolean displayOn, int winCount) {
        if (!displayOn) {
            return OFF;
        }
        if (winCount <= 0) {
            return NO_WIN;
        }
        return NO_ROOT;
    }

    static String reasonName(int reason) {
        if (reason == OFF) {
            return "off";
        }
        if (reason == NO_WIN) {
            return "no_win";
        }
        if (reason == NO_ROOT) {
            return "no_root";
        }
        return "unknown";
    }

    static void record(int reason) {
        if (reason == OFF) {
            sEmptyOff++;
        } else if (reason == NO_WIN) {
            sEmptyNoWin++;
        } else if (reason == NO_ROOT) {
            sEmptyNoRoot++;
        }
    }

    static int rawEmpty() {
        return sEmptyTree + sEmptyRecovered;
    }
}
