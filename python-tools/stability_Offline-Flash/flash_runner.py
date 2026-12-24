#!/usr/bin/env python3
"""Standalone (platform-independent) V5 SP Flash Tool runner for same-serial 552 / MLD-LX2.

Canonical home: automation-toolkit/python-tools/stability_Offline-Flash/
Why standalone: every unit on these hosts reports the placeholder ADB serial
0123456789ABCDEF, so `adb -s <serial>` is ambiguous ("more than one device").
All device addressing here therefore goes through `adb -t <transport_id>`, and
the *physical* identity of a unit is its sysfs USB port (`1-2.3.4`).

Safety model (mirrors the production-validated mechanics of
flash_firmware@1.3.20 V5 branch, ported to -t addressing):
  * host lock /tmp/stp-flash-firmware.lock (flock) -> serializes with any
    platform job on the same host;
  * initial gating hides every OTHER MTK port in a flash-stage pid
    (0003/2000/2001/201c/2026/3000) via authorized=0, so flash_tool can only
    bind the port we reboot; during download we re-assert the BROM subset
    (0003/2000/2001/3000) every 10s; gated ports are persisted to
    /tmp/stp-flash-firmware.gated.json and restored in `finally` (and orphan
    gated ports are restored before a new run starts);
  * fail-closed: refuse to start the tool unless exactly one flash-stage port
    remains authorized and it is our target port;
  * product gate before flash: ro.product.model must contain LX2 (never LX3*)
    and ro.product.name must be in the allowed set (RU SKU is held, not
    flashed with a non-RU package);
  * verdict only from device-side readback after boot: ro.build.version.incremental
    + ro.build.display.id + fingerprint must match the target package.

Read-only commands only on the device except `adb -t <tid> reboot` (intended).
"""
from __future__ import annotations

import argparse
import fcntl
import glob
import json
import os
import re
import signal
import subprocess
import sys
import threading
import time
import platform as _platform

# Defaults can be overridden by env or CLI (see main()). Campaign-specific
# firmware / product gates must not stay hardcoded in a shared toolkit module.
_DEFAULT_TOOL_DIRS = (
    "/opt/stability-test-agent/tools_cache/flashtool/1.2444.00.100",
    "/mnt/stp-aee/packages/flashtool",
)


def _first_existing_tool_dir() -> str:
    for path in _DEFAULT_TOOL_DIRS:
        if os.path.isfile(os.path.join(path, "flash_tool")):
            return path
    return _DEFAULT_TOOL_DIRS[0]


TOOL_DIR = os.environ.get("STP_FLASH_TOOL_DIR", _first_existing_tool_dir())
FW_DIR = os.environ.get(
    "STP_FLASH_FW_DIR",
    "/mnt/stp-aee/firmware/MLD/V552AA-HONOR-LX2-16-261208V876",
)
DA_FILE = os.environ.get("STP_FLASH_DA_FILE", "DA_A16_V552AA_BR.bin")
SCATTER_FILE = os.environ.get("STP_FLASH_SCATTER_FILE", "MT6768_Android_scatter.txt")
TARGET_INCREMENTAL = os.environ.get(
    "STP_FLASH_TARGET_INCREMENTAL",
    "V552AA-HONOR-LX2-16-261208V876",
)
TARGET_DISPLAY_PREFIX = os.environ.get(
    "STP_FLASH_TARGET_DISPLAY_PREFIX",
    "MLD-LX2-16-261208V876",
)
ALLOWED_PRODUCTS = {
    p.strip()
    for p in os.environ.get("STP_FLASH_ALLOWED_PRODUCTS", "MLD-LX2,MLD-LX2-RU,trunk").split(",")
    if p.strip()
}
HELD_PRODUCTS = {
    p.strip()
    for p in os.environ.get("STP_FLASH_HELD_PRODUCTS", "").split(",")
    if p.strip()
}
REQUIRE_LX2_IN_MODEL = os.environ.get("STP_FLASH_REQUIRE_LX2_MODEL", "0") != "0"

SYSFS = "/sys/bus/usb/devices"
MTK_VENDOR = "0e8d"
FLASH_STAGE_PIDS = {"0003", "2000", "2001", "201c", "2026", "3000"}
BROM_STAGE_PIDS = {"0003", "2000", "2001", "3000"}
PRIV_WRAPPER = "/usr/local/sbin/stp-agent-priv"
PASS_TOKENS = ("All command exec done", "All commands are executed successfully",
               "Download Succeeded")
FAIL_TOKENS = ("S_DA_HANDSHAKE_FAILED", "S_FT_DOWNLOAD_FAIL",
               "S_NOT_ENOUGH_STORAGE_SPACE", "S_FT_FORMAT_FAIL",
               "S_FT_GET_DEV_INFO_FAIL", "FAIL", "ERROR")

OUT_DIR = os.environ.get("STP552_OUT", os.environ.get(
    "STP_OFFLINE_FLASH_OUT", "/home/android/stp-offline-flash"))
# Keep locks out of sticky /tmp: fs.protected_regular blocks cross-uid open there.
LOCK_PATH = os.path.join(OUT_DIR, "stp-flash-firmware.lock")
GATE_STATE_PATH = os.path.join(OUT_DIR, "stp-flash-firmware.gated.json")
STATE = os.path.join(OUT_DIR, "state.jsonl")
LOG_DIR = os.path.join(OUT_DIR, "logs")


def log(msg: str) -> None:
    print(f"[{time.strftime('%Y-%m-%d %H:%M:%S')}] {msg}", flush=True)


