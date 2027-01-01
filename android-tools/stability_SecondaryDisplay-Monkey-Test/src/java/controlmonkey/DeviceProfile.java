package controlmonkey;

import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.util.Properties;
import java.util.regex.Pattern;

/**
 * Device/display/package parameters. Defaults match MLY-LX2 (built-in profile "mly_lx2");
 * a .properties file can be passed via --profile=<path>, and --display-id / --camera-pkg
 * provide high-frequency CLI overrides.
 */
final class DeviceProfile {
    static final String DEFAULT_PROFILE = "mly_lx2";
    static final int DEFAULT_WIDTH = 296;
    static final int DEFAULT_HEIGHT = 240;

    String profileName = DEFAULT_PROFILE;
    int displayId = 2;
    int width = DEFAULT_WIDTH;
    int height = DEFAULT_HEIGHT;
    String cameraPkg = "com.myos.camera";
    String shellPkg = "com.android.externaldisplay";
    String wakeAction = "com.android.externaldisplay.action.REAR_GESTURE_KEY";
    String wakeComponentPkg = "com.android.externaldisplay";
    String wakeComponentClass = "com.android.externaldisplay.secondary.RearGestureKeyReceiver";
    int wakeKeyCode = 49; // KEYCODE_U
    int wakeFlags = 0x11000000;
    String sleepTimeoutSetting = "rear_display_sleep_timeout_sec";
    String fastbotModel = "externaldisplay_d2";
    String fastbotPagePrefix = "d2_";
    int cancelX = 150;
    int cancelY = 120;
    String normalizeRids = "";
    String ignoreTapRids = "com.android.externaldisplay:id/home_time_image,com.android.externaldisplay:id/home_date";
    String ignoreTapDescs = "";
    String ignoreTapRegex = "(?i)Battery [0-9]+ percent";
    String ignoreAllRids = "";
    String ignoreAllDescs = "";
    String ignoreAllRegex = "";
    private String cachedTapRegexSource;
    private Pattern[] cachedTapRegex;
    private String cachedAllRegexSource;
    private Pattern[] cachedAllRegex;
    private String cachedNormRidsSrc;
    private String[] cachedNormRids;
    private String cachedTapRidsSrc;
    private String[] cachedTapRids;
    private String cachedAllRidsSrc;
    private String[] cachedAllRids;
    private String cachedTapDescsSrc;
    private String[] cachedTapDescs;
    private String cachedAllDescsSrc;
    private String[] cachedAllDescs;

    static DeviceProfile load(String spec) {
        DeviceProfile profile = new DeviceProfile();
        if (spec == null || spec.length() == 0 || DEFAULT_PROFILE.equals(spec)) {
            return profile;
        }
        File file = new File(spec);
        if (!file.isFile()) {
            throw new IllegalArgumentException("profile not found: " + spec);
        }
        Properties props = new Properties();
        try {
            InputStream in = new FileInputStream(file);
            try {
                props.load(in);
            } finally {
                in.close();
            }
        } catch (Exception e) {
            throw new IllegalArgumentException("cannot read profile: " + spec + " (" + e + ")");
        }
        profile.profileName = spec;
        applyProperties(profile, props);
        profile.validate();
        return profile;
    }

