package controlmonkey;

import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashSet;
import java.util.List;
import java.util.Map;

/** Pure attribution rules and dedupe for incident analysis. */
final class IncidentAnalyzer {
    private IncidentAnalyzer() {
    }

    static ArrayList<IncidentFinding> analyze(IncidentInput in) {
        ArrayList<IncidentFinding> out = new ArrayList<IncidentFinding>();
        if (in == null) {
            return out;
        }
        parsePlatformEvents(in, out);
        parseCrashes(in, out);
        parseAnrs(in, out);
        parseNativeTombstones(in, out);
        analyzeDisplay(in, out);
        analyzeModeCamera(in, out);
        analyzeScenarioFailures(in, out);
        analyzeInjectionFailures(in, out);
        dedupeAndSort(out);
        return out;
    }

    private static final class Crash {
        String timestamp = "";
        String process = "";
        String exceptionClass = "";
        String sample = "";
        String header = "";
        String source = "";
    }

    private static void parseCrashes(IncidentInput in, ArrayList<IncidentFinding> out) {
        parseCrashBuffer(in.crashLog, "raw/logcat_crash.txt", in, out);
        parseCrashBuffer(in.mainLog, "raw/logcat_main.txt", in, out);
    }

    private static void parseCrashBuffer(String text, String source, IncidentInput in,
                                         ArrayList<IncidentFinding> out) {
        Crash cur = null;
        ArrayList<String> lines = new ArrayList<String>();
        addLines(lines, text);
        int distance = 0;
        for (int i = 0; i < lines.size(); i++) {
            String line = lines.get(i);
            if (line.contains("FATAL EXCEPTION")) {
                if (cur != null) {
                    emitCrash(in, out, cur);
                }
                cur = new Crash();
                cur.timestamp = timestampOf(line);
                cur.header = line.trim();
                cur.source = source;
                distance = 0;
                continue;
            }
            if (cur == null) {
                continue;
            }
            distance++;
            if (distance > 40) {
                emitCrash(in, out, cur);
                cur = null;
                continue;
            }
            if (line.contains("Process:")) {
                int p = line.indexOf("Process:");
                String rest = line.substring(p + "Process:".length()).trim();
                int comma = rest.indexOf(',');
                if (comma >= 0) {
                    rest = rest.substring(0, comma).trim();
                }
                if (rest.length() > 0 && cur.process.length() == 0) {
                    cur.process = rest;
                }
            }
            if (cur.exceptionClass.length() == 0 && cur.process.length() > 0
                    && distance <= 25
                    && (line.contains("Exception") || line.contains("Error"))) {
                cur.exceptionClass = exceptionClassOf(line);
                cur.sample = line;
            }
        }
        if (cur != null) {
            emitCrash(in, out, cur);
        }
    }

    private static void emitCrash(IncidentInput in, ArrayList<IncidentFinding> out, Crash c) {
        IncidentFinding f = new IncidentFinding();
        f.kind = crashKind(c.process, in);
        boolean pk = platformKnown(in);
        double baseConf = f.kind.equals("other_crash") ? 0.5 : (f.kind.equals("systemui_crash") ? 0.9 : 0.95);
        f.confidence = pk ? Math.min(0.55, baseConf) : baseConf * 0.8;
        f.disposition = "fallback";
        f.process = c.process;
        f.timestamp = c.timestamp;
        String base = c.exceptionClass.length() > 0 ? c.exceptionClass : c.header;
        f.signature = "crash:" + shortHash(base);
        f.evidence.add(c.source.length() > 0 ? c.source : "raw/logcat_crash.txt");
        f.summary = "FATAL EXCEPTION in " + (c.process.length() > 0 ? c.process : "unknown")
                + (c.exceptionClass.length() > 0 ? " (" + c.exceptionClass + ")" : "")
                + (pk ? " (logcat fallback; platform source primary)" : "");
        out.add(f);
    }

