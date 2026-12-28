package controlmonkey;

import android.view.accessibility.AccessibilityNodeInfo;

import java.util.ArrayList;

import static controlmonkey.State.*;

/** One-shot device regression runner (app_process): pure tests + hidden-API bridge + artifact I/O. */
public final class DeviceSelfTest {
    private DeviceSelfTest() {
    }

    public static void main(String[] args) {
        SelfTestCore.run();
        System.out.println("SELF_TEST_CORE_OK checks=" + SelfTestCore.passed);

        SelfTestCore.reset();
        sTrans.put("A|TAP|D:x", "B");
        Artifacts.writeTransitions();
        String tsv = Artifacts.readText(Artifacts.TRANSITIONS_PATH);
        SelfTestCore.check(tsv != null && tsv.startsWith("A\tTAP\tD:x\tB"), "device transitions write");
        sTrans.clear();
        Artifacts.loadTransitions();
        SelfTestCore.eq("B", sTrans.get("A|TAP|D:x"), "device transitions load");

        SelfTestCore.reset();
        Artifacts.writeSummaryJson();
        SelfTestCore.eq(Artifacts.buildSummaryJson(), Artifacts.readText(Artifacts.SUMMARY_PATH),
                "device summary json file");
        Artifacts.writeDialogsJson();
        SelfTestCore.eq("[]", Artifacts.readText(Artifacts.DIALOGS_PATH), "device dialogs json file");

        SelfTestCore.reset();
        Artifacts.savePageXml(999, "<node/>");
        SelfTestCore.eq("<node/>", Artifacts.readText(Artifacts.BASE + "/pages/page-999.xml"),
                "device page xml file");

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

        boolean displayOn = Platform.isDisplay2On();
        System.out.println("DEVICE_DISPLAY2_ON=" + displayOn);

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
}
