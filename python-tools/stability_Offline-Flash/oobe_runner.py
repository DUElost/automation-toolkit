#!/usr/bin/env python3
"""oobe_skip 的 adb -t 特制版（同串号 552 / MLD-LX2 批量后置跳过 OOBE）。

为什么必须特制：这批机器 adbd 上报的 serial 全部是占位值 0123456789ABCDEF，
`adb -s <serial>` 直接 "more than one device with serial" ——平台 oobe_skip 的
逐机语义（它自己的文档明确反对 /data/apk-repo/.../OOBE.bat 那种对全机广播）
在这里无法用 -s 表达。本脚本**每个动作都带 `-t <transport_id>`**，并且
transport 每次都由**sysfs 物理口**重新解析（重连后 transport 会变），绝不
广播、绝不不带 -t 执行。

动作序列与 oobe_skip@1.1.2 + ensure_root 一致：
  adb root -> 轮询 get-state=device(<=15s) -> id -u
  settings put secure user_setup_complete 1
  settings put global device_provisioned 1
  settings put system system_locales en-US
  am force-stop com.google.android.setupwizard
  input keyevent 224 / 82 / 3
  回读两个标志位必须为 1（失败重试 verify_retries=2，每轮 sleep15 重写 + sleep5）
  dumpsys window mCurrentFocus 诊断（不参与成败）
范围：只处理目标 incremental + product allowlist（默认 V876 / MLD-LX2）。
RU / LX3 / unauthorized 一律只记录不写。目标版本可用环境变量或 CLI 覆盖。
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import time

TARGET_INCREMENTAL = os.environ.get(
    "STP_FLASH_TARGET_INCREMENTAL",
    "V552AA-HONOR-LX2-16-261208V876",
)
ALLOWED_PRODUCTS = {
    p.strip()
    for p in os.environ.get("STP_OOBE_ALLOWED_PRODUCTS", "MLD-LX2").split(",")
    if p.strip()
}
SUW = "com.google.android.setupwizard"
LOCALES = "en-US"
OUT = os.environ.get(
    "STP552_OUT",
    os.environ.get("STP_OFFLINE_FLASH_OUT", "/home/android/stp-offline-flash"),
)
RES = os.path.join(OUT, "oobe_results.jsonl")
LEDGER = os.path.join(OUT, "flashed_ledger.json")


def log(m):
    print(f"[{time.strftime('%Y-%m-%d %H:%M:%S')}] {m}", flush=True)


def a(tail, tid=None, timeout=30):
    cmd = ["adb"] + (["-t", str(tid)] if tid is not None else []) + tail
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout,
                           stdin=subprocess.DEVNULL)
        return p.returncode, (p.stdout or "").strip(), (p.stderr or "").strip()
    except subprocess.TimeoutExpired:
        return 124, "", "timeout"


def sh(tid, cmdline, timeout=30):
    return a(["shell"] + cmdline.split(), tid=tid, timeout=timeout)


def rec(payload):
    payload["ts"] = time.strftime("%Y-%m-%dT%H:%M:%S%z")
    with open(RES, "a", encoding="utf-8") as fh:
        fh.write(json.dumps(payload, ensure_ascii=False) + "\n")


def scan():
    """port -> {tid, product, incremental, flags, in_ledger} for reachable units."""
    ledger = set()
    try:
        ledger = set(json.load(open(LEDGER)))
    except (OSError, ValueError):
        pass
    rc, out, _ = a(["devices", "-l"], timeout=40)
    found = {}
    for line in out.splitlines()[1:]:
        f = line.split()
        if len(f) < 2 or f[0] == "List":
            continue
        port = next((x[4:] for x in f if x.startswith("usb:")), "")
        tid = next((x.split(":")[1] for x in f if x.startswith("transport_id:")), "")
        if not port or f[1] != "device" or not tid.isdigit():
            continue
        tid = int(tid)
        d = {"tid": tid, "state": f[1], "in_ledger": port in ledger}
        for prop, key in (("ro.product.name", "product"),
                          ("ro.product.model", "model"),
                          ("ro.build.version.incremental", "incremental"),
                          ("sys.boot_completed", "boot"),
                          ("settings:secure:user_setup_complete", "usc"),
                          ("settings:global:device_provisioned", "dp")):
            if prop.startswith("settings"):
                _, ns, nm = prop.split(":")
                r2, o2, _ = sh(tid, f"settings get {ns} {nm}", timeout=20)
                d[key] = (o2 or "").strip() or None
            else:
                r2, o2, _ = sh(tid, f"getprop {prop}", timeout=20)
                d[key] = (o2 or "").strip() or None
        found[port] = d
    return found


def process(port, info):
    tid = info["tid"]
    r = {"port": port, "product": info.get("product"),
         "incremental": info.get("incremental"), "in_ledger": info.get("in_ledger"),
         "flags_before": [info.get("usc"), info.get("dp")]}
    _tid, uid0, _ = sh_port(port, "id -u", timeout=20)
    r["uid_before"] = uid0
    if (uid0 or "").strip() != "0":
        # ensure_root semantics: only restart adbd when actually needed, and
        # re-resolve the transport afterwards (tid_for() does it per call).
        t0 = tid_for(port)
        r["root_rc"] = a(["root"], tid=t0, timeout=40)[0] if t0 else "no-transport"
        for _ in range(15):
            t1 = tid_for(port)
            if t1 is not None:
                rc2, o2, _ = a(["get-state"], tid=t1, timeout=8)
                if rc2 == 0 and "device" in o2:
                    break
            time.sleep(1)
        _tid, uid0, _ = sh_port(port, "id -u", timeout=20)
        r["uid_after_root"] = uid0
    if not (info.get("usc") == "1" and info.get("dp") == "1"):
        for cmd in ("settings put secure user_setup_complete 1",
                    "settings put global device_provisioned 1",
                    f"settings put system system_locales {LOCALES}"):
            _t, o3, e3 = sh_port(port, cmd, timeout=25)
            r.setdefault("puts", {})[cmd.split()[3]] = {"out": (o3 or e3)[:60]}
    _t, _o, _e = sh_port(port, f"am force-stop {SUW}", timeout=25)
    for key in ("224", "82", "3"):
        sh_port(port, f"input keyevent {key}", timeout=20)
    ok = False
    for attempt in range(3):
        vals = {}
        for nm, cmd in (("user_setup_complete", "settings get secure user_setup_complete"),
                        ("device_provisioned", "settings get global device_provisioned")):
            _t, os_, _e = sh_port(port, cmd, timeout=20)
            vals[nm] = (os_ or "").strip()
        ok = all(v == "1" for v in vals.values())
        r["verify"] = {"values": vals, "ok": ok, "attempt": attempt}
        if ok:
            break
        time.sleep(15)
        for cmd in ("settings put secure user_setup_complete 1",
                    "settings put global device_provisioned 1"):
            sh_port(port, cmd, timeout=25)
        time.sleep(5)
    _, foc, _ = sh_port(port, "dumpsys window", timeout=25)
    fl = next((ln for ln in foc.splitlines() if "mCurrentFocus" in ln), "")
    r["focus"] = fl.split("mCurrentFocus=")[-1][:120]
    r["on_setupwizard"] = SUW.lower() in fl.lower()
    r["outcome"] = "oobe_skipped" if ok else "oobe_verify_failed"
    rec(r)
    return r


def tid_for(port, _cache={}):
    """Fresh transport id for a sysfs port (ids change when adbd restarts)."""
    now = time.time()
    if now - _cache.get("t", 0) > 2:
        rc, out, _ = a(["devices", "-l"], timeout=40)
        m = {}
        for line in out.splitlines()[1:]:
            f = line.split()
            if len(f) < 2 or f[0] == "List":
                continue
            p = next((x[4:] for x in f if x.startswith("usb:")), "")
            t = next((x.split(":")[1] for x in f if x.startswith("transport_id:")), "")
            if p and f[1] == "device" and t.isdigit():
                m[p] = int(t)
        _cache["m"], _cache["t"] = m, now
        return m.get(port)
    return _cache["m"].get(port)


def sh_port(port, cmdline, timeout=30):
    """Run on the device currently attached to `port`, re-resolving its tid."""
    last = (None, "", "no transport")
    for attempt in (0, 1):
        tid = tid_for(port)
        if tid is None:
            time.sleep(3)
            continue
        rc, out, err = a(["shell"] + cmdline.split(), tid=tid, timeout=timeout)
        last = (tid, out, err)
        if rc == 0 and (out or "put " in cmdline):
            return last
        if "not found" in (err or "") or "offline" in (err or ""):
            _cache_clear()
            time.sleep(3)
            continue
        return last
    return last


def _cache_clear():
    tid_for.__defaults__[0].pop("t", None)


def done_ports():
    s = set()
    try:
        for line in open(RES, encoding="utf-8"):
            r = json.loads(line)
            if r.get("outcome") == "oobe_skipped":
                s.add(r["port"])
    except OSError:
        pass
    return s


def main():
    global TARGET_INCREMENTAL, ALLOWED_PRODUCTS, OUT, RES, LEDGER

    ap = argparse.ArgumentParser(
        description="Same-serial OOBE skip (adb -t), scoped to flashed target build")
    ap.add_argument("--once", action="store_true")
    ap.add_argument("--watch", action="store_true")
    ap.add_argument("--port",
                    help="process only this USB sysfs port once (immediate post-flash OOBE)")
    ap.add_argument("--interval", type=int, default=25)
    ap.add_argument("--idle-rounds", type=int, default=24,
                    help="watch 模式连续多少轮没有新设备就退出（默认 24≈10 分钟）")
    ap.add_argument("--target-incremental",
                    help="only process this ro.build.version.incremental")
    ap.add_argument("--allowed-products",
                    help="comma-separated ro.product.name allowlist")
    ap.add_argument("--out-dir", help="host-local output dir (ledger/results)")
    args = ap.parse_args()

    if args.target_incremental:
        TARGET_INCREMENTAL = args.target_incremental
    if args.allowed_products:
        ALLOWED_PRODUCTS = {p.strip() for p in args.allowed_products.split(",") if p.strip()}
    if args.out_dir:
        OUT = args.out_dir
        RES = os.path.join(OUT, "oobe_results.jsonl")
        LEDGER = os.path.join(OUT, "flashed_ledger.json")

    os.makedirs(OUT, exist_ok=True)
    log(f"config target={TARGET_INCREMENTAL} allowed_products={sorted(ALLOWED_PRODUCTS)} "
        f"out_dir={OUT}")

    if args.port:
        found = scan()
        info = found.get(args.port)
        if not info:
            log(f"port {args.port}: not reachable on adb; skip")
            rec({"port": args.port, "outcome": "oobe_not_reachable"})
            return 2
        if info.get("incremental") != TARGET_INCREMENTAL or info.get("product") not in ALLOWED_PRODUCTS:
            log(f"port {args.port}: out of scope product={info.get('product')} "
                f"incremental={info.get('incremental')}")
            rec({"port": args.port, "outcome": "oobe_out_of_scope",
                 "product": info.get("product"), "incremental": info.get("incremental")})
            return 3
        if args.port in done_ports():
            log(f"port {args.port}: already oobe_skipped")
            return 0
        r = process(args.port, info)
        log(f"  {args.port}: {r['outcome']} verify={r.get('verify', {}).get('values')} "
            f"suw={r.get('on_setupwizard')}")
        return 0 if r.get("outcome") == "oobe_skipped" else 1

    handled = done_ports()
    idle = 0
    rounds = 0
    while True:
        rounds += 1
        found = scan()
        targets = {
            p: i for p, i in found.items()
            if i.get("incremental") == TARGET_INCREMENTAL
            and i.get("product") in ALLOWED_PRODUCTS
        }
        new = {p: i for p, i in targets.items() if p not in handled}
        outsc = {p: i.get("product") for p, i in found.items() if p not in targets}
        log(f"round {rounds}: reachable={len(found)} at_target={len(targets)} "
            f"todo={len(new)} out_of_scope={len(outsc)} already_done={len(handled)}")
        if new:
            idle = 0
            for p, i in sorted(new.items()):
                r = process(p, i)
                log(f"  {p}: {r['outcome']} verify={r.get('verify', {}).get('values')} "
                    f"root_uid={r.get('uid')} suw={r.get('on_setupwizard')}")
                handled = done_ports()
        else:
            idle += 1
        if args.once or idle >= args.idle_rounds:
            break
        time.sleep(args.interval)
    log(f"finished: handled={len(handled)} reachable_now={len(scan())}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