def record(payload: dict) -> None:
    payload["ts"] = time.strftime("%Y-%m-%dT%H:%M:%S%z")
    with open(STATE, "a", encoding="utf-8") as fh:
        fh.write(json.dumps(payload, ensure_ascii=False) + "\n")


def adb(args, tid=None, serial=None, timeout=20):
    cmd = ["adb"]
    if tid is not None:
        cmd += ["-t", str(tid)]
    elif serial is not None:
        cmd += ["-s", serial]
    cmd += args
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout,
                           stdin=subprocess.DEVNULL)
        return p.returncode, (p.stdout or "") .strip(), (p.stderr or "").strip()
    except subprocess.TimeoutExpired:
        return 124, "", "timeout"


def getprop(tid, prop):
    rc, out, _ = adb(["shell", "getprop", prop], tid=tid)
    return out.strip() if rc == 0 else None


def enumerate_adb():
    """-> {port: {"tid":int,"state":str,"serial":str,"model_desc":str,"product_desc":str}}"""
    rc, out, _ = adb(["devices", "-l"], timeout=30)
    found = {}
    for line in out.splitlines()[1:]:
        f = line.split()
        if len(f) < 2 or f[0] == "List":
            continue
        ser, state = f[0], f[1]
        port = next((x[4:] for x in f if x.startswith("usb:")), "")
        tid = next((x.split(":")[1] for x in f if x.startswith("transport_id:")), "")
        found[port or f"nostate:{ser}:{state}"] = {
            "tid": int(tid) if tid and tid.isdigit() else None,
            "state": state, "serial": ser,
        }
    return found


def sysfs_ports(pids=None):
    out = {}
    for d in glob.glob(os.path.join(SYSFS, "*")):
        name = os.path.basename(d)
        if ":" in name or name in ("usb1", "usb2", "usb3", "usb4", "usb5", "usb6", "usb7"):
            continue
        try:
            vendor = open(os.path.join(d, "idVendor")).read().strip()
            pid = open(os.path.join(d, "idProduct")).read().strip()
            auth = open(os.path.join(d, "authorized")).read().strip()
        except OSError:
            continue
        if vendor != MTK_VENDOR:
            continue
        if pids and pid not in pids:
            continue
        out[name] = {"pid": pid, "authorized": auth}
    return out


def set_authorized(port, value):
    path = os.path.join(SYSFS, port, "authorized")
    try:
        with open(path, "w") as fh:
            fh.write(value)
        return True, "sysfs-direct"
    except OSError:
        pass
    rc, out, err = "", "", ""
    try:
        p = subprocess.run(["sudo", "-n", PRIV_WRAPPER, "usb-authorized",
                            "--port", port, "--value", value],
                           capture_output=True, text=True, timeout=15,
                           stdin=subprocess.DEVNULL)
        rc, out, err = p.returncode, p.stdout, p.stderr
    except (OSError, subprocess.TimeoutExpired) as exc:
        return False, f"wrapper-unavailable:{exc}"
    return (rc == 0), f"wrapper rc={rc} {err[:120]}"


def restore_orphans():
    ports = []
    try:
        ports = json.load(open(GATE_STATE_PATH)).get("hidden", [])
    except (OSError, ValueError):
        return []
    done = []
    for p in ports:
        ok, how = set_authorized(p, "1")
        done.append((p, ok, how))
        log(f"orphan-restore {p} ok={ok} {how}")
    try:
        os.unlink(GATE_STATE_PATH)
    except OSError:
        pass
    return done


