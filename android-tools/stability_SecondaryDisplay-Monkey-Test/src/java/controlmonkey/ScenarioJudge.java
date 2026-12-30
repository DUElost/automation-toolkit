package controlmonkey;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;

/** Pure scenario command/predicate validation, observation matching and recovery decisions. */
final class ScenarioJudge {
    private ScenarioJudge() {
    }

    static boolean isValidCommand(String cmd) {
        if (cmd == null || cmd.length() == 0) {
            return false;
        }
        if (cmd.equals("wake") || cmd.startsWith("wake:")
                || cmd.equals("swipeup") || cmd.startsWith("swipeup:")) {
            return true;
        }
        if (cmd.startsWith("sh:")) {
            return cmd.substring(3).trim().length() > 0;
        }
        if (cmd.startsWith("click:")) {
            return cmd.substring(6).trim().length() > 0;
        }
        if (cmd.startsWith("sleep:")) {
            try {
                return Integer.parseInt(cmd.substring(6).trim()) >= 0;
            } catch (NumberFormatException e) {
                return false;
            }
        }
        return false;
    }

    static boolean isValidPredicate(String pred) {
        if (pred == null) {
            return false;
        }
        int idx = firstOp(pred);
        if (idx <= 0) {
            return false;
        }
        String key = pred.substring(0, idx);
        String rest = pred.substring(idx);
        if (key.equals("on") || key.equals("loading")) {
            if (!rest.startsWith("=")) {
                return false;
            }
            String val = rest.substring(1);
            return val.equals("true") || val.equals("false");
        }
        if (key.equals("wins") || key.equals("nodes") || key.equals("battery")) {
            return parseNumericExpr(rest) != null;
        }
        if (key.equals("pkg") || key.equals("text") || key.equals("desc")
                || key.equals("rid") || key.equals("page") || key.equals("log")) {
            return rest.startsWith("=") && rest.length() > 1;
        }
        return false;
    }

    static boolean matches(ScenarioObservation obs, String pred, String baselineLog) {
        if (obs == null || !isValidPredicate(pred)) {
            return false;
        }
        int idx = firstOp(pred);
        String key = pred.substring(0, idx);
        String rest = pred.substring(idx);
        if (key.equals("on")) {
            return obs.displayOn == Boolean.parseBoolean(rest.substring(1));
        }
        if (key.equals("loading")) {
            return obs.loading == Boolean.parseBoolean(rest.substring(1));
        }
        if (key.equals("wins")) {
            Integer want = parseNumericExpr(rest);
            return want != null && compare(obs.wins, rest, want.intValue());
        }
        if (key.equals("nodes")) {
            Integer want = parseNumericExpr(rest);
            return want != null && compare(obs.nodes, rest, want.intValue());
        }
        if (key.equals("battery")) {
            Integer want = parseNumericExpr(rest);
            return want != null && obs.batteryLevel >= 0
                    && compare(obs.batteryLevel, rest, want.intValue());
        }
        String val = rest.substring(1);
        if (key.equals("pkg")) {
            return obs.pkg != null && obs.pkg.equals(val);
        }
        if (key.equals("text")) {
            return contains(obs.texts, val);
        }
        if (key.equals("desc")) {
            return contains(obs.descs, val);
        }
        if (key.equals("rid")) {
            return contains(obs.rids, val);
        }
        if (key.equals("page")) {
            return obs.pageKey != null && obs.pageKey.equals(val);
        }
        if (key.equals("log")) {
            int now = count(obs.logText, val);
            int before = baselineLog == null ? 0 : count(baselineLog, val);
            return now > before;
        }
        return false;
    }

