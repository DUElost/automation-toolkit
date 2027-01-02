package controlmonkey;

/**
 * Pure counters for the optional Fastbot decision layer: returned Operate types,
 * targets/hit classification and fallback reasons. Never touches Fastbot classes.
 */
final class FastbotStats {
    static int calls;
    static int returned;
    static int handled;
    static int blocked;
    static int noAction;
    static int unsupported;
    static int errors;
    static int actClick;
    static int actLongClick;
    static int actScroll;
    static int actBack;
    static int actNop;
    static int actFuzz;
    static int actOther;
    static int pointNode;
    static int pointRid;
    static int pointDesc;
    static int pointCls;
    static int pointMiss;
    static int opTargetSeen;
    static int opAidSeen;

    private FastbotStats() {
    }

    static void reset() {
        calls = 0;
        returned = 0;
        handled = 0;
        blocked = 0;
        noAction = 0;
        unsupported = 0;
        errors = 0;
        actClick = 0;
        actLongClick = 0;
        actScroll = 0;
        actBack = 0;
        actNop = 0;
        actFuzz = 0;
        actOther = 0;
        pointNode = 0;
        pointRid = 0;
        pointDesc = 0;
        pointCls = 0;
        pointMiss = 0;
        opTargetSeen = 0;
        opAidSeen = 0;
    }

    static void recordCall() {
        calls++;
    }

    static void recordReturned(String actName) {
        returned++;
        if ("CLICK".equals(actName) || "FEED".equals(actName)) {
            actClick++;
        } else if ("LONG_CLICK".equals(actName)) {
            actLongClick++;
        } else if (actName != null && actName.startsWith("SCROLL_")) {
            actScroll++;
        } else if ("BACK".equals(actName)) {
            actBack++;
        } else if ("NOP".equals(actName)) {
            actNop++;
        } else if ("FUZZ".equals(actName)) {
            actFuzz++;
        } else {
            actOther++;
        }
    }

    static void recordHandled() {
        handled++;
    }

    static void recordBlocked() {
        blocked++;
    }

    static void recordNoAction() {
        noAction++;
    }

    static void recordUnsupported() {
        unsupported++;
    }

    static void recordError() {
        errors++;
    }

    /** Record the node hit (or miss) for an executed point action (CLICK/LONG_CLICK). */
    static void recordPointTarget(NodeInfo node) {
        if (node == null) {
            pointMiss++;
            return;
        }
        pointNode++;
        if (node.rid != null && node.rid.length() > 0) {
            pointRid++;
        } else if (node.desc != null && node.desc.length() > 0) {
            pointDesc++;
        } else if (node.cls != null && node.cls.length() > 0) {
            pointCls++;
        }
    }

    static void recordOperate(String target, String aid) {
        if (target != null && target.length() > 0) {
            opTargetSeen++;
        }
        if (aid != null && aid.length() > 0) {
            opAidSeen++;
        }
    }

    static int fallback() {
        return calls - handled;
    }

    static String json() {
        StringBuilder sb = new StringBuilder();
        sb.append("{\"calls\":").append(calls)
                .append(",\"returned\":").append(returned)
                .append(",\"handled\":").append(handled)
                .append(",\"fallback\":").append(fallback())
                .append(",\"blocked\":").append(blocked)
                .append(",\"noAction\":").append(noAction)
                .append(",\"unsupported\":").append(unsupported)
                .append(",\"errors\":").append(errors)
                .append(",\"actions\":{\"click\":").append(actClick)
                .append(",\"longClick\":").append(actLongClick)
                .append(",\"scroll\":").append(actScroll)
                .append(",\"back\":").append(actBack)
                .append(",\"nop\":").append(actNop)
                .append(",\"fuzz\":").append(actFuzz)
                .append(",\"other\":").append(actOther)
                .append("},\"hits\":{\"node\":").append(pointNode)
                .append(",\"rid\":").append(pointRid)
                .append(",\"desc\":").append(pointDesc)
                .append(",\"cls\":").append(pointCls)
                .append(",\"miss\":").append(pointMiss)
                .append("},\"operate\":{\"targetSeen\":").append(opTargetSeen)
                .append(",\"aidSeen\":").append(opAidSeen)
                .append("}}");
        return sb.toString();
    }

    static String summaryLine() {
        return "[ControlMonkey] FASTBOT_STATS calls=" + calls
                + " returned=" + returned
                + " handled=" + handled
                + " fallback=" + fallback()
                + " blocked=" + blocked
                + " noAction=" + noAction
                + " unsupported=" + unsupported
                + " errors=" + errors
                + " click=" + actClick
                + " longClick=" + actLongClick
                + " scroll=" + actScroll
                + " back=" + actBack
                + " nop=" + actNop
                + " fuzz=" + actFuzz
                + " other=" + actOther
                + " hitNode=" + pointNode
                + " hitRid=" + pointRid
                + " hitDesc=" + pointDesc
                + " hitCls=" + pointCls
                + " pointMiss=" + pointMiss
                + " opTarget=" + opTargetSeen
                + " opAid=" + opAidSeen;
    }
}
