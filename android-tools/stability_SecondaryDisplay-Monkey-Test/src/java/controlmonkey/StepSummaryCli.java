package controlmonkey;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileInputStream;
import java.io.InputStreamReader;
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
                format = a.substring(9).toLowerCase();
                if (!format.equals("json") && !format.equals("text")) {
                    usage("invalid --format (expected json|text)");
                    return;
                }
            } else if (a.startsWith("--limit=")) {
                try {
                    limit = Integer.parseInt(a.substring(8));
                } catch (NumberFormatException e) {
                    usage("invalid --limit");
                    return;
                }
                if (limit < 0) {
                    usage("invalid --limit (must be >= 0)");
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
        ArrayList<String> lines = readLines(stepsPath);
        if (lines == null) {
            System.err.println("STEP_SUMMARY_ERROR cannot read " + stepsPath);
            System.exit(1);
            return;
        }
        String coverage = coveragePath.length() > 0 ? read(coveragePath) : "";
        String output = "text".equals(format)
                ? StepAnalyzer.buildText(lines, coverage, limit)
                : StepAnalyzer.buildJson(lines, coverage, limit);
        if (outPath.length() > 0) {
            write(outPath, output);
            System.out.println("STEP_SUMMARY_OK steps=" + lines.size() + " format=" + format
                    + " out=" + outPath);
        } else {
            System.out.print(output);
            if (!output.endsWith("\n")) {
                System.out.println();
            }
        }
    }

    private static ArrayList<String> readLines(String path) {
        try {
            File f = new File(path);
            if (!f.isFile()) {
                return null;
            }
            ArrayList<String> out = new ArrayList<String>();
            BufferedReader r = new BufferedReader(new InputStreamReader(
                    new FileInputStream(f), "UTF-8"));
            try {
                String line;
                while ((line = r.readLine()) != null) {
                    out.add(line);
                }
            } finally {
                r.close();
            }
            return out;
        } catch (Exception e) {
            return null;
        }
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
