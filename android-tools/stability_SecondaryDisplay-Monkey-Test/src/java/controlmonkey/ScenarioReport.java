package controlmonkey;

import java.util.ArrayList;
import java.util.List;

/** Pure scenario report JSON builder. */
final class ScenarioReport {
    static final class Entry {
        String id = "";
        String description = "";
        boolean ok;
        boolean injectOk;
        boolean observed;
        boolean cleanupOk;
        boolean recovered;
        boolean expectRecovery = true;
        boolean newPage;
        boolean loadingSeen;
        boolean crashNew;
        boolean tombstoneNew;
        boolean residualProc;
        long durationMs;
        int baselineNodes;
        int observedNodes;
        int observedWins;
        int newElementCount;
        String baselinePkg = "";
        String observedPkg = "";
        String baselinePageKey = "";
        String observedPageKey = "";
        boolean afterDisplayOn;
        int afterNodes;
        int afterWins;
        String afterPkg = "";
        String afterPageKey = "";
        ArrayList<String> matched = new ArrayList<String>();
        ArrayList<String> unmatched = new ArrayList<String>();
        ArrayList<String> newElements = new ArrayList<String>();
        int injectStep = -1;
        int cleanupStep = -1;
        int newPagesDuring;
        int failsDuring;
        int emptiesDuring;
        ArrayList<String> events = new ArrayList<String>();
    }

    private ScenarioReport() {
    }

    static String buildJson(String mode, List<Entry> entries, DeviceProfile profile, long startedAt) {
        StringBuilder sb = new StringBuilder();
        int ok = 0;
        int observed = 0;
        int recovered = 0;
        int newPages = 0;
        int newElements = 0;
        int loading = 0;
        int crashes = 0;
        int tombstones = 0;
        int residuals = 0;
        int failsDuring = 0;
        int emptiesDuring = 0;
        sb.append("{\"schema\":1,\"mode\":\"").append(Json.esc(mode)).append('"')
                .append(",\"profile\":\"").append(Json.esc(profile == null ? "" : profile.profileName)).append('"')
                .append(",\"display_id\":").append(profile == null ? -1 : profile.displayId)
                .append(",\"width\":").append(profile == null ? 0 : profile.width)
                .append(",\"height\":").append(profile == null ? 0 : profile.height)
                .append(",\"started_at\":").append(startedAt)
                .append(",\"scenarios\":[");
        for (int i = 0; i < entries.size(); i++) {
            Entry e = entries.get(i);
            if (e.ok) {
                ok++;
            }
            if (e.observed) {
                observed++;
            }
            if (e.recovered) {
                recovered++;
            }
            if (e.newPage) {
                newPages++;
            }
            newElements += e.newElementCount;
            if (e.loadingSeen) {
                loading++;
            }
            if (e.crashNew) {
                crashes++;
            }
            if (e.tombstoneNew) {
                tombstones++;
            }
            if (e.residualProc) {
                residuals++;
            }
            failsDuring += e.failsDuring;
            emptiesDuring += e.emptiesDuring;
            if (i > 0) {
                sb.append(',');
            }
            sb.append('{')
                    .append("\"id\":\"").append(Json.esc(e.id)).append('"')
                    .append(",\"description\":\"").append(Json.esc(e.description)).append('"')
                    .append(",\"ok\":").append(e.ok)
                    .append(",\"inject_ok\":").append(e.injectOk)
                    .append(",\"observed\":").append(e.observed)
                    .append(",\"cleanup_ok\":").append(e.cleanupOk)
                    .append(",\"expect_recovery\":").append(e.expectRecovery)
                    .append(",\"recovered\":").append(e.recovered)
                    .append(",\"new_page\":").append(e.newPage)
                    .append(",\"new_elements_count\":").append(e.newElementCount)
                    .append(",\"new_elements\":").append(strArray(e.newElements))
                    .append(",\"loading_seen\":").append(e.loadingSeen)
                    .append(",\"crash_new\":").append(e.crashNew)
                    .append(",\"tombstone_new\":").append(e.tombstoneNew)
                    .append(",\"residual_proc\":").append(e.residualProc)
                    .append(",\"duration_ms\":").append(e.durationMs)
                    .append(",\"baseline\":{\"pkg\":\"").append(Json.esc(e.baselinePkg))
                    .append("\",\"nodes\":").append(e.baselineNodes)
                    .append(",\"page_key\":\"").append(Json.esc(e.baselinePageKey)).append("\"}")
                    .append(",\"observed_snapshot\":{\"pkg\":\"").append(Json.esc(e.observedPkg))
                    .append("\",\"nodes\":").append(e.observedNodes)
                    .append(",\"wins\":").append(e.observedWins)
                    .append(",\"page_key\":\"").append(Json.esc(e.observedPageKey)).append("\"}")
                    .append(",\"after\":{\"on\":").append(e.afterDisplayOn)
                    .append(",\"pkg\":\"").append(Json.esc(e.afterPkg))
                    .append("\",\"nodes\":").append(e.afterNodes)
                    .append(",\"wins\":").append(e.afterWins)
                    .append(",\"page_key\":\"").append(Json.esc(e.afterPageKey)).append("\"}")
                    .append(",\"matched\":").append(strArray(e.matched))
                    .append(",\"unmatched\":").append(strArray(e.unmatched));
            if (e.injectStep >= 0 || e.cleanupStep >= 0 || e.events.size() > 0) {
                sb.append(",\"inject_step\":").append(e.injectStep)
                        .append(",\"cleanup_step\":").append(e.cleanupStep)
                        .append(",\"new_pages_during\":").append(e.newPagesDuring)
                        .append(",\"fails_during\":").append(e.failsDuring)
                        .append(",\"empties_during\":").append(e.emptiesDuring)
                        .append(",\"events\":").append(strArray(e.events));
            }
            sb.append('}');
        }
        sb.append("],\"summary\":{")
                .append("\"total\":").append(entries.size())
                .append(",\"ok\":").append(ok)
                .append(",\"failed\":").append(entries.size() - ok)
                .append(",\"observed\":").append(observed)
                .append(",\"recovered\":").append(recovered)
                .append(",\"new_pages\":").append(newPages)
                .append(",\"new_elements\":").append(newElements)
                .append(",\"loading_seen\":").append(loading)
                .append(",\"crashes\":").append(crashes)
                .append(",\"tombstones\":").append(tombstones)
                .append(",\"residual_procs\":").append(residuals)
                .append(",\"fails_during\":").append(failsDuring)
                .append(",\"empties_during\":").append(emptiesDuring)
                .append("}}");
        return sb.toString();
    }

    private static String strArray(List<String> values) {
        StringBuilder sb = new StringBuilder("[");
        if (values != null) {
            for (int i = 0; i < values.size(); i++) {
                if (i > 0) {
                    sb.append(',');
                }
                sb.append('"').append(Json.esc(values.get(i))).append('"');
            }
        }
        return sb.append(']').toString();
    }
}
