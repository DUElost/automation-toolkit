package controlmonkey;

import android.os.SystemClock;
import android.util.SparseArray;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityWindowInfo;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.util.ArrayList;
import java.util.List;

import static controlmonkey.State.*;
import static controlmonkey.Util.*;

/**
 * Device-side scenario executor/support used by:
 *  - standalone mode A: app_process ... controlmonkey.ScenarioDevice --scenarios=<file> ...
 *  - concurrent mode B: Engine via ScenarioConductor.
 */
public final class ScenarioDevice {
    private ScenarioDevice() {
    }

    public static void main(String[] args) {
        Config cfg;
        DeviceProfile profile;
        try {
            cfg = Config.parse(args);
            profile = DeviceProfile.load(cfg.profile);
            profile.applyOverrides(cfg.displayId, cfg.cameraPkg);
        } catch (IllegalArgumentException e) {
            System.err.println("[Scenario] " + e.getMessage());
            System.err.println(Config.usage());
            System.exit(2);
            return;
        }
        sProfile = profile;
        sNormalizeEnabled = cfg.normalize;
        sBlacklistEnabled = cfg.blacklist;
        int[] size = Platform.detectDisplaySize(sProfile.displayId);
        if (size != null && size[0] > 0 && size[1] > 0) {
            sProfile.width = size[0];
            sProfile.height = size[1];
        }
        if (sMaxDepth <= 0) {
            sMaxDepth = 12;
        }
        ArrayList<ScenarioCatalog.Scenario> scenarios;
        try {
            if (cfg.scenarios.length() == 0) {
                throw new IllegalArgumentException("--scenarios is required for ScenarioDevice");
            }
            scenarios = ScenarioCatalog.load(cfg.scenarios);
            scenarios = ScenarioCatalog.filter(scenarios, cfg.scenarioIds);
            scenarios = ScenarioCatalog.filterMode(scenarios, "solo");
            if (scenarios.isEmpty()) {
                throw new IllegalArgumentException("no scenarios support solo mode");
            }
        } catch (IllegalArgumentException e) {
            System.err.println("[Scenario] " + e.getMessage());
            System.exit(2);
            return;
        }
        ensureConnected();
        String reportPath = cfg.scenarioReport.length() > 0
                ? cfg.scenarioReport : Artifacts.baseDir() + "/scenario_report.json";
        long startedAt = System.currentTimeMillis();
        p("[Scenario] start mode=A scenarios=" + scenarios.size()
                + " display=" + sProfile.displayId + " report=" + reportPath);
        ArrayList<ScenarioReport.Entry> entries = new ArrayList<ScenarioReport.Entry>();
        boolean anyFail = false;
        for (int i = 0; i < scenarios.size(); i++) {
            ScenarioReport.Entry entry = runOne(scenarios.get(i));
            entries.add(entry);
            if (!entry.ok) {
                anyFail = true;
            }
            Artifacts.writeText(reportPath,
                    ScenarioReport.buildJson("A", entries, sProfile, startedAt));
        }
        int ok = 0;
        for (int i = 0; i < entries.size(); i++) {
            if (entries.get(i).ok) {
                ok++;
            }
        }
        p("[Scenario] SUMMARY mode=A total=" + entries.size() + " ok=" + ok
                + " failed=" + (entries.size() - ok));
        System.exit(anyFail ? 1 : 0);
    }

    static void ensureConnected() {
        if (sUi == null) {
            A11yTree.connect();
        }
    }

