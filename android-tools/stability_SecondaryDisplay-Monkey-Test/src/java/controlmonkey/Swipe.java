package controlmonkey;

/**
 * Swipe state machine with safe failure handling:
 * - DOWN failure: retry the swipe once from scratch (no pointer was established);
 * - later MOVE/UP failure: send ACTION_CANCEL, never retry a partial gesture.
 */
final class Swipe {
    interface Sink {
        long uptime();

        boolean inject(long downTime, long eventTime, int action, float x, float y);

        void sleep(long ms);
    }

    static final int ACTION_DOWN = 0;
    static final int ACTION_UP = 1;
    static final int ACTION_MOVE = 2;
    static final int ACTION_CANCEL = 3;

    private Swipe() {
    }

    static boolean run(Sink sink, int x1, int y1, int x2, int y2, int steps, int durationMs) {
        if (steps <= 0) {
            return false;
        }
        int stepSleep = durationMs / steps;
        if (stepSleep <= 0) {
            stepSleep = 1;
        }
        boolean retriedDown = false;
        while (true) {
            long downTime = sink.uptime();
            if (!sink.inject(downTime, sink.uptime(), ACTION_DOWN, x1, y1)) {
                if (!retriedDown) {
                    retriedDown = true;
                    sink.sleep(80L);
                    continue;
                }
                return false;
            }
            for (int i = 1; i <= steps; i++) {
                int x = ((x2 - x1) * i) / steps + x1;
                int y = ((y2 - y1) * i) / steps + y1;
                int action = i == steps ? ACTION_UP : ACTION_MOVE;
                if (!sink.inject(downTime, sink.uptime(), action, x, y)) {
                    sink.inject(downTime, sink.uptime(), ACTION_CANCEL, x, y);
                    return false;
                }
                sink.sleep(stepSleep);
            }
            return true;
        }
    }
}
