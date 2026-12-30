package controlmonkey;

import android.os.SystemClock;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;

import static controlmonkey.State.*;
import static controlmonkey.Util.*;

/** Mode B: concurrent scenario injection while the ControlMonkey engine loop is running. */
final class ScenarioConductor {
    private final ArrayList<ScenarioCatalog.Scenario> scenarios;
    private final int intervalSteps;
    private final String reportPath;
    private int nextIndex;
    private final ArrayList<ScenarioReport.Entry> entries = new ArrayList<ScenarioReport.Entry>();
    private ArrayList<String> events = new ArrayList<String>();
    private final long startedAt;
    private boolean active;
    private ScenarioCatalog.Scenario activeDef;
    private ScenarioObservation baseline;
    private ScenarioObservation lastObs;
    private ScenarioObservation observedObs;
    private ArrayList<String> lastMatched = new ArrayList<String>();
    private ArrayList<String> lastUnmatched = new ArrayList<String>();
    private String baselineLog = "";
    private boolean needLog;
    private boolean needBattery;
    private boolean injectOk;
    private boolean observed;
    private boolean loadingSeen;
    private int injectStep = -1;
    private long injectAt;
    private long activeAt;
    private int baseFail;
    private int baseEmpty;
    private int crashBefore;
    private int tombBefore;
    private String cameraBefore = "";
    private HashSet<String> baseVisited = new HashSet<String>();
    private HashSet<String> basePages = new HashSet<String>();

    private ScenarioConductor(ArrayList<ScenarioCatalog.Scenario> scenarios, int intervalSteps,
                              String reportPath) {
        this.scenarios = scenarios;
        this.intervalSteps = intervalSteps;
        this.reportPath = reportPath;
        this.startedAt = System.currentTimeMillis();
    }

    static ScenarioConductor create(Config cfg) {
        ArrayList<ScenarioCatalog.Scenario> all = ScenarioCatalog.load(cfg.scenarios);
        ArrayList<ScenarioCatalog.Scenario> filtered = ScenarioCatalog.filter(all, cfg.scenarioIds);
        filtered = ScenarioCatalog.filterMode(filtered, "concurrent");
        if (filtered.isEmpty()) {
            throw new IllegalArgumentException("no scenarios support concurrent mode");
        }
        String path = cfg.scenarioReport.length() > 0
                ? cfg.scenarioReport : Artifacts.baseDir() + "/scenario_report.json";
        return new ScenarioConductor(filtered, cfg.scenarioIntervalSteps, path);
    }

    void start() {
        if (sMaxDepth <= 0) {
            sMaxDepth = 12;
        }
        p("[Scenario] start mode=B scenarios=" + scenarios.size()
                + " intervalSteps=" + intervalSteps + " report=" + reportPath);
    }

    void beforeStep(int step) {
        if (active) {
            if (!observed) {
                tryObserve(step, true);
            }
            if (SystemClock.uptimeMillis() - activeAt >= activeDef.holdMs) {
                finishActive(step);
            }
        }
        if (!active && nextIndex < scenarios.size()
                && step > 0 && (step % intervalSteps) == 0) {
            startScenario(step);
        }
    }

    void finish(int lastStep) {
        if (active) {
            finishActive(lastStep);
        }
        writeReport();
        int ok = 0;
        for (int i = 0; i < entries.size(); i++) {
            if (entries.get(i).ok) {
                ok++;
            }
        }
        p("[Scenario] SUMMARY mode=B total=" + entries.size() + " ok=" + ok
                + " failed=" + (entries.size() - ok) + " remaining=" + (scenarios.size() - nextIndex));
    }

    private void startScenario(int step) {
        activeDef = scenarios.get(nextIndex++);
        needLog = ScenarioDevice.hasLogPredicate(activeDef.observe);
        needBattery = ScenarioDevice.hasBatteryPredicate(activeDef.observe);
        baseline = ScenarioDevice.resetBaseline();
        baselineLog = needLog ? ScenarioDevice.logSnapshot() : baseline.logText;
        lastObs = baseline;
        lastMatched = new ArrayList<String>();
        lastUnmatched = new ArrayList<String>(activeDef.observe);
        events = new ArrayList<String>();
        injectStep = step;
        baseVisited = new HashSet<String>(sVisited.keySet());
        basePages = new HashSet<String>(sPages.keySet());
        baseFail = sInjectedFail;
        baseEmpty = sEmptyTree;
        crashBefore = ScenarioDevice.crashCount();
        tombBefore = ScenarioDevice.tombstoneCount();
        cameraBefore = ScenarioDevice.cameraPid();
        injectAt = SystemClock.uptimeMillis();
        active = true;
        observed = false;
        loadingSeen = false;
        observedObs = null;
        p("[Scenario] step=" + step + " id=" + activeDef.id + " phase=inject");
        injectOk = ScenarioDevice.execCommands(activeDef.inject);
        events.add("inject@step=" + step + ":ok=" + (injectOk ? 1 : 0));
        p("[Scenario] step=" + step + " id=" + activeDef.id + " phase=inject ok="
                + (injectOk ? 1 : 0));
        activeAt = SystemClock.uptimeMillis();
        tryObserve(step, true);
    }

