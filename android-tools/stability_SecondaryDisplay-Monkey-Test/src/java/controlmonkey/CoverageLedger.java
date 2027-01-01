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
        java.util.HashSet<String> pageSet = new java.util.HashSet<String>();
        if (sPages != null) {
            for (String key : sPages.keySet()) {
                if (pn >= MAX_PAGES) {
                    break;
                }
                if (pageSet.add(key)) {
                    if (pn > 0) {
                        sb.append(',');
                    }
                    sb.append('"').append(Json.esc(key)).append('"');
                    pn++;
                }
            }
        }
        if (sHistoricalPages != null) {
            for (String key : sHistoricalPages) {
                if (pn >= MAX_PAGES) {
                    break;
                }
                if (key != null && key.length() > 0 && pageSet.add(key)) {
                    if (pn > 0) {
                        sb.append(',');
                    }
                    sb.append('"').append(Json.esc(key)).append('"');
                    pn++;
                }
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
            String fileProfile = Json.str(root, "profile", "");
            int fileDisplay = Json.integer(root, "display_id", -1);
            if (fileProfile.length() > 0 && sProfile != null
                    && !fileProfile.equals(sProfile.profileName)) {
                Util.p("[ControlMonkey] coverage.json skipped: profile mismatch");
                return;
            }
            if (fileDisplay >= 0 && sProfile != null && fileDisplay != sProfile.displayId) {
                Util.p("[ControlMonkey] coverage.json skipped: display_id mismatch");
                return;
            }
            Object po = root.get("pages");
            if (po instanceof List) {
                List<Object> pages = Json.arr(po);
                if (sHistoricalPages == null) {
                    sHistoricalPages = new java.util.HashSet<String>();
                }
                for (int i = 0; i < pages.size() && sHistoricalPages.size() < MAX_PAGES; i++) {
                    Object p = pages.get(i);
                    if (!(p instanceof String)) {
                        continue;
                    }
                    String key = (String) p;
                    if (key.length() > 0) {
                        sHistoricalPages.add(key);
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
                            Math.max(0, Json.integer(m, "attempts", 0)),
                            Math.max(0, Json.integer(m, "effects", 0)),
                            Math.max(0, Json.integer(m, "fails", 0)),
                            Json.integer(m, "first", -1),
                            Json.integer(m, "last", 0));
                }
            }
        } catch (Exception e) {
            Util.p("[ControlMonkey] coverage.json load failed: " + e.getMessage());
        }
    }
}