    static ScenarioReport.Entry runOne(ScenarioCatalog.Scenario sc) {
        ScenarioReport.Entry e = new ScenarioReport.Entry();
        e.id = sc.id;
        e.description = sc.description;
        e.expectRecovery = sc.expectRecovery;
        long t0 = SystemClock.uptimeMillis();
        p("[Scenario] id=" + sc.id + " phase=reset");
        ScenarioObservation baseline = resetBaseline();
        e.baselineNodes = baseline.nodes;
        e.baselinePkg = baseline.pkg;
        e.baselinePageKey = baseline.pageKey;
        double crashSince = System.currentTimeMillis() / 1000.0;
        String tombBefore = tombstoneSnapshot();
        String cameraBefore = cameraPid();
        boolean needLog = hasLogPredicate(sc.observe);
        boolean needBattery = hasBatteryPredicate(sc.observe);
        String baselineLog = needLog ? logSnapshot() : baseline.logText;
        e.injectOk = false;
        e.cleanupOk = false;
        e.observed = false;
        try {
            p("[Scenario] id=" + sc.id + " phase=inject");
            e.injectOk = execCommands(sc.inject);
            p("[Scenario] id=" + sc.id + " phase=observe inject=" + (e.injectOk ? 1 : 0));
            ScenarioObservation observed = waitObserve(sc, baselineLog, needLog, needBattery);
            ArrayList<String> matched = ScenarioJudge.matched(observed, sc.observe, baselineLog);
            ArrayList<String> unmatched = ScenarioJudge.unmatched(observed, sc.observe, baselineLog);
            e.matched = matched;
            e.unmatched = unmatched;
            e.observed = unmatched.isEmpty();
            e.observedNodes = observed.nodes;
            e.observedWins = observed.wins;
            e.observedPkg = observed.pkg;
            e.observedPageKey = observed.pageKey;
            e.loadingSeen = observed.loading;
            e.newElements = ScenarioJudge.newElements(baseline.elements, observed.elements);
            e.newElementCount = e.newElements.size();
            e.newPage = ScenarioJudge.isNewPage(baseline, observed);
            p("[Scenario] id=" + sc.id + " phase=observe ok=" + (e.observed ? 1 : 0)
                    + " matched=" + matched.size() + "/" + sc.observe.size()
                    + " nodes=" + observed.nodes + " wins=" + observed.wins
                    + " loading=" + (observed.loading ? 1 : 0)
                    + " newElements=" + e.newElementCount);
        } catch (Throwable t) {
            p("[Scenario] id=" + sc.id + " error=inject/observe " + t.getClass().getSimpleName());
        } finally {
            p("[Scenario] id=" + sc.id + " phase=cleanup");
            e.cleanupOk = execCommands(sc.cleanup);
        }
        ScenarioObservation after = waitRecovery(baseline);
        e.afterDisplayOn = after.displayOn;
        e.afterNodes = after.nodes;
        e.afterWins = after.wins;
        e.afterPkg = after.pkg;
        e.afterPageKey = after.pageKey;
        e.recovered = ScenarioJudge.isRecovered(baseline, after, true);
        boolean crashNew = crashCountSince(crashSince) > 0;
        boolean tombNew = !tombstoneSnapshot().equals(tombBefore);
        String cameraAfter = cameraPid();
        boolean cameraResidual = cameraAfter.length() > 0 && cameraBefore.length() == 0;
        boolean mainResidual = mainActivityResidual();
        e.crashNew = crashNew;
        e.tombstoneNew = tombNew;
        e.residualProc = cameraResidual || mainResidual;
        e.durationMs = SystemClock.uptimeMillis() - t0;
        e.ok = e.injectOk && e.observed && e.cleanupOk
                && (!sc.expectRecovery || e.recovered)
                && !e.crashNew && !e.tombstoneNew && !e.residualProc;
        p("[Scenario] id=" + sc.id + " phase=cleanup ok=" + (e.cleanupOk ? 1 : 0)
                + " recovered=" + (e.recovered ? 1 : 0)
                + " crash=" + (e.crashNew ? 1 : 0) + " tomb=" + (e.tombstoneNew ? 1 : 0)
                + " residual=" + (e.residualProc ? 1 : 0)
                + " newPage=" + (e.newPage ? 1 : 0) + " newElements=" + e.newElementCount
                + " durationMs=" + e.durationMs + " result=" + (e.ok ? "OK" : "FAIL"));
        return e;
    }

