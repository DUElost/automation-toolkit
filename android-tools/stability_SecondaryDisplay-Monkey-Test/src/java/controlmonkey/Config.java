package controlmonkey;

import java.util.ArrayList;
import java.util.List;

/**
 * Run configuration. Supports the legacy 14 positional arguments and named --key=value options.
 * Named options override positional values; positional order never changes.
 */
final class Config {
    static final int POSITIONAL_COUNT = 14;

    int steps = 200;
    long throttleMs = 500;
    int gesturePct = 20;
    long seed = 0;
    long runtimeMs = 0;
    int depth = 12;
    boolean useFastbot = false;
    int clickVisit = 4;
    int clickTried = 2;
    int scrollGatePct = 40;
    int satSteps = 20;
    int pageBudget = 40;
    /** 0=off, 1=legacy, 2=auto. */
    int replayMode = 1;
    boolean replayLoad = false;
    boolean coverageLoad = false;
    boolean coverageLoadSet = false;
    boolean coverageSave = true;
    boolean stepsLog = true;
    int stepsLogSample = 1;
    int stepsLogMaxKb = 8192;
    int emptyRetry = 2;
    String profile = DeviceProfile.DEFAULT_PROFILE;
    int displayId = -1;
    String cameraPkg = null;
    boolean wakeOnly = false;
    String scenarios = "";
    String scenarioIds = "";
    int scenarioIntervalSteps = 20;
    String scenarioReport = "";
    boolean normalize = true;
    boolean blacklist = true;

    static Config parse(String[] args) {
        Config cfg = new Config();
        if (args == null) {
            return cfg;
        }
        List<String> positional = new ArrayList<String>();
        List<String> named = new ArrayList<String>();
        for (int i = 0; i < args.length; i++) {
            String a = args[i];
            if (a == null) {
                continue;
            }
            if ("--wake-only".equals(a)) {
                named.add("wake-only\u00001");
                continue;
            }
            if (a.startsWith("--")) {
                String body = a.substring(2);
                String key;
                String value;
                int eq = body.indexOf('=');
                if (eq >= 0) {
                    key = body.substring(0, eq);
                    value = body.substring(eq + 1);
                } else {
                    key = body;
                    if (i + 1 >= args.length
                            || (args[i + 1] != null && args[i + 1].startsWith("--"))) {
                        throw new IllegalArgumentException("missing value for --" + key);
                    }
                    value = args[++i];
                }
                named.add(key + "\u0000" + value);
            } else {
                positional.add(a);
            }
        }
        cfg.applyPositional(positional);
        for (int i = 0; i < named.size(); i++) {
            String item = named.get(i);
            int sep = item.indexOf('\u0000');
            cfg.applyNamed(item.substring(0, sep), item.substring(sep + 1));
        }
        return cfg;
    }

    private static boolean parseDecider(String value) {
        if ("heuristic".equals(value)) {
            return false;
        }
        if ("fastbot".equals(value)) {
            return true;
        }
        throw new IllegalArgumentException("invalid decider value: " + value + " (expected heuristic|fastbot)");
    }

    private void applyPositional(List<String> p) {
        if (p.size() > POSITIONAL_COUNT) {
            throw new IllegalArgumentException("too many positional arguments: " + p.size()
                    + " (max " + POSITIONAL_COUNT + ")");
        }
        if (p.size() > 0) {
            steps = Integer.parseInt(p.get(0));
        }
        if (p.size() > 1) {
            throttleMs = Integer.parseInt(p.get(1));
        }
        if (p.size() > 2) {
            gesturePct = Integer.parseInt(p.get(2));
        }
        if (p.size() > 3) {
            seed = Long.parseLong(p.get(3));
        }
        if (p.size() > 4) {
            runtimeMs = ((long) Integer.parseInt(p.get(4))) * 60L * 1000L;
        }
        if (p.size() > 5) {
            depth = Integer.parseInt(p.get(5));
        }
        if (p.size() > 6) {
            useFastbot = parseDecider(p.get(6));
        }
        if (p.size() > 7) {
            clickVisit = Integer.parseInt(p.get(7));
        }
        if (p.size() > 8) {
            clickTried = Integer.parseInt(p.get(8));
        }
        if (p.size() > 9) {
            scrollGatePct = Integer.parseInt(p.get(9));
        }
        if (p.size() > 10) {
            satSteps = Integer.parseInt(p.get(10));
        }
        if (p.size() > 11) {
            pageBudget = Integer.parseInt(p.get(11));
        }
        if (p.size() > 12) {
            replayMode = Integer.parseInt(p.get(12)) != 0 ? 1 : 0;
        }
        if (p.size() > 13) {
            replayLoad = Integer.parseInt(p.get(13)) != 0;
        }
    }

