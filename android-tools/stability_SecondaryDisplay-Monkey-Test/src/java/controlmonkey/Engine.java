package controlmonkey;

import android.os.SystemClock;
import android.view.accessibility.AccessibilityNodeInfo;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Locale;
import java.util.Map;
import java.util.Random;

import static controlmonkey.State.*;
import static controlmonkey.Util.p;

/** Entry point and main loop of ControlMonkey. */
public final class Engine {
    private Engine() {
    }

    public static void main(String[] args) {
        Config cfg;
        DeviceProfile profile;
        try {
            cfg = Config.parse(args);
            profile = DeviceProfile.load(cfg.profile);
            profile.applyOverrides(cfg.displayId, cfg.cameraPkg);
        } catch (IllegalArgumentException e) {
            System.err.println("[ControlMonkey] " + e.getMessage());
            System.err.println(Config.usage());
            System.exit(2);
            return;
        }
        sProfile = profile;
        if (cfg.wakeOnly) {
            A11yTree.wakeOnly();
            System.exit(0);
            return;
        }
        ScenarioConductor conductor = null;
        if (cfg.scenarios.length() > 0) {
            try {
                conductor = ScenarioConductor.create(cfg);
            } catch (IllegalArgumentException e) {
                System.err.println("[ControlMonkey] " + e.getMessage());
                System.exit(2);
                return;
            }
        }
        cfg.apply();
        int[] size = Platform.detectDisplaySize(sProfile.displayId);
        if (size != null && size[0] > 0 && size[1] > 0) {
            sProfile.width = size[0];
            sProfile.height = size[1];
        }
        initState();
        p("[ControlMonkey] start: args=[steps throttleMs gesturePct seed runtimeMin depth decider clickVisit clickTried scrollGatePct satSteps pageBudget replay replayLoad]");
        if (sReplayLoad) {
            Artifacts.loadTransitions();
        }
        if (sCoverageLoad) {
            CoverageLedger.load();
        }
        A11yTree.connect();
        if (sUseFastbot) {
            Fastbot.fbInit();
        }
        sStartTime = SystemClock.uptimeMillis();
        if (conductor != null) {
            conductor.start();
        }
        StepLog stepLog = sStepsLog
                ? StepLog.open(Artifacts.baseDir() + "/" + StepLog.FILE_NAME,
                sStepsLogSample, sStepsLogMaxBytes) : null;
        boolean scenarioFailed = false;
        int finalStep = sCurStep;
        try {
            finalStep = runLoop(conductor, stepLog);
        } finally {
            if (conductor != null) {
                scenarioFailed = conductor.finish(Math.max(finalStep, sCurStep));
            }
            if (stepLog != null) {
                stepLog.close();
            }
        }
        PageActionState.resolvePending(sCurStableKey, sCurStep);
        if (sCoverageSave) {
            CoverageLedger.write();
        }
        printSummary();
        Artifacts.writeSummaryJson();
        Artifacts.writeDialogsJson();
        Artifacts.writeTransitions();
        System.exit(scenarioFailed ? 1 : 0);
    }

    private static void initState() {
        sBaseVisit = sThrVisit;
        sBaseTried = sThrTried;
        sBaseScrollPct = sThrScrollPct;
        long seed = sSeed;
        sRandom = seed != 0 ? new Random(seed) : new Random();
        sVisited = new HashMap<String, Integer>();
        sPages = new HashMap<String, Integer>();
        sPageLabels = new ArrayList<String>();
        PageActionState.reset();
        FastbotStats.reset();
        sDlgSeen = new HashSet<String>();
        sDlgLog = new StringBuilder();
        sRootPkg = "";
        Dialogs.initDlgKeywords();
        sPgSteps = new HashMap<String, Integer>();
        sPgLastNew = new HashMap<String, Integer>();
        sPgEnter = new HashMap<String, Integer>();
        sPgDone = new HashMap<String, Integer>();
        sPgUntried = new HashMap<String, Integer>();
        sRawPages = new HashSet<String>();
        sRawVisited = new HashSet<String>();
        sHistoricalPages = new HashSet<String>();
        sStepsLogLines = 0;
        sStepsLogBytes = 0;
        sStepsLogTruncated = false;
        sIgnoredTap = 0;
        sIgnoredAll = 0;
        sLastPage = null;
        sSamePageStreak = 0;
        sCurPageId = 0;
        sFocused = false;
        sGestureSeq = 0;
        sWinCount = 0;
        sDlgSig = null;
        sDlgCount = 0;
        sDialogs = 0;
        sDlgLogN = 0;
        sPageMode = 0;
        sEmptyOff = 0;
        sEmptyNoWin = 0;
        sEmptyNoRoot = 0;
        sEmptyRetries = 0;
        sEmptyRecovered = 0;
        sSatEscapes = 0;
        sEscapes = 0;
        sAdapts = 0;
        sPrevVisitedSize = 0;
        sLastActPageKey = null;
        sLogPageKey = null;
        sLogMode = 0;
        sTrans = new HashMap<String, String>();
        sTransTried = new HashSet<String>();
        sCurStableKey = null;
        sPendingSrc = null;
        sPendingKind = null;
        sPendingTarget = null;
        sReplayPage = null;
        sReplays = 0;
        sReplayCnt = 0;
    }

