package controlmonkey;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Random;

/**
 * All mutable state of one ControlMonkey run.
 * Kept in one place so the logic modules stay stateless static helpers and tests can reset it.
 */
final class State {
    static UiAutomationHandle sUi = null;
    static DeviceProfile sProfile = new DeviceProfile();

    static long sThrottleMs;
    static long sRuntimeMs;
    static long sSeed;
    static long sStartTime;
    static int sMaxSteps;
    static int sGesturePct;
    static int sMaxDepth;
    static int sStepsDone;
    static int sInjectedOk;
    static int sInjectedFail;
    static int sEmptyTree;
    static int sEmptyOff;
    static int sEmptyNoWin;
    static int sEmptyNoRoot;
    static int sEmptyRetries;
    static int sEmptyRecovered;
    static int sRewakes;
    static HashMap<String, Integer> sVisited;
    static HashMap<String, Integer> sPages;
    static ArrayList<String> sPageLabels;
    static String sLastPage;
    static int sSamePageStreak;
    static int sCurPageId;
    static boolean sFocused;
    static String sLastLabel;
    static String sLastTarget;
    static int sLastOk;
    static int sGestureSeq;
    static boolean sUseFastbot;
    static int sHardResets;
    static int sThrVisit;
    static int sThrTried;
    static int sThrScrollPct;
    static int sSatSteps;
    static int sPageBudget;
    static int sWinCount;
    static String sRootPkg;
    static String sDlgSig;
    static int sDlgCount;
    static int sDialogs;
    static HashSet<String> sDlgSeen;
    static StringBuilder sDlgLog;
    static int sDlgLogN;
    static int sCurStep;
    static String[] sKwAllow;
    static String[] sKwWait;
    static String[] sKwClose;
    static String[] sKwCancel;
    static String[] sKwOk;
    static HashMap<String, Integer> sPgSteps;
    static HashMap<String, Integer> sPgLastNew;
    static HashMap<String, Integer> sPgEnter;
    static HashMap<String, Integer> sPgDone;
    static HashMap<String, Integer> sPgUntried;
    static int sPageMode;
    static int sSatEscapes;
    static int sEscapes;
    static int sAdapts;
    static int sBaseVisit;
    static int sBaseTried;
    static int sBaseScrollPct;
    static int sPrevVisitedSize;
    static String sLastActPageKey;
    static String sLogPageKey;
    static int sLogMode;
    static String sCurStableKey;
    static String sPendingSrc;
    static String sPendingKind;
    static String sPendingTarget;
    static String sLastTargetKey;
    static HashMap<String, String> sTrans;
    static HashSet<String> sTransTried;
    static int sReplays;
    static boolean sReplayOn;
    static boolean sReplayLoad;
    static boolean sCoverageLoad;
    static boolean sCoverageSave = true;
    static String sReplayPage;
    static int sReplayCnt;
    /** 0=off, 1=legacy, 2=auto. */
    static int sReplayMode;
    /** Bounded in-step recovery attempts before declaring SKIP_NO_WINDOW; 0 disables recovery. */
    static int sEmptyRetryLimit;
    static Random sRandom;
    static boolean sNormalizeEnabled = true;
    static boolean sBlacklistEnabled = true;
    static HashSet<String> sRawPages;
    static HashSet<String> sRawVisited;
    static HashSet<String> sHistoricalPages;
    static int sIgnoredTap;
    static int sIgnoredAll;
    static boolean sStepsLog = true;
    static int sStepsLogSample = 1;
    static long sStepsLogMaxBytes = 8L * 1024L * 1024L;
    static int sStepsLogLines;
    static long sStepsLogBytes;
    static boolean sStepsLogTruncated;
}