    static ScenarioObservation resetBaseline() {
        A11yTree.hardReset();
        ScenarioObservation obs = null;
        for (int i = 0; i < 15; i++) {
            if (sMaxDepth <= 0) {
                sMaxDepth = 12;
            }
            obs = observe(false);
            if (obs.displayOn && obs.wins > 0 && !obs.loading
                    && obs.pkg.equals(sProfile.shellPkg) && !obs.scrollable) {
                return obs;
            }
            if (obs.scrollable) {
                shell("input -d " + sProfile.displayId + " keyevent KEYCODE_BACK");
                SystemClock.sleep(300L);
            } else if (!obs.displayOn) {
                A11yTree.tryWake();
            }
            SystemClock.sleep(250L);
        }
        return obs == null ? new ScenarioObservation() : obs;
    }

    static ScenarioObservation waitObserve(ScenarioCatalog.Scenario sc, String baselineLog,
                                           boolean needLog, boolean needBattery) {
        long start = SystemClock.uptimeMillis();
        ScenarioObservation obs = null;
        ArrayList<String> unmatched = null;
        while (true) {
            obs = observe(needLog, needBattery);
            unmatched = ScenarioJudge.unmatched(obs, sc.observe, baselineLog);
            if (unmatched.isEmpty()) {
                return obs;
            }
            if (SystemClock.uptimeMillis() - start >= sc.timeoutMs) {
                return obs;
            }
            SystemClock.sleep(200L);
        }
    }

    static ScenarioObservation waitRecovery(ScenarioObservation baseline) {
        ScenarioObservation obs = null;
        for (int i = 0; i < 15; i++) {
            obs = observe(false);
            if (ScenarioJudge.isRecovered(baseline, obs, true)) {
                return obs;
            }
            SystemClock.sleep(200L);
        }
        return obs == null ? new ScenarioObservation() : obs;
    }

    static boolean hasLogPredicate(List<String> preds) {
        if (preds == null) {
            return false;
        }
        for (int i = 0; i < preds.size(); i++) {
            String p = preds.get(i);
            if (p != null && p.startsWith("log=")) {
                return true;
            }
        }
        return false;
    }

    static boolean hasBatteryPredicate(List<String> preds) {
        if (preds == null) {
            return false;
        }
        for (int i = 0; i < preds.size(); i++) {
            String p = preds.get(i);
            if (p != null && p.startsWith("battery")) {
                return true;
            }
        }
        return false;
    }

    static ScenarioObservation observe(boolean needLog) {
        return observe(needLog, false);
    }

    static ScenarioObservation observe(boolean needLog, boolean needBattery) {
        ScenarioObservation o = new ScenarioObservation();
        o.displayOn = Platform.isDisplayOn(sProfile.displayId);
        AccessibilityNodeInfo root = A11yTree.getRoot2();
        o.wins = sWinCount;
        o.pkg = cs(sRootPkg);
        if (root != null) {
            ArrayList<NodeInfo> nodes = new ArrayList<NodeInfo>();
            A11yTree.collectNodes(root, 0, nodes);
            o.nodes = nodes.size();
            for (int i = 0; i < nodes.size(); i++) {
                NodeInfo n = nodes.get(i);
                if (n.rid.length() > 0) {
                    o.rids.add(n.rid);
                }
                if (n.text.length() > 0) {
                    o.texts.add(n.text);
                }
                if (n.desc.length() > 0) {
                    o.descs.add(n.desc);
                }
                if (n.scrollable) {
                    o.scrollable = true;
                }
                if (NodeOps.isCandidate(n)) {
                    o.elements.add(NodeOps.coverSig(n));
                    o.candidates++;
                }
            }
            o.pageKey = Pages.stablePageKey(nodes);
            o.loading = ScenarioJudge.isModeCamera(o.pkg, sProfile.shellPkg, o.nodes, o.rids);
        }
        if (needLog) {
            o.logText = logSnapshot();
        }
        if (needBattery) {
            String b = shellCapture("cmd battery get level 2>/dev/null").trim();
            try {
                o.batteryLevel = Integer.parseInt(b);
            } catch (Exception e) {
                o.batteryLevel = -1;
            }
        }
        return o;
    }