    static String crashKind(String process, IncidentInput in) {
        String p = process == null ? "" : process;
        if (in.cameraPkg != null && in.cameraPkg.length() > 0 && p.contains(in.cameraPkg)) {
            return "camera_crash";
        }
        if (in.shellPkg != null && in.shellPkg.length() > 0 && p.contains(in.shellPkg)) {
            return "externaldisplay_crash";
        }
        if (p.contains("com.android.systemui")) {
            return "systemui_crash";
        }
        return "other_crash";
    }

    private static void parseAnrs(IncidentInput in, ArrayList<IncidentFinding> out) {
        ArrayList<String> lines = new ArrayList<String>();
        addLines(lines, in.eventsLog);
        addLines(lines, in.mainLog);
        for (int i = 0; i < lines.size(); i++) {
            String line = lines.get(i);
            if (!line.contains("am_anr") && !line.contains("ANR in ")) {
                continue;
            }
            String pkg = "";
            String reason = "";
            if (line.contains("ANR in ")) {
                int p = line.indexOf("ANR in ") + "ANR in ".length();
                int end = p;
                while (end < line.length()) {
                    char c = line.charAt(end);
                    if (c == ' ' || c == ',' || c == '\t') {
                        break;
                    }
                    end++;
                }
                pkg = line.substring(p, end).trim();
                reason = line.substring(end).trim();
            } else {
                int lb = line.indexOf('[');
                int rb = line.indexOf(']', lb + 1);
                if (lb >= 0 && rb > lb) {
                    String[] parts = line.substring(lb + 1, rb).split(",");
                    for (int k = 0; k < parts.length; k++) {
                        String token = parts[k].trim();
                        if (looksLikePackage(token)) {
                            pkg = token;
                            break;
                        }
                    }
                    if (parts.length > 4) {
                        reason = parts[parts.length - 1].trim();
                    }
                }
            }
            if (pkg.length() == 0) {
                pkg = "unknown";
            }
            IncidentFinding f = new IncidentFinding();
            f.kind = "anr";
            boolean pk = platformKnown(in);
            f.confidence = pk ? 0.55 : 0.7;
            f.disposition = "fallback";
            f.process = pkg;
            f.timestamp = timestampOf(line);
            f.signature = "anr:" + shortHash(pkg + "|" + reason);
            f.evidence.add(line.contains("am_anr") ? "raw/logcat_events.txt" : "raw/logcat_main.txt");
            f.summary = "ANR in " + pkg + (pk ? " (logcat fallback; platform source primary)" : "");
            out.add(f);
        }
    }

    private static void parseNativeTombstones(IncidentInput in, ArrayList<IncidentFinding> out) {
        HashSet<String> before = new HashSet<String>();
        if (in.tombstonesBeforeListing != null) {
            String[] bl = in.tombstonesBeforeListing.split("\\n");
            for (int i = 0; i < bl.length; i++) {
                String line = bl[i].trim();
                if (line.length() > 0) {
                    before.add(line);
                }
            }
        }
        String[] after = in.tombstonesListing == null ? new String[0]
                : in.tombstonesListing.split("\\n");
        for (int i = 0; i < after.length; i++) {
            String line = after[i].trim();
            if (line.length() == 0) {
                continue;
            }
            String name = tombstoneName(line);
            if (name.length() == 0) {
                continue;
            }
            if (in.tombstonesBeforeListing != null && before.contains(line)) {
                continue;
            }
            if (in.tombstonesBeforeListing == null) {
                // No baseline supplied: only flag when the crash log also reports a fatal signal.
                if (!in.crashLog.contains("Fatal signal") && !in.mainLog.contains("Fatal signal")) {
                    continue;
                }
            }
            IncidentFinding f = new IncidentFinding();
            f.kind = "native_tombstone";
            f.confidence = platformKnown(in) ? 0.6 : 0.8;
            f.disposition = "fallback";
            f.process = "";
            f.timestamp = tombstoneTime(line);
            f.signature = "tombstone:" + shortHash(line);
            f.evidence.add("raw/tombstones.txt");
            if (in.tombstonesBeforeListing != null) {
                f.evidence.add("raw/tombstones_before.txt");
            }
            f.summary = "new tombstone entry: " + name;
            out.add(f);
        }
        String[] sources = {"raw/logcat_crash.txt", "raw/logcat_main.txt"};
        String[] texts = {in.crashLog, in.mainLog};
        for (int b = 0; b < sources.length; b++) {
            String[] cl = texts[b] == null ? new String[0] : texts[b].split("\n");
            for (int i = 0; i < cl.length; i++) {
                String line = cl[i];
                if (!line.contains("Fatal signal")) {
                    continue;
                }
                IncidentFinding f = new IncidentFinding();
                f.kind = "native_tombstone";
                f.confidence = platformKnown(in) ? 0.55 : 0.7;
                f.disposition = "fallback";
                f.process = "";
                f.timestamp = timestampOf(line);
                f.signature = "fatal_signal:" + shortHash(normalizeSignal(line));
                f.evidence.add(sources[b]);
                f.summary = "fatal signal reported in crash buffer";
                out.add(f);
            }
        }
    }

