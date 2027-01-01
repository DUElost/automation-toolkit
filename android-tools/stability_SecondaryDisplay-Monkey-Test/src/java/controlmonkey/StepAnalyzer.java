package controlmonkey;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/** Pure offline summarizer for steps.jsonl + optional coverage.json (no Android dependency). */
final class StepAnalyzer {
    private static final int ST_UNVISITED = 0;
    private static final int ST_VALID = 1;
    private static final int ST_ATTEMPTED = 2;
    private static final int ST_SATURATED = 3;
    static final class PageStat {
        String pageKey = "";
        int steps;
        int ok;
        int fail;
        int empty;
        int firstStep = -1;
        int lastStep = -1;
        int newElements;
        LinkedHashMap<String, Integer> actions = new LinkedHashMap<String, Integer>();
    }

    private StepAnalyzer() {
    }

    static String buildJson(List<String> stepLines, String coverageJson, int limit) {
        if (limit < 0) {
            limit = 10;
        }
        int total = 0;
        int ok = 0;
        int fail = 0;
        int empty = 0;
        LinkedHashMap<String, Integer> emptyReasons = new LinkedHashMap<String, Integer>();
        LinkedHashMap<String, PageStat> pages = new LinkedHashMap<String, PageStat>();
        ArrayList<String> head = new ArrayList<String>();
        ArrayDeque<String> tail = new ArrayDeque<String>();
        if (stepLines != null) {
            for (int i = 0; i < stepLines.size(); i++) {
                String raw = stepLines.get(i);
                if (raw == null) {
                    continue;
                }
                String trimmed = raw.trim();
                if (trimmed.length() == 0) {
                    continue;
                }
                Map<String, Object> m;
                try {
                    m = Json.obj(Json.parse(trimmed));
                } catch (Exception e) {
                    continue;
                }
                total++;
                int step = Json.integer(m, "step", total - 1);
                String action = Json.str(m, "action", "");
                int stepOk = Json.integer(m, "ok", 0);
                String emptyReason = Json.str(m, "emptyReason", "");
                String pageKey = Json.str(m, "pageStableKey", "");
                if (pageKey.length() == 0) {
                    pageKey = "(none)";
                }
                if (stepOk != 0) {
                    ok++;
                } else if (emptyReason.length() > 0) {
                    empty++;
                    Integer er = emptyReasons.get(emptyReason);
                    emptyReasons.put(emptyReason, Integer.valueOf(er == null ? 1 : er.intValue() + 1));
                } else {
                    fail++;
                }
                PageStat ps = pages.get(pageKey);
                if (ps == null) {
                    ps = new PageStat();
                    ps.pageKey = pageKey;
                    pages.put(pageKey, ps);
                }
                ps.steps++;
                if (stepOk != 0) {
                    ps.ok++;
                } else if (emptyReason.length() > 0) {
                    ps.empty++;
                } else {
                    ps.fail++;
                }
                if (ps.firstStep < 0) {
                    ps.firstStep = step;
                }
                ps.lastStep = step;
                ps.newElements += Json.integer(m, "newElements", 0);
                Integer ac = ps.actions.get(action);
                ps.actions.put(action, Integer.valueOf(ac == null ? 1 : ac.intValue() + 1));
                if (limit > 0 && head.size() < limit) {
                    head.add(trimmed);
                }
                if (limit > 0) {
                    tail.addLast(trimmed);
                    if (tail.size() > limit) {
                        tail.removeFirst();
                    }
                }
            }
        }
        // coverage.json action states (threshold mirrors PageActionState: effects>0 VALID, attempts>=2 SATURATED).
        int[] globalStates = new int[4];
        LinkedHashMap<String, int[]> statesByPage = new LinkedHashMap<String, int[]>();
        Map<String, Object> cov = null;
        if (coverageJson != null && coverageJson.trim().length() > 0) {
            try {
                cov = Json.obj(Json.parse(coverageJson));
            } catch (Exception e) {
                cov = null;
            }
        }
        if (cov != null) {
            Object ao = cov.get("actions");
            if (ao instanceof List) {
                List<Object> actions = Json.arr(ao);
                for (int i = 0; i < actions.size(); i++) {
                    Object o = actions.get(i);
                    if (!(o instanceof Map)) {
                        continue;
                    }
                    Map<String, Object> am = Json.obj(o);
                    String page = Json.str(am, "page", "(none)");
                    int attempts = Json.integer(am, "attempts", 0);
                    int effects = Json.integer(am, "effects", 0);
                    int state;
                    if (attempts <= 0) {
                        state = ST_UNVISITED;
                    } else if (effects > 0) {
                        state = ST_VALID;
                    } else if (attempts >= 2) {
                        state = ST_SATURATED;
                    } else {
                        state = ST_ATTEMPTED;
                    }
                    globalStates[state]++;
                    int[] ps = statesByPage.get(page);
                    if (ps == null) {
                        ps = new int[4];
                        statesByPage.put(page, ps);
                    }
                    ps[state]++;
                }
            }
        }
        StringBuilder sb = new StringBuilder();
        sb.append("{\"schema\":1,\"total\":").append(total)
                .append(",\"ok\":").append(ok)
                .append(",\"fail\":").append(fail)
                .append(",\"empty\":").append(empty)
                .append(",\"okRate\":").append(rate(ok, total))
                .append(",\"emptyReasons\":").append(intMap(emptyReasons))
                .append(",\"actionStates\":").append(states(globalStates))
                .append(",\"pages\":[");
        boolean first = true;
        for (PageStat ps : pages.values()) {
            if (!first) {
                sb.append(',');
            }
            first = false;
            int[] psStates = statesByPage.get(ps.pageKey);
            sb.append("{\"pageKey\":\"").append(Json.esc(ps.pageKey)).append('"')
                    .append(",\"steps\":").append(ps.steps)
                    .append(",\"ok\":").append(ps.ok)
                    .append(",\"fail\":").append(ps.fail)
                    .append(",\"empty\":").append(ps.empty)
                    .append(",\"okRate\":").append(rate(ps.ok, ps.steps))
                    .append(",\"firstStep\":").append(ps.firstStep)
                    .append(",\"lastStep\":").append(ps.lastStep)
                    .append(",\"newElements\":").append(ps.newElements)
                    .append(",\"actions\":").append(intMap(ps.actions))
                    .append(",\"actionStates\":").append(states(psStates == null ? new int[4] : psStates))
                    .append('}');
        }
        sb.append("],\"head\":").append(strArray(head))
                .append(",\"tail\":").append(strArray(new ArrayList<String>(tail)))
                .append('}');
        return sb.toString();
    }

