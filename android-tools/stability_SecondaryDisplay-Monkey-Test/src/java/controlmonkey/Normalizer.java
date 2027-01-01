package controlmonkey;

import java.util.regex.Pattern;

/** Conservative dynamic-text normalization and stable node signature helpers (pure). */
final class Normalizer {
    private static final Pattern BATTERY = Pattern.compile("(?i)battery\\s+\\d{1,3}\\s*percent");
    private static final Pattern PERCENT = Pattern.compile("\\b\\d{1,3}\\s*%");
    private static final Pattern TIME = Pattern.compile("\\b\\d{1,2}:\\d{2}(?::\\d{2})?\\s*(?:[AaPp][Mm])?\\b");
    private static final String MONTH =
            "(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?"
            + "|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\\.?";
    private static final String WEEKDAY =
            "(?:mon(?:day)?|tue(?:sday)?|wed(?:nesday)?|thu(?:rsday)?|fri(?:day)?"
            + "|sat(?:urday)?|sun(?:day)?)\\.?,?";
    private static final Pattern WEEKDAY_DATE = Pattern.compile(
            "(?i)\\b" + WEEKDAY + "\\s+" + MONTH + "\\s+\\d{1,2}\\b");
    private static final Pattern ISO_DATE = Pattern.compile("\\b\\d{4}-\\d{2}-\\d{2}\\b");
    private static final Pattern MONTH_DAY = Pattern.compile(
            "(?i)\\b" + MONTH + "\\s+\\d{1,2}\\b");

    private Normalizer() {
    }

    /** Normalizes deterministic dynamic text patterns; leaves semantic labels untouched. */
    static String normalizeText(String s) {
        if (s == null || s.length() == 0) {
            return "";
        }
        String t = BATTERY.matcher(s).replaceAll("Battery # percent");
        t = PERCENT.matcher(t).replaceAll("#%");
        t = TIME.matcher(t).replaceAll("#time");
        t = WEEKDAY_DATE.matcher(t).replaceAll("#date");
        t = ISO_DATE.matcher(t).replaceAll("#date");
        t = MONTH_DAY.matcher(t).replaceAll("#date");
        return Util.norm(t);
    }

    /** Fills derived normalized fields; raw text/desc and raw sig stay untouched. */
    static void fillNode(NodeInfo n, DeviceProfile profile, boolean enabled) {
        if (n == null) {
            return;
        }
        String rawText = n.text == null ? "" : n.text;
        String rawDesc = n.desc == null ? "" : n.desc;
        String rid = n.rid == null ? "" : n.rid;
        if (enabled) {
            n.normText = normalizeText(rawText);
            n.normDesc = normalizeText(rawDesc);
            if (profile != null && profile.shouldNormalizeRid(rid)) {
                if (rawText.length() > 0) {
                    n.normText = "#dynamic";
                }
                if (rawDesc.length() > 0) {
                    n.normDesc = "#dynamic";
                }
            }
        } else {
            // Legacy behavior fallback: norm text (old Util.norm), raw desc.
            n.normText = Util.norm(rawText);
            n.normDesc = rawDesc;
        }
        n.stableSig = n.cls + "#" + n.normText + "#" + n.normDesc + "#" + rid;
        n.legacySig = n.cls + "#" + Util.norm(rawText) + "#" + rawDesc + "#" + rid;
        n.sig = n.cls + "#" + rawText + "#" + rawDesc + "#" + rid;
    }

    static String stableSig(String cls, String normText, String normDesc, String rid) {
        return (cls == null ? "" : cls) + "#" + (normText == null ? "" : normText)
                + "#" + (normDesc == null ? "" : normDesc) + "#" + (rid == null ? "" : rid);
    }
}