    private static int runLoop(ScenarioConductor conductor, StepLog stepLog) {
        int step = 0;
        int emptyStreak = 0;
        while (true) {
            if (sMaxSteps > 0 && step >= sMaxSteps) {
                break;
            }
            sCurStep = step;
            if (sRuntimeMs > 0 && SystemClock.uptimeMillis() - sStartTime >= sRuntimeMs) {
                break;
            }
            if (conductor != null) {
                conductor.beforeStep(step);
            }
            AccessibilityNodeInfo root = A11yTree.getRoot2();
            if (root == null) {
                if (sEmptyRetryLimit > 0 && A11yTree.isDisplayOn()) {
                    int beforeRetries = sEmptyRetries;
                    root = A11yTree.waitRoot2();
                    if (root != null) {
                        sEmptyRecovered++;
                        p("[ControlMonkey] EMPTY_RECOVERED step=" + step
                                + " tries=" + (sEmptyRetries - beforeRetries));
                    }
                }
                if (root == null) {
                    int reason = Empty.classifyEmpty(A11yTree.isDisplayOn(), sWinCount);
                    Empty.record(reason);
                    p("[ControlMonkey] EMPTY step=" + step + " reason=" + Empty.reasonName(reason)
                            + " wins=" + sWinCount);
                    sEmptyTree++;
                    emptyStreak++;
                    if (emptyStreak == 3 && !A11yTree.isDisplayOn()) {
                        sRewakes++;
                        p("action=REWAKE (send REAR_GESTURE_KEY)");
                        A11yTree.tryWake();
                    }
                    if (emptyStreak >= 5) {
                        emptyStreak = 0;
                        sHardResets++;
                        p("action=HARD_RESET (force-stop camera + cancel touch)");
                        A11yTree.hardReset();
                    }
                    p("step=" + step + " action=SKIP_NO_WINDOW");
                    if (stepLog != null) {
                        stepLog.log(step, "SKIP_NO_WINDOW", 0, "-", "", 0,
                                0, sVisited.size(), 0, Empty.reasonName(reason), 0);
                    }
                    step++;
                    long sleep = sThrottleMs + sRandom.nextInt(150);
                    if (sleep < 350) {
                        sleep = 350;
                    }
                    SystemClock.sleep(sleep);
                    continue;
                }
            }
            emptyStreak = 0;
            ArrayList<NodeInfo> nodes = new ArrayList<NodeInfo>();
            A11yTree.collectNodes(root, 0, nodes);
            for (int ni = 0; ni < nodes.size(); ni++) {
                NodeInfo nn = nodes.get(ni);
                if (nn.blocked) {
                    sIgnoredAll++;
                } else if (nn.tapBlocked) {
                    sIgnoredTap++;
                }
            }
            int nodeCount = nodes.size();
            int pagesBefore = sPages.size();
            int pageId = Pages.beginPage(nodes);
            PageActionState.resolvePending(sCurStableKey, sCurStep);
            if (sPages.size() != pagesBefore) {
                String xml = A11yTree.buildPageXml(root);
                Artifacts.savePageXml(pageId, xml);
            }
            Pages.recordTransition();
            int visitedBeforeAction = sVisited.size();
            int dlg = Dialogs.detectDialog(nodes);
            boolean normalChoose = false;
            if (dlg != 0) {
                Dialogs.registerDialog();
                if (dlg == 2 && sDlgCount < 3) {
                    normalChoose = true;
                } else {
                    sPageMode = 0;
                    Actions.popupAct(root, nodes, dlg);
                    sPrevVisitedSize = sVisited.size();
                }
            } else {
                sDlgSig = null;
                sDlgCount = 0;
                normalChoose = true;
            }
            if (normalChoose) {
                Pages.updatePageStats(nodes);
                boolean replayed = false;
                if (sReplayOn) {
                    replayed = Replay.tryReplay(nodes);
                }
                if (!replayed) {
                    if (sPageMode != 2) {
                        boolean handled = false;
                        if (sUseFastbot) {
                            handled = Fastbot.fastbotAct(root, nodes);
                        }
                        if (!handled) {
                            Actions.chooseAndAct(nodes);
                        }
                    } else {
                        sSamePageStreak = 6;
                        Actions.chooseAndAct(nodes);
                    }
                }
            }
            String label = sLastLabel;
            String target = sLastTarget;
            int ok = sLastOk;
            PageActionState.setPendingResult(ok != 0);
            Pages.setPendingAction();
            sStepsDone++;
            if (ok != 0) {
                sInjectedOk++;
            } else {
                sInjectedFail++;
            }
            p("step=" + step + " action=" + label + " ok=" + ok + " nodes=" + nodeCount
                    + " unique=" + sVisited.size() + " target=" + target + " mode=" + sPageMode);
            if (stepLog != null) {
                stepLog.log(step, label, ok, target, sCurStableKey, sCurPageId,
                        nodeCount, sVisited.size(), sVisited.size() - visitedBeforeAction,
                        "", sPageMode);
            }
            step++;
            long sleep = sThrottleMs + sRandom.nextInt(150);
            if (sleep < 350) {
                sleep = 350;
            }
            SystemClock.sleep(sleep);
        }
        return step;
    }

