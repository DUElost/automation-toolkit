package controlmonkey;

import android.os.SystemClock;
import android.view.KeyEvent;
import android.view.MotionEvent;

import java.util.Random;

import static controlmonkey.State.*;
import static controlmonkey.Util.*;

/** Touch/key event construction and all input actions on display 2. */
final class Input {
    private Input() {
    }

    static MotionEvent makeEvent(long downTime, long eventTime, int action, float x, float y) {
        return Platform.makeMotionEvent(downTime, eventTime, action, x, y);
    }

    static boolean injectEvent(MotionEvent event) {
        return Platform.injectInput(event, 1);
    }

    static boolean injectKeyEvent(KeyEvent event) {
        return Platform.injectInput(event, 1);
    }

    static boolean tap(int x, int y) {
        long downTime = SystemClock.uptimeMillis();
        boolean down = injectEvent(makeEvent(downTime, downTime, 0, x, y));
        SystemClock.sleep(40L);
        boolean up = injectEvent(makeEvent(downTime, SystemClock.uptimeMillis(), 1, x, y));
        return down & up;
    }

    private static final Swipe.Sink SWIPE_SINK = new Swipe.Sink() {
        @Override
        public long uptime() {
            return SystemClock.uptimeMillis();
        }

        @Override
        public boolean inject(long downTime, long eventTime, int action, float x, float y) {
            return injectEvent(makeEvent(downTime, eventTime, action, x, y));
        }

        @Override
        public void sleep(long ms) {
            SystemClock.sleep(ms);
        }
    };

    static boolean swipe(int x1, int y1, int x2, int y2, int steps, int durationMs) {
        return Swipe.run(SWIPE_SINK, x1, y1, x2, y2, steps, durationMs);
    }

    static boolean tapNode(NodeInfo node) {
        Bounds r = node.bounds;
        int xm = r.width() / 8;
        int ym = r.height() / 8;
        int xLeft = r.left + xm;
        int xRight = r.right - xm;
        if (xRight <= xLeft) {
            xRight = xLeft;
        }
        int xSpan = xRight - xLeft;
        if (xSpan > 0) {
            xLeft += sRandom.nextInt(xSpan);
        }
        int yTop = r.top + ym;
        int yBottom = r.bottom - ym;
        if (yBottom <= yTop) {
            yBottom = yTop;
        }
        int ySpan = yBottom - yTop;
        if (ySpan > 0) {
            yTop += sRandom.nextInt(ySpan);
        }
        return tap(xLeft, yTop);
    }

    static boolean swipeInNode(NodeInfo node) {
        Bounds r = node.bounds;
        int midX = r.width() / 2 + r.left;
        int margin = r.height() / 10;
        int top = r.top + margin;
        int bottom = r.bottom - margin;
        if (bottom <= top) {
            return false;
        }
        if (sRandom.nextBoolean()) {
            int tmp = top;
            top = bottom;
            bottom = tmp;
        }
        return swipe(midX, top, midX, bottom, 6, 200);
    }

    static boolean globalGesture() {
        int seq = sGestureSeq;
        sGestureSeq++;
        seq &= 3;
        Random rnd = sRandom;
        int w = sProfile.width;
        int h = sProfile.height;
        int yMin = (h * 50) / DeviceProfile.DEFAULT_HEIGHT;
        int yMax = (h * 200) / DeviceProfile.DEFAULT_HEIGHT;
        int a = rnd.nextInt(positiveSpan(yMin, yMax)) + yMin;
        int xMin = (w * 50) / DeviceProfile.DEFAULT_WIDTH;
        int xMax = (w * 245) / DeviceProfile.DEFAULT_WIDTH;
        int b = rnd.nextInt(positiveSpan(xMin, xMax)) + xMin;
        int left = (w * 20) / DeviceProfile.DEFAULT_WIDTH;
        int right = (w * 275) / DeviceProfile.DEFAULT_WIDTH;
        int upper = (h * 30) / DeviceProfile.DEFAULT_HEIGHT;
        int lower = (h * 200) / DeviceProfile.DEFAULT_HEIGHT;
        int x1;
        int y1;
        int x2;
        int y2;
        if (seq == 0) {
            x1 = left;
            y1 = a;
            x2 = right;
            y2 = a;
        } else if (seq == 1) {
            x1 = right;
            y1 = a;
            x2 = left;
            y2 = a;
        } else if (seq == 2) {
            x1 = b;
            y1 = lower;
            x2 = b;
            y2 = upper;
        } else {
            x1 = b;
            y1 = upper;
            x2 = b;
            y2 = lower;
        }
        return swipe(x1, y1, x2, y2, 8, 300);
    }

