package controlmonkey;

import java.io.File;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.Paths;
import java.util.ArrayList;
import java.util.List;

/** Host CLI: summarize steps.jsonl (+ optional coverage.json) offline (pure Java/Json). */
public final class StepSummaryCli {
    private StepSummaryCli() {
    }

    public static void main(String[] args) {
        String stepsPath = "";
        String coveragePath = "";
        String outPath = "";
        String format = "json";
        int limit = 50;
        for (int i = 0; args != null && i < args.length; i++) {
            String a = args[i];
            if (a.startsWith("--steps=")) {
                stepsPath = a.substring(8);
            } else if (a.startsWith("--coverage=")) {
                coveragePath = a.substring(11);
            } else if (a.startsWith("--out=")) {
                outPath = a.substring(6);
            } else if (a.startsWith("--format=")) {
                format = a.substring(9);
            } else if (a.startsWith("--limit=")) {
                try {
                    limit = Integer.parseInt(a.substring(8));
                } catch (NumberFormatException e) {
                    usage("invalid --limit");
                    return;
                }
            } else if (a.equals("--help") || a.equals("-h")) {
                usage(null);
                return;
            } else {
                usage("unknown option: " + a);
                return;
            }
        }
        if (stepsPath.length() == 0) {
            usage("--steps is required");
            return;
        }
        String stepsText = read(stepsPath);
        if (stepsText == null) {
            System.err.println("STEP_SUMMARY_ERROR cannot read " + stepsPath);
            System.exit(1);
            return;
        }
        ArrayList<String> lines = new ArrayList<String>();
        String[] parts = stepsText.split("\\n");
        for (int i = 0; i < parts.length; i++) {
            lines.add(parts[i]);
        }
        String coverage = coveragePath.length() > 0 ? read(coveragePath) : "";
        String output = "text".equalsIgnoreCase(format)
                ? StepAnalyzer.buildText(lines, coverage, limit)
                : StepAnalyzer.buildJson(lines, coverage, limit);
        if (outPath.length() > 0) {
            write(outPath, output);
        } else {
            System.out.print(output);
        }
        System.out.println("STEP_SUMMARY_OK steps=" + lines.size() + " format=" + format
                + (outPath.length() > 0 ? " out=" + outPath : ""));
    }

    private static String read(String path) {
        try {
            Path p = Paths.get(path);
            if (!Files.isRegularFile(p)) {
                return null;
            }
            return new String(Files.readAllBytes(p), "UTF-8");
        } catch (Exception e) {
            return null;
        }
    }

    private static void write(String path, String text) {
        try {
            File f = new File(path);
            File parent = f.getParentFile();
            if (parent != null && !parent.exists()) {
                parent.mkdirs();
            }
            Files.write(f.toPath(), text.getBytes("UTF-8"));
        } catch (Exception e) {
            System.err.println("STEP_SUMMARY_ERROR write failed: " + path);
            System.exit(1);
        }
    }

    private static void usage(String err) {
        if (err != null) {
            System.err.println("STEP_SUMMARY_ERROR " + err);
        }
        System.err.println("Usage: StepSummaryCli --steps=<steps.jsonl> [--coverage=<coverage.json>] "
                + "[--out=<path>] [--format=json|text] [--limit=50]");
        if (err != null) {
            System.exit(2);
        }
    }
}