    private static int firstOp(String s) {
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if (c == '=' || c == '<' || c == '>') {
                return i;
            }
        }
        return -1;
    }

    static ArrayList<String> matched(ScenarioObservation obs, List<String> preds, String baselineLog) {
        ArrayList<String> out = new ArrayList<String>();
        if (preds == null) {
            return out;
        }
        for (int i = 0; i < preds.size(); i++) {
            String p = preds.get(i);
            if (matches(obs, p, baselineLog)) {
                out.add(p);
            }
        }
        return out;
    }

    static ArrayList<String> unmatched(ScenarioObservation obs, List<String> preds, String baselineLog) {
        ArrayList<String> out = new ArrayList<String>();
        if (preds == null) {
            return out;
        }
        for (int i = 0; i < preds.size(); i++) {
            String p = preds.get(i);
            if (!matches(obs, p, baselineLog)) {
                out.add(p);
            }
        }
        return out;
    }

    static boolean allMatch(ScenarioObservation obs, List<String> preds, String baselineLog) {
        return unmatched(obs, preds, baselineLog).isEmpty();
    }

    static boolean isModeCamera(String pkg, String shellPkg, int nodes, List<String> rids) {
        if (nodes != 5 || pkg == null || shellPkg == null
                || shellPkg.length() == 0 || !pkg.contains(shellPkg)) {
            return false;
        }
        if (rids != null) {
            for (int i = 0; i < rids.size(); i++) {
                String rid = rids.get(i);
                if (rid != null && rid.contains("mode_camera")) {
                    return true;
                }
            }
        }
        return false;
    }

    static boolean isRecovered(ScenarioObservation baseline, ScenarioObservation after, boolean strict) {
        if (after == null || !after.displayOn || after.wins <= 0 || after.loading) {
            return false;
        }
        if (strict && baseline != null && baseline.pageKey != null
                && baseline.pageKey.length() > 0
                && !after.pageKey.equals(baseline.pageKey)) {
            return false;
        }
        return true;
    }

    static ArrayList<String> newElements(List<String> baseline, List<String> current) {
        HashSet<String> base = new HashSet<String>();
        if (baseline != null) {
            for (int i = 0; i < baseline.size(); i++) {
                base.add(baseline.get(i));
            }
        }
        ArrayList<String> out = new ArrayList<String>();
        HashSet<String> seen = new HashSet<String>();
        if (current != null) {
            for (int i = 0; i < current.size(); i++) {
                String e = current.get(i);
                if (e != null && !base.contains(e) && seen.add(e)) {
                    out.add(e);
                }
            }
        }
        return out;
    }

    static boolean isNewPage(ScenarioObservation baseline, ScenarioObservation observed) {
        if (baseline == null || observed == null) {
            return false;
        }
        if (baseline.pageKey == null || baseline.pageKey.length() == 0) {
            return observed.pageKey != null && observed.pageKey.length() > 0;
        }
        return !baseline.pageKey.equals(observed.pageKey);
    }

    private static boolean contains(List<String> values, String needle) {
        if (values == null || needle == null) {
            return false;
        }
        for (int i = 0; i < values.size(); i++) {
            String v = values.get(i);
            if (v != null && v.contains(needle)) {
                return true;
            }
        }
        return false;
    }

    private static int count(String text, String needle) {
        if (text == null || needle == null || needle.length() == 0) {
            return 0;
        }
        int n = 0;
        int from = 0;
        while (true) {
            int idx = text.indexOf(needle, from);
            if (idx < 0) {
                return n;
            }
            n++;
            from = idx + needle.length();
        }
    }

    private static Integer parseNumericExpr(String expr) {
        if (expr == null || expr.length() == 0) {
            return null;
        }
        String v = expr;
        if (v.startsWith(">=") || v.startsWith("<=") || v.startsWith("==")) {
            v = v.substring(2);
        } else if (v.startsWith("=") || v.startsWith(">") || v.startsWith("<")) {
            v = v.substring(1);
        }
        try {
            return Integer.valueOf(v);
        } catch (NumberFormatException e) {
            return null;
        }
    }

    private static boolean compare(int actual, String expr, int want) {
        if (expr.startsWith(">=")) {
            return actual >= want;
        }
        if (expr.startsWith("<=")) {
            return actual <= want;
        }
        if (expr.startsWith(">")) {
            return actual > want;
        }
        if (expr.startsWith("<")) {
            return actual < want;
        }
        return actual == want;
    }
}