    private static void analyzeDisplay(IncidentInput in, ArrayList<IncidentFinding> out) {
        Map<String, Object> sr = parseObj(in.scenarioReportJson);
        boolean batteryExpected = scenarioPassed(sr, "battery_low_15");
        String ds = in.displayStateText == null ? "" : in.displayStateText;
        boolean targetOff = false;
        String[] dlines = ds.split("\n");
        for (int i = 0; i < dlines.length; i++) {
            String line = dlines[i];
            if (!lineMatchesDisplayId(line, in.displayId)) {
                continue;
            }
            if (line.contains("state OFF") || line.contains("mScreenState=OFF")) {
                targetOff = true;
                break;
            }
        }
        if (targetOff) {
            IncidentFinding f = new IncidentFinding();
            f.kind = "display_off";
            f.confidence = 0.95;
            f.disposition = "controlmonkey";
            f.process = in.shellPkg;
            f.signature = "display_state=OFF";
            f.evidence.add("raw/display_state.txt");
            f.summary = "display " + in.displayId + " reported OFF at collection";
            out.add(f);
        }
        Map<String, Object> summary = parseObj(in.summaryJson);
        if (summary == null) {
            return;
        }
        Map<String, Object> er = null;
        Object eo = summary.get("emptyReasons");
        if (eo instanceof Map) {
            er = Json.obj(eo);
        }
        int off = 0;
        if (er != null) {
            off = Json.integer(er, "off", 0);
        }
        if (off > 0) {
            IncidentFinding f = new IncidentFinding();
            f.kind = "display_off";
            f.confidence = batteryExpected ? 0.9 : 0.7;
            f.disposition = batteryExpected ? "expected" : "controlmonkey";
            f.process = in.shellPkg;
            f.signature = "emptyReasons.off=" + off;
            f.evidence.add("raw/controlmonkey/summary.json");
            f.summary = batteryExpected
                    ? "expected display-off soft-off empty window(s) from passing battery_low_15 scenario"
                    : "summary records " + off + " display-off empty window(s)";
            out.add(f);
        }
    }

