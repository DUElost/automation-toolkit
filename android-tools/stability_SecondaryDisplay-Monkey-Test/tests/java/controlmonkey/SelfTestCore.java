package controlmonkey;

import java.io.File;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Random;

import static controlmonkey.State.*;
import static controlmonkey.Util.*;
import static controlmonkey.NodeOps.*;
import static controlmonkey.Pages.*;
import static controlmonkey.Dialogs.*;
import static controlmonkey.Artifacts.*;

/** Pure-logic regression tests. Runs on the host JVM (no Android classes) and inside the device test dex. */
final class SelfTestCore {
    static int passed;

    private SelfTestCore() {
    }

    static void check(boolean cond, String msg) {
        if (!cond) {
            throw new AssertionError(msg);
        }
        passed++;
    }

    static void eq(Object expected, Object actual, String msg) {
        if (expected == null ? actual != null : !expected.equals(actual)) {
            throw new AssertionError(msg + ": expected=" + expected + " actual=" + actual);
        }
        passed++;
    }

    static void eqi(int expected, int actual, String msg) {
        check(expected == actual, msg + ": expected=" + expected + " actual=" + actual);
    }

    static NodeInfo node(String cls, String text, String desc, String rid,
                         int l, int t, int r, int b, boolean clickable, boolean scrollable) {
        NodeInfo n = new NodeInfo();
        n.cls = cls;
        n.text = text;
        n.desc = desc;
        n.rid = rid;
        n.bounds = new Bounds(l, t, r, b);
        n.clickable = clickable;
        n.scrollable = scrollable;
        n.visible = true;
        Normalizer.fillNode(n, sProfile, sNormalizeEnabled);
        return n;
    }

    static void reset() {
        sThrottleMs = 200;
        sRuntimeMs = 0;
        sSeed = 1;
        sStartTime = 0;
        sMaxSteps = 500;
        sGesturePct = 15;
        sMaxDepth = 12;
        sStepsDone = 0;
        sInjectedOk = 0;
        sInjectedFail = 0;
        sEmptyTree = 0;
        sEmptyOff = 0;
        sEmptyNoWin = 0;
        sEmptyNoRoot = 0;
        sEmptyRetries = 0;
        sEmptyRecovered = 0;
        sRewakes = 0;
        sHardResets = 0;
        sVisited = new HashMap<String, Integer>();
        sPages = new HashMap<String, Integer>();
        sPageLabels = new ArrayList<String>();
        PageActionState.reset();
        sLastPage = null;
        sSamePageStreak = 0;
        sCurPageId = 0;
        sFocused = false;
        sLastLabel = null;
        sLastTarget = null;
        sLastOk = 0;
        sGestureSeq = 0;
        sUseFastbot = false;
        sThrVisit = 4;
        sThrTried = 2;
        sThrScrollPct = 40;
        sSatSteps = 20;
        sPageBudget = 40;
        sBaseVisit = 4;
        sBaseTried = 2;
        sBaseScrollPct = 40;
        sWinCount = 0;
        sRootPkg = "";
        sDlgSig = null;
        sDlgCount = 0;
        sDialogs = 0;
        sDlgSeen = new HashSet<String>();
        sDlgLog = new StringBuilder();
        sDlgLogN = 0;
        sCurStep = 0;
        sPgSteps = new HashMap<String, Integer>();
        sPgLastNew = new HashMap<String, Integer>();
        sPgEnter = new HashMap<String, Integer>();
        sPgDone = new HashMap<String, Integer>();
        sPgUntried = new HashMap<String, Integer>();
        sRawPages = new HashSet<String>();
        sRawVisited = new HashSet<String>();
        sHistoricalPages = new HashSet<String>();
        sStepsLog = true;
        sStepsLogSample = 1;
        sStepsLogMaxBytes = 8L * 1024L * 1024L;
        sStepsLogLines = 0;
        sStepsLogBytes = 0;
        sStepsLogTruncated = false;
        sIgnoredTap = 0;
        sIgnoredAll = 0;
        sNormalizeEnabled = true;
        sBlacklistEnabled = true;
        sPageMode = 0;
        sSatEscapes = 0;
        sEscapes = 0;
        sAdapts = 0;
        sPrevVisitedSize = 0;
        sLastActPageKey = null;
        sLogPageKey = null;
        sLogMode = 0;
        sCurStableKey = "k1";
        sPendingSrc = null;
        sPendingKind = null;
        sPendingTarget = null;
        sLastTargetKey = null;
        sTrans = new HashMap<String, String>();
        sTransTried = new HashSet<String>();
        sReplays = 0;
        sReplayOn = true;
        sReplayLoad = false;
        sCoverageLoad = false;
        sCoverageSave = true;
        sReplayPage = null;
        sReplayCnt = 0;
        sReplayMode = 1;
        sEmptyRetryLimit = 0;
        FastbotStats.reset();
        sRandom = new Random(12345L);
        sProfile = new DeviceProfile();
    }

    static void run() {
        passed = 0;
        testUtil();
        testBoundsAndNodeOps();
        testPages();
        testTransitions();
        testDialogs();
        testConfig();
        testArtifacts();
        testEmptyAndReplayPolicy();
        testSwipe();
        testDeviceProfile();
        testScenarioConfigJudgeReport();
        testIncidentRulesReport();
        testP4NormalizerBlacklist();
        testP4ActionStateAndLedger();
        testP4StepLogAnalyzer();
        testP4FastbotStatsAndDsl();
    }

    private static void testUtil() {
        reset();
        eq("", norm(null), "norm null");
        eq("", norm(""), "norm empty");
        eq("#num", norm("12:30"), "norm time");
        eq("#num", norm("12.5"), "norm decimal");
        eq("#num", norm("1 2"), "norm space");
        eq("Mon, Dec 28", norm("Mon, Dec 28"), "norm date");
        eq("12a", norm("12a"), "norm alnum");
        eq("", esc(null), "esc null");
        eq("a&amp;&lt;&gt;&quot;", esc("a&<>\"") , "esc special");
        eqi(1, clampInt(0, 1, 5), "clamp low");
        eqi(5, clampInt(9, 1, 5), "clamp high");
        eqi(3, clampInt(3, 1, 5), "clamp mid");
        eq(null, sanitizeKey(null), "sanitize null");
        eq("D:a_b_c_d_e", sanitizeKey("D:a|b\tc\nd\re"), "sanitize special");
        check(validNodeTarget("R:x"), "valid R");
        check(!validNodeTarget(null) && !validNodeTarget("-") && !validNodeTarget("fb:rect")
                && !validNodeTarget("back"), "invalid targets");
        eq("TAP", kindForLabel("TAP_NODE"), "kind tap");
        eq("TAP", kindForLabel("FB_CLICK"), "kind fb click");
        eq("LONG", kindForLabel("ESCAPE_LONG"), "kind escape long");
        eq("LONG", kindForLabel("FB_LONG_CLICK"), "kind fb long");
        eq("SWIPE", kindForLabel("REPLAY_SWIPE"), "kind replay swipe");
        eq("BACK", kindForLabel("FB_BACK"), "kind fb back");
        eq(null, kindForLabel("GESTURE"), "kind gesture ignored");
        eq(null, kindForLabel("TAP_RANDOM"), "kind random ignored");
        eq(null, kindForLabel("FB_SCROLL_TD"), "kind fb scroll ignored");
        eq(null, kindForLabel(null), "kind null");
        eq("PERM", dialogTypeName(1), "dlg perm");
        eq("CONFIRM", dialogTypeName(2), "dlg confirm");
        eq("SYSTEM_BLOCK", dialogTypeName(3), "dlg block");
        eq("GENERIC", dialogTypeName(4), "dlg generic");
        eq("DIALOG", dialogTypeName(9), "dlg default");
    }

    private static void testBoundsAndNodeOps() {
        reset();
        Bounds b = new Bounds(1, 2, 5, 8);
        eqi(4, b.width(), "bounds width");
        eqi(6, b.height(), "bounds height");
        eqi(3, b.centerX(), "bounds cx");
        eqi(5, b.centerY(), "bounds cy");
        eq("Rect(1, 2 - 5, 8)", b.toString(), "bounds string");
        check(b.contains(1, 2) && b.contains(4, 7) && !b.contains(5, 2) && !b.contains(1, 8), "bounds contains");

        NodeInfo btn = node("android.widget.Button", "OK", "", "", 0, 0, 100, 100, true, false);
        check(isCandidate(btn), "candidate clickable");
        check(!isCandidate(node("android.widget.FrameLayout", "", "", "", 0, 0, 10, 10, false, false)),
                "root not candidate");
        check(isCandidate(node("android.view.View", "", "desc", "", 0, 0, 10, 10, false, false)),
                "desc candidate");
        eqi(30, weight(btn), "weight untried");
        sCurPageId = 1;
        markVisited(btn);
        markVisited(btn);
        eqi(2, visitCount(btn), "visit count");
        markElemTried(btn);
        eqi(1, triedElem(btn), "tried count");
        eqi(19, weight(btn), "weight tried");
        for (int i = 0; i < 20; i++) {
            markElemTried(btn);
        }
        eqi(1, weight(btn), "weight clamp min");
        check(fbClickBlocked(btn), "fb click blocked by tried");
        sThrTried = 0;
        sThrVisit = 3;
        check(!fbClickBlocked(btn), "fb click visit below threshold");
        sThrVisit = 2;
        check(fbClickBlocked(btn), "fb click blocked by visit");
        sThrVisit = 0;
        check(!fbClickBlocked(null), "fb click null");
        check(!fbClickBlocked(node("x", "y", "", "", 0, 0, 1, 1, true, false)), "fb click unblocked");

        reset();
        sCurPageId = 3;
        NodeInfo n = node("android.widget.Button", "T", "D", "com.x:id/btn", 10, 20, 30, 40, true, false);
        eq("android.widget.Button|T|D|Rect(10, 20 - 30, 40)", nodeTarget(n), "nodeTarget log");
        eq("R:com.x:id/btn", sLastTargetKey, "target key rid");
        NodeInfo d = node("android.widget.Button", "T", "a|b\tc", "", 0, 0, 1, 1, true, false);
        nodeTarget(d);
        eq("D:a_b_c", sLastTargetKey, "target key desc sanitized");
        NodeInfo c = node("android.widget.Button", "T", "", "", 0, 0, 1, 1, true, false);
        nodeTarget(c);
        eq("C:android.widget.Button", sLastTargetKey, "target key cls");
        NodeInfo empty = node("", "", "", "", 0, 0, 1, 1, false, false);
        nodeTarget(empty);
        eq(null, sLastTargetKey, "target key null");

        reset();
        ArrayList<NodeInfo> nodes = new ArrayList<NodeInfo>();
        NodeInfo root = node("android.widget.FrameLayout", "", "", "", 0, 0, 296, 240, false, false);
        NodeInfo big = node("android.widget.Button", "Big", "", "", 10, 10, 80, 80, true, false);
        NodeInfo small = node("android.widget.ImageView", "Small", "", "", 20, 20, 40, 40, true, false);
        nodes.add(root);
        nodes.add(big);
        nodes.add(small);
        eq(small, findNodeAt(nodes, 30, 30), "findNodeAt smallest");
        eq(null, findNodeAt(nodes, 1, 1), "findNodeAt none");
        sCurPageId = 1;
        String mp = markPointTried(nodes, 30, 30);
        eq("android.widget.ImageView|Small||Rect(20, 20 - 40, 40)", mp, "markPointTried target");
        eqi(1, triedElem(small), "markPointTried tried");
        eq("fb:rect", markPointTried(nodes, 1, 1), "markPointTried none");

        reset();
        sCurPageId = 1;
        ArrayList<NodeInfo> keyNodes = new ArrayList<NodeInfo>();
        NodeInfo kroot = node("android.widget.FrameLayout", "", "", "", 0, 0, 296, 240, false, false);
        NodeInfo kbtn = node("android.widget.Button", "", "MyDesc", "", 0, 0, 10, 10, true, false);
        NodeInfo krid = node("android.widget.TextView", "x", "", "sigR", 0, 0, 10, 10, true, false);
        keyNodes.add(kroot);
        keyNodes.add(kbtn);
        keyNodes.add(krid);
        eq(null, findNodeByKey(keyNodes, "C:android.widget.FrameLayout"), "find root filtered");
        eq(kbtn, findNodeByKey(keyNodes, "C:android.widget.Button"), "find cls candidate");
        eq(kbtn, findNodeByKey(keyNodes, "D:MyDesc"), "find desc");
        eq(krid, findNodeByKey(keyNodes, "R:sigR"), "find rid");
        eq(null, findNodeByKey(keyNodes, "D:nope"), "find miss");
        eq(null, findNodeByKey(keyNodes, "X:y"), "find bad prefix");
        eq(null, findNodeByKey(keyNodes, "R"), "find short");

        reset();
        ArrayList<NodeInfo> textNodes = new ArrayList<NodeInfo>();
        NodeInfo plain = node("android.widget.TextView", "Delete", "", "", 0, 0, 10, 10, false, false);
        NodeInfo b1 = node("android.widget.Button", "Cancel", "", "", 0, 0, 10, 10, false, false);
        textNodes.add(plain);
        textNodes.add(b1);
        check(hasExactText(textNodes, "cancel"), "hasExactText case");
        check(!hasExactText(textNodes, "del"), "hasExactText not contains");
        check(hasTextContains(textNodes, "Del"), "hasTextContains");
        check(!hasRidContaining(textNodes, "sub_screen"), "hasRid none");
        eq(b1, findNodeByTexts(textNodes, new String[]{"Cancel"}), "findNodeByTexts button");
        eq(null, findNodeByTexts(textNodes, new String[]{"Delete"}), "findNodeByTexts skips non-click textview");
        eqi(2, countUntried(textNodes), "countUntried");
        check(hasUntried(textNodes), "hasUntried");
        sThrScrollPct = 100;
        check(scrollGate(textNodes), "scrollGate true");
        sThrScrollPct = 0;
        check(!scrollGate(textNodes), "scrollGate false");
        NodeInfo scr = node("androidx.recyclerview.widget.RecyclerView", "", "", "", 0, 0, 10, 10, false, true);
        textNodes.add(scr);
        check(hasScrollable(textNodes), "hasScrollable");
        markElemTried(b1);
        markElemTried(scr);
        markElemTried(plain);
        check(!hasUntried(textNodes), "hasUntried none");
        eqi(0, countUntried(textNodes), "countUntried none");
        reset();
        eq(null, pickCandidate(new ArrayList<NodeInfo>()), "pickCandidate empty");
        ArrayList<NodeInfo> pc = new ArrayList<NodeInfo>();
        pc.add(node("a", "x", "", "", 0, 0, 1, 1, true, false));
        check(pickCandidate(pc) != null, "pickCandidate nonnull");
    }

