package controlmonkey;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;

/** Scenario catalog (.json) parser/validator. */
final class ScenarioCatalog {
    static final int DEFAULT_TIMEOUT_MS = 3000;
    static final int DEFAULT_HOLD_MS = 1500;

    static final class Scenario {
        String id = "";
        String description = "";
        ArrayList<String> inject = new ArrayList<String>();
        ArrayList<String> cleanup = new ArrayList<String>();
        ArrayList<String> observe = new ArrayList<String>();
        int timeoutMs = DEFAULT_TIMEOUT_MS;
        int holdMs = DEFAULT_HOLD_MS;
        boolean expectRecovery = true;
        ArrayList<String> modes = new ArrayList<String>();

        boolean supportsMode(String mode) {
            return modes == null || modes.isEmpty() || modes.contains(mode);
        }
    }

    private ScenarioCatalog() {
    }

    static ArrayList<Scenario> load(String path) {
        String text = Artifacts.readText(path);
        if (text == null) {
            throw new IllegalArgumentException("scenario catalog not readable: " + path);
        }
        return parse(text);
    }

    static ArrayList<Scenario> parse(String json) {
        Object root = Json.parse(json);
        List<Object> list;
        if (root instanceof List) {
            list = Json.arr(root);
        } else {
            Map<String, Object> m = Json.obj(root);
            Object s = m.get("scenarios");
            if (s == null) {
                throw new IllegalArgumentException("scenario catalog missing scenarios");
            }
            list = Json.arr(s);
        }
        if (list.isEmpty()) {
            throw new IllegalArgumentException("scenario catalog is empty");
        }
        ArrayList<Scenario> out = new ArrayList<Scenario>();
        HashSet<String> ids = new HashSet<String>();
        for (int i = 0; i < list.size(); i++) {
            Map<String, Object> m = Json.obj(list.get(i));
            Scenario sc = new Scenario();
            sc.id = Json.str(m, "id", "").trim();
            if (sc.id.length() == 0) {
                throw new IllegalArgumentException("scenario[" + i + "] missing id");
            }
            if (!ids.add(sc.id)) {
                throw new IllegalArgumentException("duplicate scenario id: " + sc.id);
            }
            sc.description = Json.str(m, "description", "");
            sc.inject = stringList(m, "inject", sc.id, true);
            sc.observe = stringList(m, "observe", sc.id, true);
            sc.cleanup = stringList(m, "cleanup", sc.id, false);
            sc.timeoutMs = Json.integer(m, "timeout_ms", DEFAULT_TIMEOUT_MS);
            sc.holdMs = Json.integer(m, "hold_ms", DEFAULT_HOLD_MS);
            sc.expectRecovery = Json.bool(m, "expect_recovery", true);
            sc.modes = stringList(m, "modes", sc.id, false);
            for (int k = 0; k < sc.modes.size(); k++) {
                String mode = sc.modes.get(k);
                if (!mode.equals("solo") && !mode.equals("concurrent")) {
                    throw new IllegalArgumentException(sc.id + ": invalid mode: " + mode);
                }
            }
            if (sc.timeoutMs <= 0) {
                throw new IllegalArgumentException(sc.id + ": timeout_ms must be > 0");
            }
            if (sc.holdMs < 0) {
                throw new IllegalArgumentException(sc.id + ": hold_ms must be >= 0");
            }
            for (int k = 0; k < sc.inject.size(); k++) {
                if (!ScenarioJudge.isValidCommand(sc.inject.get(k))) {
                    throw new IllegalArgumentException(sc.id + ": invalid inject command: " + sc.inject.get(k));
                }
            }
            for (int k = 0; k < sc.cleanup.size(); k++) {
                if (!ScenarioJudge.isValidCommand(sc.cleanup.get(k))) {
                    throw new IllegalArgumentException(sc.id + ": invalid cleanup command: " + sc.cleanup.get(k));
                }
            }
            for (int k = 0; k < sc.observe.size(); k++) {
                if (!ScenarioJudge.isValidPredicate(sc.observe.get(k))) {
                    throw new IllegalArgumentException(sc.id + ": invalid observe predicate: " + sc.observe.get(k));
                }
            }
            out.add(sc);
        }
        return out;
    }

    static ArrayList<Scenario> filterMode(List<Scenario> all, String mode) {
        ArrayList<Scenario> out = new ArrayList<Scenario>();
        for (int i = 0; i < all.size(); i++) {
            if (all.get(i).supportsMode(mode)) {
                out.add(all.get(i));
            }
        }
        return out;
    }

    static ArrayList<Scenario> filter(List<Scenario> all, String idsCsv) {
        if (idsCsv == null || idsCsv.trim().length() == 0) {
            return new ArrayList<Scenario>(all);
        }
        ArrayList<Scenario> out = new ArrayList<Scenario>();
        String[] parts = idsCsv.split(",");
        for (int i = 0; i < parts.length; i++) {
            String id = parts[i].trim();
            if (id.length() == 0) {
                continue;
            }
            Scenario found = null;
            for (int k = 0; k < all.size(); k++) {
                if (all.get(k).id.equals(id)) {
                    found = all.get(k);
                    break;
                }
            }
            if (found == null) {
                throw new IllegalArgumentException("unknown scenario id: " + id);
            }
            out.add(found);
        }
        if (out.isEmpty()) {
            throw new IllegalArgumentException("scenario filter matched nothing");
        }
        return out;
    }

    private static ArrayList<String> stringList(Map<String, Object> m, String key,
                                                String id, boolean required) {
        Object v = m.get(key);
        ArrayList<String> out = new ArrayList<String>();
        if (v == null) {
            if (required) {
                throw new IllegalArgumentException(id + ": missing " + key);
            }
            return out;
        }
        if (v instanceof String) {
            out.add((String) v);
        } else {
            List<Object> arr = Json.arr(v);
            for (int i = 0; i < arr.size(); i++) {
                Object e = arr.get(i);
                if (!(e instanceof String)) {
                    throw new IllegalArgumentException(id + ": " + key + "[" + i + "] must be string");
                }
                out.add((String) e);
            }
        }
        if (required && out.isEmpty()) {
            throw new IllegalArgumentException(id + ": " + key + " must not be empty");
        }
        return out;
    }
}
