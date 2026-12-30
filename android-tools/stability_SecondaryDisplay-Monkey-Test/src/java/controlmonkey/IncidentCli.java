package controlmonkey;

import java.util.ArrayList;

/** Host CLI: analyze a raw incident directory and write incident.json/report.md. */
public final class IncidentCli {
    private IncidentCli() {
    }

    public static void main(String[] args) {
        String raw = "";
        String out = "";
        String id = "incident";
        String trigger = "manual";
        String profile = "mly_lx2";
        int displayId = 2;
        String cameraPkg = "com.myos.camera";
        String shellPkg = "com.android.externaldisplay";
        long sinceEpoch = 0L;
        for (int i = 0; args != null && i < args.length; i++) {
            String a = args[i];
            if (a.startsWith("--raw=")) {
                raw = a.substring(6);
            } else if (a.startsWith("--out=")) {
                out = a.substring(6);
            } else if (a.startsWith("--id=")) {
                id = a.substring(5);
            } else if (a.startsWith("--trigger=")) {
                trigger = a.substring(10);
            } else if (a.startsWith("--profile=")) {
                profile = a.substring(10);
            } else if (a.startsWith("--display-id=")) {
                try {
                    displayId = Integer.parseInt(a.substring(13));
                } catch (NumberFormatException e) {
                    usage("invalid --display-id");
                    return;
                }
            } else if (a.startsWith("--camera-pkg=")) {
                cameraPkg = a.substring(13);
            } else if (a.startsWith("--shell-pkg=")) {
                shellPkg = a.substring(12);
            } else if (a.startsWith("--since-epoch=")) {
                try {
                    sinceEpoch = Long.parseLong(a.substring(14));
                } catch (NumberFormatException e) {
                    usage("invalid --since-epoch");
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
        if (raw.length() == 0 || out.length() == 0) {
            usage("--raw and --out are required");
            return;
        }
        IncidentInput in = IncidentPackager.loadRaw(raw, id, trigger, profile,
                displayId, cameraPkg, shellPkg, sinceEpoch);
        ArrayList<IncidentFinding> findings = IncidentAnalyzer.analyze(in);
        if (!IncidentPackager.writeOutputs(out, in, findings)) {
            System.err.println("INCIDENT_ERROR cannot write outputs: " + out);
            System.exit(1);
            return;
        }
        String verdict = IncidentAnalyzer.verdict(in, findings);
        System.out.println("INCIDENT_OK id=" + id + " trigger=" + trigger
                + " platform=" + in.platformName + " verdict=" + verdict
                + " findings=" + findings.size() + " json=" + out + "/incident.json");
        for (int i = 0; i < findings.size(); i++) {
            IncidentFinding f = findings.get(i);
            System.out.println("[Incident] kind=" + f.kind
                    + " disposition=" + f.disposition
                    + " confidence=" + f.confidence
                    + " process=" + f.process
                    + " signature=" + f.signature
                    + " evidence=" + f.evidence);
        }
    }

    private static void usage(String err) {
        if (err != null) {
            System.err.println("INCIDENT_ERROR " + err);
        }
        System.err.println("Usage: IncidentCli --raw=<dir> --out=<dir> [--id=incident] "
                + "[--trigger=manual] [--profile=mly_lx2] [--display-id=2] "
                + "[--camera-pkg=PKG] [--shell-pkg=PKG] [--since-epoch=SEC]");
        if (err != null) {
            System.exit(2);
        }
    }
}