    static String buildText(List<String> stepLines, String coverageJson, int limit) {
        String json = buildJson(stepLines, coverageJson, limit);
        Map<String, Object> root = Json.obj(Json.parse(json));
        StringBuilder sb = new StringBuilder();
        sb.append("STEP_SUMMARY total=").append(Json.integer(root, "total", 0))
                .append(" ok=").append(Json.integer(root, "ok", 0))
                .append(" fail=").append(Json.integer(root, "fail", 0))
                .append(" empty=").append(Json.integer(root, "empty", 0))
                .append(" okRate=").append(root.get("okRate"))
                .append(" pages=").append(Json.arr(root.get("pages")).size()).append('\n');
        sb.append("actionStates ").append(statesText(root.get("actionStates"))).append('\n');
        List<Object> pages = Json.arr(root.get("pages"));
        for (int i = 0; i < pages.size(); i++) {
            Map<String, Object> p = Json.obj(pages.get(i));
            sb.append("page ").append(p.get("pageKey"))
                    .append(" steps=").append(p.get("steps"))
                    .append(" ok=").append(p.get("ok"))
                    .append(" fail=").append(p.get("fail"))
                    .append(" empty=").append(p.get("empty"))
                    .append(" okRate=").append(p.get("okRate"))
                    .append(" newElements=").append(p.get("newElements"))
                    .append(" states=").append(statesText(p.get("actionStates")))
                    .append('\n');
        }
        List<Object> tail = Json.arr(root.get("tail"));
        sb.append("recent_steps n=").append(tail.size()).append('\n');
        for (int i = 0; i < tail.size(); i++) {
            sb.append(tail.get(i)).append('\n');
        }
        return sb.toString();
    }

    private static String statesText(Object o) {
        if (!(o instanceof Map)) {
            return "{\"unvisited\":0,\"valid\":0,\"attempted\":0,\"saturated\":0}";
        }
        Map<String, Object> m = Json.obj(o);
        return "{\"unvisited\":" + Json.integer(m, "unvisited", 0)
                + ",\"valid\":" + Json.integer(m, "valid", 0)
                + ",\"attempted\":" + Json.integer(m, "attempted", 0)
                + ",\"saturated\":" + Json.integer(m, "saturated", 0) + "}";
    }

    private static String rate(int ok, int total) {
        double v = total <= 0 ? 0.0 : (100.0 * ok / total);
        return String.format(Locale.US, "%.2f", v);
    }

    private static String intMap(Map<String, Integer> m) {
        StringBuilder sb = new StringBuilder("{");
        boolean first = true;
        for (Map.Entry<String, Integer> e : m.entrySet()) {
            if (!first) {
                sb.append(',');
            }
            first = false;
            sb.append('"').append(Json.esc(e.getKey())).append("\":").append(e.getValue());
        }
        return sb.append('}').toString();
    }

    private static String states(int[] st) {
        return "{\"unvisited\":" + st[ST_UNVISITED]
                + ",\"valid\":" + st[ST_VALID]
                + ",\"attempted\":" + st[ST_ATTEMPTED]
                + ",\"saturated\":" + st[ST_SATURATED] + "}";
    }

    private static String strArray(List<String> list) {
        StringBuilder sb = new StringBuilder("[");
        for (int i = 0; i < list.size(); i++) {
            if (i > 0) {
                sb.append(',');
            }
            sb.append('"').append(Json.esc(list.get(i))).append('"');
        }
        return sb.append(']').toString();
    }
}