    private static void analyzeModeCamera(IncidentInput in, ArrayList<IncidentFinding> out) {
        Map<String, Object> sr = parseObj(in.scenarioReportJson);
        if (sr != null) {
            Object so = sr.get("scenarios");
            if (so instanceof List) {
                List<Object> list = Json.arr(so);
                for (int i = 0; i < list.size(); i++) {
                    Object o = list.get(i);
                    if (!(o instanceof Map)) {
                        continue;
                    }
                    Map<String, Object> sc = Json.obj(o);
                    boolean loading = Json.bool(sc, "loading_seen", false);
                    if (!loading) {
                        continue;
                    }
                    String id = Json.str(sc, "id", "unknown");
                    boolean passed = Json.bool(sc, "ok", false);
                    IncidentFinding f = new IncidentFinding();
                    f.kind = "window_stuck/mode_camera";
                    f.confidence = 0.9;
                    f.disposition = passed ? "expected" : "controlmonkey";
                    f.process = in.shellPkg;
                    f.signature = "scenario:" + id + ":loading_seen";
                    f.evidence.add("raw/controlmonkey/scenario_report.json");
                    f.summary = passed
                            ? "expected mode_camera transition during passing scenario " + id
                            : "mode_camera loading observed in failing scenario " + id;
                    out.add(f);
                }
            }
        }
        for (int i = 0; i < in.expectedModeCameraPages.size(); i++) {
            String page = in.expectedModeCameraPages.get(i);
            IncidentFinding f = new IncidentFinding();
            f.kind = "window_stuck/mode_camera";
            f.confidence = 0.8;
            f.disposition = "expected";
            f.process = in.shellPkg;
            f.signature = "expected-page:" + page;
            f.evidence.add("raw/controlmonkey/pages/" + page);
            f.summary = "expected camera launch cover/mode_camera page snapshot " + page;
            out.add(f);
        }
        for (int i = 0; i < in.modeCameraPages.size(); i++) {
            String page = in.modeCameraPages.get(i);
            IncidentFinding f = new IncidentFinding();
            f.kind = "window_stuck/mode_camera";
            f.confidence = 0.65;
            f.disposition = "candidate";
            f.process = in.shellPkg;
            f.signature = "page:" + page;
            f.evidence.add("raw/controlmonkey/pages/" + page);
            f.summary = "page snapshot " + page + " contains mode_camera (context-only)";
            out.add(f);
        }
    }

    private static void analyzeScenarioFailures(IncidentInput in, ArrayList<IncidentFinding> out) {
        Map<String, Object> sr = parseObj(in.scenarioReportJson);
        if (sr == null) {
            return;
        }
        Object so = sr.get("scenarios");
        if (!(so instanceof List)) {
            return;
        }
        List<Object> list = Json.arr(so);
        for (int i = 0; i < list.size(); i++) {
            Object o = list.get(i);
            if (!(o instanceof Map)) {
                continue;
            }
            Map<String, Object> sc = Json.obj(o);
            if (Json.bool(sc, "ok", true)) {
                continue;
            }
            String id = Json.str(sc, "id", "unknown");
            IncidentFinding f = new IncidentFinding();
            f.kind = "scenario_failure";
            f.confidence = 0.8;
            f.disposition = "controlmonkey";
            f.process = in.shellPkg;
            f.signature = "scenario:" + id;
            f.evidence.add("raw/controlmonkey/scenario_report.json");
            f.summary = "scenario " + id + " failed (observed=" + Json.bool(sc, "observed", false)
                    + ", cleanup_ok=" + Json.bool(sc, "cleanup_ok", false)
                    + ", recovered=" + Json.bool(sc, "recovered", false) + ")";
            out.add(f);
        }
    }

    private static void analyzeInjectionFailures(IncidentInput in, ArrayList<IncidentFinding> out) {
        Map<String, Object> summary = parseObj(in.summaryJson);
        if (summary == null) {
            return;
        }
        int fail = Json.integer(summary, "fail", 0);
        if (fail <= 0) {
            return;
        }
        int steps = Json.integer(summary, "steps", 0);
        boolean lowRate = steps > 0 && fail * 100 < steps;
        boolean hasCrash = hasCrashEvidence(out);
        IncidentFinding f = new IncidentFinding();
        f.kind = "injection_fail_transient";
        f.disposition = (hasCrash || !lowRate) ? "candidate" : "info";
        f.confidence = hasCrash ? 0.45 : (lowRate ? 0.4 : 0.65);
        f.process = "";
        f.signature = "fail=" + fail;
        f.evidence.add("raw/controlmonkey/summary.json");
        f.summary = "summary reports " + fail + " injection failure(s)"
                + (hasCrash ? " alongside crash/tombstone/anr evidence"
                : lowRate ? " below 1% transient threshold (" + steps + " steps)"
                : " without crash/tombstone/anr evidence");
        out.add(f);
    }

