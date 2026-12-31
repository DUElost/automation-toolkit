package controlmonkey;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.util.ArrayList;
import java.util.Collections;

/** Raw-directory reader and incident bundle writer (host-testable packager). */
final class IncidentPackager {
    private IncidentPackager() {
    }

    static IncidentInput loadRaw(String rawDir, String id, String trigger, String profile,
                                 int displayId, String cameraPkg, String shellPkg) {
        return loadRaw(rawDir, id, trigger, profile, displayId, cameraPkg, shellPkg, 0L);
    }

    static IncidentInput loadRaw(String rawDir, String id, String trigger, String profile,
                                 int displayId, String cameraPkg, String shellPkg,
                                 long windowStartEpochSec) {
        IncidentInput in = new IncidentInput();
        in.windowStartEpochSec = windowStartEpochSec;
        in.id = id == null ? "" : id;
        in.trigger = trigger == null || trigger.length() == 0 ? "manual" : trigger;
        in.profileName = profile == null || profile.length() == 0 ? "mly_lx2" : profile;
        in.displayId = displayId;
        in.cameraPkg = cameraPkg == null ? "" : cameraPkg;
        in.shellPkg = shellPkg == null ? "" : shellPkg;
        in.collectedAtMs = System.currentTimeMillis();
        File raw = new File(rawDir);
        in.crashLog = read(new File(raw, "logcat_crash.txt"));
        in.eventsLog = read(new File(raw, "logcat_events.txt"));
        in.mainLog = read(new File(raw, "logcat_main.txt"));
        in.dumpsysActivity = read(new File(raw, "dumpsys_activity.txt"));
        in.dumpsysDisplay = read(new File(raw, "dumpsys_display.txt"));
        in.dumpsysInput = read(new File(raw, "dumpsys_input.txt"));
        in.ps = read(new File(raw, "ps.txt"));
        in.displayStateText = read(new File(raw, "display_state.txt"));
        in.tombstonesListing = read(new File(raw, "tombstones.txt"));
        File tb = new File(raw, "tombstones_before.txt");
        in.tombstonesBeforeListing = tb.exists() ? read(tb) : null;
        in.summaryJson = read(new File(raw, "controlmonkey/summary.json"));
        in.scenarioReportJson = read(new File(raw, "controlmonkey/scenario_report.json"));
        in.stepsLog = read(new File(raw, "recent_steps.log"));
        String platformText = read(new File(raw, "platform.txt"));
        long platformSince = 0L;
        String[] platLines = platformText.split("\\n");
        for (int i = 0; i < platLines.length; i++) {
            String line = platLines[i].trim();
            if (line.startsWith("platform=")) {
                in.platformName = line.substring("platform=".length()).trim();
            } else if (line.startsWith("since_epoch=")) {
                try {
                    platformSince = Long.parseLong(line.substring("since_epoch=".length()).trim());
                } catch (NumberFormatException e) {
                    platformSince = 0L;
                }
            }
        }
        if (in.windowStartEpochSec <= 0 && platformSince > 0) {
            in.windowStartEpochSec = platformSince;
        }
        String pEvents = read(new File(raw, "platform_events.txt"));
        String[] evLines = pEvents.split("\\n");
        for (int i = 0; i < evLines.length; i++) {
            String line = evLines[i].trim();
            if (line.length() > 0) {
                in.platformEvents.add(line);
            }
        }
        File pages = new File(raw, "controlmonkey/pages");
        File[] pageFiles = pages.listFiles();
        if (pageFiles != null) {
            for (int i = 0; i < pageFiles.length; i++) {
                if (!pageFiles[i].isFile()) {
                    continue;
                }
                in.pageFiles.add(pageFiles[i].getName());
                if (pageFiles[i].getName().endsWith(".xml")) {
                    String content = read(pageFiles[i]);
                    if (content.contains("mode_camera")) {
                        if (content.contains("camera_launch_cover")) {
                            in.expectedModeCameraPages.add(pageFiles[i].getName());
                        } else {
                            in.modeCameraPages.add(pageFiles[i].getName());
                        }
                    }
                }
            }
        }
        Collections.sort(in.pageFiles);
        Collections.sort(in.modeCameraPages);
        Collections.sort(in.expectedModeCameraPages);
        in.rawFiles = listRawFiles(raw, "");
        return in;
    }

    static boolean writeOutputs(String outDir, IncidentInput in,
                                ArrayList<IncidentFinding> findings) {
        File out = new File(outDir);
        if (!out.exists() && !out.mkdirs()) {
            return false;
        }
        return write(new File(out, "incident.json"),
                IncidentReport.buildJson(in, findings))
                && write(new File(out, "report.md"),
                IncidentReport.buildMarkdown(in, findings));
    }

    static String read(File f) {
        if (f == null || !f.isFile()) {
            return "";
        }
        try {
            FileInputStream in = new FileInputStream(f);
            try {
                ByteArrayOutputStream buf = new ByteArrayOutputStream();
                byte[] chunk = new byte[8192];
                int n;
                while ((n = in.read(chunk)) > 0) {
                    buf.write(chunk, 0, n);
                }
                return new String(buf.toByteArray(), "UTF-8");
            } finally {
                in.close();
            }
        } catch (IOException e) {
            return "";
        }
    }

    static boolean write(File f, String text) {
        try {
            File parent = f.getParentFile();
            if (parent != null && !parent.exists()) {
                parent.mkdirs();
            }
            FileOutputStream out = new FileOutputStream(f);
            try {
                out.write(text.getBytes("UTF-8"));
            } finally {
                out.close();
            }
            return true;
        } catch (IOException e) {
            return false;
        }
    }

    private static ArrayList<String> listRawFiles(File dir, String prefix) {
        ArrayList<String> out = new ArrayList<String>();
        if (dir == null || !dir.isDirectory()) {
            return out;
        }
        File[] files = dir.listFiles();
        if (files == null) {
            return out;
        }
        for (int i = 0; i < files.length; i++) {
            File f = files[i];
            String rel = prefix.length() == 0 ? f.getName() : prefix + "/" + f.getName();
            if (f.isDirectory()) {
                out.addAll(listRawFiles(f, rel));
            } else {
                out.add(rel);
            }
        }
        Collections.sort(out);
        return out;
    }
}
