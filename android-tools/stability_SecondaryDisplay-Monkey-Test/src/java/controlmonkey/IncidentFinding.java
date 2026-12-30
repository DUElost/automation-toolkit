package controlmonkey;

import java.util.ArrayList;

/** One attributed incident finding (dedupe key: kind + process + timestamp + signature). */
final class IncidentFinding {
    String kind = "";
    double confidence;
    String process = "";
    String timestamp = "";
    String signature = "";
    int occurrences = 1;
    ArrayList<String> evidence = new ArrayList<String>();
    String summary = "";
    String disposition = "candidate";

    String dedupeKey() {
        return kind + "|" + process + "|" + timestamp + "|" + signature;
    }
}