    private static boolean lineMatchesDisplayId(String line, int displayId) {
        String needle = "Display id ";
        int idx = line.indexOf(needle);
        if (idx < 0) {
            return false;
        }
        int p = idx + needle.length();
        int end = p;
        while (end < line.length() && line.charAt(end) >= '0' && line.charAt(end) <= '9') {
            end++;
        }
        if (end == p) {
            return false;
        }
        if (end < line.length()) {
            char c = line.charAt(end);
            if (c >= '0' && c <= '9') {
                return false;
            }
        }
        try {
            return Integer.parseInt(line.substring(p, end)) == displayId;
        } catch (NumberFormatException e) {
            return false;
        }
    }

    private static void dedupeAndSort(ArrayList<IncidentFinding> out) {
        ArrayList<IncidentFinding> merged = new ArrayList<IncidentFinding>();
        HashSet<String> keys = new HashSet<String>();
        for (int i = 0; i < out.size(); i++) {
            IncidentFinding f = out.get(i);
            String key = f.dedupeKey();
            if (keys.add(key)) {
                merged.add(f);
                continue;
            }
            for (int k = 0; k < merged.size(); k++) {
                IncidentFinding m = merged.get(k);
                if (m.dedupeKey().equals(key)) {
                    m.occurrences++;
                    for (int e = 0; e < f.evidence.size(); e++) {
                        if (!m.evidence.contains(f.evidence.get(e))) {
                            m.evidence.add(f.evidence.get(e));
                        }
                    }
                    break;
                }
            }
        }
        Collections.sort(merged, new Comparator<IncidentFinding>() {
            @Override
            public int compare(IncidentFinding a, IncidentFinding b) {
                int c = a.kind.compareTo(b.kind);
                if (c != 0) {
                    return c;
                }
                c = a.timestamp.compareTo(b.timestamp);
                if (c != 0) {
                    return c;
                }
                c = a.process.compareTo(b.process);
                if (c != 0) {
                    return c;
                }
                return a.signature.compareTo(b.signature);
            }
        });
        out.clear();
        out.addAll(merged);
    }

    private static void parsePlatformEvents(IncidentInput in, ArrayList<IncidentFinding> out) {
        for (int i = 0; i < in.platformEvents.size(); i++) {
            String line = in.platformEvents.get(i).trim();
            if (line.length() == 0) {
                continue;
            }
            String[] parts = line.split("\\|", 3);
            if (parts.length < 3) {
                continue;
            }
            long mtime;
            try {
                mtime = Long.parseLong(parts[0]);
            } catch (NumberFormatException e) {
                continue;
            }
            if (in.windowStartEpochSec > 0 && mtime < in.windowStartEpochSec) {
                continue;
            }
            String path = parts[2].trim();
            String kind = platformKind(path);
            IncidentFinding f = new IncidentFinding();
            f.kind = kind;
            f.confidence = kind.equals("platform_event") ? 0.8
                    : kind.equals("platform_restart") ? 0.9 : 0.95;
            f.disposition = kind.equals("platform_event") ? "platform_info" : "platform";
            f.process = "";
            f.timestamp = String.valueOf((mtime / 60L) * 60L);
            String dir = platformDir(path);
            String file = platformFile(path);
            f.signature = "platform:" + shortHash(dir + "|" + f.timestamp + "|" + kind);
            f.evidence.add("raw/platform_events.txt");
            f.summary = "platform event (" + kind + ") " + dir + " file=" + file;
            out.add(f);
        }
    }

