package controlmonkey;

import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.util.Properties;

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
