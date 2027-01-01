package controlmonkey;

/** Small pure helpers shared by all modules. */
final class Util {
    private Util() {
    }

    static void p(String s) {
        System.out.println(s);
    }

    static String cs(CharSequence cs) {
        return cs == null ? "" : cs.toString();
    }

    static String norm(String s) {
        if (s == null || s.length() <= 0) {
            return "";
        }
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if ((c >= '0' && c <= '9') || c == ':' || c == ' ' || c == '.') {
                continue;
            }
            return s;
        }
        return "#num";
    }

    static String esc(String s) {
        if (s == null) {
            return "";
        }
        return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;");
    }

    /** Positive span for Random.nextInt; guards tiny/equal bounds (e.g. 1px display). */
    static int positiveSpan(int lo, int hi) {
        int span = hi - lo;
        return span > 0 ? span : 1;
    }

    static int clampInt(int v, int lo, int hi) {
        if (v < lo) {
            return lo;
        }
        return v <= hi ? v : hi;
    }

    static String sanitizeKey(String s) {
        if (s == null) {
            return null;
        }
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if (c == '|' || c == '\t' || c == '\n' || c == '\r') {
                sb.append('_');
            } else {
                sb.append(c);
            }
        }
        return sb.toString();
    }

    static boolean validNodeTarget(String s) {
        return s != null && !s.equals("-") && !s.equals("fb:rect") && !s.equals("back");
    }

    static String kindForLabel(String label) {
        if (label == null) {
            return null;
        }
        if (label.equals("TAP_NODE") || label.equals("REPLAY_TAP") || label.equals("FB_CLICK")) {
            return "TAP";
        }
        if (label.equals("LONG_NODE") || label.equals("REPLAY_LONG") || label.equals("ESCAPE_LONG")
                || label.equals("FB_LONG_CLICK")) {
            return "LONG";
        }
        if (label.equals("SWIPE_NODE") || label.equals("REPLAY_SWIPE")) {
            return "SWIPE";
        }
        if (label.equals("BACK") || label.equals("ESCAPE_BACK") || label.equals("REPLAY_BACK")
                || label.equals("FB_BACK")) {
            return "BACK";
        }
        return null;
    }

    static String fastbotActId(String prefix, String stableKey) {
        String p = prefix == null ? "" : prefix;
        if (stableKey == null || stableKey.length() == 0) {
            return p + "0";
        }
        return p + stableKey;
    }

    static String dialogTypeName(int type) {
        switch (type) {
            case 1:
                return "PERM";
            case 2:
                return "CONFIRM";
            case 3:
                return "SYSTEM_BLOCK";
            case 4:
                return "GENERIC";
            default:
                return "DIALOG";
        }
    }
}