    static boolean randTap() {
        Random rnd = sRandom;
        int x = rnd.nextInt(sProfile.width);
        int y = rnd.nextInt(sProfile.height);
        return tap(x, y);
    }

    static boolean backKey() {
        int remaining = 2;
        while (true) {
            long t1 = SystemClock.uptimeMillis();
            KeyEvent down = Platform.makeKeyEvent(t1, t1, 0, 4, 0, 0, -1, 0, 0, 0x101);
            Platform.setDisplayId(down, sProfile.displayId);
            boolean downOk = injectKeyEvent(down);
            SystemClock.sleep(30L);
            long t2 = SystemClock.uptimeMillis();
            KeyEvent up = Platform.makeKeyEvent(t2, t2, 1, 4, 0, 0, -1, 0, 0, 0x101);
            Platform.setDisplayId(up, sProfile.displayId);
            boolean upOk = injectKeyEvent(up);
            boolean ok = downOk & upOk;
            if (ok) {
                return true;
            }
            remaining--;
            if (remaining <= 0) {
                return false;
            }
            SystemClock.sleep(150L);
        }
    }

    static boolean longPress(int x, int y) {
        long downTime = SystemClock.uptimeMillis();
        boolean down = injectEvent(makeEvent(downTime, downTime, 0, x, y));
        SystemClock.sleep(720L);
        boolean up = injectEvent(makeEvent(downTime, SystemClock.uptimeMillis(), 1, x, y));
        return down | up;
    }

    static boolean longPressNode(NodeInfo node) {
        Bounds r = node.bounds;
        return longPress(r.centerX(), r.centerY());
    }

    static boolean tapRect(int x1, int y1, int x2, int y2) {
        int xm = (x2 - x1) / 8;
        int ym = (y2 - y1) / 8;
        int xLeft = x1 + xm;
        int xRight = x2 - xm;
        if (xRight <= xLeft) {
            xRight = xLeft;
        }
        int xSpan = xRight - xLeft;
        if (xSpan > 0) {
            xLeft += sRandom.nextInt(xSpan);
        }
        int yTop = y1 + ym;
        int yBottom = y2 - ym;
        if (yBottom <= yTop) {
            yBottom = yTop;
        }
        int ySpan = yBottom - yTop;
        if (ySpan > 0) {
            yTop += sRandom.nextInt(ySpan);
        }
        return tap(xLeft, yTop);
    }

    static boolean fbSwipeRect(int x1, int y1, int x2, int y2, int dir) {
        if (x2 <= x1) {
            x1 = 0;
            y1 = 0;
            x2 = sProfile.width;
            y2 = sProfile.height;
        }
        if (y2 <= y1) {
            x1 = 0;
            y1 = 0;
            x2 = sProfile.width;
            y2 = sProfile.height;
        }
        int xm = (x2 - x1) / 8;
        int ym = (y2 - y1) / 8;
        int left = x1 + xm;
        int right = x2 - xm;
        if (right <= left) {
            left = x1;
            right = x2;
        }
        int top = y1 + ym;
        int bottom = y2 - ym;
        if (bottom <= top) {
            top = y1;
            bottom = y2;
        }
        int cx = (left + right) / 2;
        int cy = (top + bottom) / 2;
        int sx;
        int sy;
        int ex;
        int ey;
        if (dir == 0) {
            sx = cx;
            sy = top;
            ex = cx;
            ey = bottom;
        } else if (dir == 1) {
            sx = cx;
            sy = bottom;
            ex = cx;
            ey = top;
        } else if (dir == 2) {
            sx = left;
            sy = cy;
            ex = right;
            ey = cy;
        } else {
            sx = right;
            sy = cy;
            ex = left;
            ey = cy;
        }
        return swipe(sx, sy, ex, ey, 8, 250);
    }
}