    static void applyProperties(DeviceProfile profile, Properties props) {
        if (props.containsKey("display.id")) {
            profile.displayId = intProp(props, "display.id");
        }
        if (props.containsKey("display.width")) {
            profile.width = intProp(props, "display.width");
        }
        if (props.containsKey("display.height")) {
            profile.height = intProp(props, "display.height");
        }
        if (props.containsKey("camera.pkg")) {
            profile.cameraPkg = props.getProperty("camera.pkg").trim();
        }
        if (props.containsKey("shell.pkg")) {
            profile.shellPkg = props.getProperty("shell.pkg").trim();
        }
        if (props.containsKey("wake.action")) {
            profile.wakeAction = props.getProperty("wake.action").trim();
        }
        if (props.containsKey("wake.component.pkg")) {
            profile.wakeComponentPkg = props.getProperty("wake.component.pkg").trim();
        }
        if (props.containsKey("wake.component.class")) {
            profile.wakeComponentClass = props.getProperty("wake.component.class").trim();
        }
        if (props.containsKey("wake.keycode")) {
            profile.wakeKeyCode = intProp(props, "wake.keycode");
        }
        if (props.containsKey("wake.flags")) {
            profile.wakeFlags = decodeInt(props.getProperty("wake.flags").trim(), "wake.flags");
        }
        if (props.containsKey("sleep.timeout.setting")) {
            profile.sleepTimeoutSetting = props.getProperty("sleep.timeout.setting").trim();
        }
        if (props.containsKey("fastbot.model")) {
            profile.fastbotModel = props.getProperty("fastbot.model").trim();
        }
        if (props.containsKey("fastbot.page.prefix")) {
            profile.fastbotPagePrefix = props.getProperty("fastbot.page.prefix").trim();
        }
        if (props.containsKey("cancel.x")) {
            profile.cancelX = intProp(props, "cancel.x");
        }
        if (props.containsKey("cancel.y")) {
            profile.cancelY = intProp(props, "cancel.y");
        }
        if (props.containsKey("normalize.rid")) {
            profile.normalizeRids = props.getProperty("normalize.rid").trim();
        }
        if (props.containsKey("ignore.tap.rid")) {
            profile.ignoreTapRids = props.getProperty("ignore.tap.rid").trim();
        }
        if (props.containsKey("ignore.tap.desc")) {
            profile.ignoreTapDescs = props.getProperty("ignore.tap.desc").trim();
        }
        if (props.containsKey("ignore.tap.regex")) {
            profile.ignoreTapRegex = props.getProperty("ignore.tap.regex").trim();
        }
        if (props.containsKey("ignore.all.rid")) {
            profile.ignoreAllRids = props.getProperty("ignore.all.rid").trim();
        }
        if (props.containsKey("ignore.all.desc")) {
            profile.ignoreAllDescs = props.getProperty("ignore.all.desc").trim();
        }
        if (props.containsKey("ignore.all.regex")) {
            profile.ignoreAllRegex = props.getProperty("ignore.all.regex").trim();
        }
    }

    void applyOverrides(int displayIdOverride, String cameraPkgOverride) {
        if (displayIdOverride >= 0) {
            displayId = displayIdOverride;
        }
        if (cameraPkgOverride != null && cameraPkgOverride.trim().length() > 0) {
            cameraPkg = cameraPkgOverride.trim();
        }
        validate();
    }

    void validate() {
        if (displayId < 0) {
            throw new IllegalArgumentException("invalid display.id: " + displayId);
        }
        if (width <= 0 || height <= 0) {
            throw new IllegalArgumentException("invalid display size: " + width + "x" + height);
        }
        if (cameraPkg.length() == 0 || shellPkg.length() == 0) {
            throw new IllegalArgumentException("camera.pkg/shell.pkg must be non-empty");
        }
        if (wakeAction.length() == 0) {
            throw new IllegalArgumentException("wake.action must be non-empty");
        }
        if (wakeComponentPkg.length() == 0 || wakeComponentClass.length() == 0) {
            throw new IllegalArgumentException("wake.component.pkg/class must be non-empty");
        }
        if (cancelX < 0 || cancelY < 0) {
            throw new IllegalArgumentException("cancel.x/y must be >= 0");
        }
        if (fastbotModel.length() == 0 || fastbotPagePrefix.length() == 0) {
            throw new IllegalArgumentException("fastbot.model/page.prefix must be non-empty");
        }
        validateRegex("ignore.tap.regex", ignoreTapRegex);
        validateRegex("ignore.all.regex", ignoreAllRegex);
    }

    boolean shouldNormalizeRid(String rid) {
        if (rid == null || rid.length() == 0 || normalizeRids == null || normalizeRids.length() == 0) {
            return false;
        }
        if (cachedNormRidsSrc == null || !cachedNormRidsSrc.equals(normalizeRids)) {
            cachedNormRids = splitCsv(normalizeRids);
            cachedNormRidsSrc = normalizeRids;
        }
        for (int i = 0; i < cachedNormRids.length; i++) {
            if (cachedNormRids[i].equals(rid)) {
                return true;
            }
        }
        return false;
    }

    boolean isTapBlocked(String rid, String text, String desc) {
        return listExactContains(ignoreTapRids, rid, true)
                || descExactContains(ignoreTapDescs, text, desc, true)
                || regexMatches(ignoreTapRegex, text, desc, true);
    }

    boolean isAllIgnored(String rid, String text, String desc) {
        return listExactContains(ignoreAllRids, rid, false)
                || descExactContains(ignoreAllDescs, text, desc, false)
                || regexMatches(ignoreAllRegex, text, desc, false);
    }

