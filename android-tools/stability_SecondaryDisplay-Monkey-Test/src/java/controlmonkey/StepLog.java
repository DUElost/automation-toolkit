package controlmonkey;

import java.io.BufferedWriter;
import java.io.File;
import java.io.FileOutputStream;
import java.io.OutputStreamWriter;
import java.io.Writer;

import static controlmonkey.State.*;
import static controlmonkey.Util.p;

/** Streaming bounded steps.jsonl writer (batch flush, sample, hard byte cap). */
final class StepLog {
    static final String FILE_NAME = "steps.jsonl";
    static final int FLUSH_EVERY = 20;

    private Writer out;
    private final int sampleEvery;
    private final long maxBytes;
    private int seen;
    private int lines;
    private int pendingFlush;
    private long bytes;
    private boolean truncated;
    private boolean truncationLogged;

    private StepLog(Writer out, int sampleEvery, long maxBytes) {
        this.out = out;
        this.sampleEvery = sampleEvery < 1 ? 1 : sampleEvery;
        this.maxBytes = maxBytes <= 0 ? 8L * 1024L * 1024L : maxBytes;
    }

    static StepLog open(String path, int sampleEvery, long maxBytes) {
        if (path == null || path.length() == 0) {
            return null;
        }
        try {
            File f = new File(path);
            File parent = f.getParentFile();
            if (parent != null && !parent.exists()) {
                parent.mkdirs();
            }
            Writer w = new BufferedWriter(new OutputStreamWriter(
                    new FileOutputStream(f, false), "UTF-8"), 8192);
            return new StepLog(w, sampleEvery, maxBytes);
        } catch (Exception e) {
            p("[ControlMonkey] steps log open failed: " + e.getMessage());
            return null;
        }
    }

    static String line(int step, String action, int ok, String target, String pageStableKey,
                       int pageId, int nodeCount, int unique, int newElements,
                       String emptyReason, int mode) {
        StringBuilder sb = new StringBuilder(160);
        sb.append("{\"step\":").append(step)
                .append(",\"action\":\"").append(Json.esc(action == null ? "" : action)).append('"')
                .append(",\"ok\":").append(ok)
                .append(",\"target\":\"").append(Json.esc(target == null ? "" : target)).append('"')
                .append(",\"pageStableKey\":\"").append(Json.esc(pageStableKey == null ? "" : pageStableKey)).append('"')
                .append(",\"pageId\":").append(pageId)
                .append(",\"nodeCount\":").append(nodeCount)
                .append(",\"unique\":").append(unique)
                .append(",\"newElements\":").append(newElements)
                .append(",\"emptyReason\":\"").append(Json.esc(emptyReason == null ? "" : emptyReason)).append('"')
                .append(",\"mode\":").append(mode)
                .append('}');
        return sb.toString();
    }

    void log(int step, String action, int ok, String target, String pageStableKey,
             int pageId, int nodeCount, int unique, int newElements,
             String emptyReason, int mode) {
        seen++;
        if (sampleEvery > 1 && ((seen - 1) % sampleEvery) != 0) {
            return;
        }
        if (out == null || truncated) {
            return;
        }
        String s = line(step, action, ok, target, pageStableKey, pageId,
                nodeCount, unique, newElements, emptyReason, mode) + "\n";
        try {
            byte[] b = s.getBytes("UTF-8");
            if (bytes + b.length > maxBytes) {
                truncated = true;
                sStepsLogTruncated = true;
                if (!truncationLogged) {
                    truncationLogged = true;
                    p("[ControlMonkey] steps log truncated at " + bytes
                            + " bytes (max=" + maxBytes + ")");
                }
                return;
            }
            out.write(s);
            bytes += b.length;
            lines++;
            sStepsLogLines = lines;
            sStepsLogBytes = bytes;
            pendingFlush++;
            if (pendingFlush >= FLUSH_EVERY) {
                out.flush();
                pendingFlush = 0;
            }
        } catch (Exception e) {
            p("[ControlMonkey] steps log write failed: " + e.getMessage());
            truncated = true;
            sStepsLogTruncated = true;
        }
    }

    void close() {
        if (out == null) {
            return;
        }
        try {
            out.flush();
            out.close();
        } catch (Exception e) {
            // ignore flush error on close
        }
        out = null;
        sStepsLogLines = lines;
        sStepsLogBytes = bytes;
        sStepsLogTruncated = truncated;
    }

    int lines() {
        return lines;
    }

    long bytes() {
        return bytes;
    }

    boolean truncated() {
        return truncated;
    }
}