    private static void testPages() {
        reset();
        ArrayList<NodeInfo> nodes = new ArrayList<NodeInfo>();
        nodes.add(node("clsA", "A", "dA", "rA", 0, 0, 10, 10, true, false));
        nodes.add(node("clsB", "B", "", "rB", 0, 0, 10, 10, true, false));
        eqi(1, Pages.beginPage(nodes), "beginPage id1");
        eqi(0, sSamePageStreak, "streak initial");
        eqi(1, sPageLabels.size(), "page label count");
        eq("clsA|A|dA|nodes=2", sPageLabels.get(0), "page label");
        eqi(1, Pages.beginPage(nodes), "beginPage same id");
        eqi(1, sSamePageStreak, "streak increment");
        nodes.get(1).text = "B2";
        Normalizer.fillNode(nodes.get(1), sProfile, sNormalizeEnabled);
        eqi(2, Pages.beginPage(nodes), "beginPage new id");
        eqi(0, sSamePageStreak, "streak reset");

        reset();
        ArrayList<NodeInfo> kn = new ArrayList<NodeInfo>();
        kn.add(node("android.widget.TextView", "12:30", "D", "R", 0, 0, 1, 1, true, false));
        Pages.computeStableKey(kn);
        String k1 = sCurStableKey;
        kn.get(0).text = "10:47";
        Normalizer.fillNode(kn.get(0), sProfile, sNormalizeEnabled);
        Pages.computeStableKey(kn);
        eq(k1, sCurStableKey, "stable key ignores normalized time text");
        kn.get(0).desc = "D2";
        Normalizer.fillNode(kn.get(0), sProfile, sNormalizeEnabled);
        Pages.computeStableKey(kn);
        check(!k1.equals(sCurStableKey), "stable key changes with desc");

        reset();
        sCurPageId = 1;
        sSamePageStreak = 0;
        sCurStep = 0;
        sSatSteps = 20;
        sPageBudget = 40;
        sReplayPage = "old";
        sReplayCnt = 2;
        ArrayList<NodeInfo> un = new ArrayList<NodeInfo>();
        NodeInfo u1 = node("a", "x", "", "", 0, 0, 1, 1, true, false);
        NodeInfo u2 = node("b", "y", "", "", 0, 0, 1, 1, true, false);
        un.add(u1);
        un.add(u2);
        Pages.updatePageStats(un);
        eqi(1, pg(sPgSteps, "k1"), "page steps increment");
        eqi(1, pg(sPgEnter, "k1"), "page enter mark");
        eqi(2, pg(sPgUntried, "k1"), "page untried");
        eqi(0, sPageMode, "page mode click");
        check(sReplayPage == null && sReplayCnt == 0, "page change resets replay limit");

        reset();
        sCurPageId = 1;
        sSatSteps = 0;
        sPageBudget = 1;
        sSamePageStreak = 1;
        sPrevVisitedSize = sVisited.size();
        ArrayList<NodeInfo> un2 = new ArrayList<NodeInfo>();
        un2.add(node("a", "x", "", "", 0, 0, 1, 1, true, false));
        Pages.updatePageStats(un2);
        eqi(2, sPageMode, "budget escape mode");
        eqi(1, pg(sPgDone, "k1"), "budget marks done");
        eqi(1, sSatEscapes, "satEscapes increment");

        reset();
        sCurPageId = 1;
        sSatSteps = 20;
        sPageBudget = 40;
        ArrayList<NodeInfo> scr = new ArrayList<NodeInfo>();
        NodeInfo sn = node("androidx.recyclerview.widget.RecyclerView", "", "", "", 0, 0, 10, 10, false, true);
        scr.add(sn);
        NodeOps.markElemTried(sn);
        Pages.updatePageStats(scr);
        eqi(1, sPageMode, "scrollable observation mode");

        reset();
        sCurPageId = 1;
        sSatSteps = 20;
        sPageBudget = 40;
        sSamePageStreak = 1;
        sCurStep = 25;
        sPgEnter.put("k1", 1);
        ArrayList<NodeInfo> staleNodes = new ArrayList<NodeInfo>();
        NodeInfo st = node("a", "x", "", "", 0, 0, 1, 1, true, false);
        staleNodes.add(st);
        NodeOps.markElemTried(st);
        Pages.updatePageStats(staleNodes);
        eqi(2, sPageMode, "stale escape mode");

        reset();
        sCurPageId = 1;
        sSatSteps = 0;
        sPageBudget = 0;
        ArrayList<NodeInfo> dis = new ArrayList<NodeInfo>();
        NodeInfo dn = node("a", "x", "", "", 0, 0, 1, 1, true, false);
        dis.add(dn);
        NodeOps.markElemTried(dn);
        Pages.updatePageStats(dis);
        eqi(0, sPageMode, "scheduling disabled mode");

        reset();
        sUseFastbot = false;
        sCurPageId = 1;
        sSamePageStreak = 0;
        sPgSteps.put("k1", 6);
        sPgLastNew.put("k1", 5);
        sPgUntried.put("k1", 2);
        Pages.adaptThresholds();
        eqi(0, sAdapts, "adapt disabled for heuristic");

        reset();
        sUseFastbot = true;
        sCurPageId = 1;
        sSamePageStreak = 4;
        sCurStep = 10;
        sPgSteps.put("k1", 6);
        sPgLastNew.put("k1", 10);
        sPgUntried.put("k1", 2);
        Pages.adaptThresholds();
        eqi(1, sAdapts, "adapt productive");
        eqi(5, sThrVisit, "adapt visit up");
        eqi(2, sThrTried, "adapt tried unchanged");
        eqi(30, sThrScrollPct, "adapt scroll down");

        reset();
        sUseFastbot = true;
        sCurPageId = 1;
        sSamePageStreak = 4;
        sCurStep = 20;
        sPgSteps.put("k1", 6);
        sPgLastNew.put("k1", 0);
        sPgEnter.put("k1", 1);
        sPgUntried.put("k1", 2);
        Pages.adaptThresholds();
        eqi(1, sAdapts, "adapt stale");
        eqi(3, sThrVisit, "adapt visit down");
        eqi(1, sThrTried, "adapt tried down");
        eqi(60, sThrScrollPct, "adapt scroll up");

        reset();
        sUseFastbot = true;
        sCurPageId = 1;
        sSamePageStreak = 0;
        sCurStep = 10;
        sPgSteps.put("k1", 6);
        sPgLastNew.put("k1", 10);
        sPgUntried.put("k1", 2);
        sBaseVisit = 8;
        sBaseScrollPct = 0;
        sThrVisit = 8;
        sThrTried = 2;
        sThrScrollPct = 0;
        Pages.adaptThresholds();
        eqi(8, sThrVisit, "adapt visit clamp high");
        eqi(0, sThrScrollPct, "adapt scroll base zero kept");
        eqi(0, sAdapts, "adapt no change no count");

        reset();
        sCurStableKey = "src";
        sLastOk = 1;
        sLastLabel = "TAP_NODE";
        sLastTarget = "android.widget.Button|OK||Rect(0, 0 - 1, 1)";
        sLastTargetKey = "R:com.x:id/ok";
        Pages.setPendingAction();
        eq("src", sPendingSrc, "pending src");
        eq("TAP", sPendingKind, "pending kind");
        eq("R:com.x:id/ok", sPendingTarget, "pending target");
        sLastTarget = "-";
        Pages.setPendingAction();
        check(sPendingSrc == null && sPendingKind == null && sPendingTarget == null, "pending invalid target cleared");
        sLastOk = 0;
        sLastTarget = "valid";
        Pages.setPendingAction();
        check(sPendingSrc == null, "pending lastOk zero cleared");
        sLastOk = 1;
        sLastLabel = "GESTURE";
        Pages.setPendingAction();
        check(sPendingSrc == null, "pending ignored label cleared");
        sLastLabel = "BACK";
        sLastTarget = "back";
        Pages.setPendingAction();
        eq("BACK", sPendingKind, "pending back kind");
        eq("-", sPendingTarget, "pending back target");
        sPendingSrc = "keep";
        sCurStableKey = null;
        Pages.setPendingAction();
        eq("keep", sPendingSrc, "pending kept when stable key null");
    }

    private static void testTransitions() {
        reset();
        sPendingSrc = "A";
        sPendingKind = "TAP";
        sPendingTarget = "D:x";
        sCurStableKey = "B";
        Pages.recordTransition();
        eq("B", sTrans.get("A|TAP|D:x"), "transition recorded");
        check(sPendingSrc == null, "transition clears pending");
        sPendingSrc = "B";
        sPendingKind = "TAP";
        sPendingTarget = "D:y";
        sCurStableKey = "B";
        Pages.recordTransition();
        eqi(1, sTrans.size(), "same page not recorded");
        sTrans.clear();
        for (int i = 0; i < 200; i++) {
            sTrans.put("S" + i + "|TAP|D:z", "T" + i);
        }
        sPendingSrc = "S999";
        sPendingKind = "TAP";
        sPendingTarget = "D:new";
        sCurStableKey = "Dst";
        Pages.recordTransition();
        eqi(200, sTrans.size(), "transition cap 200");
        sPendingSrc = "S0";
        sPendingKind = "TAP";
        sPendingTarget = "D:z";
        sCurStableKey = "Updated";
        Pages.recordTransition();
        eq("Updated", sTrans.get("S0|TAP|D:z"), "transition update existing at cap");
    }

    private static void testDialogs() {
        reset();
        Dialogs.initDlgKeywords();
        eqi(10, sKwAllow.length, "kw allow size");
        eqi(6, sKwCancel.length, "kw cancel size");
        eq("Allow", sKwAllow[4], "kw allow content");
        eq("取消", sKwCancel[1], "kw cancel content");

        reset();
        ArrayList<NodeInfo> nodes = new ArrayList<NodeInfo>();
        sRootPkg = "com.android.permissioncontroller";
        eqi(1, Dialogs.detectDialog(nodes), "detect permission dialog");
        sRootPkg = "android";
        sFocused = true;
        eqi(4, Dialogs.detectDialog(nodes), "detect generic system dialog");
        nodes.add(node("android.widget.TextView", "System UI isn't responding", "", "", 0, 0, 1, 1, false, false));
        eqi(3, Dialogs.detectDialog(nodes), "detect system block");
        reset();
        nodes.clear();
        nodes.add(node("android.widget.TextView", "Delete this photo?", "", "com.x:id/sub_screen_delete_title", 0, 0, 1, 1, false, false));
        eqi(2, Dialogs.detectDialog(nodes), "detect confirm rid");
        reset();
        nodes.clear();
        nodes.add(node("android.widget.Button", "Delete", "", "", 0, 0, 1, 1, true, false));
        nodes.add(node("android.widget.Button", "Cancel", "", "", 0, 0, 1, 1, true, false));
        eqi(2, Dialogs.detectDialog(nodes), "detect confirm text en");
        reset();
        nodes.clear();
        nodes.add(node("android.widget.Button", "删除", "", "", 0, 0, 1, 1, true, false));
        nodes.add(node("android.widget.Button", "取消", "", "", 0, 0, 1, 1, true, false));
        eqi(2, Dialogs.detectDialog(nodes), "detect confirm text cn");
        reset();
        eqi(0, Dialogs.detectDialog(new ArrayList<NodeInfo>()), "detect none");

        reset();
        sLastPage = "abc";
        String sig = Integer.toHexString("abc".hashCode());
        Dialogs.registerDialog();
        eq(sig, sDlgSig, "dialog sig");
        eqi(1, sDlgCount, "dialog count 1");
        check(sDlgSeen.contains(sig), "dialog seen");
        Dialogs.registerDialog();
        eqi(2, sDlgCount, "dialog count 2");
        sLastPage = "def";
        Dialogs.registerDialog();
        eqi(1, sDlgCount, "dialog new sig count 1");
        eqi(2, sDlgSeen.size(), "dialog pages 2");

        reset();
        sCurStep = 5;
        sRootPkg = "p";
        sDlgSig = "s";
        sCurPageId = 2;
        sDlgCount = 3;
        Dialogs.appendDialogEvent(1, "DLG_ALLOW", 1);
        eq("{\"step\":5,\"type\":\"PERM\",\"pkg\":\"p\",\"sig\":\"s\",\"pageId\":2,\"count\":3,\"action\":\"DLG_ALLOW\",\"ok\":1}",
                sDlgLog.toString(), "dialog event json");
        Dialogs.appendDialogEvent(2, "DLG_DISMISS", 0);
        eqi(2, sDlgLogN, "dialog event count");
        check(sDlgLog.toString().startsWith("{\"step\":5") && sDlgLog.toString().contains("},{"), "dialog event comma");
    }