    private static void printSummary() {
        int total = sStepsDone + sEmptyTree;
        int rawEmpty = sEmptyTree + sEmptyRecovered;
        String rawPct = total > 0 ? String.format(Locale.US, "%.2f", 100.0 * rawEmpty / total) : "0.00";
        String finalPct = total > 0 ? String.format(Locale.US, "%.2f", 100.0 * sEmptyTree / total) : "0.00";
        p("[ControlMonkey] EMPTY_STATS off=" + sEmptyOff + " noWin=" + sEmptyNoWin
                + " noRoot=" + sEmptyNoRoot + " retries=" + sEmptyRetries
                + " recovered=" + sEmptyRecovered + " rawEmpty=" + rawEmpty
                + " finalEmpty=" + sEmptyTree + " total=" + total
                + " rawPct=" + rawPct + " finalPct=" + finalPct);
        p("[ControlMonkey] NORM_STATS normalize=" + (sNormalizeEnabled ? 1 : 0)
                + " blacklist=" + (sBlacklistEnabled ? 1 : 0)
                + " uniqueNodes=" + sVisited.size() + " pages=" + sPages.size()
                + " rawUniqueNodes=" + (sRawVisited == null ? 0 : sRawVisited.size())
                + " rawPages=" + (sRawPages == null ? 0 : sRawPages.size())
                + " ignoredTap=" + sIgnoredTap + " ignoredAll=" + sIgnoredAll);
        if (sUseFastbot || FastbotStats.calls > 0) {
            p(FastbotStats.summaryLine());
        }
        p("SUMMARY steps=" + sStepsDone + " ok=" + sInjectedOk + " fail=" + sInjectedFail
                + " empty=" + sEmptyTree + " uniqueNodes=" + sVisited.size()
                + " pages=" + sPages.size() + " rewakes=" + sRewakes + " hardResets=" + sHardResets);
        int n = sPageLabels.size();
        p("PAGES n=" + n);
        for (int i = 0; i < n; i++) {
            p("  page#" + (i + 1) + ": " + sPageLabels.get(i));
        }
        for (Map.Entry<String, Integer> entry : sVisited.entrySet()) {
            p("  elem: " + entry.getKey() + " x" + entry.getValue().intValue());
        }
    }
}
