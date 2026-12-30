package controlmonkey;

import android.os.SystemClock;
import android.view.accessibility.AccessibilityNodeInfo;

import java.io.BufferedReader;
import java.io.File;
import java.io.InputStreamReader;
import java.util.ArrayList;

import static controlmonkey.State.*;

/** One-shot device regression runner (app_process): pure tests + hidden-API bridge + artifact I/O. */
public final class DeviceSelfTest {
    private DeviceSelfTest() {
    }

    private static void deleteTree(File f) {
        if (f == null) {
            return;
        }
        File[] children = f.listFiles();
        if (children != null) {
            for (File c : children) {
                deleteTree(c);
            }
        }
        f.delete();
    }

    public static void main(String[] args) {
        if (args != null && args.length > 0 && "hardreset".equals(args[0])) {
            if (args.length > 1) {
                try {
                    sProfile.displayId = Integer.parseInt(args[1]);
                } catch (NumberFormatException e) {
                    SelfTestCore.check(false, "invalid hardreset display id: " + args[1]);
                }
            }
            if (args.length > 2 && args[2].length() > 0) {
                sProfile.cameraPkg = args[2];
            }
            runHardResetE2E();
            return;
        }
        int targetDisplayId = sProfile.displayId;
        if (args != null && args.length > 0) {
            try {
                int parsed = Integer.parseInt(args[0]);
                if (parsed < 0) {
                    SelfTestCore.check(false, "invalid display id: " + args[0]);
                } else {
                    targetDisplayId = parsed;
                }
            } catch (NumberFormatException e) {
                SelfTestCore.check(false, "invalid display id: " + args[0]);
            }
        }
        SelfTestCore.run();
        System.out.println("SELF_TEST_CORE_OK checks=" + SelfTestCore.passed);

        String officialBase = Artifacts.baseDir();
        String testBase = "/data/local/tmp/ControlMonkeyTest";
        File testDir = new File(testBase);
        deleteTree(testDir);
        Artifacts.sBaseDir = testBase;
        try {
            SelfTestCore.reset();
            sTrans.put("A|TAP|D:x", "B");
            Artifacts.writeTransitions();
            String tsv = Artifacts.readText(Artifacts.transitionsPath());
            SelfTestCore.check(tsv != null && tsv.startsWith("A\tTAP\tD:x\tB"), "device transitions write");
            sTrans.clear();
            Artifacts.loadTransitions();
            SelfTestCore.eq("B", sTrans.get("A|TAP|D:x"), "device transitions load");

            SelfTestCore.reset();
            Artifacts.writeSummaryJson();
            SelfTestCore.eq(Artifacts.buildSummaryJson(), Artifacts.readText(Artifacts.summaryPath()),
                    "device summary json file");
            Artifacts.writeDialogsJson();
            SelfTestCore.eq("[]", Artifacts.readText(Artifacts.dialogsPath()), "device dialogs json file");

            SelfTestCore.reset();
            Artifacts.savePageXml(999, "<node/>");
            SelfTestCore.eq("<node/>", Artifacts.readText(Artifacts.baseDir() + "/pages/page-999.xml"),
                    "device page xml file");
        } finally {
            Artifacts.sBaseDir = officialBase;
            deleteTree(testDir);
        }
        SelfTestCore.check(!testDir.exists(), "device test artifacts cleaned");
        SelfTestCore.eq("/data/local/tmp/ControlMonkey", Artifacts.baseDir(), "device artifacts base restored");

        // Replay selection / retry semantics that do not inject any input events.
        SelfTestCore.reset();
        sReplayOn = true;
        {
            sFocused = false;
            sPageMode = 0;
            sSamePageStreak = 0;
            sCurStableKey = "A";
            sTrans.put("A|BACK|-", "B");
            SelfTestCore.check(!Replay.tryReplay(new ArrayList<NodeInfo>()), "replay no trigger");
            sSamePageStreak = 6;
            SelfTestCore.check(!Replay.tryReplay(new ArrayList<NodeInfo>()), "replay unfocused BACK stays retryable");
            SelfTestCore.check(!sTransTried.contains("A|BACK|-"), "unfocused BACK removed from tried");
            sTrans.clear();
            sTrans.put("A|TAP|D:missing", "B");
            sReplayPage = null;
            sReplayCnt = 0;
            sPageMode = 2;
            sSamePageStreak = 6;
            SelfTestCore.check(!Replay.tryReplay(new ArrayList<NodeInfo>()), "replay missing node returns false");
            SelfTestCore.check(sTransTried.contains("A|TAP|D:missing"), "missing node remains tried");
            sTrans.clear();
            sTrans.put("A|TAP|D:same", "A");
            sTransTried.clear();
            sTransTried.add("A|TAP|D:same");
            SelfTestCore.check(!Replay.tryReplay(new ArrayList<NodeInfo>()), "replay same-page edge skipped");
            SelfTestCore.check(!sTransTried.contains("A|TAP|D:same"), "exhausted prefix rotates tried set");
            sTrans.clear();
            sTrans.put("A|TAP|D:x", "B");
            sReplayPage = "A";
            sReplayCnt = 2;
            SelfTestCore.check(!Replay.tryReplay(new ArrayList<NodeInfo>()), "replay per-page limit");
        }

        sProfile.displayId = targetDisplayId;
        boolean displayOn = Platform.isDisplayOn(sProfile.displayId);
        int[] size = Platform.detectDisplaySize(sProfile.displayId);
        System.out.println("DEVICE_DISPLAY_ON=" + displayOn + " SIZE=" + (size == null ? "null" : (size[0] + "x" + size[1])));

        A11yTree.connect();
        AccessibilityNodeInfo root = A11yTree.getRoot2();
        int nodes = 0;
        if (root != null) {
            ArrayList<NodeInfo> list = new ArrayList<NodeInfo>();
            A11yTree.collectNodes(root, 0, list);
            nodes = list.size();
            SelfTestCore.check(nodes > 0, "device tree should contain nodes");
        }
        System.out.println("DEVICE_TREE_NODES=" + nodes + " WINS=" + sWinCount);
        System.out.println("DEVICE_TESTS_OK checks=" + SelfTestCore.passed);
        System.exit(0);
    }