    static boolean execCommands(List<String> cmds) {
        if (cmds == null) {
            return true;
        }
        boolean allOk = true;
        for (int i = 0; i < cmds.size(); i++) {
            String c = cmds.get(i);
            boolean ok;
            if (c.startsWith("sleep:")) {
                long ms = Long.parseLong(c.substring(6).trim());
                SystemClock.sleep(ms);
                ok = true;
            } else if (c.equals("wake") || c.startsWith("wake:")) {
                A11yTree.tryWake();
                SystemClock.sleep(250L);
                ok = true;
            } else if (c.equals("swipeup") || c.startsWith("swipeup:")) {
                int cx = sProfile.width / 2;
                int y1 = (sProfile.height * 80) / 100;
                int y2 = (sProfile.height * 20) / 100;
                int rc = shell("input -d " + sProfile.displayId + " swipe "
                        + cx + " " + y1 + " " + cx + " " + y2 + " 200");
                SystemClock.sleep(300L);
                ok = rc == 0;
            } else if (c.startsWith("click:")) {
                String text = c.substring(6).trim();
                ok = clickText(text);
                p("[Scenario] click text=\"" + text + "\" ok=" + (ok ? 1 : 0));
            } else if (c.equals("back")) {
                ok = Input.backKey();
                p("[Scenario] back ok=" + (ok ? 1 : 0));
            } else if (c.startsWith("tap:") || c.startsWith("longclick:")) {
                boolean longClick = c.startsWith("longclick:");
                String target = c.substring(longClick ? 10 : 4).trim();
                ok = tapTarget(target, longClick);
                p("[Scenario] " + (longClick ? "longclick" : "tap")
                        + " target=\"" + target + "\" ok=" + (ok ? 1 : 0));
            } else if (c.startsWith("sh:")) {
                String shellCmd = c.substring(3);
                int rc = shell(shellCmd);
                ok = rc == 0;
                if (!ok) {
                    p("[Scenario] sh rc=" + rc + " cmd=" + shellCmd);
                }
            } else {
                ok = false;
            }
            if (!ok) {
                allOk = false;
            }
        }
        return allOk;
    }

    /** Directed UI action for scenario DSL: tap/longclick by x,y or text:/desc:/rid: selector. */
    static boolean tapTarget(String target, boolean longClick) {
        if (!ScenarioJudge.hasSelectorPrefix(target == null ? "" : target.trim())) {
            int[] xy = ScenarioJudge.parseCoords(target);
            if (xy != null) {
                if (xy[0] < 0 || xy[1] < 0 || xy[0] >= sProfile.width || xy[1] >= sProfile.height) {
                    return false;
                }
                return longClick ? Input.longPress(xy[0], xy[1]) : Input.tap(xy[0], xy[1]);
            }
        }
        if (!ScenarioJudge.isValidTapTarget(target)) {
            return false;
        }
        AccessibilityNodeInfo root = A11yTree.getRoot2();
        if (root == null) {
            return false;
        }
        ArrayList<NodeInfo> nodes = new ArrayList<NodeInfo>();
        A11yTree.collectNodes(root, 0, nodes);
        NodeInfo node = ScenarioJudge.resolveTapTarget(nodes, target);
        if (node == null) {
            return false;
        }
        int cx = node.bounds.centerX();
        int cy = node.bounds.centerY();
        p("[Scenario] target node rid=" + node.rid + " cls=" + node.cls
                + " bounds=" + node.bounds + " center=" + cx + "," + cy);
        return longClick ? Input.longPress(cx, cy) : Input.tap(cx, cy);
    }