    private void tryObserve(int step, boolean log) {
        if (!active || activeDef == null) {
            return;
        }
        boolean changed = false;
        ScenarioObservation obs = ScenarioDevice.observe(needLog, needBattery);
        lastObs = obs;
        lastMatched = ScenarioJudge.matched(obs, activeDef.observe, baselineLog);
        lastUnmatched = ScenarioJudge.unmatched(obs, activeDef.observe, baselineLog);
        if (obs.loading) {
            loadingSeen = true;
        }
        if (!observed && lastUnmatched.isEmpty()) {
            observed = true;
            observedObs = obs;
            changed = true;
            events.add("observe@step=" + step + ":ok=1");
            if (log) {
                p("[Scenario] step=" + step + " id=" + activeDef.id
                        + " phase=observe ok=1 matched=" + lastMatched.size()
                        + "/" + activeDef.observe.size()
                        + " nodes=" + obs.nodes + " wins=" + obs.wins
                        + " loading=" + (obs.loading ? 1 : 0));
            }
        } else if (!observed && log) {
            p("[Scenario] step=" + step + " id=" + activeDef.id
                    + " phase=observe ok=0 matched=" + lastMatched.size()
                    + "/" + activeDef.observe.size() + " nodes=" + obs.nodes);
        } else if (changed && log) {
            p("[Scenario] step=" + step + " id=" + activeDef.id + " phase=observe ok=1");
        }
    }

    private void finishActive(int step) {
        p("[Scenario] step=" + step + " id=" + activeDef.id + " phase=cleanup");
        boolean cleanupOk = ScenarioDevice.execCommands(activeDef.cleanup);
        events.add("cleanup@step=" + step + ":ok=" + (cleanupOk ? 1 : 0));
        p("[Scenario] step=" + step + " id=" + activeDef.id + " phase=cleanup ok="
                + (cleanupOk ? 1 : 0));
        ScenarioObservation after = ScenarioDevice.waitRecovery(baseline, needLog);
        boolean recovered = ScenarioJudge.isRecovered(baseline, after, false);
        int crashAfter = ScenarioDevice.crashCount();
        int tombAfter = ScenarioDevice.tombstoneCount();
        boolean crashNew = crashAfter > crashBefore;
        boolean tombNew = tombAfter > tombBefore;
        // Mode B runs concurrently with engine actions; engine may legitimately launch camera.
        // Only treat a leftover debug MainActivity as a scenario residual.
        boolean residual = ScenarioDevice.mainActivityResidual();
        HashSet<String> newPageKeys = new HashSet<String>();
        for (String key : sPages.keySet()) {
            if (!basePages.contains(key)) {
                newPageKeys.add(key);
            }
        }
        ArrayList<String> newEls = new ArrayList<String>();
        HashSet<String> seen = new HashSet<String>();
        for (String key : sVisited.keySet()) {
            if (!baseVisited.contains(key) && seen.add(key)) {
                newEls.add(key);
            }
        }
        ScenarioObservation seenObs = observedObs != null ? observedObs : lastObs;
        if (seenObs != null) {
            ArrayList<String> obsNew = ScenarioJudge.newElements(baseline.elements, seenObs.elements);
            for (int i = 0; i < obsNew.size(); i++) {
                if (seen.add(obsNew.get(i))) {
                    newEls.add(obsNew.get(i));
                }
            }
        }
        boolean newPage = newPageKeys.size() > 0
                || ScenarioJudge.isNewPage(baseline, seenObs);
        int failsDuring = sInjectedFail - baseFail;
        int emptiesDuring = sEmptyTree - baseEmpty;

        ScenarioReport.Entry e = new ScenarioReport.Entry();
        e.id = activeDef.id;
        e.description = activeDef.description;
        e.expectRecovery = activeDef.expectRecovery;
        e.injectOk = injectOk;
        e.observed = observed;
        e.cleanupOk = cleanupOk;
        e.recovered = recovered;
        e.newPage = newPage;
        e.loadingSeen = loadingSeen;
        e.crashNew = crashNew;
        e.tombstoneNew = tombNew;
        e.residualProc = residual;
        e.durationMs = SystemClock.uptimeMillis() - injectAt;
        e.baselineNodes = baseline.nodes;
        e.baselinePkg = baseline.pkg;
        e.baselinePageKey = baseline.pageKey;
        if (seenObs != null) {
            e.observedNodes = seenObs.nodes;
            e.observedWins = seenObs.wins;
            e.observedPkg = seenObs.pkg;
            e.observedPageKey = seenObs.pageKey;
        }
        e.afterDisplayOn = after.displayOn;
        e.afterNodes = after.nodes;
        e.afterWins = after.wins;
        e.afterPkg = after.pkg;
        e.afterPageKey = after.pageKey;
        e.matched = lastMatched;
        e.unmatched = lastUnmatched;
        e.newElements = newEls;
        e.newElementCount = newEls.size();
        e.injectStep = injectStep;
        e.cleanupStep = step;
        e.newPagesDuring = newPageKeys.size();
        e.failsDuring = failsDuring;
        e.emptiesDuring = emptiesDuring;
        e.events = events;
        e.ok = e.injectOk && e.observed && e.cleanupOk
                && (!activeDef.expectRecovery || e.recovered)
                && !e.crashNew && !e.tombstoneNew && !e.residualProc;
        entries.add(e);
        writeReport();
        p("[Scenario] step=" + step + " id=" + e.id + " phase=cleanup"
                + " observed=" + (e.observed ? 1 : 0)
                + " recovered=" + (e.recovered ? 1 : 0)
                + " newPages=" + e.newPagesDuring + " newElements=" + e.newElementCount
                + " fails=" + e.failsDuring + " empties=" + e.emptiesDuring
                + " crash=" + (e.crashNew ? 1 : 0) + " tomb=" + (e.tombstoneNew ? 1 : 0)
                + " result=" + (e.ok ? "OK" : "FAIL"));
        active = false;
        activeDef = null;
    }

    private void writeReport() {
        Artifacts.writeText(reportPath,
                ScenarioReport.buildJson("B", entries, sProfile, startedAt));
    }
}
