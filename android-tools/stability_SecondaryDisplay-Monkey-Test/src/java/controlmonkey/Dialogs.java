package controlmonkey;

import java.util.ArrayList;
import java.util.HashSet;

import static controlmonkey.State.*;
import static controlmonkey.Util.*;

/** Dialog signature detection and event log construction (pure logic). */
final class Dialogs {
    private Dialogs() {
    }

    static void initDlgKeywords() {
        sKwAllow = new String[]{
                "While using the app", "仅在使用该应用时允许", "仅在使用时允许", "使用时允许",
                "Allow", "允许", "Only this time", "仅此一次", "OK", "确定"
        };
        sKwWait = new String[]{"Wait", "等待"};
        sKwClose = new String[]{"Close app", "关闭应用"};
        sKwCancel = new String[]{"Cancel", "取消", "Not now", "稍后", "No", "否"};
        sKwOk = new String[]{"OK", "确定", "Yes", "是"};
    }

    static int detectDialog(ArrayList<NodeInfo> nodes) {
        String pkg = sRootPkg;
        if (pkg != null && (pkg.contains("permissioncontroller") || pkg.contains("packageinstaller"))) {
            return 1;
        }
        if (sFocused && pkg != null && (pkg.equals("android") || pkg.contains("systemui"))) {
            if (NodeOps.hasTextContains(nodes, "isn't responding")
                    || NodeOps.hasTextContains(nodes, "keeps stopping")
                    || NodeOps.hasTextContains(nodes, "has stopped")
                    || NodeOps.hasTextContains(nodes, "无响应")
                    || NodeOps.hasTextContains(nodes, "已停止运行")
                    || NodeOps.hasTextContains(nodes, "Close app")
                    || NodeOps.hasTextContains(nodes, "关闭应用")) {
                return 3;
            }
            return 4;
        }
        if (NodeOps.hasRidContaining(nodes, "sub_screen_delete_confirm")
                || NodeOps.hasRidContaining(nodes, "sub_screen_delete_title")) {
            return 2;
        }
        if (NodeOps.hasExactText(nodes, "Delete") && NodeOps.hasExactText(nodes, "Cancel")) {
            return 2;
        }
        if (NodeOps.hasExactText(nodes, "删除") && NodeOps.hasExactText(nodes, "取消")) {
            return 2;
        }
        return 0;
    }

    static void registerDialog() {
        String sig;
        if (sLastPage != null) {
            sig = Integer.toHexString(sLastPage.hashCode());
        } else {
            sig = "0";
        }
        if (sDlgSig != null && sDlgSig.equals(sig)) {
            sDlgCount++;
        } else {
            sDlgSig = sig;
            sDlgCount = 1;
        }
        HashSet<String> seen = sDlgSeen;
        if (!seen.contains(sig)) {
            seen.add(sig);
        }
    }

    static void appendDialogEvent(int type, String action, int ok) {
        StringBuilder sb = new StringBuilder();
        if (sDlgLogN > 0) {
            sb.append(',');
        }
        sb.append("{\"step\":").append(sCurStep)
                .append(",\"type\":\"").append(dialogTypeName(type))
                .append("\",\"pkg\":\"").append(sRootPkg)
                .append("\",\"sig\":\"").append(sDlgSig)
                .append("\",\"pageId\":").append(sCurPageId)
                .append(",\"count\":").append(sDlgCount)
                .append(",\"action\":\"").append(action)
                .append("\",\"ok\":").append(ok)
                .append('}');
        sDlgLog.append(sb);
        sDlgLogN++;
    }
}