    private boolean listExactContains(String csv, String value, boolean tap) {
        if (csv == null || csv.length() == 0 || value == null || value.length() == 0) {
            return false;
        }
        String[] parts;
        if (tap) {
            if (cachedTapRidsSrc == null || !cachedTapRidsSrc.equals(csv)) {
                cachedTapRids = splitCsv(csv);
                cachedTapRidsSrc = csv;
            }
            parts = cachedTapRids;
        } else {
            if (cachedAllRidsSrc == null || !cachedAllRidsSrc.equals(csv)) {
                cachedAllRids = splitCsv(csv);
                cachedAllRidsSrc = csv;
            }
            parts = cachedAllRids;
        }
        for (int i = 0; i < parts.length; i++) {
            if (parts[i].equals(value)) {
                return true;
            }
        }
        return false;
    }

    private boolean descExactContains(String csv, String text, String desc, boolean tap) {
        if (csv == null || csv.length() == 0) {
            return false;
        }
        String[] parts;
        if (tap) {
            if (cachedTapDescsSrc == null || !cachedTapDescsSrc.equals(csv)) {
                cachedTapDescs = splitCsv(csv);
                cachedTapDescsSrc = csv;
            }
            parts = cachedTapDescs;
        } else {
            if (cachedAllDescsSrc == null || !cachedAllDescsSrc.equals(csv)) {
                cachedAllDescs = splitCsv(csv);
                cachedAllDescsSrc = csv;
            }
            parts = cachedAllDescs;
        }
        String t = text == null ? "" : text;
        String d = desc == null ? "" : desc;
        for (int i = 0; i < parts.length; i++) {
            if (parts[i].equalsIgnoreCase(t) || parts[i].equalsIgnoreCase(d)) {
                return true;
            }
        }
        return false;
    }

    private static String[] splitCsv(String csv) {
        String[] raw = csv.split(",");
        java.util.ArrayList<String> out = new java.util.ArrayList<String>();
        for (int i = 0; i < raw.length; i++) {
            String p = raw[i].trim();
            if (p.length() > 0) {
                out.add(p);
            }
        }
        return out.toArray(new String[0]);
    }

    private boolean regexMatches(String semicolonSource, String text, String desc, boolean tap) {
        Pattern[] patterns;
        if (tap) {
            if (cachedTapRegexSource == null || !cachedTapRegexSource.equals(semicolonSource)) {
                cachedTapRegex = compileSemicolon(semicolonSource);
                cachedTapRegexSource = semicolonSource;
            }
            patterns = cachedTapRegex;
        } else {
            if (cachedAllRegexSource == null || !cachedAllRegexSource.equals(semicolonSource)) {
                cachedAllRegex = compileSemicolon(semicolonSource);
                cachedAllRegexSource = semicolonSource;
            }
            patterns = cachedAllRegex;
        }
        if (patterns == null) {
            return false;
        }
        String t = text == null ? "" : text;
        String d = desc == null ? "" : desc;
        for (int i = 0; i < patterns.length; i++) {
            if (patterns[i].matcher(t).find() || patterns[i].matcher(d).find()) {
                return true;
            }
        }
        return false;
    }

    private static Pattern[] compileSemicolon(String source) {
        if (source == null || source.trim().length() == 0) {
            return null;
        }
        String[] parts = source.split(";");
        java.util.ArrayList<Pattern> out = new java.util.ArrayList<Pattern>();
        for (int i = 0; i < parts.length; i++) {
            String p = parts[i].trim();
            if (p.length() > 0) {
                out.add(Pattern.compile(p));
            }
        }
        return out.toArray(new Pattern[0]);
    }

    private static void validateRegex(String key, String source) {
        if (source == null || source.trim().length() == 0) {
            return;
        }
        String[] parts = source.split(";");
        for (int i = 0; i < parts.length; i++) {
            String p = parts[i].trim();
            if (p.length() == 0) {
                continue;
            }
            try {
                Pattern.compile(p);
            } catch (Exception e) {
                throw new IllegalArgumentException("invalid regex for " + key + ": " + p);
            }
        }
    }

    private static int intProp(Properties props, String key) {
        return parseInt(props.getProperty(key), key);
    }

    private static int parseInt(String value, String key) {
        try {
            return Integer.parseInt(value.trim());
        } catch (Exception e) {
            throw new IllegalArgumentException("invalid integer for " + key + ": " + value);
        }
    }

    private static int decodeInt(String value, String key) {
        try {
            long v;
            String s = value;
            int sign = 1;
            if (s.startsWith("-")) {
                sign = -1;
                s = s.substring(1);
            }
            if (s.startsWith("0x") || s.startsWith("0X")) {
                v = Long.parseLong(s.substring(2), 16);
            } else {
                v = Long.parseLong(s);
            }
            return (int) (sign * v);
        } catch (Exception e) {
            throw new IllegalArgumentException("invalid integer for " + key + ": " + value);
        }
    }
}