    private void applyNamed(String key, String value) {
        if (key.equals("steps")) {
            steps = Integer.parseInt(value);
        } else if (key.equals("throttle-ms") || key.equals("throttle")) {
            throttleMs = Long.parseLong(value);
        } else if (key.equals("gesture-pct")) {
            gesturePct = Integer.parseInt(value);
        } else if (key.equals("seed")) {
            seed = Long.parseLong(value);
        } else if (key.equals("runtime-min")) {
            runtimeMs = ((long) Integer.parseInt(value)) * 60L * 1000L;
        } else if (key.equals("depth")) {
            depth = Integer.parseInt(value);
        } else if (key.equals("decider")) {
            useFastbot = parseDecider(value);
        } else if (key.equals("click-visit")) {
            clickVisit = Integer.parseInt(value);
        } else if (key.equals("click-tried")) {
            clickTried = Integer.parseInt(value);
        } else if (key.equals("scroll-gate-pct")) {
            scrollGatePct = Integer.parseInt(value);
        } else if (key.equals("sat-steps")) {
            satSteps = Integer.parseInt(value);
        } else if (key.equals("page-budget")) {
            pageBudget = Integer.parseInt(value);
        } else if (key.equals("replay")) {
            String v = value.toLowerCase();
            if (v.equals("off") || v.equals("0")) {
                replayMode = 0;
            } else if (v.equals("legacy") || v.equals("1")) {
                replayMode = 1;
            } else if (v.equals("auto")) {
                replayMode = 2;
            } else {
                throw new IllegalArgumentException("invalid --replay value: " + value + " (expected off|legacy|auto)");
            }
        } else if (key.equals("replay-load")) {
            String v = value.toLowerCase();
            if (v.equals("1") || v.equals("true") || v.equals("on")) {
                replayLoad = true;
            } else if (v.equals("0") || v.equals("false") || v.equals("off")) {
                replayLoad = false;
            } else {
                throw new IllegalArgumentException("invalid --replay-load value: " + value);
            }
        } else if (key.equals("coverage-load")) {
            coverageLoad = parseOnOff(key, value);
            coverageLoadSet = true;
        } else if (key.equals("coverage-save")) {
            coverageSave = parseOnOff(key, value);
        } else if (key.equals("steps-log")) {
            stepsLog = parseOnOff(key, value);
        } else if (key.equals("steps-log-sample")) {
            int n = Integer.parseInt(value);
            if (n <= 0) {
                throw new IllegalArgumentException("invalid --steps-log-sample: " + value);
            }
            stepsLogSample = n;
        } else if (key.equals("steps-log-max-kb")) {
            int n = Integer.parseInt(value);
            if (n <= 0) {
                throw new IllegalArgumentException("invalid --steps-log-max-kb: " + value);
            }
            stepsLogMaxKb = n;
        } else if (key.equals("empty-retry")) {
            emptyRetry = Integer.parseInt(value);
        } else if (key.equals("profile")) {
            String v = value.trim();
            if (v.length() == 0) {
                throw new IllegalArgumentException("--profile must not be empty");
            }
            profile = v;
        } else if (key.equals("display-id")) {
            int id = Integer.parseInt(value);
            if (id < 0) {
                throw new IllegalArgumentException("invalid --display-id: " + value);
            }
            displayId = id;
        } else if (key.equals("camera-pkg")) {
            String v = value.trim();
            if (v.length() == 0) {
                throw new IllegalArgumentException("--camera-pkg must not be empty");
            }
            cameraPkg = v;
        } else if (key.equals("wake-only")) {
            String v = value.trim().toLowerCase();
            if (v.equals("1") || v.equals("true") || v.equals("on") || v.equals("yes")) {
                wakeOnly = true;
            } else if (v.equals("0") || v.equals("false") || v.equals("off") || v.equals("no")) {
                wakeOnly = false;
            } else {
                throw new IllegalArgumentException("invalid --wake-only value: " + value);
            }
        } else if (key.equals("scenarios")) {
            String v = value.trim();
            if (v.length() == 0) {
                throw new IllegalArgumentException("--scenarios must not be empty");
            }
            scenarios = v;
        } else if (key.equals("scenario-ids")) {
            String v = value.trim();
            if (v.length() == 0) {
                throw new IllegalArgumentException("--scenario-ids must not be empty");
            }
            scenarioIds = v;
        } else if (key.equals("scenario-interval-steps")) {
            int n = Integer.parseInt(value);
            if (n <= 0) {
                throw new IllegalArgumentException("invalid --scenario-interval-steps: " + value);
            }
            scenarioIntervalSteps = n;
        } else if (key.equals("scenario-report")) {
            String v = value.trim();
            if (v.length() == 0) {
                throw new IllegalArgumentException("--scenario-report must not be empty");
            }
            scenarioReport = v;
        } else if (key.equals("normalize")) {
            normalize = parseOnOff(key, value);
        } else if (key.equals("blacklist")) {
            blacklist = parseOnOff(key, value);
        } else {
            throw new IllegalArgumentException("unknown option: --" + key);
        }
    }

