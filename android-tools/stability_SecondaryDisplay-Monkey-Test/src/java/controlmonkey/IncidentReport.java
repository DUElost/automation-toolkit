package controlmonkey;

import java.util.List;
import java.util.Locale;

/** Renders incident.json and report.md from attribution findings (sanitized summaries only). */
final class IncidentReport {
    private IncidentReport() {
    }

    static String buildJson(IncidentInput in, List<IncidentFinding> findings) {
        StringBuilder sb = new StringBuilder();
        sb.append("{\"schema\":1")
                .append(",\"id\":\"").append(Json.esc(in.id)).append('"')
                .append(",\"trigger\":\"").append(Json.esc(in.trigger)).append('"')
                .append(",\"created_at\":").append(in.collectedAtMs)
                .append(",\"profile\":\"").append(Json.esc(in.profileName)).append('"')
                .append(",\"display_id\":").append(in.displayId)
                .append(",\"camera_pkg\":\"").append(Json.esc(in.cameraPkg)).append('"')
                .append(",\"shell_pkg\":\"").append(Json.esc(in.shellPkg)).append('"')
                .append(",\"raw_files\":[");
        for (int i = 0; i < in.rawFiles.size(); i++) {
            if (i > 0) {
                sb.append(',');
            }
            sb.append('"').append(Json.esc(in.rawFiles.get(i))).append('"');
        }
        sb.append("],\"findings\":[");
        for (int i = 0; i < findings.size(); i++) {
            if (i > 0) {
                sb.append(',');
            }
            IncidentFinding f = findings.get(i);
            sb.append('{')
                    .append("\"kind\":\"").append(Json.esc(f.kind)).append('"')
                    .append(",\"confidence\":").append(String.format(Locale.US, "%.2f", f.confidence))
                    .append(",\"process\":\"").append(Json.esc(f.process)).append('"')
                    .append(",\"timestamp\":\"").append(Json.esc(f.timestamp)).append('"')
                    .append(",\"signature\":\"").append(Json.esc(f.signature)).append('"')
                    .append(",\"occurrences\":").append(f.occurrences)
                    .append(",\"disposition\":\"").append(Json.esc(f.disposition)).append('"')
                    .append(",\"evidence\":[");
            for (int e = 0; e < f.evidence.size(); e++) {
                if (e > 0) {
                    sb.append(',');
                }
                sb.append('"').append(Json.esc(f.evidence.get(e))).append('"');
            }
            sb.append("],\"summary\":\"").append(Json.esc(f.summary)).append("\"}");
        }
        sb.append("],\"summary\":{");
        String[] kinds = {"camera_crash", "externaldisplay_crash", "systemui_crash", "other_crash",
                "anr", "native_tombstone", "display_off", "window_stuck/mode_camera",
                "scenario_failure", "injection_fail_transient"};
        double maxConf = 0.0;
        sb.append("\"findings\":").append(findings.size());
        for (int k = 0; k < kinds.length; k++) {
            int n = countKind(findings, kinds[k]);
            if (kinds[k].equals("camera_crash")) {
                sb.append(",\"crashes\":").append(countKind(findings, "camera_crash")
                        + countKind(findings, "externaldisplay_crash")
                        + countKind(findings, "systemui_crash")
                        + countKind(findings, "other_crash"));
            }
            sb.append(",\"").append(kinds[k].equals("window_stuck/mode_camera") ? "mode_camera"
                    : kinds[k].equals("injection_fail_transient") ? "injection_failures"
                    : kinds[k].equals("scenario_failure") ? "scenario_failures" : kinds[k])
                    .append("\":").append(n);
        }
        for (int i = 0; i < findings.size(); i++) {
            if (findings.get(i).confidence > maxConf) {
                maxConf = findings.get(i).confidence;
            }
        }
        sb.append(",\"confidence_max\":").append(String.format(Locale.US, "%.2f", maxConf));
        sb.append(",\"platform_crashes\":").append(countKind(findings, "platform_crash")
                + countKind(findings, "platform_kernel_exception"));
        sb.append(",\"platform_anrs\":").append(countKind(findings, "platform_anr"));
        sb.append(",\"platform_tombstones\":").append(countKind(findings, "platform_native_tombstone"));
        sb.append(",\"platform_restarts\":").append(countKind(findings, "platform_restart"));
        sb.append(",\"platform_watchdogs\":").append(countKind(findings, "platform_watchdog"));
        sb.append(",\"platform_events\":").append(countKind(findings, "platform_event"));
        sb.append(",\"platform\":\"").append(Json.esc(in.platformName)).append('"');
        sb.append(",\"verdict\":\"").append(Json.esc(IncidentAnalyzer.verdict(in, findings))).append("\"");
        sb.append("}}");
        return sb.toString();
    }

    static String buildMarkdown(IncidentInput in, List<IncidentFinding> findings) {
        StringBuilder sb = new StringBuilder();
        sb.append("# Incident Report\n\n");
        sb.append("- id: `").append(in.id).append("`\n");
        sb.append("- trigger: `").append(in.trigger).append("`\n");
        sb.append("- profile: `").append(in.profileName).append("` (display ").append(in.displayId).append(")\n");
        sb.append("- platform: `").append(in.platformName).append("` / verdict: `")
                .append(IncidentAnalyzer.verdict(in, findings)).append("`\n");
        sb.append("- collected_at_ms: ").append(in.collectedAtMs).append("\n");
        sb.append("- raw_files: ").append(in.rawFiles.size()).append(" (see incident.json / raw directory)\n\n");
        sb.append("## Findings (").append(findings.size()).append(")\n\n");
        if (findings.isEmpty()) {
            sb.append("No anomaly matched.\n");
            return sb.toString();
        }
        sb.append("| kind | disposition | confidence | process | timestamp | occurrences | summary |\n");
        sb.append("|---|---|---:|---|---|---:|---|\n");
        for (int i = 0; i < findings.size(); i++) {
            IncidentFinding f = findings.get(i);
            sb.append("| ").append(cell(f.kind))
                    .append(" | ").append(cell(f.disposition))
                    .append(" | ").append(String.format(Locale.US, "%.2f", f.confidence))
                    .append(" | ").append(cell(f.process))
                    .append(" | ").append(cell(f.timestamp))
                    .append(" | ").append(f.occurrences)
                    .append(" | ").append(cell(f.summary)).append(" |\n");
        }
        sb.append("\n## Evidence\n\n");
        for (int i = 0; i < findings.size(); i++) {
            IncidentFinding f = findings.get(i);
            sb.append("- `").append(f.kind).append("` (`").append(f.signature).append("`): ");
            for (int e = 0; e < f.evidence.size(); e++) {
                if (e > 0) {
                    sb.append(", ");
                }
                sb.append('`').append(f.evidence.get(e)).append('`');
            }
            sb.append('\n');
        }
        sb.append("\n> Raw logs/dumps remain local under the incident `raw/` directory and are not committed to the repository.\n");
        return sb.toString();
    }

    private static int countKind(List<IncidentFinding> findings, String kind) {
        int n = 0;
        for (int i = 0; i < findings.size(); i++) {
            if (findings.get(i).kind.equals(kind)) {
                n++;
            }
        }
        return n;
    }

    private static String cell(String s) {
        if (s == null) {
            return "";
        }
        return s.replace("|", "\\|").replace("\n", " ");
    }
}
