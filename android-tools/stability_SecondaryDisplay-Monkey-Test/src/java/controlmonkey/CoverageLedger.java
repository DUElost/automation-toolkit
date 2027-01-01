package controlmonkey;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;

import static controlmonkey.State.*;

/** Lightweight cross-run coverage ledger (coverage.json); transitions.txt stays compatible. */
final class CoverageLedger {
    static final int MAX_PAGES = 500;
    static final int MAX_ACTIONS = PageActionState.MAX_ENTRIES;

    private CoverageLedger() {
    }

    static String buildJson() {
        StringBuilder sb = new StringBuilder();
        sb.append("{\"schema\":1,\"profile\":\"")
                .append(Json.esc(sProfile == null ? "" : sProfile.profileName))
                .append("\",\"display_id\":").append(sProfile == null ? 0 : sProfile.displayId)
                .append(",\"pages\":[");
        int pn = 0;
        if (sPages != null) {
            for (String key : sPages.keySet()) {
                if (pn >= MAX_PAGES) {
                    break;
                }
                if (pn > 0) {
                    sb.append(',');
                }
                sb.append('"').append(Json.esc(key)).append('"');
                pn++;
            }
        }
        sb.append("],\"actions\":[");
        ArrayList<PageActionState.Entry> list = new ArrayList<PageActionState.Entry>(PageActionState.entries());
        int an = 0;
        for (int i = 0; i < list.size() && an < MAX_ACTIONS; i++) {
            PageActionState.Entry e = list.get(i);
            if (an > 0) {
                sb.append(',');
            }
            sb.append('{')
                    .append("\"page\":\"").append(Json.esc(e.page)).append('"')
                    .append(",\"kind\":\"").append(Json.esc(e.kind)).append('"')
                    .append(",\"target\":\"").append(Json.esc(e.target)).append('"')
                    .append(",\"attempts\":").append(e.attempts)
                    .append(",\"effects\":").append(e.effectCount)
                    .append(",\"fails\":").append(e.failCount)
                    .append(",\"first\":").append(e.firstStep)
                    .append(",\"last\":").append(e.lastStep)
                    .append('}');
            an++;
        }
        sb.append("]}");
        return sb.toString();
    }

    static void write() {
        Artifacts.writeText(Artifacts.coveragePath(), buildJson());
    }

    static void load() {
        String text = Artifacts.readText(Artifacts.coveragePath());
        if (text == null || text.trim().length() == 0) {
            return;
        }
        try {
            Object rootObj = Json.parse(text);
            Map<String, Object> root = Json.obj(rootObj);
            Object po = root.get("pages");
            if (po instanceof List) {
                List<Object> pages = Json.arr(po);
                if (sPages == null) {
                    sPages = new java.util.HashMap<String, Integer>();
                    sPageLabels = new ArrayList<String>();
                }
                for (int i = 0; i < pages.size() && sPages.size() < MAX_PAGES; i++) {
                    Object p = pages.get(i);
                    if (!(p instanceof String)) {
                        continue;
                    }
                    String key = (String) p;
                    if (key.length() > 0 && !sPages.containsKey(key)) {
                        int id = sPages.size() + 1;
                        sPages.put(key, Integer.valueOf(id));
                        if (sPageLabels != null) {
                            sPageLabels.add("");
                        }
                    }
                }
            }
            Object ao = root.get("actions");
            if (ao instanceof List) {
                List<Object> actions = Json.arr(ao);
                for (int i = 0; i < actions.size(); i++) {
                    Object o = actions.get(i);
                    if (!(o instanceof Map)) {
                        continue;
                    }
                    Map<String, Object> m = Json.obj(o);
                    PageActionState.mergeEntry(
                            Json.str(m, "page", ""),
                            Json.str(m, "kind", ""),
                            Json.str(m, "target", ""),
                            Json.integer(m, "attempts", 0),
                            Json.integer(m, "effects", 0),
                            Json.integer(m, "fails", 0),
                            Json.integer(m, "first", -1),
                            Json.integer(m, "last", 0));
                }
            }
        } catch (Exception e) {
            Util.p("[ControlMonkey] coverage.json load failed: " + e.getMessage());
        }
    }
}