    static String verdict(IncidentInput in, List<IncidentFinding> findings) {
        boolean platformHard = false;
        boolean fallbackHard = false;
        boolean cmAnomaly = false;
        boolean candidate = false;
        boolean expected = false;
        for (int i = 0; i < findings.size(); i++) {
            IncidentFinding f = findings.get(i);
            if (f.disposition.equals("platform") && isHardKind(f.kind)) {
                platformHard = true;
            }
            if (f.disposition.equals("fallback") && isHardKind(f.kind)) {
                fallbackHard = true;
            }
            if (f.disposition.equals("controlmonkey")) {
                cmAnomaly = true;
            }
            if (f.disposition.equals("candidate")) {
                candidate = true;
            }
            if (f.disposition.equals("expected")) {
                expected = true;
            }
        }
        if (platformHard) {
            return "confirmed_platform_defect";
        }
        if (fallbackHard && !platformKnown(in)) {
            return "confirmed_defect";
        }
        if (cmAnomaly) {
            return "controlmonkey_anomaly";
        }
        if (candidate || fallbackHard) {
            return "anomaly_candidate";
        }
        if (expected) {
            return "expected_transition";
        }
        return "no_issue";
    }

    private static boolean isHardKind(String kind) {
        return kind.equals("camera_crash") || kind.equals("externaldisplay_crash")
                || kind.equals("systemui_crash") || kind.equals("other_crash")
                || kind.equals("anr") || kind.equals("native_tombstone")
                || kind.equals("platform_crash") || kind.equals("platform_anr")
                || kind.equals("platform_native_tombstone") || kind.equals("platform_restart")
                || kind.equals("platform_kernel_exception") || kind.equals("platform_watchdog");
    }

    private static boolean hasCrashEvidence(List<IncidentFinding> out) {
        for (int i = 0; i < out.size(); i++) {
            IncidentFinding f = out.get(i);
            if (!f.disposition.equals("expected") && isHardKind(f.kind)) {
                return true;
            }
        }
        return false;
    }

    private static boolean platformKnown(IncidentInput in) {
        return in.platformName != null && in.platformName.length() > 0
                && !in.platformName.equals("unknown");
    }

    private static String platformKind(String path) {
        String p = stripPlatformRoots(path == null ? "" : path.toLowerCase());
        String[] segs = p.split("/");
        boolean ne = false;
        boolean anr = false;
        boolean restart = false;
        boolean je = false;
        boolean ke = false;
        boolean watchdog = false;
        boolean tombstone = false;
        for (int i = 0; i < segs.length; i++) {
            String seg = segs[i];
            if (seg.length() == 0) {
                continue;
            }
            if (seg.contains("tombstone")) {
                tombstone = true;
            }
            if (seg.contains("anr")) {
                anr = true;
            }
            if (seg.contains("reboot") || seg.contains("restart")) {
                restart = true;
            }
            if (segHasToken(seg, "ne")) {
                ne = true;
            }
            if (segHasToken(seg, "je") || segHasToken(seg, "fatal")) {
                je = true;
            }
            if (segHasToken(seg, "ke")) {
                ke = true;
            }
            if (segHasToken(seg, "swt") || segHasToken(seg, "hwt")) {
                watchdog = true;
            }
        }
        if (tombstone || ne) {
            return "platform_native_tombstone";
        }
        if (anr) {
            return "platform_anr";
        }
        if (restart) {
            return "platform_restart";
        }
        if (ke) {
            return "platform_kernel_exception";
        }
        if (watchdog) {
            return "platform_watchdog";
        }
        if (je) {
            return "platform_crash";
        }
        return "platform_event";
    }

    private static String stripPlatformRoots(String p) {
        String[] roots = {
                "/data/ylog/uniview_exception/", "/data/ylog/uniview_event/",
                "/data/ylog/", "/data/aee_exp/", "/data/vendor/aee_exp/",
                "/data/vendor/mtklog/aee_exp/", "/data/mtklog/aee_exp/",
                "/data/anr/", "/data/tombstones/"
        };
        for (int i = 0; i < roots.length; i++) {
            if (p.startsWith(roots[i])) {
                p = p.substring(roots[i].length());
                break;
            }
        }
        return p;
    }

