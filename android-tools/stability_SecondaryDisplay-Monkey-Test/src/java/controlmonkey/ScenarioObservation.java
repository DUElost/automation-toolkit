package controlmonkey;

import java.util.ArrayList;

/** Snapshot of the secondary display observed during a scenario. */
final class ScenarioObservation {
    boolean displayOn;
    int wins;
    String pkg = "";
    int nodes;
    int candidates;
    String pageKey = "";
    boolean loading;
    ArrayList<String> elements = new ArrayList<String>();
    ArrayList<String> texts = new ArrayList<String>();
    ArrayList<String> descs = new ArrayList<String>();
    ArrayList<String> rids = new ArrayList<String>();
    String logText = "";
    String cameraPid = "";
    int batteryLevel = -1;
    boolean scrollable;
}