    private static String pidOfCamera() {
        try {
            Process p = Runtime.getRuntime().exec(new String[]{"sh", "-c", "pidof " + sProfile.cameraPkg});
            BufferedReader reader = new BufferedReader(new InputStreamReader(p.getInputStream()));
            String line = reader.readLine();
            reader.close();
            p.waitFor();
            return line == null ? "" : line.trim();
        } catch (Exception e) {
            return "";
        }
    }

    private static void runHardResetE2E() {
        try {
            String cameraBefore = pidOfCamera();
            SelfTestCore.check(cameraBefore.length() > 0, "hardReset E2E requires running camera");
            A11yTree.connect();
            AccessibilityNodeInfo beforeRoot = A11yTree.getRoot2();
            String pkgBefore = beforeRoot == null ? "" : Util.cs(beforeRoot.getPackageName());
            sPendingSrc = "sentinel";
            sPendingKind = "TAP";
            sPendingTarget = "sentinel";
            A11yTree.hardReset();
            SelfTestCore.check(sPendingSrc == null && sPendingKind == null && sPendingTarget == null,
                    "hardReset clears pending");
            String cameraAfter = pidOfCamera();
            SelfTestCore.check(cameraAfter.length() == 0, "hardReset stops camera process");
            SelfTestCore.check(Platform.isDisplayOn(sProfile.displayId), "display on after hardReset");
            AccessibilityNodeInfo afterRoot = null;
            for (int i = 0; i < 10 && afterRoot == null; i++) {
                SystemClock.sleep(200L);
                afterRoot = A11yTree.getRoot2();
            }
            SelfTestCore.check(afterRoot != null, "display2 root restored after hardReset");
            String pkgAfter = afterRoot == null ? "" : Util.cs(afterRoot.getPackageName());
            SelfTestCore.check(!pkgAfter.contains(sProfile.cameraPkg), "hardReset leaves camera UI");
            sPendingSrc = "sentinel2";
            sPendingKind = "TAP";
            sPendingTarget = "sentinel2";
            A11yTree.tryWake();
            SelfTestCore.check(sPendingSrc == null && sPendingKind == null && sPendingTarget == null,
                    "tryWake clears pending");
            System.out.println("HARD_RESET_E2E camera_before=" + cameraBefore + " camera_after=" + cameraAfter
                    + " pkg_before=" + pkgBefore + " pkg_after=" + pkgAfter
                    + " display_on=" + Platform.isDisplayOn(sProfile.displayId));
            System.out.println("HARD_RESET_E2E_OK checks=" + SelfTestCore.passed);
        } catch (Throwable t) {
            System.out.println("HARD_RESET_E2E_FAIL " + t);
            t.printStackTrace(System.out);
            System.exit(1);
        }
        System.exit(0);
    }
}