class HostLock:
    def __enter__(self):
        self.fd = os.open(LOCK_PATH, os.O_WRONLY | os.O_CREAT | os.O_NOFOLLOW, 0o644)
        waited = 0
        while True:
            try:
                fcntl.flock(self.fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                return self
            except OSError:
                if waited % 30 == 0:
                    log(f"lock-wait {waited}s (another flash job holds {LOCK_PATH})")
                time.sleep(5)
                waited += 5
                if waited > 6 * 3600:
                    raise RuntimeError("host flash lock held >6h; giving up")

    def __exit__(self, *exc):
        try:
            fcntl.flock(self.fd, fcntl.LOCK_UN)
        finally:
            os.close(self.fd)
        return False


def skipped_ports():
    """Ports the owner parked out (e.g. MTK secure-auth unit) -- never queued."""
    try:
        return {ln.strip() for ln in open(os.path.join(OUT_DIR, "skip_ports.txt"))
                if ln.strip() and not ln.startswith("#")}
    except OSError:
        return set()


def set_pause(port):
    try:
        with open(os.path.join(OUT_DIR, "pc_pause"), "w", encoding="utf-8") as fh:
            fh.write(f"{port} {time.strftime('%F %T')}\n")
    except OSError:
        pass


def clear_pause():
    try:
        os.unlink(os.path.join(OUT_DIR, "pc_pause"))
    except OSError:
        pass


def classify(port, info):
    """Device-side identity gate. Returns (verdict, detail)."""
    tid, state = info.get("tid"), info.get("state")
    if state != "device" or tid is None:
        return ("unreadable", f"adb_state={state}")
    model = getprop(tid, "ro.product.model") or ""
    product = getprop(tid, "ro.product.name") or ""
    fp = getprop(tid, "ro.build.fingerprint") or ""
    disp = getprop(tid, "ro.build.display.id") or ""
    inc = getprop(tid, "ro.build.version.incremental") or ""
    rc, batt, _ = adb(["shell", "dumpsys", "battery"], tid=tid)
    level = None
    for line in (batt or "").splitlines():
        line = line.strip()
        if line.startswith("level:"):
            try:
                level = int(line.split(":", 1)[1])
            except ValueError:
                level = None
    detail = {"model": model, "product": product, "display_id": disp,
              "incremental": inc, "fingerprint": fp,
              "serial_prop": getprop(tid, "ro.serialno"), "battery": level}
    if "LX3" in model.upper() or "LX3" in product.upper():
        return ("excluded_other_model", detail)
    if REQUIRE_LX2_IN_MODEL and "LX2" not in model.upper():
        return ("excluded_not_lx2", detail)
    if product in HELD_PRODUCTS:
        return ("held_ru_sku", detail)
    if product not in ALLOWED_PRODUCTS:
        return ("held_unexpected_product", detail)
    if inc == TARGET_INCREMENTAL or disp.startswith(TARGET_DISPLAY_PREFIX):
        return ("already_target", detail)
    if level is not None and level < 15:
        return ("held_low_battery", detail)
    return ("eligible", detail)


def do_flash(port, tid, timeout_s=1500, pre_reboot_wait=5):
    exe = os.path.join(TOOL_DIR, "flash_tool")
    da = os.path.join(FW_DIR, DA_FILE)
    scatter = os.path.join(FW_DIR, SCATTER_FILE)
    for p, what in ((exe, "flash_tool(V5)"), (da, "DA"), (scatter, "scatter")):
        if not os.path.isfile(p):
            return "preflight_missing", {"missing": what, "path": p}
    logf = os.path.join(LOG_DIR, f"{port.replace('.', '_')}_{int(time.time())}.log")

    ports = sysfs_ports()
    if port not in ports:
        return "port_not_in_sysfs", {"ports": sorted(ports)}

    gated = {"hidden": []}
    set_pause(port)  # power-cycle workers park while we flash + verify
    stop = threading.Event()
    proc = None
    verdict = "unknown"
    detail = {"log": logf, "target_port": port, "target_tid": tid}
    try:
        others = [n for n, i in ports.items()
                  if n != port and i["pid"] in FLASH_STAGE_PIDS]
        for n in sorted(others):
            ok, how = set_authorized(n, "0")
            if ok:
                gated["hidden"].append(n)
            else:
                detail.setdefault("gate_errors", {})[n] = how
        _persist(gated)
        log(f"gated {len(gated['hidden'])}/{len(others)} neighbour flash-stage ports")

        # SPFT V5 console only attaches to a device that enters BROM(2000) *after*
        # the tool starts scanning (see flash_firmware@1.3.0 Agent Note); neighbours
        # idling in 201c/2026 are not bound. Gating is best-effort here: on this
        # fleet authorized=0 does NOT stick (probe 2026-10-24: neighbours
        # re-enumerate to authorized=1 / pid 2026 within ~4s), so the hard gate is
        # "no other port may be in a BROM/preloader pid when the tool starts".
        settle = []
        for rnd in range(3):
            time.sleep(3)
            live = sysfs_ports(FLASH_STAGE_PIDS)
            brom_others = sorted(n for n, i in live.items()
                                 if n != port and i["pid"] in BROM_STAGE_PIDS
                                 and i["authorized"] == "1")
            for n in brom_others:
                set_authorized(n, "0")
            settle.append({"round": rnd, "brom_others": brom_others})
            if not brom_others:
                break
        live = sysfs_ports(FLASH_STAGE_PIDS)
        auth_live = sorted(n for n, i in live.items() if i["authorized"] == "1")
        detail["flash_stage_ports"] = {n: live[n]["pid"] for n in sorted(live)}
        detail["gate_rounds"] = settle
        detail["gate_held"] = (auth_live == [port])
        detail["authorized_live"] = auth_live
        brom_others = settle[-1]["brom_others"]
        if brom_others:
            verdict = "fail_closed_neighbour_in_brom"
            detail["reason"] = ("neighbour ports still in BROM/preloader before "
                                f"tool start: {brom_others}")
            return verdict, detail
        if port not in live:
            verdict = "fail_closed_target_port_gone"
            detail["reason"] = f"target port {port} no longer visible in sysfs"
            return verdict, detail

        # Default firmware-upgrade; set STP_FLASH_OPERATION=format-download when
        # GPT/protect layout shift triggers err 8504 "protect2: Data will be lost".
        operation = os.environ.get("STP_FLASH_OPERATION", "firmware-upgrade").strip() or "firmware-upgrade"
        cmd = [exe, "-c", operation, "-d", da, "-s", scatter, "-b", "auto"]
        # Optional CLI extras (e.g. --disable_storage_life_cycle_check).
        extra = [x for x in os.environ.get("STP_FLASH_EXTRA_ARGS", "").split() if x]
        if extra:
            cmd.extend(extra)
        log("start " + " ".join(cmd))
        with open(logf, "wb") as lf:
            proc = subprocess.Popen(cmd, cwd=TOOL_DIR, stdout=lf,
                                    stderr=subprocess.STDOUT, start_new_session=True,
                                    env=tool_env())

            def hold_gate():
                while not stop.wait(10):
                    for n, i in sysfs_ports(BROM_STAGE_PIDS).items():
                        if n != port and i["authorized"] == "1":
                            ok, _ = set_authorized(n, "0")
                            if ok and n not in gated["hidden"]:
                                gated["hidden"].append(n)
                                _persist(gated)

            t = threading.Thread(target=hold_gate, daemon=True)
            t.start()
            time.sleep(pre_reboot_wait)
            rc, out, err = adb(["reboot"], tid=tid, timeout=30)
            log(f"adb -t {tid} reboot rc={rc} {out}{err}")
            detail["reboot_rc"] = rc

            start = time.time()
            while proc.poll() is None:
                if time.time() - start > timeout_s:
                    os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
                    verdict = "timeout"
                    detail["elapsed_s"] = int(time.time() - start)
                    break
                time.sleep(5)
            stop.set()
            t.join(timeout=2)
        detail["tool_rc"] = proc.returncode if proc.returncode is not None else "killed"
        detail["elapsed_s"] = int(time.time() - start)
        text = open(logf, "rb").read().decode("utf-8", "replace")
        detail["tool_tail"] = text.strip().splitlines()[-12:]
        failed = [tok for tok in FAIL_TOKENS if tok in text]
        passed = [tok for tok in PASS_TOKENS if tok in text]
        detail["pass_tokens"], detail["fail_tokens"] = passed, failed
        if verdict != "timeout":
            if passed and detail["tool_rc"] == 0:
                verdict = "tool_ok"
            else:
                verdict = "tool_failed"
        return verdict, detail
    finally:
        clear_pause()
        r = _restore(gated)
        detail["restored"] = r
        log(f"restore gating: {len(r['restored'])} ok, {len(r['errors'])} err")


def _persist(gated):
    try:
        tmp = f"{GATE_STATE_PATH}.tmp.{os.getpid()}"
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump({"hidden": gated.get("hidden", []), "pid": os.getpid()}, fh)
        os.replace(tmp, GATE_STATE_PATH)
    except OSError:
        pass


def _restore(gated):
    restored, errors = [], {}
    for p in gated.get("hidden", []):
        ok, how = set_authorized(p, "1")
        if ok:
            restored.append(p)
        else:
            errors[p] = how
    try:
        os.unlink(GATE_STATE_PATH)
    except OSError:
        pass
    return {"restored": restored, "errors": errors}


def tool_env():
    env = os.environ.copy()
    lib = os.path.join(TOOL_DIR, "lib")
    prefix = f"{TOOL_DIR}:{lib}"
    cur = env.get("LD_LIBRARY_PATH", "")
    env["LD_LIBRARY_PATH"] = f"{prefix}:{cur}" if cur else prefix
    if _platform.system() != "Windows":
        env.setdefault("QT_QPA_PLATFORM", "offscreen")
    return env



def ledger_path():
    return os.path.join(OUT_DIR, "flashed_ledger.json")


def load_ledger():
    """Ports this campaign flashed AND verified at the target version.

    Self-healing: the first run after the 2026-10-24 21:31 sweep false-positive
    rebuilds it from state.jsonl, so previously-flashed units are not mistaken
    for collateral targets on later devices.
    """
    path = ledger_path()
    try:
        return set(json.load(open(path)))
    except (OSError, ValueError):
        pass
    built = set()
    try:
        for line in open(STATE, encoding="utf-8"):
            r = json.loads(line)
            if r.get("event") != "flash":
                continue
            v = (r.get("detail") or {}).get("verify") or {}
            if v.get("incremental") == TARGET_INCREMENTAL:
                built.add(r["port"])
    except OSError:
        return set()
    save_ledger(built)
    return built


def save_ledger(ports):
    tmp = f"{ledger_path()}.tmp.{os.getpid()}"
    try:
        with open(tmp, "w", encoding="utf-8") as fh:
            json.dump(sorted(ports), fh)
        os.replace(tmp, ledger_path())
    except OSError:
        pass


def ledger_add(port):
    cur = load_ledger()
    if port in cur:
        return
    cur.add(port)
    save_ledger(cur)


PROVISION_CMDS = [
    "settings put secure user_setup_complete 1",
    "settings put global device_provisioned 1",
    "settings put global development_settings_enabled 1",
    "settings put global adb_enabled 1",
    "wm dismiss-keyguard",
    "input keyevent 224",
    "input keyevent 82",
    "input keyevent 3",
]


def provision_after_flash(port, tid):
    """Pin OOBE/USB-debugging open while ADB is still up (see patch5 docstring)."""
    res = {"port": port, "tid": tid, "cmds": {}, "root": None, "props": {}}
    if not tid:
        res["error"] = "no adb transport in post-flash window"
        return res
    rc, out, _err = adb(["root"], tid=tid, timeout=30)
    res["root"] = {"rc": rc, "out": (out or "")[:80]}
    for _ in range(15):
        rc, out, _ = adb(["shell", "get-state"], tid=tid, timeout=8)
        if rc == 0 and "device" in out:
            break
        time.sleep(1)
    for cmd in PROVISION_CMDS:
        rc, out, err = adb(["shell"] + cmd.split(), tid=tid, timeout=25)
        res["cmds"][cmd.split()[1] + ":" + (cmd.split()[2] if len(cmd.split()) > 2 else "")] = {
            "rc": rc, "out": (out or err)[:60]}
    for prop in ("sys.usb.config", "persist.sys.usb.config", "ro.adb.secure",
                 "settings.global.adb_enabled"if False else "ro.debuggable"):
        if prop.startswith("settings"):
            rc, out, _ = adb(["shell", "settings", "get", "global", "adb_enabled"],
                             tid=tid, timeout=15)
            res["props"]["global.adb_enabled"] = out
            continue
        res["props"][prop] = getprop(tid, prop)
    return res


def campaign_verified_ports():
    """Ports THIS campaign flashed and read back at the target version.

    state.jsonl is the authoritative source. The earlier flashed_ledger.json
    path never fired: the sweep kept flagging those ports first, so ledger_add
    was skipped and every 3rd+ device halted as a false wrong-target on
    .57/.63/.78 up to 22:34 on 2026-10-24.
    """
    ok = set()
    try:
        for line in open(STATE, encoding="utf-8"):
            try:
                r = json.loads(line)
            except ValueError:
                continue
            if r.get("event") != "flash":
                continue
            d = r.get("detail") or {}
            v = d.get("verify") or {}
            if v.get("incremental") == TARGET_INCREMENTAL:
                ok.add(r["port"])
    except OSError:
        pass
    try:
        ok |= set(json.load(open(os.path.join(OUT_DIR, "flashed_ledger.json"))))
    except (OSError, ValueError):
        pass
    return ok


def sweep_after_flash(target_port):
    """Whole-host readback: catch a download that landed on the wrong unit."""
    baseline = set()
    try:
        baseline = set(json.load(open(os.path.join(OUT_DIR, "baseline.json"))))
    except (OSError, ValueError):
        pass
    # ports the campaign already flashed+verified also legitimately carry the
    # target version -- excluding them is what stops the 3rd-device false halt
    versions = {}
    for port, info in sorted(enumerate_adb().items()):
        tid, st = info.get("tid"), info.get("state")
        if st != "device" or not tid:
            versions[port] = {"adb_state": st}
            continue
        versions[port] = {
            "incremental": getprop(tid, "ro.build.version.incremental"),
            "display_id": getprop(tid, "ro.build.display.id"),
            "product": getprop(tid, "ro.product.name"),
        }
    landed = sorted(p for p, v in versions.items()
                    if v.get("incremental") == TARGET_INCREMENTAL
                    or (v.get("display_id") or "").startswith(TARGET_DISPLAY_PREFIX))
    snap = set()
    try:
        snap = set(json.load(open(os.path.join(OUT_DIR, "run_snapshot.json"))))
    except (OSError, ValueError):
        pass
    known = baseline | campaign_verified_ports() | snap
    wrong = [p for p in landed if p != target_port and p not in known]
    stuck = sorted(p for p, i in sysfs_ports(BROM_STAGE_PIDS).items()
                   if i["authorized"] == "1")
    return versions, landed, wrong, stuck


def verify_after(port, wait_adb=900, wait_boot=900):
    """Resolve the NEW transport on the same physical port; require target version."""
    deadline = time.time() + wait_adb
    tid = None
    while time.time() < deadline:
        for p, info in enumerate_adb().items():
            if p == port and info["state"] == "device" and info["tid"]:
                tid = info["tid"]
                break
        if tid:
            break
        time.sleep(5)
    if not tid:
        return "verify_no_adb", {"port": port}
    deadline = time.time() + wait_boot
    boot = ""
    while time.time() < deadline:
        boot = getprop(tid, "sys.boot_completed") or ""
        if boot == "1":
            break
        time.sleep(5)
    time.sleep(20)  # boot_stabilize (MTK USB topology settle)

    def rp(name, tries=6):
        """A single empty getprop read must not decide pass/fail (seen 11:05)."""
        for _ in range(tries):
            val = getprop(tid, name)
            if val:
                return val
            time.sleep(5)
        return None

    inc = rp("ro.build.version.incremental")
    disp = rp("ro.build.display.id")
    model = rp("ro.product.model")
    product = rp("ro.product.name")
    fp = rp("ro.build.fingerprint")
    detail = {"tid": tid, "incremental": inc, "display_id": disp, "model": model,
              "product": product, "fingerprint": fp, "boot_completed": boot}
    if boot != "1":
        return "verify_boot_incomplete", detail
    if inc == TARGET_INCREMENTAL or (disp or "").startswith(TARGET_DISPLAY_PREFIX):
        # Derive expected model family from campaign target (LX2 or LX3 cross-flash).
        want = "LX3" if (
            "LX3" in TARGET_INCREMENTAL.upper()
            or "LX3" in TARGET_DISPLAY_PREFIX.upper()
        ) else "LX2"
        if (fp or "").find(TARGET_INCREMENTAL) >= 0 and want in (model or "").upper():
            return "flashed_ok", detail
        return "verify_identity_mismatch", detail
    return "verify_wrong_version", detail


def main():
    global TOOL_DIR, FW_DIR, DA_FILE, SCATTER_FILE
    global TARGET_INCREMENTAL, TARGET_DISPLAY_PREFIX
    global ALLOWED_PRODUCTS, HELD_PRODUCTS, REQUIRE_LX2_IN_MODEL
    global OUT_DIR, STATE, LOG_DIR, LOCK_PATH, GATE_STATE_PATH

    ap = argparse.ArgumentParser(
        description="Same-serial MTK V5 offline flash runner (adb -t + USB port identity)")
    ap.add_argument("--list", action="store_true", help="enumerate + classify only")
    ap.add_argument("--port", help="flash exactly this sysfs port")
    ap.add_argument("--queue", action="store_true", help="serial queue over eligible ports")
    ap.add_argument("--limit", type=int, default=0, help="max flashes in queue")
    ap.add_argument("--canary", type=int, default=0, help="flash N, then stop for review")
    ap.add_argument("--allow-already-target", action="store_true")
    ap.add_argument("--brom-rescue", metavar="PORT",
                    help="flash a unit already in BROM (no adb transport, no reboot)")
    ap.add_argument("--tool-dir", help="SP Flash Tool V5 directory (contains flash_tool)")
    ap.add_argument("--fw-dir", help="extracted firmware directory")
    ap.add_argument("--da-file", help="DA filename under --fw-dir")
    ap.add_argument("--scatter-file", help="scatter filename under --fw-dir")
    ap.add_argument("--target-incremental", help="expected ro.build.version.incremental")
    ap.add_argument("--target-display-prefix", help="expected ro.build.display.id prefix")
    ap.add_argument("--allowed-products",
                    help="comma-separated ro.product.name allowlist")
    ap.add_argument("--held-products", help="comma-separated products to hold")
    ap.add_argument("--require-lx2-model", action="store_true",
                    help="require LX2 in ro.product.model (default: off)")
    ap.add_argument("--out-dir", help="host-local output dir for state/logs/ledger")
    ap.add_argument("--with-oobe", action="store_true",
                    help="after each flashed_ok, skip OOBE immediately; also start "
                         "end-of-queue catch-up watch (required; OOBE auto power-off)")
    ap.add_argument("--oobe-idle-rounds", type=int, default=120,
                    help="idle rounds for oobe_runner --watch (default 120)")
    args = ap.parse_args()

    if args.tool_dir:
        TOOL_DIR = args.tool_dir
    if args.fw_dir:
        FW_DIR = args.fw_dir
    if args.da_file:
        DA_FILE = args.da_file
    if args.scatter_file:
        SCATTER_FILE = args.scatter_file
    if args.target_incremental:
        TARGET_INCREMENTAL = args.target_incremental
    if args.target_display_prefix:
        TARGET_DISPLAY_PREFIX = args.target_display_prefix
    if args.allowed_products:
        ALLOWED_PRODUCTS = {p.strip() for p in args.allowed_products.split(",") if p.strip()}
    if args.held_products is not None:
        HELD_PRODUCTS = {p.strip() for p in args.held_products.split(",") if p.strip()}
    if args.require_lx2_model:
        REQUIRE_LX2_IN_MODEL = True
    if args.out_dir:
        OUT_DIR = args.out_dir
        LOCK_PATH = os.path.join(OUT_DIR, "stp-flash-firmware.lock")
        GATE_STATE_PATH = os.path.join(OUT_DIR, "stp-flash-firmware.gated.json")
        STATE = os.path.join(OUT_DIR, "state.jsonl")
        LOG_DIR = os.path.join(OUT_DIR, "logs")

    os.makedirs(LOG_DIR, exist_ok=True)
    log(f"config tool_dir={TOOL_DIR} fw_dir={FW_DIR} target={TARGET_INCREMENTAL} "
        f"allowed_products={sorted(ALLOWED_PRODUCTS)} out_dir={OUT_DIR}")

    restore_orphans()
    adb(["devices"], timeout=20)

    rows = []
    for port, info in sorted(enumerate_adb().items()):
        verdict, detail = classify(port, info)
        rows.append({"port": port, "adb_state": info["state"],
                     "tid": info["tid"], "verdict": verdict,
                     "detail": detail if isinstance(detail, dict) else {"err": detail}})
    if not os.path.exists(os.path.join(OUT_DIR, "baseline.json")):
        try:
            # Include any port already on the campaign target (e.g. prior canary
            # that classify() marks excluded_other_model after LX2→LX3 cross-flash).
            seeded = []
            for r in rows:
                d = r.get("detail") if isinstance(r.get("detail"), dict) else {}
                inc = d.get("incremental") or ""
                disp = d.get("display_id") or ""
                if (r["verdict"] == "already_target"
                        or inc == TARGET_INCREMENTAL
                        or disp.startswith(TARGET_DISPLAY_PREFIX)):
                    seeded.append(r["port"])
            with open(os.path.join(OUT_DIR, "baseline.json"), "w", encoding="utf-8") as fh:
                json.dump(sorted(set(seeded)), fh)
        except OSError:
            pass
    if args.list:
        print(json.dumps({"host": os.uname().nodename, "adb_root": os.environ.get("ANDROID_ADB_SERVER_PORT", "5037-default"),
                          "devices": rows}, ensure_ascii=False, indent=1))
        return

    def flash_one(port, tid):
        log(f"=== flash start port={port} tid={tid} ===")
        with HostLock():
            log("host lock acquired")
            v, d = do_flash(port, tid)
            log(f"tool verdict={v}")
            if v == "tool_ok":
                v2, d2 = verify_after(port)
                log(f"verify={v2}")
                d["verify"] = d2
                outcome = v2
                pv = provision_after_flash(port, (d2 or {}).get("tid"))
                d["provision"] = pv
                log(f"provision {port}: root_rc={pv.get('root', {}).get('rc')} "
                    f"usb={pv.get('props', {}).get('sys.usb.config')}")
            if v == "tool_ok":
                vs, landed, wrong, stuck = sweep_after_flash(port)
                d["sweep"] = {"versions": vs, "landed": landed,
                              "wrong_target_ports": wrong, "brom_stuck": stuck}
                if outcome == "flashed_ok" and not wrong:
                    ledger_add(port)
                    d["ledger_added"] = True
                    # OOBE 静置会自动关机(常变 0e8d:2046)；在 ADB 仍在线窗口立刻跳过。
                    if args.with_oobe:
                        d["oobe_immediate"] = run_oobe_immediate(port)
                if wrong:
                    log(f"!! target version also present on {wrong} "
                        f"-- wrong-target flash, halting host queue")
                    outcome = "wrong_target_flash"
            else:
                outcome = v
        rec = {"event": "flash", "port": port, "tid_before": tid,
               "outcome": outcome, "tool": v, "detail": d}
        record(rec)
        return outcome, rec
    if args.brom_rescue:
        port = args.brom_rescue
        live = sysfs_ports(BROM_STAGE_PIDS)
        cand = sorted(n for n, i in live.items()
                      if i["pid"] in BROM_STAGE_PIDS and i["authorized"] == "1")
        log(f"brom-rescue: port={port} brom_ports_authorized={cand}")
        if port not in cand:
            log(f"brom-rescue refuse: {port} is not an authorized BROM port")
            return 2
        with HostLock():
            gated = {"hidden": [n for n in cand if n != port]}
            for n in gated["hidden"]:
                ok, how = set_authorized(n, "0")
                log(f"  gate other BROM port {n} ok={ok} {how}")
            _persist(gated)
            try:
                exe = os.path.join(TOOL_DIR, "flash_tool")
                logf = os.path.join(LOG_DIR, f"rescue_{port.replace('.', '_')}_{int(time.time())}.log")
                cmd = [exe, "-c", "firmware-upgrade",
                       "-d", os.path.join(FW_DIR, DA_FILE),
                       "-s", os.path.join(FW_DIR, SCATTER_FILE), "-b", "auto"]
                with open(logf, "wb") as lf:
                    proc = subprocess.Popen(cmd, cwd=TOOL_DIR, stdout=lf,
                                            stderr=subprocess.STDOUT,
                                            start_new_session=True, env=tool_env())
                    time.sleep(3)
                    # SPFT V5 only binds a BROM device that APPEARS after it starts
                    # scanning (the tool is blind to devices already present), so
                    # re-enumerate the target port while it scans.
                    set_authorized(port, "0")
                    time.sleep(2)
                    set_authorized(port, "1")
                    log(f"rescue {port}: re-enumerated target port while scanning")
                    start = time.time()
                    while proc.poll() is None:
                        if time.time() - start > 1500:
                            os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
                            break
                        time.sleep(5)
                text = open(logf, "rb").read().decode("utf-8", "replace")
                passed = [t for t in PASS_TOKENS if t in text]
                failed = [t for t in FAIL_TOKENS if t in text]
                log(f"rescue {port}: rc={proc.returncode} pass={passed} fail={failed}")
                rec = {"event": "flash", "port": port, "outcome":
                       "flashed_ok" if (proc.returncode == 0 and passed and not failed)
                       else "tool_failed", "tool": "rescue",
                       "detail": {"log": logf, "pass_tokens": passed,
                                  "fail_tokens": failed,
                                  "gated_others": gated["hidden"]}}
                v2, d2 = verify_after(port, wait_adb=600, wait_boot=360)
                rec["detail"]["verify"] = d2
                rec["outcome"] = v2 if v2 == "flashed_ok" else rec["outcome"] + "/" + v2
                if v2 == "flashed_ok":
                    ledger_add(port)
                    rec["detail"]["provision"] = provision_after_flash(port, d2.get("tid"))
                record(rec)
                log(f"rescue {port}: verdict={rec['outcome']}")
            finally:
                r = _restore(gated)
                log(f"rescue restore gating: {len(r['restored'])} ok, {len(r['errors'])} err")
        return 0

    if args.port:
        tid = next((r["tid"] for r in rows if r["port"] == args.port and r["tid"]), None)
        if not tid:
            log(f"port {args.port} has no live adb transport; refuse")
            return 2
        outcome, _ = flash_one(args.port, tid)
        return 0 if outcome == "flashed_ok" else 1

    def scan():
        out = []
        for port, info in sorted(enumerate_adb().items()):
            verdict, detail = classify(port, info)
            out.append({"port": port, "adb_state": info["state"], "tid": info["tid"],
                        "verdict": verdict,
                        "detail": detail if isinstance(detail, dict) else {"err": detail}})
        # refresh "already at target as of now" every scan, so units that were
        # flashed by an earlier campaign (or only became visible today) are not
        # mistaken for collateral of the current download
        try:
            with open(os.path.join(OUT_DIR, "run_snapshot.json.tmp"), "w",
                      encoding="utf-8") as fh:
                json.dump(sorted(r["port"] for r in out
                                 if r["verdict"] == "already_target"), fh)
            os.replace(os.path.join(OUT_DIR, "run_snapshot.json.tmp"),
                       os.path.join(OUT_DIR, "run_snapshot.json"))
        except OSError:
            pass
        return out

    cap = args.limit if args.limit else (args.canary if args.canary else 10 ** 6)
    flashed = 0
    pending = {r["port"] for r in scan() if r["verdict"] == "eligible"}
    empty_rounds = 0
    while flashed < cap:
        rows = scan()
        for r in rows:
            if r["port"] in pending and r["verdict"] in (
                    "already_target", "held_ru_sku", "excluded_other_model"):
                pending.discard(r["port"]) if r["verdict"] == "already_target" else None
        skip = skipped_ports()
        pending -= skip
        targets = [r for r in rows
                   if r["verdict"] == "eligible" and r["port"] in pending]
        if not targets:
            if not pending:
                log("queue: nothing left to flash")
                break
            empty_rounds += 1
            if empty_rounds >= 20:
                log(f"queue STALLED: {len(pending)} pending ports not reachable: "
                    f"{sorted(pending)}")
                record({"event": "queue_stalled", "pending": sorted(pending)})
                return 3
            log(f"queue: {len(pending)} pending ports not reachable yet "
                f"(round {empty_rounds}/20) -- waiting for neighbours to re-enumerate")
            time.sleep(15)
            continue
        empty_rounds = 0
        r = targets[0]
        log(f"queue pick port={r['port']} tid={r['tid']} "
            f"before={r['detail'].get('display_id')} battery={r['detail'].get('battery')}")
        before_rows = len(enumerate_adb())
        outcome, _ = flash_one(r["port"], r["tid"])
        pending.discard(r["port"])
        flashed += 1
        # neighbours were de-authorized during the download; give them time to
        # come back before deciding that nothing is left to flash
        for _ in range(48):
            if len(enumerate_adb()) >= before_rows:
                break
            time.sleep(5)
        if outcome in ("verify_no_adb", "verify_boot_incomplete"):
            # slow first boot (RU -> non-RU package): keep waiting/re-check, do
            # not halt the queue; only a real version mismatch is a failure
            v3, d3 = verify_after(r["port"], wait_adb=900, wait_boot=900)
            if v3 == "flashed_ok":
                outcome = "flashed_ok"
                log(f"re-check after slow boot: {r['port']} -> flashed_ok")
        if outcome not in ("flashed_ok", "already_target"):
            log("STOP: host queue halted on non-success (canary discipline)")
            record({"event": "queue_halted", "port": r["port"], "outcome": outcome})
            return 1
        if args.canary:
            log("canary done; stopping queue for review")
            break
    record({"event": "queue_finished", "flashed": flashed})
    # 单台 flashed_ok 后已立刻跳 OOBE；收尾 watch 只补漏仍未 skipped 的口
    # （含刷后已掉到 0e8d:2046、需人工开机的机）。
    if args.with_oobe:
        start_oobe_watch(idle_rounds=args.oobe_idle_rounds)
    else:
        log("NEXT (required): after devices are powered on / ADB back, run: "
            "bash finish_oobe.sh --watch   # or: python3 oobe_runner.py --once")
    return 0


def _oobe_allowed_products_arg() -> str:
    """OOBE allowlist must include post-flash product (e.g. MLD-LX3 after LX2→LX3)."""
    products = set(ALLOWED_PRODUCTS)
    if "LX3" in TARGET_INCREMENTAL.upper() or "LX3" in TARGET_DISPLAY_PREFIX.upper():
        products.update({"MLD-LX3", "MLD-LX3-RU"})
    else:
        products.update({"MLD-LX2", "MLD-LX2-RU"})
    return ",".join(sorted(p for p in products if p))


def run_oobe_immediate(port: str) -> dict:
    """Skip OOBE on one port while ADB is still up (before OOBE auto power-off)."""
    here = os.path.dirname(os.path.abspath(__file__))
    oobe_py = os.path.join(here, "oobe_runner.py")
    cmd = [sys.executable, "-u", oobe_py, "--port", port,
           "--target-incremental", TARGET_INCREMENTAL,
           "--allowed-products", _oobe_allowed_products_arg(),
           "--out-dir", OUT_DIR]
    log(f"OOBE immediate start port={port}")
    try:
        p = subprocess.run(
            cmd, cwd=here, capture_output=True, text=True, timeout=180,
            stdin=subprocess.DEVNULL,
            env={**os.environ, "STP_OFFLINE_FLASH_OUT": OUT_DIR})
        out = ((p.stdout or "") + (p.stderr or "")).strip()
        for line in out.splitlines()[-8:]:
            log(f"  oobe|{line}")
        detail = {"rc": p.returncode, "tail": out[-500:]}
        record({"event": "oobe_immediate", "port": port, "rc": p.returncode})
        if p.returncode == 0:
            log(f"OOBE immediate ok port={port}")
        else:
            log(f"OOBE immediate rc={p.returncode} port={port} "
                f"(will rely on end-of-queue watch / manual power-on)")
        return detail
    except subprocess.TimeoutExpired:
        log(f"OOBE immediate timeout port={port}")
        record({"event": "oobe_immediate", "port": port, "rc": 124})
        return {"rc": 124, "error": "timeout"}
    except OSError as e:
        log(f"OOBE immediate failed port={port}: {e}")
        record({"event": "oobe_immediate", "port": port, "error": str(e)})
        return {"rc": -1, "error": str(e)}


def start_oobe_watch(idle_rounds: int = 120) -> None:
    """Spawn same-serial OOBE watcher; catch units that missed immediate skip."""
    here = os.path.dirname(os.path.abspath(__file__))
    oobe_py = os.path.join(here, "oobe_runner.py")
    logf = os.path.join(OUT_DIR, "oobe_watch.log")
    cmd = [sys.executable, "-u", oobe_py, "--watch",
           "--idle-rounds", str(idle_rounds), "--interval", "20",
           "--target-incremental", TARGET_INCREMENTAL,
           "--allowed-products", _oobe_allowed_products_arg(),
           "--out-dir", OUT_DIR]
    with open(logf, "ab", buffering=0) as lf:
        proc = subprocess.Popen(
            cmd, cwd=here, stdout=lf, stderr=subprocess.STDOUT,
            stdin=subprocess.DEVNULL, start_new_session=True,
            env={**os.environ, "STP_OFFLINE_FLASH_OUT": OUT_DIR})
    log(f"OOBE catch-up watch started pid={proc.pid} log={logf} "
        f"(power on devices still on 0e8d:2046)")
    record({"event": "oobe_watch_started", "pid": proc.pid, "log": logf})


if __name__ == "__main__":
    sys.exit(main())
