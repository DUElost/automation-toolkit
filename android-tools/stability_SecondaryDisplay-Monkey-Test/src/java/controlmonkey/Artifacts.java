package controlmonkey;

import java.io.File;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.HashMap;
import java.util.Map;

import static controlmonkey.State.*;
import static controlmonkey.Util.p;

/** File artifacts: pages XML, transitions TSV, dialogs.json and summary.json. */
final class Artifacts {
    /** Official output directory; tests override it to a temporary directory and restore it. */
    static String sBaseDir = "/data/local/tmp/ControlMonkey";

    static String baseDir() {
        return sBaseDir;
    }

    static String transitionsPath() {
        return sBaseDir + "/transitions.txt";
    }

    static String summaryPath() {
        return sBaseDir + "/summary.json";
    }

    static String dialogsPath() {
        return sBaseDir + "/dialogs.json";
    }

    static String coveragePath() {
        return sBaseDir + "/coverage.json";
    }

    private Artifacts() {
    }

    static void writeText(String path, String text) {
        if (path == null || text == null) {
            return;
        }
        try {
            File parent = new File(path).getParentFile();
            if (parent != null) {
                parent.mkdirs();
            }
            Files.write(Paths.get(path), text.getBytes("UTF-8"));
        } catch (Exception e) {
            p("[ControlMonkey] writeText failed: " + path + " (" + e + ")");
        }
    }

    static void savePageXml(int pageId, String xml) {
        writeText(baseDir() + "/pages/page-" + pageId + ".xml", xml);
    }

    static String readText(String path) {
        try {
            if (path == null) {
                return null;
            }
            Path p = Paths.get(path);
            byte[] bytes = Files.readAllBytes(p);
            return new String(bytes, "UTF-8");
        } catch (Exception e) {
            return null;
        }
    }

    static void loadTransitions() {
        String text = readText(transitionsPath());
        if (text == null) {
            return;
        }
        text = text.trim();
        if (text.length() <= 0) {
            return;
        }
        String[] lines = text.split("\\n");
        for (int i = 0; i < lines.length; i++) {
            String line = lines[i].trim();
            String[] parts = line.split("\\t");
            if (parts.length < 4) {
                continue;
            }
            HashMap<String, String> trans = sTrans;
            if (trans.size() >= 200) {
                continue;
            }
            String key = parts[0] + "|" + parts[1] + "|" + parts[2];
            trans.put(key, parts[3]);
        }
    }

    static void writeTransitions() {
        StringBuilder sb = new StringBuilder();
        HashMap<String, String> trans = sTrans;
        if (trans != null) {
            for (Map.Entry<String, String> entry : trans.entrySet()) {
                String[] parts = entry.getKey().split("\\|", 3);
                if (parts.length < 3) {
                    continue;
                }
                sb.append(parts[0]).append('\t').append(parts[1]).append('\t')
                        .append(parts[2]).append('\t').append(entry.getValue()).append('\n');
            }
        }
        writeText(transitionsPath(), sb.toString());
    }

    static void writeDialogsJson() {
        writeText(dialogsPath(), "[" + sDlgLog.toString() + "]");
    }

    static void writeSummaryJson() {
        writeText(summaryPath(), buildSummaryJson());
    }

    static String buildSummaryJson() {
        StringBuilder sb = new StringBuilder();
        sb.append("{\"decider\":\"").append(sUseFastbot ? "fastbot" : "heuristic")
                .append("\",\"seed\":").append(sSeed)
                .append(",\"steps\":").append(sStepsDone)
                .append(",\"ok\":").append(sInjectedOk)
                .append(",\"fail\":").append(sInjectedFail)
                .append(",\"empty\":").append(sEmptyTree)
                .append(",\"emptyReasons\":{\"off\":").append(sEmptyOff)
                .append(",\"noWin\":").append(sEmptyNoWin)
                .append(",\"noRoot\":").append(sEmptyNoRoot)
                .append("},\"emptyRetries\":").append(sEmptyRetries)
                .append(",\"emptyRecovered\":").append(sEmptyRecovered)
                .append(",\"emptyRaw\":").append(sEmptyTree + sEmptyRecovered)
                .append(",\"uniqueNodes\":").append(sVisited.size())
                .append(",\"pages\":").append(sPages.size())
                .append(",\"rewakes\":").append(sRewakes)
                .append(",\"hardResets\":").append(sHardResets)
                .append(",\"dialogs\":").append(sDialogs)
                .append(",\"dialogPages\":").append(sDlgSeen.size())
                .append(",\"satEscapes\":").append(sSatEscapes)
                .append(",\"escapes\":").append(sEscapes)
                .append(",\"adapts\":").append(sAdapts)
                .append(",\"replays\":").append(sReplays)
                .append(",\"transitions\":").append(sTrans.size())
                .append(",\"normalize\":").append(sNormalizeEnabled)
                .append(",\"blacklist\":").append(sBlacklistEnabled)
                .append(",\"rawUniqueNodes\":").append(sRawVisited == null ? 0 : sRawVisited.size())
                .append(",\"rawPages\":").append(sRawPages == null ? 0 : sRawPages.size())
                .append(",\"ignoredTap\":").append(sIgnoredTap)
                .append(",\"ignoredAll\":").append(sIgnoredAll)
                .append(",\"coverageLoad\":").append(sCoverageLoad)
                .append(",\"coverageSave\":").append(sCoverageSave)
                .append(",\"stepsLog\":").append(sStepsLog)
                .append(",\"stepsLogLines\":").append(sStepsLogLines)
                .append(",\"stepsLogBytes\":").append(sStepsLogBytes)
                .append(",\"stepsLogTruncated\":").append(sStepsLogTruncated)
                .append(",\"actions\":").append(PageActionState.actionCount())
                .append(",\"actionStates\":{\"unvisited\":")
                .append(PageActionState.countState(PageActionState.UNVISITED))
                .append(",\"valid\":").append(PageActionState.countState(PageActionState.VALID))
                .append(",\"attempted\":").append(PageActionState.countState(PageActionState.ATTEMPTED))
                .append(",\"saturated\":").append(PageActionState.countState(PageActionState.SATURATED))
                .append("}")
                .append(",\"fastbot\":").append(FastbotStats.json())
                .append(",\"thresholds\":{\"visit\":").append(sThrVisit)
                .append(",\"tried\":").append(sThrTried)
                .append(",\"scrollPct\":").append(sThrScrollPct)
                .append(",\"satSteps\":").append(sSatSteps)
                .append(",\"pageBudget\":").append(sPageBudget)
                .append("}}");
        return sb.toString();
    }
}
