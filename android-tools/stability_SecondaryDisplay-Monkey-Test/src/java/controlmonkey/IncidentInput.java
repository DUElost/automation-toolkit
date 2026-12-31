package controlmonkey;

import java.util.ArrayList;

/** Raw inputs and metadata for one incident analysis. */
final class IncidentInput {
    String id = "";
    String trigger = "manual";
    String profileName = "mly_lx2";
    int displayId = 2;
    String cameraPkg = "com.myos.camera";
    String shellPkg = "com.android.externaldisplay";
    long collectedAtMs;
    String platformName = "unknown";
    long windowStartEpochSec;
    ArrayList<String> platformEvents = new ArrayList<String>();

    String crashLog = "";
    String eventsLog = "";
    String mainLog = "";
    String dumpsysActivity = "";
    String dumpsysDisplay = "";
    String dumpsysInput = "";
    String ps = "";
    String displayStateText = "";
    String tombstonesListing = "";
    /** null means no baseline was supplied; "" is an explicit empty baseline. */
    String tombstonesBeforeListing = null;
    String summaryJson = "";
    String scenarioReportJson = "";
    String stepsLog = "";
    ArrayList<String> modeCameraPages = new ArrayList<String>();
    ArrayList<String> expectedModeCameraPages = new ArrayList<String>();
    ArrayList<String> pageFiles = new ArrayList<String>();
    ArrayList<String> rawFiles = new ArrayList<String>();
}