    private static boolean parseOnOff(String key, String value) {
        String v = value.trim().toLowerCase();
        if (v.equals("1") || v.equals("true") || v.equals("on")) {
            return true;
        }
        if (v.equals("0") || v.equals("false") || v.equals("off")) {
            return false;
        }
        throw new IllegalArgumentException("invalid --" + key + " value: " + value + " (expected on|off)");
    }

    void apply() {
        State.sMaxSteps = steps;
        State.sThrottleMs = throttleMs;
        State.sGesturePct = gesturePct;
        State.sSeed = seed;
        State.sRuntimeMs = runtimeMs;
        State.sMaxDepth = depth;
        State.sUseFastbot = useFastbot;
        State.sThrVisit = clickVisit;
        State.sThrTried = clickTried;
        State.sThrScrollPct = scrollGatePct;
        State.sSatSteps = satSteps;
        State.sPageBudget = pageBudget;
        State.sReplayMode = replayMode;
        State.sReplayOn = replayMode != 0;
        State.sReplayLoad = replayLoad;
        State.sCoverageLoad = coverageLoadSet ? coverageLoad : replayLoad;
        State.sCoverageSave = coverageSave;
        State.sStepsLog = stepsLog;
        State.sStepsLogSample = stepsLogSample;
        State.sStepsLogMaxBytes = ((long) stepsLogMaxKb) * 1024L;
        State.sEmptyRetryLimit = emptyRetry;
        State.sNormalizeEnabled = normalize;
        State.sBlacklistEnabled = blacklist;
    }

    static String usage() {
        return "Usage: ControlMonkey [steps throttleMs gesturePct seed runtimeMin depth decider "
                + "clickVisit clickTried scrollGatePct satSteps pageBudget replay replayLoad]\n"
                + "  or: ControlMonkey --steps=200 --throttle-ms=500 --gesture-pct=20 --seed=0 "
                + "--runtime-min=0 --depth=12 --decider=heuristic --click-visit=4 --click-tried=2 "
                + "--scroll-gate-pct=40 --sat-steps=20 --page-budget=40 --replay=legacy --replay-load=0 "
                + "[--empty-retry=2] [--profile=mly_lx2|<file>] [--display-id=N] [--camera-pkg=PKG] [--wake-only]\n"
                + "  scenario: [--scenarios=<file>] [--scenario-ids=a,b] [--scenario-interval-steps=20] [--scenario-report=<path>]\n"
                + "  P4: [--normalize=on|off] [--blacklist=on|off] [--coverage-load=on|off] [--coverage-save=on|off]\n"
                + "      [--steps-log=on|off] [--steps-log-sample=N] [--steps-log-max-kb=8192]";
    }
}