    private static boolean segHasToken(String seg, String token) {
        String[] parts = seg.split("[^a-z0-9]+");
        for (int i = 0; i < parts.length; i++) {
            if (parts[i].equals(token)) {
                return true;
            }
        }
        return false;
    }

    private static String platformDir(String path) {
        int slash = path.lastIndexOf('/');
        return slash > 0 ? path.substring(0, slash) : path;
    }

    private static String platformFile(String path) {
        int slash = path.lastIndexOf('/');
        return slash >= 0 ? path.substring(slash + 1) : path;
    }

    private static boolean scenarioPassed(Map<String, Object> sr, String id) {
        if (sr == null) {
            return false;
        }
        Object so = sr.get("scenarios");
        if (!(so instanceof List)) {
            return false;
        }
        List<Object> list = Json.arr(so);
        for (int i = 0; i < list.size(); i++) {
            Object o = list.get(i);
            if (!(o instanceof Map)) {
                continue;
            }
            Map<String, Object> sc = Json.obj(o);
            if (id.equals(Json.str(sc, "id", "")) && Json.bool(sc, "ok", false)) {
                return true;
            }
        }
        return false;
    }

    static Map<String, Object> parseObj(String json) {
        if (json == null || json.trim().length() == 0) {
            return null;
        }
        try {
            Object v = Json.parse(json);
            if (v instanceof Map) {
                return Json.obj(v);
            }
        } catch (Exception e) {
            return null;
        }
        return null;
    }

    private static void addLines(ArrayList<String> out, String text) {
        if (text == null || text.length() == 0) {
            return;
        }
        String[] lines = text.split("\\n");
        for (int i = 0; i < lines.length; i++) {
            out.add(lines[i]);
        }
    }

    private static String timestampOf(String line) {
        String t = line.trim();
        if (t.length() == 0) {
            return "";
        }
        String[] p = t.split("\\s+");
        if (p.length >= 2 && p[0].matches("\\d\\d-\\d\\d") && p[1].matches("\\d\\d:\\d\\d:\\d\\d\\.\\d+")) {
            return p[0] + " " + p[1];
        }
        if (p.length >= 1 && p[0].matches("\\d{10,}(\\.\\d+)?")) {
            return p[0];
        }
        return "";
    }

    private static String exceptionClassOf(String line) {
        String t = line;
        int colon = t.indexOf("AndroidRuntime:");
        if (colon >= 0) {
            t = t.substring(colon + "AndroidRuntime:".length());
        }
        t = t.trim();
        int c = t.indexOf(':');
        if (c > 0) {
            t = t.substring(0, c).trim();
        }
        if (t.length() > 120) {
            t = t.substring(0, 120);
        }
        return t;
    }

    private static boolean looksLikePackage(String s) {
        if (s.length() < 3 || !s.contains(".")) {
            return false;
        }
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
                    || (c >= '0' && c <= '9') || c == '.' || c == '_')) {
                return false;
            }
        }
        return true;
    }

    private static String tombstoneName(String line) {
        String[] parts = line.trim().split("\\s+");
        for (int i = parts.length - 1; i >= 0; i--) {
            if (parts[i].startsWith("tombstone")) {
                return parts[i];
            }
        }
        return "";
    }

    private static String tombstoneTime(String line) {
        String[] parts = line.trim().split("\\s+");
        if (parts.length >= 8) {
            return parts[5] + " " + parts[6];
        }
        return "";
    }

    private static String normalizeSignal(String line) {
        int idx = line.indexOf("Fatal signal");
        String t = idx >= 0 ? line.substring(idx) : line;
        t = t.replaceAll("pid \\d+ \\(([^)]+)\\)", "pid <pid> ($1)");
        t = t.replaceAll("tid \\d+", "tid <tid>");
        return t.trim();
    }

    private static String shortHash(String s) {
        return Integer.toHexString(s == null ? 0 : s.hashCode());
    }
}
