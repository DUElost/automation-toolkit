package controlmonkey;

/** Pure-Java replacement for the small subset of android.graphics.Rect used by the engine. */
public final class Bounds {
    public int left;
    public int top;
    public int right;
    public int bottom;

    public Bounds() {
    }

    public Bounds(int left, int top, int right, int bottom) {
        this.left = left;
        this.top = top;
        this.right = right;
        this.bottom = bottom;
    }

    public int width() {
        return right - left;
    }

    public int height() {
        return bottom - top;
    }

    public int centerX() {
        return (left + right) >> 1;
    }

    public int centerY() {
        return (top + bottom) >> 1;
    }

    public boolean contains(int x, int y) {
        return left < right && top < bottom && x >= left && x < right && y >= top && y < bottom;
    }

    /** Matches android.graphics.Rect.toString() so log lines stay byte-compatible. */
    @Override
    public String toString() {
        return "Rect(" + left + ", " + top + " - " + right + ", " + bottom + ")";
    }
}