    /** Click a clickable node with exact (case-insensitive) text/desc on any display, then substring fallback. */
    static boolean clickText(String target) {
        SparseArray<?> all = Platform.getWindowsOnAllDisplays();
        if (all == null) {
            return false;
        }
        for (int pass = 0; pass < 2; pass++) {
            boolean exact = pass == 0;
            for (int i = 0; i < all.size(); i++) {
                int displayId = all.keyAt(i);
                Object v = all.get(displayId);
                if (!(v instanceof List)) {
                    continue;
                }
                List<?> wins = (List<?>) v;
                for (int w = 0; w < wins.size(); w++) {
                    Object wo = wins.get(w);
                    if (!(wo instanceof AccessibilityWindowInfo)) {
                        continue;
                    }
                    AccessibilityNodeInfo root = ((AccessibilityWindowInfo) wo).getRoot();
                    AccessibilityNodeInfo found = findClickable(root, target, exact, 0);
                    if (found != null && found.performAction(0x10)) {
                        return true;
                    }
                }
            }
        }
        return false;
    }

    private static AccessibilityNodeInfo findClickable(AccessibilityNodeInfo node, String target,
                                                       boolean exact, int depth) {
        if (node == null || depth > 30) {
            return null;
        }
        String cls = cs(node.getClassName());
        boolean clickable = node.isClickable() || cls.contains("Button");
        if (clickable) {
            String text = cs(node.getText());
            String desc = cs(node.getContentDescription());
            boolean match;
            if (exact) {
                match = text.equalsIgnoreCase(target) || desc.equalsIgnoreCase(target);
            } else {
                String t = target.toLowerCase();
                match = text.toLowerCase().contains(t) || desc.toLowerCase().contains(t);
            }
            if (match) {
                return node;
            }
        }
        int count = node.getChildCount();
        for (int i = 0; i < count; i++) {
            AccessibilityNodeInfo found = findClickable(node.getChild(i), target, exact, depth + 1);
            if (found != null) {
                return found;
            }
        }
        return null;
    }

    static String shellCapture(String cmd) {
        try {
            Process p = new ProcessBuilder("sh", "-c", cmd)
                    .redirectErrorStream(true).start();
            BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()));
            StringBuilder sb = new StringBuilder();
            String line;
            while ((line = reader.readLine()) != null) {
                sb.append(line).append('\n');
            }
            reader.close();
            p.waitFor();
            return sb.toString();
        } catch (Exception e) {
            return "";
        }
    }

    static int shell(String cmd) {
        try {
            Process p = new ProcessBuilder("sh", "-c", cmd)
                    .redirectErrorStream(true).start();
            BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()));
            while (reader.readLine() != null) {
            }
            reader.close();
            return p.waitFor();
        } catch (Exception e) {
            return -1;
        }
    }

    static String logSnapshot() {
        return shellCapture("logcat -d -v brief -t 1500 2>/dev/null");
    }

    /** Count crash-buffer events newer than the epoch timestamp (survives ring rotation). */
    static int crashCountSince(double sinceEpochSec) {
        String out = shellCapture("logcat -d -b crash -v epoch 2>/dev/null");
        String[] lines = out.split("\\n");
        int n = 0;
        for (int i = 0; i < lines.length; i++) {
            String line = lines[i].trim();
            if (line.length() == 0) {
                continue;
            }
            int sp = line.indexOf(' ');
            if (sp <= 0) {
                continue;
            }
            try {
                double ts = Double.parseDouble(line.substring(0, sp));
                if (ts + 0.001 < sinceEpochSec) {
                    continue;
                }
            } catch (NumberFormatException e) {
                continue;
            }
            if (line.contains("FATAL EXCEPTION") || line.contains("ANR in ")) {
                n++;
            }
        }
        return n;
    }

    /** Tombstone listing snapshot (name/mtime/size changes detect rotation). */
    static String tombstoneSnapshot() {
        return shellCapture("ls -l /data/tombstones 2>/dev/null");
    }

    static String cameraPid() {
        return shellCapture("pidof " + sProfile.cameraPkg + " 2>/dev/null").trim();
    }

    static boolean mainActivityResidual() {
        for (int i = 0; i < 6; i++) {
            String out = shellCapture("dumpsys activity activities 2>/dev/null | grep -E "
                    + "'(topResumedActivity|mResumedActivity).*" + sProfile.shellPkg
                    + "/.MainActivity' | head -1");
            if (out.trim().length() == 0) {
                return false;
            }
            SystemClock.sleep(200L);
        }
        return true;
    }
}