    private static void testConfig() {
        Config c = Config.parse(new String[0]);
        eqi(200, c.steps, "default steps");
        eq(500L, c.throttleMs, "default throttle");
        eqi(20, c.gesturePct, "default gesture");
        eq(0L, c.seed, "default seed");
        eq(0L, c.runtimeMs, "default runtime");
        eqi(12, c.depth, "default depth");
        check(!c.useFastbot, "default heuristic");
        eqi(4, c.clickVisit, "default clickVisit");
        eqi(2, c.clickTried, "default clickTried");
        eqi(40, c.scrollGatePct, "default scrollGate");
        eqi(20, c.satSteps, "default satSteps");
        eqi(40, c.pageBudget, "default pageBudget");
        eqi(1, c.replayMode, "default replay legacy");
        check(!c.replayLoad, "default replayLoad");
        eqi(2, c.emptyRetry, "default emptyRetry");
        eq(DeviceProfile.DEFAULT_PROFILE, c.profile, "default profile");
        eqi(-1, c.displayId, "default displayId override");
        check(c.cameraPkg == null, "default cameraPkg override");
        check(!c.wakeOnly, "default wakeOnly");
        check(c.normalize, "default normalize");
        check(c.blacklist, "default blacklist");
        check(!c.coverageLoad && c.coverageSave, "default coverage flags");
        eq("", c.scenarios, "default scenarios");
        eq("", c.scenarioIds, "default scenarioIds");
        eqi(20, c.scenarioIntervalSteps, "default scenarioIntervalSteps");
        eq("", c.scenarioReport, "default scenarioReport");

        String[] pos = {"60", "300", "15", "20261228", "2", "8", "fastbot", "3", "1", "50", "10", "20", "0", "1"};
        Config p = Config.parse(pos);
        eqi(60, p.steps, "pos steps");
        eq(300L, p.throttleMs, "pos throttle");
        eqi(15, p.gesturePct, "pos gesture");
        eq(20261228L, p.seed, "pos seed");
        eq(120000L, p.runtimeMs, "pos runtime");
        eqi(8, p.depth, "pos depth");
        check(p.useFastbot, "pos decider");
        eqi(3, p.clickVisit, "pos clickVisit");
        eqi(1, p.clickTried, "pos clickTried");
        eqi(50, p.scrollGatePct, "pos scrollGate");
        eqi(10, p.satSteps, "pos satSteps");
        eqi(20, p.pageBudget, "pos pageBudget");
        eqi(0, p.replayMode, "pos replay off");
        check(p.replayLoad, "pos replayLoad");

        Config n = Config.parse(new String[]{
                "--steps=60", "--throttle-ms=250", "--gesture-pct=25", "--seed=42",
                "--runtime-min=1", "--depth=10", "--decider=fastbot", "--click-visit=5",
                "--click-tried=3", "--scroll-gate-pct=35", "--sat-steps=15", "--page-budget=30",
                "--replay=auto", "--replay-load=true", "--empty-retry=2"
        });
        eqi(60, n.steps, "named steps");
        eq(250L, n.throttleMs, "named throttle");
        eqi(25, n.gesturePct, "named gesture");
        eq(42L, n.seed, "named seed");
        eq(60000L, n.runtimeMs, "named runtime");
        eqi(10, n.depth, "named depth");
        check(n.useFastbot, "named decider");
        eqi(5, n.clickVisit, "named clickVisit");
        eqi(3, n.clickTried, "named clickTried");
        eqi(35, n.scrollGatePct, "named scrollGate");
        eqi(15, n.satSteps, "named satSteps");
        eqi(30, n.pageBudget, "named pageBudget");
        eqi(2, n.replayMode, "named replay auto");
        check(n.replayLoad, "named replayLoad");
        eqi(2, n.emptyRetry, "named emptyRetry");
        eqi(1, Config.parse(new String[]{"--replay=legacy"}).replayMode, "named replay legacy");
        eqi(0, Config.parse(new String[]{"--replay=off"}).replayMode, "named replay off");
        eqi(0, Config.parse(new String[]{"--replay=0"}).replayMode, "named replay 0");
        eqi(0, Config.parse(new String[]{"--empty-retry=0"}).emptyRetry, "named empty-retry zero");
        check(!Config.parse(new String[]{"--replay-load=off"}).replayLoad, "named replay-load off");

        Config mix = Config.parse(new String[]{"10", "--steps=20", "--depth", "7"});
        eqi(20, mix.steps, "named overrides positional");
        eqi(7, mix.depth, "named space value");

        Config dp = Config.parse(new String[]{"--profile=profiles/custom.properties",
                "--display-id=7", "--camera-pkg=com.example.cam", "--wake-only"});
        eq("profiles/custom.properties", dp.profile, "named profile");
        eqi(7, dp.displayId, "named display id");
        eq("com.example.cam", dp.cameraPkg, "named camera pkg");
        check(dp.wakeOnly, "named wake-only");
        Config nb = Config.parse(new String[]{"--normalize=off", "--blacklist=false"});
        check(!nb.normalize && !nb.blacklist, "named normalize/blacklist off");
        Config cov = Config.parse(new String[]{"--coverage-load=on", "--coverage-save=off"});
        check(cov.coverageLoad && cov.coverageLoadSet && !cov.coverageSave, "named coverage flags");
        Config sl = Config.parse(new String[]{"--steps-log=off", "--steps-log-sample=3", "--steps-log-max-kb=512"});
        check(!sl.stepsLog && sl.stepsLogSample == 3 && sl.stepsLogMaxKb == 512, "named steps log flags");
        try {
            Config.parse(new String[]{"--steps-log-sample=0"});
            check(false, "zero steps-log-sample must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        try {
            Config.parse(new String[]{"--coverage-load=maybe"});
            check(false, "invalid coverage-load must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        try {
            Config.parse(new String[]{"--normalize=maybe"});
            check(false, "invalid normalize must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        check(Config.parse(new String[]{"--wake-only"}).wakeOnly, "bare wake-only flag");
        check(!Config.parse(new String[]{"--wake-only=0"}).wakeOnly, "wake-only false");
        try {
            Config.parse(new String[]{"--nope=1"});
            check(false, "unknown named option must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        try {
            Config.parse(new String[]{"--steps"});
            check(false, "missing value must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        try {
            Config.parse(new String[]{"--replay=bogus"});
            check(false, "invalid replay must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        try {
            Config.parse(new String[]{"--decider=fastbott"});
            check(false, "invalid decider must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        try {
            Config.parse(new String[]{"1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14", "15"});
            check(false, "more than 14 positional args must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        try {
            Config.parse(new String[]{"--steps", "--depth=7"});
            check(false, "space-separated value starting with -- must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        try {
            Config.parse(new String[]{"--display-id=-1"});
            check(false, "negative display-id must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }

        Config sc = Config.parse(new String[]{"--scenarios=/tmp/sc.json", "--scenario-ids=s1,s2",
                "--scenario-interval-steps=15", "--scenario-report=/tmp/rep.json"});
        eq("/tmp/sc.json", sc.scenarios, "named scenarios");
        eq("s1,s2", sc.scenarioIds, "named scenario ids");
        eqi(15, sc.scenarioIntervalSteps, "named scenario interval");
        eq("/tmp/rep.json", sc.scenarioReport, "named scenario report");
        try {
            Config.parse(new String[]{"--scenarios="});
            check(false, "empty scenarios must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        try {
            Config.parse(new String[]{"--scenario-interval-steps=0"});
            check(false, "zero scenario interval must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }

        reset();
        n.apply();
        eqi(60, sMaxSteps, "apply steps");
        eqi(2, sReplayMode, "apply replayMode");
        check(sReplayOn, "apply replayOn auto");
        check(sReplayLoad, "apply replayLoad");
        eqi(2, sEmptyRetryLimit, "apply emptyRetry");
        eqi(5, sThrVisit, "apply clickVisit");
        eqi(2, sEmptyRetryLimit, "apply emptyRetry2");
        Config slApply = Config.parse(new String[]{"--steps-log=off", "--steps-log-sample=2", "--steps-log-max-kb=256"});
        slApply.apply();
        check(!sStepsLog && sStepsLogSample == 2 && sStepsLogMaxBytes == 256 * 1024L, "steps log apply");
        Config covApply = Config.parse(new String[]{"--replay-load=1", "--coverage-save=0"});
        covApply.apply();
        check(sCoverageLoad, "coverage load inherits replay-load");
        check(!sCoverageSave, "coverage save off applied");
        Config covApply2 = Config.parse(new String[]{"--replay-load=1", "--coverage-load=0"});
        covApply2.apply();
        check(!sCoverageLoad, "coverage load explicit off overrides replay-load");
    }

    private static void testArtifacts() {
        reset();
        sUseFastbot = true;
        sSeed = 7;
        sStepsDone = 3;
        sInjectedOk = 2;
        sInjectedFail = 1;
        sEmptyTree = 4;
        sEmptyOff = 1;
        sEmptyNoWin = 2;
        sEmptyNoRoot = 3;
        sEmptyRetries = 4;
        sEmptyRecovered = 5;
        sVisited.put("a", 1);
        sVisited.put("b", 2);
        sPages.put("p", 1);
        sRewakes = 0;
        sHardResets = 0;
        sDialogs = 1;
        sDlgSeen.add("d");
        sSatEscapes = 2;
        sEscapes = 3;
        sAdapts = 4;
        sReplays = 5;
        sTrans.put("s|TAP|D:x", "d");
        sThrVisit = 4;
        sThrTried = 2;
        sThrScrollPct = 40;
        sSatSteps = 20;
        sPageBudget = 40;
        String json = Artifacts.buildSummaryJson();
        eq("{\"decider\":\"fastbot\",\"seed\":7,\"steps\":3,\"ok\":2,\"fail\":1,\"empty\":4,"
                + "\"emptyReasons\":{\"off\":1,\"noWin\":2,\"noRoot\":3},"
                + "\"emptyRetries\":4,\"emptyRecovered\":5,\"emptyRaw\":9,"
                + "\"uniqueNodes\":2,\"pages\":1,\"rewakes\":0,\"hardResets\":0,\"dialogs\":1,"
                + "\"dialogPages\":1,\"satEscapes\":2,\"escapes\":3,\"adapts\":4,\"replays\":5,"
                + "\"transitions\":1,\"normalize\":true,\"blacklist\":true,"
                + "\"rawUniqueNodes\":0,\"rawPages\":0,\"ignoredTap\":0,\"ignoredAll\":0,"
                + "\"coverageLoad\":false,\"coverageSave\":true,"
                + "\"stepsLog\":true,\"stepsLogLines\":0,\"stepsLogBytes\":0,\"stepsLogTruncated\":false,"
                + "\"actions\":0,"
                + "\"actionStates\":{\"unvisited\":0,\"valid\":0,\"attempted\":0,\"saturated\":0},"
                + "\"fastbot\":{\"calls\":0,\"returned\":0,\"handled\":0,\"fallback\":0,"
                + "\"blocked\":0,\"noAction\":0,\"unsupported\":0,\"errors\":0,"
                + "\"actions\":{\"click\":0,\"longClick\":0,\"scroll\":0,\"back\":0,"
                + "\"nop\":0,\"fuzz\":0,\"other\":0},"
                + "\"hits\":{\"node\":0,\"rid\":0,\"desc\":0,\"cls\":0,\"miss\":0},"
                + "\"operate\":{\"targetSeen\":0,\"aidSeen\":0}},"
                + "\"thresholds\":{\"visit\":4,\"tried\":2,\"scrollPct\":40,"
                + "\"satSteps\":20,\"pageBudget\":40}}", json, "summary json");
        String tmpDir = System.getProperty("java.io.tmpdir", "/data/local/tmp");
        File tmp = new File(tmpDir, "controlmonkey_selftest.txt");
        String path = tmp.getAbsolutePath();
        Artifacts.writeText(path, "hello-测试");
        eq("hello-测试", Artifacts.readText(path), "write/read text");
        tmp.delete();
        Artifacts.writeText(null, "x");
        Artifacts.writeText(path, null);
        eq(null, Artifacts.readText(null), "read null path");
        eq(null, Artifacts.readText(new File(tmpDir, "no_such_controlmonkey_file").getAbsolutePath()), "read missing");
    }

    private static void testEmptyAndReplayPolicy() {
        reset();
        eqi(Empty.OFF, Empty.classifyEmpty(false, 0), "empty off zero wins");
        eqi(Empty.OFF, Empty.classifyEmpty(false, 5), "empty off priority");
        eqi(Empty.NO_WIN, Empty.classifyEmpty(true, 0), "empty no_win");
        eqi(Empty.NO_WIN, Empty.classifyEmpty(true, -1), "empty no_win neg");
        eqi(Empty.NO_ROOT, Empty.classifyEmpty(true, 2), "empty no_root");
        eq("off", Empty.reasonName(Empty.OFF), "empty reason off");
        eq("no_win", Empty.reasonName(Empty.NO_WIN), "empty reason no_win");
        eq("no_root", Empty.reasonName(Empty.NO_ROOT), "empty reason no_root");
        Empty.record(Empty.OFF);
        Empty.record(Empty.NO_WIN);
        Empty.record(Empty.NO_WIN);
        Empty.record(Empty.NO_ROOT);
        eqi(1, sEmptyOff, "empty off count");
        eqi(2, sEmptyNoWin, "empty no_win count");
        eqi(1, sEmptyNoRoot, "empty no_root count");
        sEmptyTree = 3;
        sEmptyRecovered = 2;
        eqi(5, Empty.rawEmpty(), "empty raw count");

        check(ReplayPolicy.allowAuto(ReplayPolicy.MODE_LEGACY, true, 0, 100, 50), "replay legacy always");
        check(ReplayPolicy.allowAuto(ReplayPolicy.MODE_OFF, false, 0, 100, 50), "replay off gate unused");
        check(ReplayPolicy.allowAuto(ReplayPolicy.MODE_AUTO, false, 0, 19, 100), "replay auto min steps");
        check(ReplayPolicy.allowAuto(ReplayPolicy.MODE_AUTO, false, 0, 20, 1), "replay auto heuristic allowed");
        check(!ReplayPolicy.allowAuto(ReplayPolicy.MODE_AUTO, false, 0, 20, 2), "replay auto heuristic budget");
        check(ReplayPolicy.allowAuto(ReplayPolicy.MODE_AUTO, false, 0, 100, 9), "replay auto heuristic below");
        check(!ReplayPolicy.allowAuto(ReplayPolicy.MODE_AUTO, false, 0, 100, 10), "replay auto heuristic at cap");
        check(!ReplayPolicy.allowAuto(ReplayPolicy.MODE_AUTO, true, 0, 100, 0), "replay auto fastbot mode0");
        check(!ReplayPolicy.allowAuto(ReplayPolicy.MODE_AUTO, true, 1, 100, 0), "replay auto fastbot mode1");
        check(ReplayPolicy.allowAuto(ReplayPolicy.MODE_AUTO, true, 2, 100, 0), "replay auto fastbot mode2");
        check(ReplayPolicy.allowAuto(ReplayPolicy.MODE_AUTO, true, 2, 20, 0), "replay auto fastbot under budget");
        check(!ReplayPolicy.allowAuto(ReplayPolicy.MODE_AUTO, true, 2, 20, 1), "replay auto fastbot budget");
    }

    static final class FakeSwipeSink implements Swipe.Sink {
        final StringBuilder log = new StringBuilder();
        int downFailures;
        int failAction = -1;
        boolean failedOnce;
        int calls;
        long now = 1000L;
        int sleeps;

        @Override
        public long uptime() {
            now += 1L;
            return now;
        }

        @Override
        public boolean inject(long downTime, long eventTime, int action, float x, float y) {
            calls++;
            log.append(action).append('@').append((int) x).append(',').append((int) y).append(';');
            if (action == Swipe.ACTION_DOWN && downFailures > 0) {
                downFailures--;
                return false;
            }
            if (action == failAction && !failedOnce) {
                failedOnce = true;
                return false;
            }
            return true;
        }

        @Override
        public void sleep(long ms) {
            sleeps++;
            now += ms;
        }
    }

    private static void testSwipe() {
        FakeSwipeSink sink = new FakeSwipeSink();
        check(!Swipe.run(sink, 10, 20, 20, 20, 0, 200), "swipe zero steps");
        eqi(0, sink.calls, "swipe zero steps no calls");

        sink = new FakeSwipeSink();
        check(Swipe.run(sink, 10, 20, 20, 20, 2, 200), "swipe success");
        eq("0@10,20;2@15,20;1@20,20;", sink.log.toString(), "swipe success actions");
        eqi(2, sink.sleeps, "swipe success sleeps");

        sink = new FakeSwipeSink();
        sink.downFailures = 1;
        check(Swipe.run(sink, 10, 20, 20, 20, 2, 200), "swipe down retry success");
        eq("0@10,20;0@10,20;2@15,20;1@20,20;", sink.log.toString(), "swipe down retry actions");
        eqi(3, sink.sleeps, "swipe down retry sleeps incl backoff");

        sink = new FakeSwipeSink();
        sink.downFailures = 2;
        check(!Swipe.run(sink, 10, 20, 20, 20, 2, 200), "swipe down twice fails");
        eq("0@10,20;0@10,20;", sink.log.toString(), "swipe down twice actions");
        eqi(1, sink.sleeps, "swipe down retry backoff sleeps");

        sink = new FakeSwipeSink();
        sink.failAction = Swipe.ACTION_MOVE;
        check(!Swipe.run(sink, 10, 20, 20, 20, 2, 200), "swipe mid failure");
        eq("0@10,20;2@15,20;3@15,20;", sink.log.toString(), "swipe mid failure cancel");
        eqi(3, sink.calls, "swipe mid failure no retry");

        sink = new FakeSwipeSink();
        sink.failAction = Swipe.ACTION_UP;
        check(!Swipe.run(sink, 10, 20, 20, 20, 1, 100), "swipe up failure");
        eq("0@10,20;1@20,20;3@20,20;", sink.log.toString(), "swipe up failure cancel");
    }

    private static void testDeviceProfile() {
        reset();
        eqi(1, positiveSpan(10, 10), "positiveSpan equal");
        eqi(1, positiveSpan(20, 10), "positiveSpan reversed");
        eqi(150, positiveSpan(50, 200), "positiveSpan normal");
        DeviceProfile p = DeviceProfile.load(null);
        eq(DeviceProfile.DEFAULT_PROFILE, p.profileName, "profile default name");
        eqi(2, p.displayId, "profile default display id");
        eqi(296, p.width, "profile default width");
        eqi(240, p.height, "profile default height");
        eq("com.myos.camera", p.cameraPkg, "profile camera pkg");
        eq("com.android.externaldisplay", p.shellPkg, "profile shell pkg");
        eq("com.android.externaldisplay.action.REAR_GESTURE_KEY", p.wakeAction, "profile wake action");
        eq("com.android.externaldisplay", p.wakeComponentPkg, "profile wake pkg");
        eq("com.android.externaldisplay.secondary.RearGestureKeyReceiver", p.wakeComponentClass, "profile wake class");
        eqi(49, p.wakeKeyCode, "profile wake key");
        eqi(0x11000000, p.wakeFlags, "profile wake flags");
        eq("rear_display_sleep_timeout_sec", p.sleepTimeoutSetting, "profile sleep setting");
        eq("externaldisplay_d2", p.fastbotModel, "profile fastbot model");
        eq("d2_", p.fastbotPagePrefix, "profile fastbot prefix");
        eqi(150, p.cancelX, "profile cancel x");
        eqi(120, p.cancelY, "profile cancel y");
        eq("com.android.externaldisplay:id/home_time_image,com.android.externaldisplay:id/home_date",
                p.ignoreTapRids, "profile default ignore tap rids");
        eq("(?i)Battery [0-9]+ percent", p.ignoreTapRegex, "profile default ignore tap regex");
        check(!p.isTapBlocked("com.android.externaldisplay:id/pet_wallpaper", "", "Corgi pet live wallpaper"),
                "profile default keeps wallpaper clickable");
        DeviceProfile same = DeviceProfile.load("mly_lx2");
        eqi(2, same.displayId, "builtin profile load");

        String tmpDir = System.getProperty("java.io.tmpdir", "/data/local/tmp");
        File f = new File(tmpDir, "controlmonkey_profile_selftest.properties");
        try {
            Artifacts.writeText(f.getAbsolutePath(),
                    "display.id=3\ndisplay.width=320\ndisplay.height=200\n"
                    + "camera.pkg=com.test.cam\nshell.pkg=com.test.shell\n"
                    + "wake.action=com.test.WAKE\nwake.component.pkg=com.test\n"
                    + "wake.component.class=com.test.Recv\nwake.keycode=50\n"
                    + "wake.flags=0x11000001\nsleep.timeout.setting=test_timeout\n"
                    + "fastbot.model=test_model\nfastbot.page.prefix=t_\n"
                    + "cancel.x=10\ncancel.y=20\n"
                    + "normalize.rid=com.test:id/dyn,com.test:id/dyn2\n"
                    + "ignore.tap.rid=com.test:id/tap1,com.test:id/tap2\n"
                    + "ignore.tap.desc=Static Label\n"
                    + "ignore.tap.regex=Count [0-9]+;Other [0-9]+\n"
                    + "ignore.all.rid=com.test:id/all1\n"
                    + "ignore.all.desc=Hidden\n"
                    + "ignore.all.regex=Secret [0-9]+\n");
            DeviceProfile custom = DeviceProfile.load(f.getAbsolutePath());
            eqi(3, custom.displayId, "custom display id");
            eqi(320, custom.width, "custom width");
            eqi(200, custom.height, "custom height");
            eq("com.test.cam", custom.cameraPkg, "custom camera pkg");
            eq("com.test.shell", custom.shellPkg, "custom shell pkg");
            eq("com.test.WAKE", custom.wakeAction, "custom wake action");
            eq("com.test", custom.wakeComponentPkg, "custom wake pkg");
            eq("com.test.Recv", custom.wakeComponentClass, "custom wake class");
            eqi(50, custom.wakeKeyCode, "custom wake key");
            eqi(0x11000001, custom.wakeFlags, "custom wake flags");
            eq("test_timeout", custom.sleepTimeoutSetting, "custom sleep setting");
            eq("test_model", custom.fastbotModel, "custom fastbot model");
            eq("t_", custom.fastbotPagePrefix, "custom fastbot prefix");
            eqi(10, custom.cancelX, "custom cancel x");
            eqi(20, custom.cancelY, "custom cancel y");
            check(custom.shouldNormalizeRid("com.test:id/dyn2"), "custom normalize rid");
            check(custom.isTapBlocked("com.test:id/tap2", "", ""), "custom ignore tap rid");
            check(custom.isTapBlocked("", "Static Label", ""), "custom ignore tap desc");
            check(custom.isTapBlocked("", "Other 42", ""), "custom ignore tap regex list");
            check(custom.isAllIgnored("com.test:id/all1", "", ""), "custom ignore all rid");
            check(custom.isAllIgnored("", "", "Hidden"), "custom ignore all desc");
            check(custom.isAllIgnored("", "Secret 7", ""), "custom ignore all regex");
            custom.applyOverrides(5, "com.override.cam");
            eqi(5, custom.displayId, "override display id");
            eq("com.override.cam", custom.cameraPkg, "override camera pkg");
            Artifacts.writeText(f.getAbsolutePath(), "wake.action=\n");
            try {
                DeviceProfile.load(f.getAbsolutePath());
                check(false, "empty wake.action must fail");
            } catch (IllegalArgumentException ok) {
                passed++;
            }
            Artifacts.writeText(f.getAbsolutePath(), "cancel.x=-1\n");
            try {
                DeviceProfile.load(f.getAbsolutePath());
                check(false, "negative cancel.x must fail");
            } catch (IllegalArgumentException ok) {
                passed++;
            }
            Artifacts.writeText(f.getAbsolutePath(), "ignore.tap.regex=bad[\n");
            try {
                DeviceProfile.load(f.getAbsolutePath());
                check(false, "invalid ignore regex must fail");
            } catch (IllegalArgumentException ok) {
                passed++;
            }
            Artifacts.writeText(f.getAbsolutePath(), "cancel.y=-5\n");
            try {
                DeviceProfile.load(f.getAbsolutePath());
                check(false, "negative cancel.y must fail");
            } catch (IllegalArgumentException ok) {
                passed++;
            }
        } finally {
            f.delete();
        }
        try {
            DeviceProfile.load(f.getAbsolutePath());
            check(false, "missing profile must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
    }

    private static void testScenarioConfigJudgeReport() {
        reset();
        Object parsed = Json.parse("{\"a\":1,\"b\":[true,null,\"x\\n\"]}");
        HashMap<?, ?> m = (HashMap<?, ?>) parsed;
        eqi(1, ((Number) m.get("a")).intValue(), "json number");
        eq("x\n", ((java.util.List<?>) m.get("b")).get(2), "json string escape");
        eq("q\\\"\\\\", Json.esc("q\"\\"), "json esc");

        String catalog = "{\"scenarios\":["
                + "{\"id\":\"debug_notify\",\"description\":\"notify\","
                + "\"inject\":[\"sh:am start -n a/.B\",\"sleep:100\",\"click:Simulate\"],"
                + "\"observe\":[\"text=Debug\",\"nodes>=5\"],"
                + "\"cleanup\":[\"sh:input keyevent 4\",\"wake\"],"
                + "\"timeout_ms\":1200,\"hold_ms\":600,\"expect_recovery\":false},"
                + "{\"id\":\"cam\",\"inject\":\"sh:true\",\"observe\":\"pkg=com.android.externaldisplay\"}"
                + "]}";
        ArrayList<ScenarioCatalog.Scenario> list = ScenarioCatalog.parse(catalog);
        eqi(2, list.size(), "catalog size");
        eq("debug_notify", list.get(0).id, "catalog id");
        eqi(3, list.get(0).inject.size(), "catalog inject list");
        eqi(2, list.get(0).cleanup.size(), "catalog cleanup list");
        eqi(1200, list.get(0).timeoutMs, "catalog timeout");
        eqi(600, list.get(0).holdMs, "catalog hold");
        check(!list.get(0).expectRecovery, "catalog expect recovery");
        eqi(1, list.get(1).inject.size(), "catalog string inject");
        eqi(ScenarioCatalog.DEFAULT_TIMEOUT_MS, list.get(1).timeoutMs, "catalog default timeout");
        check(list.get(1).expectRecovery, "catalog default recovery");
        check(list.get(0).supportsMode("solo") && list.get(0).supportsMode("concurrent"),
                "catalog default modes");
        eqi(1, ScenarioCatalog.filter(list, "cam").size(), "catalog filter");
        ArrayList<ScenarioCatalog.Scenario> soloOnly = ScenarioCatalog.parse(
                "{\"scenarios\":[{\"id\":\"s\",\"inject\":\"sh:true\",\"observe\":\"text=a\",\"modes\":[\"solo\"]}]}");
        check(soloOnly.get(0).supportsMode("solo") && !soloOnly.get(0).supportsMode("concurrent"),
                "catalog solo-only mode");
        eqi(0, ScenarioCatalog.filterMode(soloOnly, "concurrent").size(), "catalog mode filter");
        try {
            ScenarioCatalog.parse("{\"scenarios\":[{\"id\":\"s\",\"inject\":\"sh:true\",\"observe\":\"text=a\",\"modes\":[\"bad\"]}]}");
            check(false, "invalid scenario mode must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        try {
            ScenarioCatalog.parse("{\"scenarios\":[{\"id\":\"x\",\"inject\":\"sh:true\",\"observe\":\"text=a\"},{\"id\":\"x\",\"inject\":\"sh:true\",\"observe\":\"text=b\"}]}");
            check(false, "duplicate scenario id must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        try {
            ScenarioCatalog.parse("{\"scenarios\":[{\"id\":\"x\",\"inject\":\"bogus\",\"observe\":\"text=a\"}]}");
            check(false, "invalid scenario command must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        try {
            ScenarioCatalog.parse("{\"scenarios\":[{\"id\":\"x\",\"inject\":\"sh:true\",\"observe\":\"badpred\"}]}");
            check(false, "invalid scenario predicate must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }
        try {
            ScenarioCatalog.filter(list, "nope");
            check(false, "unknown scenario filter must fail");
        } catch (IllegalArgumentException ok) {
            passed++;
        }

        ScenarioObservation base = new ScenarioObservation();
        base.displayOn = true;
        base.wins = 1;
        base.pkg = "com.android.externaldisplay";
        base.nodes = 9;
        base.pageKey = "basekey";
        base.elements.add("baseElem");
        base.texts.add("Battery 100 percent");
        base.descs.add("Corgi pet live wallpaper");

        ScenarioObservation cur = new ScenarioObservation();
        cur.displayOn = true;
        cur.wins = 1;
        cur.pkg = "com.android.externaldisplay";
        cur.nodes = 12;
        cur.pageKey = "newkey";
        cur.elements.add("baseElem");
        cur.elements.add("newElem");
        cur.texts.add("Debug notify");
        cur.descs.add("App icon");
        cur.rids.add("com.android.externaldisplay:id/notify_title");
        cur.logText = "CameraPreviewReceiver: camera preview open\nGestureRouter mode=CAMERA\n";
        cur.batteryLevel = 16;
        ArrayList<String> preds = new ArrayList<String>();
        preds.add("on=true");
        preds.add("wins>=1");
        preds.add("nodes>10");
        preds.add("pkg=com.android.externaldisplay");
        preds.add("text=Debug");
        preds.add("desc=App icon");
        preds.add("rid=notify_title");
        preds.add("page=newkey");
        preds.add("loading=false");
        preds.add("log=camera preview open");
        preds.add("battery=16");
        check(ScenarioJudge.allMatch(cur, preds, ""), "scenario predicates match");
        check(!ScenarioJudge.matches(cur, "log=camera preview open", cur.logText), "scenario log baseline delta");
        check(!ScenarioJudge.matches(cur, "text=missing", ""), "scenario predicate mismatch");
        ArrayList<String> logUnmatched = ScenarioJudge.unmatched(cur, preds, cur.logText);
        eqi(1, logUnmatched.size(), "baseline log unmatched count");
        eq("log=camera preview open", logUnmatched.get(0), "baseline log unmatched value");

        ArrayList<String> rids = new ArrayList<String>();
        rids.add("com.android.externaldisplay:id/mode_camera");
        check(ScenarioJudge.isModeCamera("com.android.externaldisplay",
                "com.android.externaldisplay", 5, rids), "mode camera loading");
        check(!ScenarioJudge.isModeCamera("com.android.externaldisplay",
                "com.android.externaldisplay", 6, rids), "mode camera node count");
        check(!ScenarioJudge.isModeCamera("com.other",
                "com.android.externaldisplay", 5, rids), "mode camera pkg");
        check(!ScenarioJudge.isModeCamera("com.android.externaldisplay",
                "", 5, rids), "mode camera empty shell pkg");

        ArrayList<String> newEls = ScenarioJudge.newElements(base.elements, cur.elements);
        eqi(1, newEls.size(), "scenario new elements");
        eq("newElem", newEls.get(0), "scenario new element value");
        check(ScenarioJudge.isNewPage(base, cur), "scenario new page");
        check(ScenarioJudge.isRecovered(base, base, true), "scenario recovered strict");
        ScenarioObservation off = new ScenarioObservation();
        off.displayOn = false;
        off.wins = 1;
        off.pageKey = "basekey";
        check(!ScenarioJudge.isRecovered(base, off, true), "scenario recovered display off");
        ScenarioObservation other = new ScenarioObservation();
        other.displayOn = true;
        other.wins = 1;
        other.pageKey = "other";
        check(!ScenarioJudge.isRecovered(base, other, true), "scenario recovered strict page");
        check(ScenarioJudge.isRecovered(base, other, false), "scenario recovered relaxed page");

        ScenarioReport.Entry e = new ScenarioReport.Entry();
        e.id = "debug_notify";
        e.description = "desc \"quoted\"\nline";
        e.ok = true;
        e.injectOk = true;
        e.observed = true;
        e.cleanupOk = true;
        e.recovered = true;
        e.newPage = true;
        e.newElementCount = 2;
        e.newElements.add("newA");
        e.baselinePkg = base.pkg;
        e.baselineNodes = base.nodes;
        e.baselinePageKey = base.pageKey;
        e.observedPkg = cur.pkg;
        e.observedNodes = cur.nodes;
        e.observedWins = cur.wins;
        e.observedPageKey = cur.pageKey;
        e.matched.add("text=Debug");
        e.unmatched.add("desc=missing");
        e.injectStep = 10;
        e.cleanupStep = 13;
        e.newPagesDuring = 1;
        e.failsDuring = 0;
        e.emptiesDuring = 0;
        e.events.add("inject@step=10:ok=1");
        ArrayList<ScenarioReport.Entry> entries = new ArrayList<ScenarioReport.Entry>();
        entries.add(e);
        String report = ScenarioReport.buildJson("B", entries, new DeviceProfile(), 123L);
        Object rvo = Json.parse(report);
        HashMap<?, ?> rv = (HashMap<?, ?>) rvo;
        eqi(1, ((Number) rv.get("schema")).intValue(), "report schema");
        eq("B", rv.get("mode"), "report mode");
        eqi(2, ((Number) rv.get("display_id")).intValue(), "report display id");
        HashMap<?, ?> rsum = (HashMap<?, ?>) rv.get("summary");
        eqi(1, ((Number) rsum.get("total")).intValue(), "report summary total");
        eqi(1, ((Number) rsum.get("ok")).intValue(), "report summary ok");
        eqi(0, ((Number) rsum.get("failed")).intValue(), "report summary failed");
        eqi(2, ((Number) rsum.get("new_elements")).intValue(), "report summary new elements");
        java.util.List<?> rlist = (java.util.List<?>) rv.get("scenarios");
        HashMap<?, ?> r0 = (HashMap<?, ?>) rlist.get(0);
        eq("debug_notify", r0.get("id"), "report entry id");
        eq("desc \"quoted\"\nline", r0.get("description"), "report escaping");
        eqi(10, ((Number) r0.get("inject_step")).intValue(), "report inject step");
        eqi(1, ((java.util.List<?>) r0.get("events")).size(), "report events");
        eq("newA", ((java.util.List<?>) r0.get("new_elements")).get(0), "report new element");

        String tmpDir = System.getProperty("java.io.tmpdir", "/data/local/tmp");
        File f = new File(tmpDir, "controlmonkey_scenario_selftest.json");
        try {
            Artifacts.writeText(f.getAbsolutePath(), catalog);
            ArrayList<ScenarioCatalog.Scenario> loaded = ScenarioCatalog.load(f.getAbsolutePath());
            eqi(2, loaded.size(), "catalog file load");
        } finally {
            f.delete();
        }
    }

    private static void testIncidentRulesReport() {
        reset();
        String tmpDir = System.getProperty("java.io.tmpdir", "/data/local/tmp");
        File raw = new File(tmpDir, "controlmonkey_incident_selftest_raw");
        File out = new File(tmpDir, "controlmonkey_incident_selftest_out");
        File pages = new File(raw, "controlmonkey/pages");
        deleteTree(raw);
        deleteTree(out);
        Artifacts.writeText(raw.getAbsolutePath() + "/logcat_crash.txt",
                "12-30 10:00:01.000 100 100 E AndroidRuntime: FATAL EXCEPTION: main\n"
                + "12-30 10:00:01.000 100 100 E AndroidRuntime: Process: com.myos.camera, PID: 100\n"
                + "12-30 10:00:01.000 100 100 E AndroidRuntime: java.lang.RuntimeException: camera boom\n"
                + "12-30 10:00:01.000 100 100 E AndroidRuntime: \tat com.myos.camera.Foo.bar(Foo.java:1)\n"
                + "12-30 10:00:01.000 100 100 E AndroidRuntime: FATAL EXCEPTION: main\n"
                + "12-30 10:00:01.000 100 100 E AndroidRuntime: Process: com.myos.camera, PID: 100\n"
                + "12-30 10:00:01.000 100 100 E AndroidRuntime: java.lang.RuntimeException: camera boom\n"
                + "12-30 10:00:02.000 101 101 E AndroidRuntime: FATAL EXCEPTION: main\n"
                + "12-30 10:00:02.000 101 101 E AndroidRuntime: Process: com.android.externaldisplay, PID: 101\n"
                + "12-30 10:00:02.000 101 101 E AndroidRuntime: java.lang.IllegalStateException: display boom\n"
                + "12-30 10:00:03.000 102 102 E AndroidRuntime: FATAL EXCEPTION: main\n"
                + "12-30 10:00:03.000 102 102 E AndroidRuntime: Process: com.android.systemui, PID: 102\n"
                + "12-30 10:00:03.000 102 102 E AndroidRuntime: java.lang.NullPointerException: ui boom\n");
        Artifacts.writeText(raw.getAbsolutePath() + "/logcat_events.txt",
                "12-30 10:00:04.000 200 200 I am_anr  : [0,200,com.myos.camera,0,Input dispatching timed out]\n");
        Artifacts.writeText(raw.getAbsolutePath() + "/logcat_main.txt", "");
        Artifacts.writeText(raw.getAbsolutePath() + "/display_state.txt",
                "Display id 2: DisplayInfo{...} state OFF, committedState OFF\n");
        Artifacts.writeText(raw.getAbsolutePath() + "/tombstones_before.txt",
                "-rw-rw-r-- 1 tombstoned system 100 2026-12-17 22:23 tombstone_00\n");
        Artifacts.writeText(raw.getAbsolutePath() + "/tombstones.txt",
                "-rw-rw-r-- 1 tombstoned system 100 2026-12-17 22:23 tombstone_00\n"
                + "-rw-rw-r-- 1 tombstoned system 200 2026-12-30 10:00:05 tombstone_01\n");
        Artifacts.writeText(raw.getAbsolutePath() + "/controlmonkey/summary.json",
                "{\"steps\":10,\"ok\":8,\"fail\":2,\"empty\":3,"
                + "\"emptyReasons\":{\"off\":1,\"noWin\":0,\"noRoot\":2}}");
        Artifacts.writeText(raw.getAbsolutePath() + "/controlmonkey/scenario_report.json",
                "{\"schema\":1,\"mode\":\"A\",\"scenarios\":["
                + "{\"id\":\"camera_preview\",\"ok\":true,\"loading_seen\":true,"
                + "\"observed\":true,\"cleanup_ok\":true,\"recovered\":true},"
                + "{\"id\":\"bad_scenario\",\"ok\":false,\"loading_seen\":false,"
                + "\"observed\":false,\"cleanup_ok\":true,\"recovered\":true}]}");
        Artifacts.writeText(pages.getAbsolutePath() + "/page-1.xml",
                "<node resource-id=\"com.android.externaldisplay:id/mode_camera\"/>");
        Artifacts.writeText(raw.getAbsolutePath() + "/recent_steps.log", "step=0\nstep=1\n");

        IncidentInput in = IncidentPackager.loadRaw(raw.getAbsolutePath(), "inc-selftest",
                "unit_test", "mly_lx2", 2, "com.myos.camera", "com.android.externaldisplay");
        ArrayList<IncidentFinding> findings = IncidentAnalyzer.analyze(in);
        eqi(11, findings.size(), "incident finding count");
        eqi(1, countIncidentKind(findings, "camera_crash"), "incident camera crash");
        eqi(1, countIncidentKind(findings, "externaldisplay_crash"), "incident ext crash");
        eqi(1, countIncidentKind(findings, "systemui_crash"), "incident sysui crash");
        eqi(1, countIncidentKind(findings, "anr"), "incident anr");
        eqi(1, countIncidentKind(findings, "native_tombstone"), "incident tombstone");
        eqi(2, countIncidentKind(findings, "display_off"), "incident display off");
        eqi(2, countIncidentKind(findings, "window_stuck/mode_camera"), "incident mode camera");
        eqi(1, countIncidentKind(findings, "scenario_failure"), "incident scenario failure");
        eqi(1, countIncidentKind(findings, "injection_fail_transient"), "incident injection fail");
        IncidentFinding cam = findIncidentKind(findings, "camera_crash");
        eqi(2, cam.occurrences, "incident crash dedupe occurrences");
        check(cam.confidence >= 0.7 && cam.confidence < 0.95, "incident camera fallback confidence");
        eq("fallback", cam.disposition, "incident crash disposition");
        check(cam.evidence.contains("raw/logcat_crash.txt"), "incident crash evidence");
        eq("confirmed_defect", IncidentAnalyzer.verdict(in, findings), "incident fallback verdict");
        IncidentFinding inj = findIncidentKind(findings, "injection_fail_transient");
        check(inj.confidence <= 0.5, "incident injection fail lower confidence with crash");
        eq("com.myos.camera", findIncidentKind(findings, "anr").process, "incident anr process");
        check(in.rawFiles.contains("logcat_crash.txt"), "incident raw files list");
        check(in.rawFiles.contains("controlmonkey/pages/page-1.xml"), "incident pages list");
        eqi(1, in.modeCameraPages.size(), "incident mode camera page list");

        String json = IncidentReport.buildJson(in, findings);
        Object rv = Json.parse(json);
        check(rv instanceof java.util.Map, "incident json object");
        HashMap<?, ?> rmap = (HashMap<?, ?>) rv;
        eqi(1, ((Number) rmap.get("schema")).intValue(), "incident json schema");
        eq("inc-selftest", rmap.get("id"), "incident json id");
        eq("unit_test", rmap.get("trigger"), "incident json trigger");
        HashMap<?, ?> rsum = (HashMap<?, ?>) rmap.get("summary");
        eqi(11, ((Number) rsum.get("findings")).intValue(), "incident summary findings");
        eqi(3, ((Number) rsum.get("crashes")).intValue(), "incident summary crashes");
        eqi(2, ((Number) rsum.get("display_off")).intValue(), "incident summary display off");
        eqi(2, ((Number) rsum.get("mode_camera")).intValue(), "incident summary mode camera");
        eq("confirmed_defect", rsum.get("verdict"), "incident summary verdict");
        String md = IncidentReport.buildMarkdown(in, findings);
        check(md.contains("camera_crash") && md.contains("window_stuck/mode_camera")
                && md.contains("raw/controlmonkey/summary.json"), "incident markdown content");
        check(IncidentPackager.writeOutputs(out.getAbsolutePath(), in, findings),
                "incident write outputs");
        check(new File(out, "incident.json").isFile() && new File(out, "report.md").isFile(),
                "incident output files");
        try {
            ArrayList<IncidentFinding> none = IncidentAnalyzer.analyze(new IncidentInput());
            eqi(0, none.size(), "incident empty input no findings");
        } finally {
            deleteTree(raw);
            deleteTree(out);
        }

        // Platform-first: AEE/Uniview event refs are primary; logcat crash is downgraded fallback.
        File raw2 = new File(tmpDir, "controlmonkey_incident_selftest_platform");
        deleteTree(raw2);
        Artifacts.writeText(raw2.getAbsolutePath() + "/platform.txt",
                "platform=sprd_uniview\nsince_epoch=1798617000\n");
        Artifacts.writeText(raw2.getAbsolutePath() + "/platform_events.txt",
                "1798618000|2085869|/data/ylog/uniview_exception/JE.103000004/001-2026-12-30_10-00-00.tar.gz\n"
                + "1798618001|1190000|/data/ylog/uniview_exception/NE.103000003/002-2026-12-30_10-00-01.tar.gz\n"
                + "1798618002|359|/data/ylog/uniview_exception/JE.103000004/unievent_info\n"
                + "1798618003|4096|/data/anr/anr_2026-12-30-10-00-03\n"
                + "1798600000|999|/data/tombstones/tombstone_old\n");
        Artifacts.writeText(raw2.getAbsolutePath() + "/logcat_crash.txt",
                "12-30 10:00:01.000 100 100 E AndroidRuntime: FATAL EXCEPTION: main\n"
                + "12-30 10:00:01.000 100 100 E AndroidRuntime: Process: com.myos.camera, PID: 100\n"
                + "12-30 10:00:01.000 100 100 E AndroidRuntime: java.lang.RuntimeException: camera boom\n");
        Artifacts.writeText(raw2.getAbsolutePath() + "/display_state.txt",
                "Display id 2: DisplayInfo{...} state ON\n");
        Artifacts.writeText(raw2.getAbsolutePath() + "/controlmonkey/summary.json",
                "{\"steps\":10,\"ok\":10,\"fail\":0,\"empty\":3,"
                + "\"emptyReasons\":{\"off\":3,\"noWin\":0,\"noRoot\":0}}");
        Artifacts.writeText(raw2.getAbsolutePath() + "/controlmonkey/scenario_report.json",
                "{\"schema\":1,\"mode\":\"A\",\"scenarios\":["
                + "{\"id\":\"camera_preview\",\"ok\":true,\"loading_seen\":true},"
                + "{\"id\":\"battery_low_15\",\"ok\":true,\"loading_seen\":false}]}");
        IncidentInput pin = IncidentPackager.loadRaw(raw2.getAbsolutePath(), "inc-platform",
                "platform_test", "mly_lx2", 2, "com.myos.camera", "com.android.externaldisplay",
                1798617000L);
        ArrayList<IncidentFinding> pf = IncidentAnalyzer.analyze(pin);
        eq("sprd_uniview", pin.platformName, "incident platform detect");
        eqi(1, countIncidentKind(pf, "platform_crash"), "incident platform crash");
        eqi(1, countIncidentKind(pf, "platform_native_tombstone"), "incident platform tombstone");
        eqi(1, countIncidentKind(pf, "platform_anr"), "incident platform anr");
        eqi(1, countIncidentKind(pf, "camera_crash"), "incident fallback crash retained");
        eqi(1, countIncidentKind(pf, "display_off"), "incident expected display off retained");
        eqi(1, countIncidentKind(pf, "window_stuck/mode_camera"), "incident expected mode camera");
        IncidentFinding pcr = findIncidentKind(pf, "platform_crash");
        eq("platform", pcr.disposition, "incident platform disposition");
        eqi(2, pcr.occurrences, "incident platform event dedupe");
        IncidentFinding fallback = findIncidentKind(pf, "camera_crash");
        eq("fallback", fallback.disposition, "incident fallback disposition");
        check(fallback.confidence <= 0.55, "incident fallback downgraded");
        eq("expected", findIncidentKind(pf, "window_stuck/mode_camera").disposition,
                "incident mode camera expected disposition");
        eq("expected", findIncidentKind(pf, "display_off").disposition,
                "incident display off expected disposition");
        eq("confirmed_platform_defect", IncidentAnalyzer.verdict(pin, pf),
                "incident platform verdict");
        String pjson = IncidentReport.buildJson(pin, pf);
        HashMap<?, ?> pmap = (HashMap<?, ?>) Json.parse(pjson);
        HashMap<?, ?> psum = (HashMap<?, ?>) pmap.get("summary");
        eq("sprd_uniview", psum.get("platform"), "incident report platform");
        eq("confirmed_platform_defect", psum.get("verdict"), "incident report verdict");
        eqi(1, ((Number) psum.get("platform_crashes")).intValue(), "incident platform crashes");
        eqi(1, ((Number) psum.get("platform_anrs")).intValue(), "incident platform anrs");
        eqi(1, ((Number) psum.get("platform_tombstones")).intValue(), "incident platform tombstones");
        eqi(0, ((Number) psum.get("platform_restarts")).intValue(), "incident platform restarts");
        eqi(0, ((Number) psum.get("platform_events")).intValue(), "incident platform events");
        IncidentInput pin2 = IncidentPackager.loadRaw(raw2.getAbsolutePath(), "inc-platform2",
                "platform_test", "mly_lx2", 2, "com.myos.camera", "com.android.externaldisplay");
        eq(1798617000L, pin2.windowStartEpochSec, "incident platform since readback");

        IncidentInput pt = new IncidentInput();
        pt.platformName = "sprd_uniview";
        pt.platformEvents.add("1798618000|10|/data/ylog/uniview_exception/MODEM.001/modem_info.txt");
        pt.platformEvents.add("1798618000|10|/data/aee_exp/db.00.JE/SYS_ANDROID_LOG");
        pt.platformEvents.add("1798618000|10|/data/aee_exp/db.01.NE/SYS_MINI_RDUMP");
        pt.platformEvents.add("1798618000|10|/data/aee_exp/db.02.KE/SYS_KERNEL");
        pt.platformEvents.add("1798618000|10|/data/aee_exp/db.03.SWT/stack");
        pt.platformEvents.add("1798618000|10|/data/aee_exp/db.04.HWT/stack");
        pt.platformEvents.add("1798618000|10|/data/aee_exp/db.05.ANR/trace");
        pt.platformEvents.add("1798618000|10|/data/ylog/uniview_exception/Reboot.103000002/unievent_info");
        ArrayList<IncidentFinding> ptf = IncidentAnalyzer.analyze(pt);
        eqi(1, countIncidentKind(ptf, "platform_event"), "incident platform modem event");
        eqi(1, countIncidentKind(ptf, "platform_crash"), "incident platform aee JE");
        eqi(1, countIncidentKind(ptf, "platform_native_tombstone"), "incident platform aee NE");
        eqi(1, countIncidentKind(ptf, "platform_kernel_exception"), "incident platform aee KE");
        eqi(2, countIncidentKind(ptf, "platform_watchdog"), "incident platform SWT/HWT");
        eqi(1, countIncidentKind(ptf, "platform_anr"), "incident platform aee ANR");
        eqi(1, countIncidentKind(ptf, "platform_restart"), "incident platform reboot");

        IncidentInput mdsp = new IncidentInput();
        mdsp.displayId = 2;
        mdsp.platformName = "sprd_uniview";
        mdsp.displayStateText = "Display id 0: DisplayInfo{...} state OFF\n"
                + "Display id 2: DisplayInfo{...} state ON, committedState ON\n";
        ArrayList<IncidentFinding> mf = IncidentAnalyzer.analyze(mdsp);
        eqi(0, mf.size(), "incident main display off ignored");
        mdsp.displayStateText = "Display id 0: DisplayInfo{...} state ON\n"
                + "Display id 2: DisplayInfo{...} state OFF, committedState OFF\n";
        mf = IncidentAnalyzer.analyze(mdsp);
        eqi(1, countIncidentKind(mf, "display_off"), "incident target display off");

        IncidentInput cb = new IncidentInput();
        cb.crashLog = "12-30 10:00:01.000 100 100 E AndroidRuntime: FATAL EXCEPTION: main\n"
                + "12-30 10:00:01.000 100 100 E AndroidRuntime: Process: com.myos.camera, PID: 100\n"
                + "12-30 10:00:01.000 100 100 E AndroidRuntime: java.lang.RuntimeException: cam\n";
        cb.mainLog = "12-30 10:00:02.000 101 101 E AndroidRuntime: FATAL EXCEPTION: main\n"
                + "12-30 10:00:02.000 101 101 E AndroidRuntime: Process: com.android.systemui, PID: 101\n"
                + "12-30 10:00:02.000 101 101 E AndroidRuntime: java.lang.NullPointerException: ui\n";
        ArrayList<IncidentFinding> cbf = IncidentAnalyzer.analyze(cb);
        IncidentFinding cbc = findIncidentKind(cbf, "camera_crash");
        IncidentFinding cbs = findIncidentKind(cbf, "systemui_crash");
        check(cbc.evidence.contains("raw/logcat_crash.txt"), "incident crash buffer source");
        check(cbs.evidence.contains("raw/logcat_main.txt"), "incident main buffer source");

        IncidentInput ex = new IncidentInput();
        ex.platformName = "sprd_uniview";
        ex.summaryJson = "{\"steps\":5,\"ok\":5,\"fail\":0,\"empty\":2,"
                + "\"emptyReasons\":{\"off\":2,\"noWin\":0,\"noRoot\":0}}";
        ex.scenarioReportJson = "{\"scenarios\":[{\"id\":\"camera_preview\","
                + "\"ok\":true,\"loading_seen\":true},{\"id\":\"battery_low_15\",\"ok\":true}]}";
        ArrayList<IncidentFinding> ef = IncidentAnalyzer.analyze(ex);
        eqi(2, ef.size(), "incident expected only count");
        eq("expected_transition", IncidentAnalyzer.verdict(ex, ef), "incident expected verdict");
        ex.scenarioReportJson = "{\"scenarios\":[{\"id\":\"camera_preview\","
                + "\"ok\":false,\"loading_seen\":true,\"observed\":false,"
                + "\"cleanup_ok\":true,\"recovered\":true}]}";
        ex.summaryJson = "";
        ArrayList<IncidentFinding> cf = IncidentAnalyzer.analyze(ex);
        eq("controlmonkey", findIncidentKind(cf, "window_stuck/mode_camera").disposition,
                "incident mode camera failing disposition");
        eq("controlmonkey_anomaly", IncidentAnalyzer.verdict(ex, cf),
                "incident controlmonkey verdict");

        // Expected camera launch-cover page and low-rate transient/platform-info findings do not fail.
        File raw3 = new File(tmpDir, "controlmonkey_incident_selftest_pages");
        deleteTree(raw3);
        Artifacts.writeText(raw3.getAbsolutePath() + "/controlmonkey/pages/page-cover.xml",
                "<node resource-id=\"com.android.externaldisplay:id/camera_launch_cover\"/>"
                + "<node resource-id=\"com.android.externaldisplay:id/mode_camera\"/>");
        Artifacts.writeText(raw3.getAbsolutePath() + "/controlmonkey/pages/page-stuck.xml",
                "<node resource-id=\"com.android.externaldisplay:id/mode_camera\"/>");
        IncidentInput pi = IncidentPackager.loadRaw(raw3.getAbsolutePath(), "inc-pages",
                "unit", "mly_lx2", 2, "com.myos.camera", "com.android.externaldisplay");
        eqi(1, pi.expectedModeCameraPages.size(), "incident expected cover page list");
        eqi(1, pi.modeCameraPages.size(), "incident non-cover page list");
        ArrayList<IncidentFinding> pif = IncidentAnalyzer.analyze(pi);
        eqi(2, countIncidentKind(pif, "window_stuck/mode_camera"), "incident cover/stuck pages");
        boolean sawExpectedPage = false;
        boolean sawCandidatePage = false;
        for (int i = 0; i < pif.size(); i++) {
            IncidentFinding f = pif.get(i);
            if (f.kind.equals("window_stuck/mode_camera") && f.disposition.equals("expected")) {
                sawExpectedPage = true;
            }
            if (f.kind.equals("window_stuck/mode_camera") && f.disposition.equals("candidate")) {
                sawCandidatePage = true;
            }
        }
        check(sawExpectedPage && sawCandidatePage, "incident cover page expected vs non-cover candidate");

        IncidentInput ep = new IncidentInput();
        ep.platformName = "sprd_uniview";
        ep.expectedModeCameraPages.add("page-2.xml");
        ep.platformEvents.add("1798618000|10|/data/ylog/uniview_event/107000003/unievent_info");
        ep.summaryJson = "{\"steps\":33275,\"ok\":33273,\"fail\":2,\"empty\":0}";
        ArrayList<IncidentFinding> epf = IncidentAnalyzer.analyze(ep);
        eq("info", findIncidentKind(epf, "injection_fail_transient").disposition,
                "incident low-rate injection fail info");
        eq("platform_info", findIncidentKind(epf, "platform_event").disposition,
                "incident platform info disposition");
        eq("expected", findIncidentKind(epf, "window_stuck/mode_camera").disposition,
                "incident expected page disposition");
        eq("expected_transition", IncidentAnalyzer.verdict(ep, epf),
                "incident info-only expected verdict");
        deleteTree(raw3);
        deleteTree(raw2);
    }

    private static int pg(HashMap<String, Integer> m, String key) {
        Integer v = m.get(key);
        return v == null ? 0 : v.intValue();
    }

    private static void deleteTree(File f) {
        if (f == null) {
            return;
        }
        File[] children = f.listFiles();
        if (children != null) {
            for (int i = 0; i < children.length; i++) {
                deleteTree(children[i]);
            }
        }
        f.delete();
    }

    private static int countIncidentKind(ArrayList<IncidentFinding> list, String kind) {
        int n = 0;
        for (int i = 0; i < list.size(); i++) {
            if (list.get(i).kind.equals(kind)) {
                n++;
            }
        }
        return n;
    }

    private static IncidentFinding findIncidentKind(ArrayList<IncidentFinding> list, String kind) {
        for (int i = 0; i < list.size(); i++) {
            if (list.get(i).kind.equals(kind)) {
                return list.get(i);
            }
        }
        throw new AssertionError("missing incident kind: " + kind);
    }

    private static void testP4NormalizerBlacklist() {
        reset();
        eq("Battery # percent", Normalizer.normalizeText("Battery 96 percent"), "normalize battery");
        eq("Battery # percent", Normalizer.normalizeText("Battery 100 percent"), "normalize battery 100");
        eq("#time", Normalizer.normalizeText("10:47 AM"), "normalize time am");
        eq("#time", Normalizer.normalizeText("23:59"), "normalize time 24h");
        eq("#date", Normalizer.normalizeText("Thu, Dec 31"), "normalize date");
        eq("#date", Normalizer.normalizeText("Thu, Dec. 31"), "normalize date dot");
        eq("#date", Normalizer.normalizeText("Thursday, December 31"), "normalize full date");
        eq("#date", Normalizer.normalizeText("Mar. 3"), "normalize month dot");
        eq("#date", Normalizer.normalizeText("2026-12-31"), "normalize iso date");
        eq("#num", Normalizer.normalizeText("12345"), "normalize pure num");
        eq("Delete", Normalizer.normalizeText("Delete"), "normalize semantic untouched");
        eq("Flash is on", Normalizer.normalizeText("Flash is on"), "normalize label untouched");
        eq("Mark 2", Normalizer.normalizeText("Mark 2"), "normalize negative Mark");
        eq("Margin 10", Normalizer.normalizeText("Margin 10"), "normalize negative Margin");
        eq("Decoder 1", Normalizer.normalizeText("Decoder 1"), "normalize negative Decoder");
        eq("Separate 5", Normalizer.normalizeText("Separate 5"), "normalize negative Separate");
        eq("Junior 2", Normalizer.normalizeText("Junior 2"), "normalize negative Junior");
        eq("Apron 3", Normalizer.normalizeText("Apron 3"), "normalize negative Apron");
        eq("#%", Normalizer.normalizeText("50%"), "normalize percent");

        DeviceProfile p = new DeviceProfile();
        check(p.isTapBlocked("com.android.externaldisplay:id/home_time_image", "", ""), "profile tap rid blocked");
        check(p.isTapBlocked("", "", "Battery 96 percent"), "profile tap battery regex blocked");
        check(!p.isTapBlocked("com.android.externaldisplay:id/pet_wallpaper", "", "Corgi pet live wallpaper"),
                "profile wallpaper not blocked");
        check(!p.isAllIgnored("", "", "Battery 96 percent"), "profile tap not all-blocked");
        p.normalizeRids = "com.test:id/dynamic";
        check(p.shouldNormalizeRid("com.test:id/dynamic"), "profile normalize rid");
        check(!p.shouldNormalizeRid("com.test:id/other"), "profile normalize rid miss");
        DeviceProfile p2 = new DeviceProfile();
        p2.ignoreAllRids = "com.test:id/hidden";
        p2.ignoreAllRegex = "secret;foo [0-9]+";
        check(p2.isAllIgnored("com.test:id/hidden", "", ""), "profile all rid");
        check(p2.isAllIgnored("", "secret value", ""), "profile all regex1");
        check(p2.isAllIgnored("", "", "foo 42"), "profile all regex2");
        check(!p2.isTapBlocked("com.test:id/hidden", "", ""), "profile all not tap-only");

        NodeInfo n1 = node("android.view.View", "", "Battery 96 percent", "", 0, 0, 1, 1, false, false);
        NodeInfo n2 = node("android.view.View", "", "Battery 97 percent", "", 0, 0, 1, 1, false, false);
        eq(n1.stableSig, n2.stableSig, "battery desc normalizes stable sig");
        NodeInfo dyn = node("android.widget.TextView", "message one", "", "com.test:id/dynamic", 0, 0, 1, 1, false, false);
        NodeInfo dyn2 = node("android.widget.TextView", "message two", "", "com.test:id/dynamic", 0, 0, 1, 1, false, false);
        eq("message one", dyn.text, "raw text preserved");
        Normalizer.fillNode(dyn, p, true);
        Normalizer.fillNode(dyn2, p, true);
        eq(dyn.stableSig, dyn2.stableSig, "profile normalize rid merges stable sig");
        NodeInfo blk = node("android.widget.Button", "OK", "", "", 0, 0, 1, 1, true, false);
        blk.tapBlocked = true;
        check(!isSelectable(blk), "tapBlocked not selectable");
        check(isCandidate(blk), "tapBlocked still candidate/tree");
        blk.blocked = true;
        check(!isCandidate(blk), "blocked fully excluded");
        ArrayList<NodeInfo> bn = new ArrayList<NodeInfo>();
        bn.add(blk);
        check(pickCandidate(bn) == null, "blocked pick none");

        // Stable page key ignores battery values and changes with semantic page content.
        reset();
        ArrayList<NodeInfo> pa = new ArrayList<NodeInfo>();
        pa.add(node("android.view.View", "", "Battery 96 percent", "com.x:id/batt", 0, 0, 1, 1, false, false));
        pa.add(node("android.widget.Button", "OK", "", "com.x:id/ok", 0, 0, 1, 1, true, false));
        String k1 = Pages.stablePageKey(pa);
        ArrayList<NodeInfo> pb = new ArrayList<NodeInfo>();
        pb.add(node("android.view.View", "", "Battery 100 percent", "com.x:id/batt", 0, 0, 1, 1, false, false));
        pb.add(node("android.widget.Button", "OK", "", "com.x:id/ok", 0, 0, 1, 1, true, false));
        eq(k1, Pages.stablePageKey(pb), "stable page key battery invariant");
        pb.get(1).rid = "com.x:id/cancel";
        Normalizer.fillNode(pb.get(1), sProfile, true);
        check(!k1.equals(Pages.stablePageKey(pb)), "stable page key semantic change");

        // Legacy raw page key still detects battery change for A/B comparison.
        check(!Pages.rawPageKey(pa).equals(Pages.rawPageKey(pb)), "raw page key reflects raw change");

        // Normalized-off fallback: battery desc remains distinct.
        reset();
        sNormalizeEnabled = false;
        NodeInfo off = node("android.view.View", "", "Battery 96 percent", "", 0, 0, 1, 1, false, false);
        check(off.stableSig.contains("Battery 96 percent"), "normalize off keeps raw desc");
        sNormalizeEnabled = true;

        // Fastbot actId should use stable key (same for normalized battery states).
        String ida = Util.fastbotActId("d2_", Pages.stablePageKey(pa));
        String idb = Util.fastbotActId("d2_", Pages.stablePageKey(pb));
        check(ida.startsWith("d2_") && !ida.equals(idb), "fastbot actId prefix and semantic change");
        eq("d2_0", Util.fastbotActId("d2_", ""), "fastbot actId empty key");

        // ignore.all node excluded from stable page key but retained in raw page key.
        reset();
        ArrayList<NodeInfo> allNodes = new ArrayList<NodeInfo>();
        NodeInfo keep = node("android.widget.Button", "OK", "", "com.x:id/ok", 0, 0, 1, 1, true, false);
        NodeInfo hidden = node("android.widget.TextView", "secret", "", "com.x:id/hidden", 0, 0, 1, 1, false, false);
        hidden.blocked = true;
        allNodes.add(keep);
        allNodes.add(hidden);
        ArrayList<NodeInfo> keepOnly = new ArrayList<NodeInfo>();
        keepOnly.add(node("android.widget.Button", "OK", "", "com.x:id/ok", 0, 0, 1, 1, true, false));
        eq(Pages.stablePageKey(keepOnly), Pages.stablePageKey(allNodes), "ignore.all excluded stable key");
        check(!Pages.rawPageKey(keepOnly).equals(Pages.rawPageKey(allNodes)), "ignore.all kept raw key");

        // tapBlocked target must not be allowed for replay actions.
        reset();
        NodeInfo blockedTarget = node("android.widget.Button", "T", "", "com.x:id/t", 0, 0, 1, 1, true, false);
        blockedTarget.tapBlocked = true;
        check(!replayAllowed(blockedTarget), "replay tapBlocked blocked");
        NodeInfo normalTarget = node("android.widget.Button", "T", "", "com.x:id/t", 0, 0, 1, 1, true, false);
        check(replayAllowed(normalTarget), "replay normal target allowed");

        // >256 distinct pages no longer hit fixed array limit.
        reset();
        int lastId = 0;
        for (int i = 0; i < 300; i++) {
            ArrayList<NodeInfo> loopNodes = new ArrayList<NodeInfo>();
            loopNodes.add(node("cls" + i, "txt" + i, "", "rid" + i, 0, 0, 1, 1, true, false));
            lastId = Pages.beginPage(loopNodes);
        }
        eqi(300, lastId, "beginPage over 256 pages");
        eqi(300, sPages.size(), "pages map over 256");
        sSatSteps = 0;
        sPageBudget = 40;
        sSamePageStreak = 0;
        ArrayList<NodeInfo> lastNodes = new ArrayList<NodeInfo>();
        NodeInfo lastNode = node("cls299", "txt299", "", "rid299", 0, 0, 1, 1, true, false);
        lastNodes.add(lastNode);
        Pages.updatePageStats(lastNodes);
        eqi(1, pg(sPgSteps, sCurStableKey), "page stats over 256 keyed map");
        NodeOps.markElemTried(lastNode);
        check(countUntried(lastNodes) == 0, "untried over 256 page");
    }

    private static void testP4ActionStateAndLedger() {
        reset();
        PageActionState.reset();
        sCurStableKey = "A";
        sThrTried = 2;
        sCurStep = 1;
        PageActionState.Entry e = PageActionState.recordAttempt("A", "TAP", "x", 1);
        eqi(PageActionState.ATTEMPTED, PageActionState.stateOf(e), "action attempted after attempt");
        eq("attempted", PageActionState.stateName(PageActionState.stateOf(e)), "action state name attempted");
        PageActionState.setPendingResult(true);
        PageActionState.resolvePending("A", 2);
        eqi(0, e.effectCount, "action non-causal ok no effect");
        eqi(0, e.failCount, "action non-causal ok no fail");
        PageActionState.recordAttempt("A", "TAP", "x", 3);
        PageActionState.setPendingResult(false);
        PageActionState.resolvePending("A", 4);
        eqi(2, e.attempts, "action attempts increment");
        eqi(1, e.failCount, "action fail count");
        eqi(PageActionState.SATURATED, PageActionState.stateOf(e), "action saturated");
        eq("saturated", PageActionState.stateName(PageActionState.stateOf(e)), "action state name saturated");
        PageActionState.Entry causal = PageActionState.recordAttempt("A", "TAP", "y", 5);
        PageActionState.setPendingResult(true);
        PageActionState.resolvePending("B", 6);
        eqi(1, causal.effectCount, "action causal effect");
        eqi(PageActionState.VALID, PageActionState.stateOf(causal), "action valid causal");
        eqi(0, PageActionState.attemptsForTarget("B", "x"), "action cross-page isolation");
        PageActionState.recordAttempt("B", "TAP", "x", 7);
        eqi(PageActionState.ATTEMPTED, PageActionState.stateOf(
                PageActionState.get("B", "TAP", "x")), "action new page unvisited->attempted");

        sCurStep = 5;
        int wUnvisited = PageActionState.weighted("A", "z", 22);
        int wValid = PageActionState.weighted("A", "y", 22);
        int wSat = PageActionState.weighted("A", "x", 22);
        eqi(30, wUnvisited, "action weight unvisited");
        eqi(21, wValid, "action weight valid causal");
        eqi(1, wSat, "action weight saturated fresh floor");
        sCurStep = 200;
        eqi(17, PageActionState.weighted("A", "x", 22), "action epoch decay boost");
        check(wValid > PageActionState.weighted("A", "x", 22), "action valid above decayed");
        sThrTried = 2;
        sCurStep = 20;
        for (int i = 0; i < 20; i++) {
            PageActionState.recordAttempt("A", "TAP", "lowbase", i);
        }
        eqi(1, PageActionState.weighted("A", "lowbase", 1), "action saturated floor non-zero");

        // Real markElemAction + markVisited chain must not treat first visit as causal.
        reset();
        PageActionState.reset();
        sCurStableKey = "P";
        sCurStep = 1;
        sThrTried = 2;
        ArrayList<NodeInfo> chainNodes = new ArrayList<NodeInfo>();
        NodeInfo chainNode = node("android.widget.Button", "NoOp", "", "com.x:id/noop", 0, 0, 1, 1, true, false);
        chainNodes.add(chainNode);
        NodeOps.markElemAction(chainNode, "TAP");
        NodeOps.markVisited(chainNode);
        PageActionState.setPendingResult(false);
        PageActionState.resolvePending("P", 2);
        PageActionState.Entry chain = PageActionState.get("P", "TAP", NodeOps.coverSig(chainNode));
        eqi(0, chain.effectCount, "action chain failed first visit not causal");
        eqi(PageActionState.ATTEMPTED, PageActionState.stateOf(chain), "action chain attempted");
        sCurStep = 3;
        NodeOps.markElemAction(chainNode, "TAP");
        NodeOps.markVisited(chainNode);
        PageActionState.setPendingResult(false);
        PageActionState.resolvePending("P", 4);
        eqi(PageActionState.SATURATED, PageActionState.stateOf(chain), "action chain saturated after threshold");

        // High attempts keep VALID > decayed SATURATED > fresh SATURATED >= 1; historical lastStep decays.
        reset();
        PageActionState.reset();
        sThrTried = 2;
        sCurStep = 5;
        PageActionState.mergeEntry("P", "TAP", "valid", 20, 1, 0, 1, 5);
        PageActionState.mergeEntry("P", "TAP", "old", 20, 0, 0, 1, 30000);
        PageActionState.mergeEntry("P", "TAP", "fresh", 20, 0, 0, 1, 5);
        int vw = PageActionState.weighted("P", "valid", 22);
        int dw = PageActionState.weighted("P", "old", 22);
        int fw = PageActionState.weighted("P", "fresh", 22);
        check(vw > dw && dw >= 3 && dw > fw && fw >= 1,
                "action high attempts ordering: " + vw + ">" + dw + ">" + fw);

        reset();
        PageActionState.reset();
        for (int i = 0; i < PageActionState.MAX_ENTRIES + 25; i++) {
            PageActionState.recordAttempt("P", "TAP", "t" + i, i);
        }
        eqi(PageActionState.MAX_ENTRIES, PageActionState.actionCount(), "action state cap");
        check(PageActionState.recordAttempt("P", "TAP", "overflow", 9999) == null,
                "action state cap returns null");

        reset();
        PageActionState.reset();
        sProfile = new DeviceProfile();
        String tmpDir = System.getProperty("java.io.tmpdir", "/data/local/tmp");
        File covDir = new File(tmpDir, "controlmonkey_coverage_selftest");
        deleteTree(covDir);
        String oldBase = Artifacts.sBaseDir;
        Artifacts.sBaseDir = covDir.getAbsolutePath();
        try {
            sCurStableKey = "pageA";
            sPages.put("pageA", 1);
            sPageLabels.add("p1");
            PageActionState.recordAttempt("pageA", "TAP", "t1", 1);
            PageActionState.setPendingResult(false);
            PageActionState.resolvePending("pageA", 2);
            PageActionState.recordAttempt("pageA", "LONG", "t2", 3);
            PageActionState.setPendingResult(true);
            PageActionState.resolvePending("pageB", 4);
            String json = CoverageLedger.buildJson();
            HashMap<?, ?> root = (HashMap<?, ?>) Json.parse(json);
            eqi(1, ((Number) root.get("schema")).intValue(), "coverage ledger schema");
            eq("mly_lx2", root.get("profile"), "coverage ledger profile");
            eqi(1, ((java.util.List<?>) root.get("pages")).size(), "coverage ledger pages");
            eqi(2, ((java.util.List<?>) root.get("actions")).size(), "coverage ledger actions");
            CoverageLedger.write();
            check(new File(Artifacts.coveragePath()).isFile(), "coverage ledger file");
            PageActionState.reset();
            sPages = new HashMap<String, Integer>();
            sPageLabels = new ArrayList<String>();
            CoverageLedger.load();
            eqi(2, PageActionState.actionCount(), "coverage ledger load actions");
            eqi(1, PageActionState.attempts("pageA", "TAP", "t1"), "coverage ledger load attempts");
            eqi(1, PageActionState.get("pageA", "TAP", "t1").failCount, "coverage ledger load fails");
            eqi(PageActionState.VALID, PageActionState.stateOf(
                    PageActionState.get("pageA", "LONG", "t2")), "coverage ledger load effect");
            check(sHistoricalPages.contains("pageA"), "coverage ledger historical page kept separate");
            check(!sPages.containsKey("pageA"), "coverage ledger does not prefill sPages");
            check(CoverageLedger.buildJson().contains("pageA"), "coverage ledger writes historical page");
            // Legacy transitions load remains compatible alongside coverage ledger.
            sTrans = new HashMap<String, String>();
            Artifacts.writeText(Artifacts.transitionsPath(), "A\tTAP\tD:x\tB\n");
            Artifacts.loadTransitions();
            eq("B", sTrans.get("A|TAP|D:x"), "legacy transitions load with coverage ledger");
            // Profile/display mismatch and negative counters are defended on load.
            Artifacts.writeText(Artifacts.coveragePath(),
                    "{\"schema\":1,\"profile\":\"other\",\"display_id\":2,"
                    + "\"pages\":[\"badpage\"],\"actions\":[{\"page\":\"p\",\"kind\":\"TAP\","
                    + "\"target\":\"t\",\"attempts\":-3,\"effects\":-2,\"fails\":-1,\"first\":0,\"last\":0}]}");
            PageActionState.reset();
            sHistoricalPages = new HashSet<String>();
            CoverageLedger.load();
            eqi(0, PageActionState.actionCount(), "coverage ledger mismatch skipped");
            check(!sHistoricalPages.contains("badpage"), "coverage ledger mismatch page skipped");
        } finally {
            Artifacts.sBaseDir = oldBase;
            deleteTree(covDir);
        }
    }

    private static void testP4StepLogAnalyzer() {
        reset();
        String tmpDir = System.getProperty("java.io.tmpdir", "/data/local/tmp");
        File f = new File(tmpDir, "controlmonkey_steps_selftest.jsonl");
        try {
            StepLog log = StepLog.open(f.getAbsolutePath(), 1, 1024 * 1024L);
            log.log(0, "TAP_NODE", 1, "R:x", "pkA", 1, 9, 1, 1, "", 0);
            log.log(1, "SKIP_NO_WINDOW", 0, "-", "pkA", 1, 0, 1, 0, "no_root", 0);
            log.log(2, "TAP_NODE", 0, "R:y", "pkB", 2, 5, 2, 1, "", 0);
            log.close();
            String txt = Artifacts.readText(f.getAbsolutePath());
            String[] ls = txt.trim().split("\n");
            eqi(3, ls.length, "step log line count");
            HashMap<?, ?> first = (HashMap<?, ?>) Json.parse(ls[0]);
            eqi(0, ((Number) first.get("step")).intValue(), "step log step");
            eq("TAP_NODE", first.get("action"), "step log action");
            eqi(1, ((Number) first.get("ok")).intValue(), "step log ok");
            eq("pkA", first.get("pageStableKey"), "step log page key");
            eqi(9, ((Number) first.get("nodeCount")).intValue(), "step log node count");
            eqi(1, ((Number) first.get("newElements")).intValue(), "step log new elements");
            eqi(3, sStepsLogLines, "step log state lines");
            check(sStepsLogBytes > 0 && !sStepsLogTruncated, "step log state bytes");

            StepLog sampled = StepLog.open(f.getAbsolutePath(), 2, 1024 * 1024L);
            for (int i = 0; i < 5; i++) {
                sampled.log(i, "GESTURE", 1, "-", "pkA", 1, 1, 1, 0, "", 0);
            }
            sampled.close();
            eqi(3, Artifacts.readText(f.getAbsolutePath()).trim().split("\n").length,
                    "step log sampling every 2");

            StepLog capped = StepLog.open(f.getAbsolutePath(), 1, 120L);
            for (int i = 0; i < 20; i++) {
                capped.log(i, "TAP_NODE", 1, "R:x", "pkA", 1, 9, 1, 0, "", 0);
            }
            capped.close();
            check(capped.truncated() && capped.bytes() <= 120L, "step log hard cap");
            check(sStepsLogTruncated, "step log truncated state");

            ArrayList<String> lines = new ArrayList<String>();
            lines.add(StepLog.line(0, "TAP_NODE", 1, "R:x", "pkA", 1, 9, 1, 1, "", 0));
            lines.add(StepLog.line(1, "SKIP_NO_WINDOW", 0, "-", "pkA", 1, 0, 1, 0, "no_root", 0));
            lines.add(StepLog.line(2, "TAP_NODE", 0, "R:y", "pkB", 2, 5, 2, 1, "", 0));
            String cov = "{\"schema\":1,\"actions\":["
                    + "{\"page\":\"pkA\",\"kind\":\"TAP\",\"target\":\"t1\",\"attempts\":2,\"effects\":0,\"fails\":1},"
                    + "{\"page\":\"pkA\",\"kind\":\"LONG\",\"target\":\"t2\",\"attempts\":1,\"effects\":1,\"fails\":0}]}";
            String summ = StepAnalyzer.buildJson(lines, cov, 2);
            HashMap<?, ?> sj = (HashMap<?, ?>) Json.parse(summ);
            eqi(3, ((Number) sj.get("total")).intValue(), "step analyzer total");
            eqi(1, ((Number) sj.get("ok")).intValue(), "step analyzer ok");
            eqi(1, ((Number) sj.get("fail")).intValue(), "step analyzer fail");
            eqi(1, ((Number) sj.get("empty")).intValue(), "step analyzer empty");
            check(Math.abs(((Number) sj.get("okRate")).doubleValue() - 33.33) < 0.01,
                    "step analyzer okRate");
            HashMap<?, ?> ast = (HashMap<?, ?>) sj.get("actionStates");
            eqi(1, ((Number) ast.get("valid")).intValue(), "step analyzer valid");
            eqi(1, ((Number) ast.get("saturated")).intValue(), "step analyzer saturated");
            eqi(2, ((java.util.List<?>) sj.get("pages")).size(), "step analyzer pages");
            eqi(2, ((java.util.List<?>) sj.get("tail")).size(), "step analyzer tail limit");
            String text = StepAnalyzer.buildText(lines, cov, 2);
            check(text.contains("STEP_SUMMARY total=3 ok=1 fail=1 empty=1")
                    && text.contains("recent_steps n=2") && text.contains("pkA"),
                    "step analyzer text summary");
        } finally {
            f.delete();
        }
    }

    private static void testP4FastbotStatsAndDsl() {
        reset();
        FastbotStats.recordCall();
        FastbotStats.recordReturned("CLICK");
        FastbotStats.recordOperate("tgt", "aid");
        FastbotStats.recordPointTarget(node("android.widget.Button", "OK", "", "com.x:id/ok",
                0, 0, 10, 10, true, false));
        FastbotStats.recordHandled();
        FastbotStats.recordCall();
        FastbotStats.recordReturned("SCROLL_LEFT_RIGHT");
        FastbotStats.recordBlocked();
        FastbotStats.recordCall();
        FastbotStats.recordReturned("LONG_CLICK");
        FastbotStats.recordPointTarget(node("android.widget.Button", "OK", "desc", "",
                0, 0, 10, 10, true, false));
        FastbotStats.recordHandled();
        FastbotStats.recordCall();
        FastbotStats.recordReturned("BACK");
        FastbotStats.recordBlocked();
        FastbotStats.recordCall();
        FastbotStats.recordNoAction();
        FastbotStats.recordCall();
        FastbotStats.recordReturned("WEIRD");
        FastbotStats.recordUnsupported();
        FastbotStats.recordCall();
        FastbotStats.recordError();
        HashMap<?, ?> fj = (HashMap<?, ?>) Json.parse(FastbotStats.json());
        eqi(7, ((Number) fj.get("calls")).intValue(), "fastbot stats calls");
        eqi(5, ((Number) fj.get("returned")).intValue(), "fastbot stats returned");
        eqi(2, ((Number) fj.get("handled")).intValue(), "fastbot stats handled");
        eqi(5, ((Number) fj.get("fallback")).intValue(), "fastbot stats fallback");
        eqi(2, ((Number) fj.get("blocked")).intValue(), "fastbot stats blocked");
        eqi(1, ((Number) fj.get("noAction")).intValue(), "fastbot stats noAction");
        eqi(1, ((Number) fj.get("unsupported")).intValue(), "fastbot stats unsupported");
        eqi(1, ((Number) fj.get("errors")).intValue(), "fastbot stats errors");
        HashMap<?, ?> fa = (HashMap<?, ?>) fj.get("actions");
        eqi(1, ((Number) fa.get("click")).intValue(), "fastbot stats click");
        eqi(1, ((Number) fa.get("longClick")).intValue(), "fastbot stats longClick");
        eqi(1, ((Number) fa.get("scroll")).intValue(), "fastbot stats scroll");
        eqi(1, ((Number) fa.get("back")).intValue(), "fastbot stats back");
        eqi(1, ((Number) fa.get("other")).intValue(), "fastbot stats other");
        HashMap<?, ?> fh = (HashMap<?, ?>) fj.get("hits");
        eqi(2, ((Number) fh.get("node")).intValue(), "fastbot stats hit node");
        eqi(1, ((Number) fh.get("rid")).intValue(), "fastbot stats hit rid");
        eqi(1, ((Number) fh.get("desc")).intValue(), "fastbot stats hit desc");
        eqi(0, ((Number) fh.get("miss")).intValue(), "fastbot stats hit miss before reset");
        HashMap<?, ?> fo = (HashMap<?, ?>) fj.get("operate");
        eqi(1, ((Number) fo.get("targetSeen")).intValue(), "fastbot stats operate target");
        eqi(1, ((Number) fo.get("aidSeen")).intValue(), "fastbot stats operate aid");
        check(FastbotStats.summaryLine().contains("calls=7") && FastbotStats.summaryLine().contains("hitRid=1"),
                "fastbot stats summary line");
        FastbotStats.recordPointTarget(null);
        eqi(1, FastbotStats.pointMiss, "fastbot stats point miss");
        FastbotStats.reset();
        eqi(0, FastbotStats.calls, "fastbot stats reset");
        check(!FastbotStats.summaryLine().contains("calls=7"), "fastbot stats reset line");

        // Scenario DSL: tap / longclick / back validation, coordinate parsing and target resolution.
        check(ScenarioJudge.isValidCommand("back"), "dsl back valid");
        check(!ScenarioJudge.isValidCommand("back:1"), "dsl back prefix invalid");
        check(ScenarioJudge.isValidCommand("tap:148,120"), "dsl tap coords valid");
        check(ScenarioJudge.isValidCommand("longclick:10,20"), "dsl longclick coords valid");
        check(ScenarioJudge.isValidCommand("tap:rid:sub_screen_shutter"), "dsl tap rid valid");
        check(ScenarioJudge.isValidCommand("longclick:desc:Dark beach"), "dsl longclick desc valid");
        check(ScenarioJudge.isValidCommand("tap:text:Take photo"), "dsl tap text valid");
        check(ScenarioJudge.isValidCommand("tap:wallpaper"), "dsl tap plain valid");
        check(ScenarioJudge.isValidCommand("tap:text:Hello, world"), "dsl tap text with comma valid");
        check(ScenarioJudge.isValidCommand("longclick:rid:a,b"), "dsl longclick rid with comma valid");
        check(!ScenarioJudge.isValidCommand("tap:"), "dsl tap empty invalid");
        check(!ScenarioJudge.isValidCommand("tap:rid:"), "dsl tap prefix empty invalid");
        check(!ScenarioJudge.isValidCommand("tap:1,2,3"), "dsl tap malformed coords invalid");
        check(!ScenarioJudge.isValidCommand("tap:a,b"), "dsl tap nonnumeric coords invalid");
        check(!ScenarioJudge.isValidCommand("tap:-1,2"), "dsl tap negative coords invalid");
        check(!ScenarioJudge.isValidCommand("longclick:1,"), "dsl longclick trailing comma invalid");
        check(ScenarioJudge.parseCoords(" 12 , 34 ") != null
                && ScenarioJudge.parseCoords("12,34")[0] == 12
                && ScenarioJudge.parseCoords("12,34")[1] == 34, "dsl coords parse");
        check(ScenarioJudge.parseCoords("rid:x") == null && ScenarioJudge.parseCoords("x") == null,
                "dsl coords non-coordinate null");

        reset();
        ArrayList<NodeInfo> nodes = new ArrayList<NodeInfo>();
        NodeInfo cover = node("android.widget.ImageView", "", "Corgi pet live wallpaper",
                "com.android.externaldisplay:id/pet_wallpaper", 0, 0, 296, 240, false, false);
        NodeInfo shutter = node("android.widget.ImageButton", "", "Take photo",
                "com.android.externaldisplay:id/sub_screen_shutter", 236, 160, 280, 204, true, false);
        NodeInfo delete = node("android.widget.TextView", "Delete", "",
                "com.android.externaldisplay:id/sub_screen_delete_confirm", 64, 95, 232, 135, true, false);
        NodeInfo blocked = node("android.widget.TextView", "12:00", "",
                "com.android.externaldisplay:id/home_time_image", 0, 0, 100, 20, true, false);
        blocked.tapBlocked = true;
        NodeInfo hidden = node("android.widget.Button", "Delete", "", "com.x:id/zero", 0, 0, 0, 0, true, false);
        nodes.add(cover);
        nodes.add(shutter);
        nodes.add(delete);
        nodes.add(blocked);
        nodes.add(hidden);
        eq(shutter, ScenarioJudge.resolveTapTarget(nodes, "rid:sub_screen_shutter"), "dsl resolve rid exact");
        eq(shutter, ScenarioJudge.resolveTapTarget(nodes, "Take photo"), "dsl resolve desc substring");
        eq(delete, ScenarioJudge.resolveTapTarget(nodes, "text:Delete"), "dsl resolve text exact");
        eq(delete, ScenarioJudge.resolveTapTarget(nodes, "DELETE"), "dsl resolve any case-insensitive");
        eq(cover, ScenarioJudge.resolveTapTarget(nodes, "wallpaper"), "dsl resolve plain substring");
        eq(null, ScenarioJudge.resolveTapTarget(nodes, "rid:home_time_image"), "dsl resolve skips tapBlocked");
        eq(null, ScenarioJudge.resolveTapTarget(nodes, "rid:zero"), "dsl resolve skips zero bounds");
        eq(null, ScenarioJudge.resolveTapTarget(nodes, "10,20"), "dsl resolve coords returns null");
        eq(null, ScenarioJudge.resolveTapTarget(nodes, "desc:missing"), "dsl resolve miss");
        ArrayList<NodeInfo> commaNodes = new ArrayList<NodeInfo>();
        commaNodes.add(node("android.widget.TextView", "Hello, world", "", "com.x:id/a,b",
                0, 0, 100, 20, true, false));
        commaNodes.add(node("android.widget.TextView", "12,34", "", "", 0, 20, 100, 40, true, false));
        eq(commaNodes.get(0), ScenarioJudge.resolveTapTarget(commaNodes, "text:Hello, world"),
                "dsl resolve prefixed text with comma");
        eq(commaNodes.get(0), ScenarioJudge.resolveTapTarget(commaNodes, "rid:a,b"),
                "dsl resolve prefixed rid with comma");
        eq(commaNodes.get(1), ScenarioJudge.resolveTapTarget(commaNodes, "text:12,34"),
                "dsl resolve prefixed numeric text not coordinate");

        String catalog = "{\"scenarios\":[{\"id\":\"path\",\"description\":\"directed\","
                + "\"inject\":[\"tap:rid:sub_screen_shutter\",\"longclick:wallpaper\",\"back\",\"sleep:10\"],"
                + "\"observe\":[\"text=Delete\"],\"cleanup\":[\"back\"],\"modes\":[\"solo\"]}]}";
        ArrayList<ScenarioCatalog.Scenario> parsed = ScenarioCatalog.parse(catalog);
        eqi(1, parsed.size(), "dsl catalog parse");
        eqi(4, parsed.get(0).inject.size(), "dsl catalog inject count");
        boolean rejected = false;
        try {
            ScenarioCatalog.parse("{\"scenarios\":[{\"id\":\"bad\",\"inject\":[\"tap:a,b\"],\"observe\":[\"text=x\"]}]}");
        } catch (IllegalArgumentException e) {
            rejected = true;
        }
        check(rejected, "dsl catalog rejects bad coords");
    }
}
