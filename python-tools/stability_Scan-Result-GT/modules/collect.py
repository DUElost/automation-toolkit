# -*- coding: utf-8 -*-
"""问题包扫描与 12 列记录提取。

输入：第一阶段保存根目录 `{save}/{version}/{device}/{type}_{ts}/`
（设备级 ylog/ 目录跳过）。
输出：记录列表（dict，12 列对齐 Y 盘金标准）。
"""

import json
import os
import random
import re
import string
from datetime import datetime

from modules.classify import classify, expclass_family
from modules.caused_by_rules import (
    anr_subtypes,
    cpassert_patterns,
    get_active_rules,
    set_active_rules,
    sysinfo_patterns,
)
from modules.logger import TEST_LOGGER

SUMMARY_FILENAME = "summary.txt"

_TS_RE = re.compile(r"(\d{4}-\d{2}-\d{2})-(\d{6})$")
_SIGNAL_RE = re.compile(r"signal\s+\d+\s*\(([^)]*)\)")
_JANK_RE = re.compile(r"Jank|focus timeout|102200004", re.IGNORECASE)
_ASSERT_RE = re.compile(r"Assert|109000001|110000001", re.IGNORECASE)
_WCN_RE = re.compile(r"WCN|109000003", re.IGNORECASE)
_PACKAGE_RE = re.compile(r"^(.+)[_-](\d{4}-\d{2}-\d{2}-\d{6})(?:_s\d+)?$")
_UNIVIEW_EVENT_ID_SUFFIX_RE = re.compile(r"\.\d{6,}$")

# uniview 通用 message/event_name 不作弱兜底：event_name 过粗（SWT/Assert 会误并）。
# Assert/WCN 已有专用指纹（unievent.message）；Jank 已有 event_name + 包名。
# SR 仍走随机兜底，不按 reboot_reason 合并。
_SKIP_UNIVIEW_CAUSE_FALLBACK = frozenset(("SWT", "Assert", "WCN", "SR"))
_GENERIC_REBOOT_REASONS = frozenset((
    "unknow_reboot",
    "unknown_reboot",
    "reboot due to sysdump finish",
))
_NORMAL_REBOOT_EXACT = frozenset((
    "normalboot",
    "normal",
    "userrequested",
    "reboot,userrequested",
    "shutdown",
    "poweroff",
    "bootloader",
    "recovery",
    "fastboot",
))
_ABNORMAL_REBOOT_KEYWORDS = (
    "ap_watchdog",
    "watchdog",
    "kernel_crash",
    "panic",
    "sysdump",
    "minidump",
    "ramdump",
    "hardlockup",
    "softlockup",
    "hung",
    "crash",
    "exception",
    "tz_crash",
    "modem_crash",
    "wcn_crash",
    "fatal",
    "abort",
    "thermal",
    "ocp",
    "uvlo",
    "smpl",
)
_AM_CRASH_RE = re.compile(r"am_crash:\s*\[([^]]+)\]")
# ActivityRecord{… u0 com.foo/.Bar tN d0} → 包名 / 组件
_ACTIVITY_RECORD_RE = re.compile(r"([\w.]+)/(\.?[\w.$]+)")


def _find_problem_dirs(root):
    """扫描问题包目录：{save}/{version}/{device}/{type}-{ts}/。

    设备级 ylog/ 目录跳过；返回包目录列表（device/version 由路径层级推导）。
    """
    packages = []
    try:
        versions = sorted(os.listdir(root))
    except OSError:
        return []
    for version in versions:
        vpath = os.path.join(root, version)
        if not os.path.isdir(vpath):
            continue
        for device in sorted(os.listdir(vpath)):
            dpath = os.path.join(vpath, device)
            if not os.path.isdir(dpath):
                continue
            for name in sorted(os.listdir(dpath)):
                p = os.path.join(dpath, name)
                if os.path.isdir(p) and name != "ylog" and _PACKAGE_RE.match(name):
                    packages.append(p)
    return packages


def _parse_package_name(package_dir):
    """包名 {type}-{ts} -> (type 还原, ts)。"""
    base = os.path.basename(package_dir)
    m = _PACKAGE_RE.match(base)
    if m:
        type_dash, ts = m.groups()
        return type_dash.replace("-", "_"), ts
    return base, ""


def _read_first_line(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                if line.strip():
                    return line.strip()
    except OSError:
        pass
    return ""


def _find_file(package_dir, names):
    for name in names:
        p = os.path.join(package_dir, name)
        if os.path.isfile(p):
            return p
    return None


def _find_summary(package_dir):
    """问题包 summary 固定为 summary.txt。"""
    p = os.path.join(package_dir, SUMMARY_FILENAME)
    return p if os.path.isfile(p) else None


_FATAL_NE_EVENT_ID = "103100003"
_FATAL_NE_SCENE_RE = re.compile(r"场景:\s*FATAL\b")


def _uniview_type_from_tars(package_dir):
    """从 tar.gz 内路径/exp_main 推断 uniview 源类型目录（如 FATAL.NE）。"""
    import tarfile

    if not os.path.isdir(package_dir):
        return None
    for name in sorted(os.listdir(package_dir)):
        if not name.endswith(".tar.gz"):
            continue
        try:
            with tarfile.open(os.path.join(package_dir, name), "r:gz") as tf:
                for member in tf.getmembers():
                    if "FATAL.NE" in member.name:
                        return "FATAL.NE"
                for member in tf.getmembers():
                    if not member.name.endswith("exp_main.txt"):
                        continue
                    f = tf.extractfile(member)
                    if not f:
                        continue
                    text = f.read().decode("utf-8", "replace")
                    if "FATAL.NE" in text or '"event_id":"103100003"' in text:
                        return "FATAL.NE"
                    for line in text.splitlines():
                        line = line.strip()
                        if not line.startswith("{"):
                            continue
                        try:
                            obj = json.loads(line)
                        except (ValueError, json.JSONDecodeError):
                            continue
                        eid = str(obj.get("event_id", ""))
                        if eid == _FATAL_NE_EVENT_ID:
                            return "FATAL.NE"
                        en = (obj.get("event_name") or "").strip().upper()
                        if en in ("FATAL", "FATAL.NE", "FATAL NE"):
                            return "FATAL.NE"
        except (OSError, tarfile.TarError, EOFError):
            continue
    return None


def _resolve_uniview_exp_type(package_dir, exp_type, ev):
    """uniview 包名可能为 native-crash（tag），实际源目录可能是 FATAL.NE。"""
    if exp_type in ("FATAL.NE",):
        return exp_type
    if exp_type not in ("native_crash", "NE"):
        return exp_type
    if ev:
        if (ev.get("uniview_type_dir") or "").replace("-", "_") == "FATAL.NE":
            return "FATAL.NE"
        if str(ev.get("event_id", "")) == _FATAL_NE_EVENT_ID:
            return "FATAL.NE"
        en = (ev.get("event_name") or "").strip().upper()
        if en in ("FATAL", "FATAL.NE", "FATAL NE"):
            return "FATAL.NE"
    uv = _uniview_type_from_tars(package_dir)
    if uv:
        return uv.replace("-", "_")
    summary = _find_summary(package_dir)
    if summary:
        for line in _read_lines(summary, 30):
            if _FATAL_NE_SCENE_RE.search(line):
                return "FATAL.NE"
    return exp_type


def _read_lines(path, max_lines=None):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            lines = f.read().splitlines()
        return lines[:max_lines] if max_lines else lines
    except OSError:
        return []


def _uniview_info_path(package_dir):
    """优先读第一阶段落盘的 ``unievent_info.json``；兼容设备原文 ``unievent_info``。"""
    for name in ("unievent_info.json", "unievent_info"):
        p = os.path.join(package_dir, name)
        if os.path.isfile(p):
            return p
    return None


def _pick_primary_reboot_reason(reasons):
    """从同一 JSON 行可能出现的多条 reboot_reason 中选取主因（避免被结尾通用提示覆盖）。"""
    cleaned = [r.strip() for r in reasons if isinstance(r, str) and r.strip()]
    if not cleaned:
        return ""
    for r in cleaned:
        low = r.lower()
        if low not in _GENERIC_REBOOT_REASONS and not low.startswith("reboot into normal"):
            return r
    for r in cleaned:
        if r.lower().startswith("reboot into normal"):
            return r
    return cleaned[0]


def _parse_uniview_json(raw):
    """解析单段 JSON，保留重复出现的 reboot_reason 键。"""
    reboot_reasons = []

    def _hook(pairs):
        obj = {}
        for k, v in pairs:
            if k == "reboot_reason" and isinstance(v, str):
                s = v.strip()
                if s:
                    reboot_reasons.append(s)
            obj[k] = v
        return obj

    obj = json.loads(raw, object_pairs_hook=_hook)
    if isinstance(obj, dict) and reboot_reasons:
        obj["reboot_reason"] = _pick_primary_reboot_reason(reboot_reasons)
        if len(reboot_reasons) > 1:
            obj["reboot_reasons"] = reboot_reasons
    return obj


def _uniview_info(package_dir):
    """读取 uniview 事件元信息（unievent_info.json / unievent_info，包根）。

    兼容：单对象 JSON；设备 JSONL 多行（设备头 + B 类元数据 + 多事件 kick 行）。
    多事件时按问题包 ExpTime 匹配对应 kick_datetime 行，并把 B 类
    ``event_name`` / ``event_id`` 合并进返回对象（供 Jank 等稳定指纹使用）。
    """
    p = _uniview_info_path(package_dir)
    if not p:
        return None
    try:
        text = open(p, encoding="utf-8").read()
    except OSError:
        return None
    try:
        obj = _parse_uniview_json(text)
        if isinstance(obj, dict):
            return obj
    except (ValueError, json.JSONDecodeError):
        pass
    _, exp_time = _parse_package_name(package_dir)
    meta = {}
    events = []
    for line in text.splitlines():
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            obj = _parse_uniview_json(line)
        except (ValueError, json.JSONDecodeError):
            continue
        if not isinstance(obj, dict):
            continue
        # B 类元数据行：event_name / event_id，不是发生行
        if "event_name" in obj or "event_id" in obj:
            for key in ("event_name", "event_id", "event_type", "event_level"):
                if obj.get(key) not in (None, ""):
                    meta[key] = obj[key]
        if obj.get("kick_datetime") or obj.get("event_time") or obj.get("reboot_reason"):
            events.append(obj)
        elif obj.get("tag") and obj.get("proc"):
            events.append(obj)
    if not events:
        return dict(meta) if meta else None
    chosen = events[0]
    if exp_time:
        for ev in events:
            kd = ev.get("kick_datetime") or ev.get("event_time") or ""
            if _kick_matches_exp_time(kd, exp_time):
                chosen = ev
                break
    if meta:
        folded = dict(meta)
        folded.update({k: v for k, v in chosen.items() if v not in (None, "")})
        return folded
    return chosen


def _kick_matches_exp_time(kick_datetime, exp_time):
    """kick_datetime（2026-08-12_09:28:52.511）与包 ExpTime（2026-08-12-092852）对齐。"""
    m = re.match(r"^(\d{4}-\d{2}-\d{2})-(\d{6})$", exp_time or "")
    if not m or not kick_datetime:
        return False
    d, t = m.groups()
    prefix = "%s_%s:%s:%s" % (d, t[0:2], t[2:4], t[4:6])
    return kick_datetime.startswith(prefix)


def _has_crash_signal(lines):
    """内容是否含崩溃现场信号（backtrace/Abort message/signal 等）。

    exp_main.txt 部分类型仅事件元信息（json 行），须继续找 tombstone 兜底。
    """
    return any(re.search(r"backtrace:|Abort message|Caused by|FATAL EXCEPTION|signal \d+",
                         line) for line in lines)


def _extract_exp_detail(package_dir):
    """流式读取 uniview tar.gz 内的异常现场内容（优先）：
    exp_detail.txt -> exp_main.txt（含崩溃信号时）-> DATA_TOMBSTONES/tombstone_*。

    FATAL.NE 类聚合包 exp_main 仅事件元信息，backtrace 在 DATA_TOMBSTONES/ 下；
    返回内容行列表；无 tar.gz 或无现场文件时返回 []。
    """
    import tarfile

    if not os.path.isdir(package_dir):
        return []
    # 包根下 tar.gz；目录形式的 uniview 聚合包（Reboot 等在设备上即展开，名带序号前缀）
    tars = sorted(
        f for f in os.listdir(package_dir)
        if f.endswith(".tar.gz")
        or (re.match(r"^\d+-", f) and os.path.isdir(os.path.join(package_dir, f))))
    for name in tars:
        p = os.path.join(package_dir, name)
        try:
            if name.endswith(".tar.gz"):
                with tarfile.open(p, "r:gz") as tf:
                    # 1) exp_detail / exp_main（exp_main 需含崩溃信号，否则继续找现场）
                    for target in ("exp_detail.txt", "exp_main.txt"):
                        for member in tf.getmembers():
                            if member.name.endswith(target):
                                f = tf.extractfile(member)
                                if f:
                                    lines = f.read().decode("utf-8", "replace").splitlines()
                                    if target == "exp_detail.txt" or _has_crash_signal(lines):
                                        return lines
                    # 2) DATA_TOMBSTONES/tombstone_*（backtrace 现场兜底，多份时按事件匹配）
                    tb_lines = _pick_tombstone_lines(package_dir, _uniview_info(package_dir))
                    if tb_lines:
                        return tb_lines
            else:
                # Reboot 等类型在设备上即展开目录（名 {seq}-{ts}.tar.gz）
                for target in ("exp_detail.txt", "exp_main.txt"):
                    exp = os.path.join(p, target)
                    if os.path.isfile(exp):
                        with open(exp, encoding="utf-8", errors="replace") as f:
                            lines = f.read().splitlines()
                        if target == "exp_detail.txt" or _has_crash_signal(lines):
                            return lines
                # DATA_TOMBSTONES/tombstone_* 现场兜底（多份时按事件匹配）
                tb_lines = _pick_tombstone_lines(package_dir, _uniview_info(package_dir))
                if tb_lines:
                    return tb_lines
        except (OSError, tarfile.TarError, EOFError):
            continue
    return []


def _norm_pkg(p):
    """Package 统一为原始路径形式（/vendor/...），反替换第一阶段可能的 % 化。"""
    return p.replace("%", "/") if "%" in p else p


def _cmdline_from_tombstone(lines):
    """tombstone 头部 Cmdline: 行 → 包名。"""
    for line in lines[:80]:
        if "Cmdline:" in line:
            return _norm_pkg(line.split("Cmdline:", 1)[1].strip())
    return ""


_TOMBSTONE_TS_RE = re.compile(
    r"^Timestamp:\s*(\d{4}-\d{2}-\d{2})\s+(\d{2}:\d{2}:\d{2})")
_TOMBSTONE_PID_RE = re.compile(r"^\s*pid:\s*(\d+)", re.I)
_KICK_DT_RE = re.compile(r"^(\d{4}-\d{2}-\d{2})_(\d{2}):(\d{2}):(\d{2})")


def _parse_exp_time_stamp(exp_time):
    """包名 ExpTime（2026-08-12-093004）→ datetime。"""
    m = re.match(r"^(\d{4}-\d{2}-\d{2})-(\d{6})$", exp_time or "")
    if not m:
        return None
    d, t = m.groups()
    try:
        return datetime.strptime(
            "%s %s:%s:%s" % (d, t[0:2], t[2:4], t[4:6]), "%Y-%m-%d %H:%M:%S")
    except ValueError:
        return None


def _parse_kick_datetime(kick_datetime):
    """unievent kick_datetime（2026-08-12_09:30:04.605）→ datetime。"""
    m = _KICK_DT_RE.match(kick_datetime or "")
    if not m:
        return None
    try:
        return datetime.strptime(
            "%s %s:%s:%s" % (m.group(1), m.group(2), m.group(3), m.group(4)),
            "%Y-%m-%d %H:%M:%S")
    except ValueError:
        return None


def _parse_tombstone_meta(lines):
    """tombstone 头部元信息：Cmdline、pid、Timestamp。"""
    meta = {"cmdline": "", "pid": "", "timestamp": None}
    for line in lines[:80]:
        if line.startswith("Cmdline:"):
            meta["cmdline"] = _norm_pkg(line.split("Cmdline:", 1)[1].strip())
        m = _TOMBSTONE_PID_RE.match(line)
        if m and not meta["pid"]:
            meta["pid"] = m.group(1)
        m = _TOMBSTONE_TS_RE.match(line.strip())
        if m:
            try:
                meta["timestamp"] = datetime.strptime(
                    "%s %s" % (m.group(1), m.group(2)), "%Y-%m-%d %H:%M:%S")
            except ValueError:
                pass
    return meta


def _tombstone_match_score(meta, ev, anchor_dt):
    """多 tombstone 时按 unievent pid/proc 与事件时间打分。"""
    score = 0
    if ev:
        ev_pid = str(ev.get("pid") or "")
        if ev_pid and meta.get("pid") == ev_pid:
            score += 1000
        ev_proc = (ev.get("proc") or "").strip()
        cmd = meta.get("cmdline") or ""
        if ev_proc and (ev_proc == cmd or ev_proc in cmd or cmd.endswith(ev_proc)):
            score += 100
    if anchor_dt and meta.get("timestamp"):
        delta = abs((meta["timestamp"] - anchor_dt).total_seconds())
        if delta <= 600:
            score += max(0, 600 - int(delta))
    return score


def _list_tombstones_from_package(package_dir):
    """收集包内全部 tombstone 内容 [(name, lines), ...]。"""
    import tarfile

    out = []
    p = _find_file(package_dir, ("tombstone.txt",))
    if p:
        out.append(("tombstone.txt", _read_lines(p)))
    if not os.path.isdir(package_dir):
        return out
    tars = sorted(
        f for f in os.listdir(package_dir)
        if f.endswith(".tar.gz")
        or (re.match(r"^\d+-", f) and os.path.isdir(os.path.join(package_dir, f))))
    for name in tars:
        p = os.path.join(package_dir, name)
        try:
            if name.endswith(".tar.gz"):
                with tarfile.open(p, "r:gz") as tf:
                    members = [
                        m for m in tf.getmembers()
                        if "/DATA_TOMBSTONES/" in m.name
                        and os.path.basename(m.name).startswith("tombstone")]
                    for member in sorted(members, key=lambda m: m.name):
                        f = tf.extractfile(member)
                        if f:
                            lines = f.read().decode("utf-8", "replace").splitlines()
                            out.append((member.name, lines))
            else:
                for root, _dirs, files in os.walk(p):
                    if "DATA_TOMBSTONES" in root:
                        for f in sorted(files):
                            if f.startswith("tombstone"):
                                try:
                                    with open(os.path.join(root, f),
                                              encoding="utf-8", errors="replace") as fh:
                                        out.append((os.path.join(root, f),
                                                    fh.read().splitlines()))
                                except OSError:
                                    continue
        except (OSError, tarfile.TarError, EOFError):
            continue
    return out


def _pick_tombstone_lines(package_dir, ev=None):
    """多 tombstone 时选与 unievent/ExpTime 最匹配的一份；单份则直接返回。"""
    tombstones = _list_tombstones_from_package(package_dir)
    if not tombstones:
        return []
    if len(tombstones) == 1:
        return tombstones[0][1]
    _, exp_time = _parse_package_name(package_dir)
    anchor_dt = None
    if ev:
        anchor_dt = _parse_kick_datetime(
            ev.get("kick_datetime") or ev.get("event_time") or "")
    if anchor_dt is None:
        anchor_dt = _parse_exp_time_stamp(exp_time)
    best_item = tombstones[0]
    best_score = -1
    for item in tombstones:
        score = _tombstone_match_score(_parse_tombstone_meta(item[1]), ev, anchor_dt)
        if score > best_score:
            best_score = score
            best_item = item
    if best_score <= 0:
        best_item = max(
            tombstones,
            key=lambda item: _parse_tombstone_meta(item[1]).get("timestamp") or datetime.min)
    return best_item[1]


def _extract_tombstone_cmdline(package_dir, ev=None):
    """从匹配后的 tombstone 提取 Cmdline 包名。"""
    if ev is None:
        ev = _uniview_info(package_dir)
    lines = _pick_tombstone_lines(package_dir, ev)
    if lines:
        return _cmdline_from_tombstone(lines)
    return ""


def _extract_package(detail_lines, package_dir):
    """包名：detail Process: 行；ANR 包用 anr_trace Cmd line:；tombstone Cmdline:；uniview unievent_info proc；summary 兜底。"""
    for line in detail_lines:
        if "Process:" in line:
            return _norm_pkg(line.split("Process:", 1)[1].strip())
    trace = _find_file(package_dir, ("anr_trace.txt",))
    if trace:
        for line in _read_lines(trace, 100):
            if "Cmd line:" in line:
                return _norm_pkg(line.split("Cmd line:", 1)[1].strip())
    cmd = _extract_tombstone_cmdline(package_dir)
    if cmd:
        return cmd
    ev = _uniview_info(package_dir)
    if ev:
        proc = ev.get("proc") or ev.get("appname") or ""
        if proc:
            if "/" in proc or "%" in proc:
                # 路径型（/vendor/bin/...）：原始路径形式
                return _norm_pkg(proc[:100])
            # appname 形如 ActivityRecord{... com.foo/...} 提取包名
            m = re.search(r"([\w.]+)/", proc)
            return m.group(1) if m else proc[:100]
    summary = _find_summary(package_dir)
    if summary:
        for line in _read_lines(summary, 30):
            if "进程/包" in line or "Package" in line:
                return _norm_pkg(line.split(":", 1)[1].strip())
    return ""


_LIB_VERSION = "scan_result_GT v1.0"

# 市场 SKU（MTK rom_ram 同表）
_ROM_SKU_GB = (32, 64, 128, 256, 512, 1024)
_RAM_SKU_GB = (2, 3, 4, 6, 8, 12, 16, 24, 32)


def _ceil_sku_gb(value_gb, sku_table):
    for sku in sku_table:
        if value_gb <= sku:
            return sku
    return sku_table[-1]


def _extract_rom_ram(package_dir):
    """Rom_Ram：SYS_FILE_SYSTEMS /data 分区（ROM）+ SYS_PROPERTIES ddrsize（RAM）。

    返回 '64GB+4GB'；任一缺失时返回可得部分；全缺返回 ''。
    /data 1K-blocks 为可用容量，向上取整到市场 SKU（43.5GB -> 64GB）。
    支持 tar.gz 文件与展开目录（Reboot 等）两种聚合包形态。
    """
    import tarfile

    data_kb = None
    ddr_raw = None
    for name in os.listdir(package_dir):
        p = os.path.join(package_dir, name)
        if name.endswith(".tar.gz") and os.path.isfile(p):
            try:
                with tarfile.open(p, "r:gz") as tf:
                    for m in tf.getmembers():
                        if data_kb is None and m.name.endswith("SYS_FILE_SYSTEMS"):
                            f = tf.extractfile(m)
                            data_kb = _parse_data_kb(f.read().decode("utf-8", "replace"))
                        elif ddr_raw is None and m.name.endswith("SYS_PROPERTIES"):
                            f = tf.extractfile(m)
                            for line in f.read().decode("utf-8", "replace").splitlines():
                                if "ro.boot.ddrsize" in line and "]: [" in line:
                                    ddr_raw = line.split("]: [", 1)[1].rstrip("]")
                                    break
            except (OSError, tarfile.TarError, EOFError):
                continue
        elif os.path.isdir(p):
            # 展开目录（Reboot 等）：直接读文件
            for root, _dirs, files in os.walk(p):
                for f in files:
                    if f == "SYS_FILE_SYSTEMS" and data_kb is None:
                        data_kb = _parse_data_kb(open(os.path.join(root, f),
                                                      encoding="utf-8", errors="replace").read())
                    elif f == "SYS_PROPERTIES" and ddr_raw is None:
                        for line in open(os.path.join(root, f),
                                         encoding="utf-8", errors="replace"):
                            if "ro.boot.ddrsize" in line and "]: [" in line:
                                ddr_raw = line.split("]: [", 1)[1].rstrip("]")
                                break
    return _format_rom_ram(data_kb, ddr_raw)


def _parse_data_kb(text):
    for line in text.splitlines():
        if re.search(r"\s+/data\s*$", line.strip()):
            parts = line.split()
            if len(parts) >= 2:
                try:
                    return int(parts[1])
                except ValueError:
                    return None
    return None


def _format_rom_ram(data_kb, ddr_raw):
    rom_gb = ram_gb = 0
    if data_kb:
        data_gb = data_kb / 1024.0 / 1024.0
        rom_gb = _ceil_sku_gb(data_gb, _ROM_SKU_GB)
    if ddr_raw:
        m = re.match(r"(\d+(?:\.\d+)?)\s*(G|GB|M|MB)?", ddr_raw.strip(), re.I)
        if m:
            val = float(m.group(1))
            unit = (m.group(2) or "G").upper()
            ram_gb = val / 1024.0 if unit.startswith("M") else val
            ram_gb = _ceil_sku_gb(ram_gb, _RAM_SKU_GB)
    parts = []
    if rom_gb:
        parts.append("%dGB" % rom_gb)
    if ram_gb:
        parts.append("%dGB" % ram_gb)
    return "+".join(parts)


def _extract_pid(package_dir, ev, detail_lines):
    """pid：unievent_info.pid / halfAnrPid -> detail PID: 行 -> tombstone pid: 行。"""
    if ev:
        for key in ("pid", "halfAnrPid"):
            if ev.get(key) not in (None, ""):
                return str(ev[key])
    for line in detail_lines:
        s = line.strip()
        if s.startswith("PID:"):
            p = s[len("PID:"):].strip()
            if p and p != "0":
                return p
    tb = _find_file(package_dir, ("tombstone.txt",))
    if tb:
        for line in _read_lines(tb, 30):
            m = re.search(r"\bpid:\s*(\d+)", line)
            if m:
                return m.group(1)
    return ""


def _pkg_version_suffix(detail_lines):
    """应用版本段：detail.txt Package: 行 'v{code} ({name})'（MTK 格式 ['pkg v36 (16)']）。"""
    for line in detail_lines:
        s = line.strip()
        if s.startswith("Package:"):
            rest = s[len("Package:"):].strip()
            m = re.search(r"\sv\d+(?: \([^)]*\))?", rest)
            return m.group(0) if m else ""
    return ""


def _parse_appname_identity(appname):
    """从 ActivityRecord / proc 提取 (package, component)。

    例：``ActivityRecord{… u0 com.android.settings/.SubSettings t6470 d0}``
    → ``("com.android.settings", "com.android.settings/.SubSettings")``
    """
    text = (appname or "").strip()
    if not text:
        return "", ""
    m = _ACTIVITY_RECORD_RE.search(text)
    if m:
        pkg, comp = m.group(1), m.group(2)
        if not comp.startswith("."):
            comp = "." + comp
        return pkg, "%s/%s" % (pkg, comp)
    m = re.search(r"([\w.]+)/", text)
    if m:
        return m.group(1), ""
    if re.match(r"^[\w.]+$", text):
        return text, ""
    return "", ""


def _event_meta_from_json_lines(lines):
    """从 exp_main / unievent JSON 行提取 (event_id, event_name)。"""
    event_id = ""
    event_name = ""
    for line in lines or []:
        s = (line or "").strip()
        if not s.startswith("{"):
            continue
        try:
            obj = json.loads(s)
        except (ValueError, json.JSONDecodeError):
            continue
        if not isinstance(obj, dict):
            continue
        if not event_id:
            raw_id = obj.get("event_id")
            if raw_id not in (None, ""):
                event_id = str(raw_id).strip()
        if not event_name:
            raw_name = obj.get("event_name")
            if raw_name not in (None, ""):
                event_name = str(raw_name).strip()
        if event_id and event_name:
            break
    return event_id, event_name


def _event_name_from_json_lines(lines):
    """从 exp_main / unievent JSON 行提取首个非空 event_name。"""
    return _event_meta_from_json_lines(lines)[1]


def _jank_event_meta(package_dir, ev, exp_detail=None):
    """Jank 事件元信息：unievent → exp_detail → exp_main → summary 关键词。"""
    event_id = ""
    event_name = ""
    if ev:
        raw_id = ev.get("event_id")
        if raw_id not in (None, ""):
            event_id = str(raw_id).strip()
        raw_name = ev.get("event_name")
        if raw_name not in (None, ""):
            event_name = str(raw_name).strip()
    if not event_id or not event_name:
        eid, name = _event_meta_from_json_lines(exp_detail)
        if not event_id:
            event_id = eid
        if not event_name:
            event_name = name
    if not event_id or not event_name:
        # 打包在 tar / 展开目录里的 exp_main（Jank 无 crash 信号，_extract_exp_detail 可能跳过）
        em = _read_pkg_file(package_dir, "exp_main.txt")
        eid, name = _event_meta_from_json_lines(em)
        if not event_id:
            event_id = eid
        if not event_name:
            event_name = name
    if not event_name:
        summary = _find_summary(package_dir)
        if summary:
            for line in _read_lines(summary, 40):
                low = line.lower()
                if "focus timeout" in low:
                    event_name = "focus timeout"
                    break
                if "event_name" in low and ":" in line:
                    event_name = line.split(":", 1)[1].strip()[:80]
                    break
    return event_id, event_name


def _jank_event_name(package_dir, ev, exp_detail=None):
    """Jank 问题名：unievent event_name → exp_main → summary 关键词。"""
    return _jank_event_meta(package_dir, ev, exp_detail)[1]


def _jank_package_name(ev, fallback_package=""):
    """Jank 真实包名：unievent appname/proc → 已提取的 Package → 空。"""
    if ev:
        pkg, _comp = _parse_appname_identity(ev.get("appname") or ev.get("proc") or "")
        if pkg:
            return pkg
    fb = (fallback_package or "").strip()
    if fb and fb != "Jank" and re.match(r"^[\w.]+$", fb):
        return fb
    return ""


_JANK_TASK_HEADER_RE = re.compile(r"^\s*\* Task\{.*#(\d+)\b")
_JANK_TASK_HIST_RE = re.compile(r"^\s*Hist\s+#(\d+):\s*ActivityRecord\{(.*)\}")
_JANK_TASK_TOP_RESUMED_RE = re.compile(r"^\s*topResumedActivity=(ActivityRecord\{.*\})")
_JANK_APPNAME_TASK_RE = re.compile(r"\bt(\d+)\b")
_ACTIVITY_TOP_RECORD_RES = (
    re.compile(r"\btopResumedActivity=\s*(ActivityRecord\{[^}]+\})"),
    re.compile(r"\bResumedActivity:\s*(ActivityRecord\{[^}]+\})"),
    re.compile(r"\bmResumedActivity[:=]\s*(ActivityRecord\{[^}]+\})"),
    re.compile(r"\bmFocusedApp=\s*(ActivityRecord\{[^}]+\})"),
)
_ANR_PKG_TS_RE = re.compile(r"[_-](\d{4}-\d{2}-\d{2}-\d{6})$")


def _extract_task_root_from_dumpsys_lines(lines, component, appname=""):
    """从 ACTIVITY MANAGER dump 行提取顶层子 Activity 所在 Task 的根 Activity。"""
    if not component or not lines:
        return ""
    # dumpsys activity 前置的 Task 层级树也含 * Task{...}，优先只看 ACTIVITY MANAGER 段
    start = 0
    for idx, line in enumerate(lines):
        if "ACTIVITY MANAGER ACTIVITIES" in line:
            start = idx
            break
    tasks = []
    cur = None
    for raw in lines[start:]:
        m = _JANK_TASK_HEADER_RE.match(raw)
        if m:
            if cur is not None:
                tasks.append(cur)
            cur = {"id": m.group(1), "top": "", "hist": {}}
            continue
        if cur is None:
            continue
        m = _JANK_TASK_TOP_RESUMED_RE.match(raw)
        if m and not cur["top"]:
            _pkg, comp = _parse_appname_identity(m.group(1))
            if comp:
                cur["top"] = comp
            continue
        m = _JANK_TASK_HIST_RE.match(raw)
        if m:
            idx = int(m.group(1))
            _pkg, comp = _parse_appname_identity(m.group(2))
            if comp and idx not in cur["hist"]:
                cur["hist"][idx] = comp
    if cur is not None:
        tasks.append(cur)

    target_id = ""
    tm = _JANK_APPNAME_TASK_RE.search(appname or "")
    if tm:
        target_id = tm.group(1)
    candidates = []
    if target_id:
        candidates = [t for t in tasks if t["id"] == target_id]
    if not candidates:
        candidates = [t for t in tasks if t["top"] == component]
    for task in candidates:
        root = task["hist"].get(0)
        if root:
            return root
    return ""


def _extract_jank_task_root(package_dir, component, appname=""):
    """从已有 ``DUMPSYS_ACTIVITY`` 提取顶层子 Activity（.SubSettings）所在 Task 的根 Activity。

    仅使用事件包内已有 dump；输出归一化 ``pkg/.Activity``，不携带 task id 等运行时字段。
    """
    if not component:
        return ""
    lines = _read_uniview_basename(package_dir, "DUMPSYS_ACTIVITY")
    return _extract_task_root_from_dumpsys_lines(lines, component, appname)


def _anr_lifecycle_from_dumpsys_lines(lines):
    """从 Activity/Task dump 行提取 (顶层 Activity 组件, 所在 Task 根组件)。

    输出归一化 ``pkg/.Activity``，不含 task id 等运行时字段；缺 dump/身份返回空串。
    """
    if not lines:
        return "", ""
    top_record = ""
    for rx in _ACTIVITY_TOP_RECORD_RES:
        for raw in lines:
            m = rx.search(raw or "")
            if m:
                top_record = m.group(1)
                break
        if top_record:
            break
    if not top_record:
        return "", ""
    _pkg, comp = _parse_appname_identity(top_record)
    if not comp:
        return "", ""
    root = _extract_task_root_from_dumpsys_lines(lines, comp, top_record)
    return comp, root


def _anr_lifecycle_dumpsys_lines(package_dir):
    """读取 ANR 生命周期 dump 行：优先事件包内，其次同时间戳配对 Jank 包。

    Half ANR（data-app-anr/system-app-anr）仅落 anr_trace.txt 时，同设备同时间戳的
    Jank 事件包通常含完整 DUMPSYS_ACTIVITY，可补 Activity/Task 生命周期字段。
    """
    if not package_dir:
        return []
    lines = _read_uniview_basename(package_dir, "DUMPSYS_ACTIVITY")
    if lines:
        return lines
    base = os.path.basename(os.path.normpath(package_dir))
    m = _ANR_PKG_TS_RE.search(base)
    if not m:
        return []
    ts = m.group(1)
    device_dir = os.path.dirname(os.path.normpath(package_dir))
    if not os.path.isdir(device_dir):
        return []
    for name in sorted(os.listdir(device_dir)):
        if not name.startswith("Jank") or not name.endswith(ts):
            continue
        cand = os.path.join(device_dir, name)
        if not os.path.isdir(cand) or os.path.abspath(cand) == os.path.abspath(package_dir):
            continue
        lines = _read_uniview_basename(cand, "DUMPSYS_ACTIVITY")
        if lines:
            return lines
    return []


def _extract_caused_by_jank(package_dir, ev=None, exp_detail=None, package=""):
    """Jank 稳定去重指纹（作为 CausedBy 输出并被 dedup 直接比较）。

    格式：``<event_name>[ | id=<event_id>][ | component=<pkg/.Activity>][ | root=<Task根Activity>]``。
    ``root`` 取自事件包内 DUMPSYS_ACTIVITY（如 SubSettings 所在 Task 的根 Activity）；
    不含 task id/pid/时间等易变字段；缺身份时回退旧的 Jank 兜底格式。
    """
    if ev is None:
        ev = _uniview_info(package_dir)
    event_id, event_name = _jank_event_meta(package_dir, ev, exp_detail)
    appname = ""
    if ev:
        appname = ev.get("appname") or ev.get("proc") or ""
    _p, component = _parse_appname_identity(appname)
    if event_name:
        parts = [event_name]
        if event_id:
            parts.append("id=%s" % event_id)
        if component:
            parts.append("component=%s" % component)
            root = _extract_jank_task_root(package_dir, component, appname)
            if root and root != component:
                parts.append("root=%s" % root)
        return " | ".join(parts)[:200]
    pkg = _jank_package_name(ev, package)
    if component:
        return ("Jank | %s" % component)[:200]
    if pkg:
        return ("Jank | %s" % pkg)[:200]
    return ""


def _assert_message_from_lines(lines):
    """从 exp_main / unievent JSON 行提取首个非空 ``message``。"""
    if not lines:
        return ""
    for line in lines:
        s = (line or "").strip()
        if not s.startswith("{"):
            continue
        try:
            obj = json.loads(s)
        except (ValueError, json.JSONDecodeError):
            continue
        if not isinstance(obj, dict):
            continue
        msg = (obj.get("message") or "").strip()
        if msg:
            return msg[:200]
    return ""


def _extract_caused_by_assert(package_dir, ev=None, exp_detail=None):
    """Assert/WCN 稳定去重指纹。

    优先 ``unievent.message``（如 ``WCN-CP2-EXCEPTION WCN loopcheck erro!`` /
    ``WCN-CP2-EXCEPTION [CMD] ..., [REASON] ...``）；缺省再读 exp_main JSON 行。
    不用 ``event_name``（本批恒为 ``CP2 Assert``，过粗会误并）。
    """
    if ev is None:
        ev = _uniview_info(package_dir)
    if ev:
        msg = (ev.get("message") or "").strip()
        if msg:
            return msg[:200]
    msg = _assert_message_from_lines(exp_detail)
    if msg:
        return msg
    exp_main = _read_pkg_file(package_dir, "exp_main.txt")
    return _assert_message_from_lines(exp_main)


def _fallback_caused_by(expclass, package):
    """MTK 兜底逻辑：未获取到详细信息时随机串（200 字符），防止去重误合并。

    参照 MTK AnalyseAee：detail/caused_by 为空或 SWT/OCP reboot/HWT 等严重类型
    强制默认格式——每个问题单独看待，不与其他条目合并为一类。
    """
    rand = "".join(random.choice(string.ascii_letters + string.digits) for _ in range(200))
    return ("class:[%s] process:[%s] 未获取到详细信息格式，仅供 Jira 提交去重\n%s"
            % (expclass, package or "unknown", rand))


def _truncate(text, limit=4000):
    """截断并加标记，避免强行截断无提示。"""
    if len(text) > limit:
        return text[:limit] + "\n... (详情已截断，完整内容见问题包日志)"
    return text


_SWT_JAVA_FRAME_RE = re.compile(
    r"(?:^|\s)at\s+((?:[A-Za-z_$][\w$]*\.)+[A-Za-z_$][\w$]*\([^)]*\))"
)
_SWT_NATIVE_FRAME_RE = re.compile(r"((?:native:\s*)?#\d+\s+pc\s+[0-9a-fA-Fx]+.*)")


def _swt_top_frame_from_lines(lines, start_idx, blocked_text=""):
    """SWT 阻塞现场栈顶帧：从 Blocked in 行后取首个 Java/native 栈帧。"""
    if not lines or start_idx < 0:
        return ""
    for j in range(start_idx + 1, min(start_idx + 201, len(lines))):
        s = lines[j].strip()
        if not s:
            continue
        if "Blocked in" in s:
            pos = s.find("Blocked in")
            if not blocked_text or s[pos:] != blocked_text:
                break
        m = _SWT_JAVA_FRAME_RE.search(s)
        if m:
            return m.group(1).strip()[:160]
        m = _SWT_NATIVE_FRAME_RE.search(s)
        if m:
            return m.group(1).strip()[:160]
    return ""


def _extract_caused_by_swt(lines):
    """SWT CausedBy：优先 Blocked in 阻塞详情 + 阻塞线程栈顶帧（``| at=``）。

    优先取具体 ``Blocked in`` 行（含 logcat/watchdog 前缀归一化）；无 Blocked in
    时才回退泛化 ``WATCHDOG KILLING SYSTEM PROCESS`` 行；无阻塞详情时返回 ''，
    走 MTK 兜底（各自保留）。
    """
    blocked_text = ""
    blocked_idx = -1
    for idx, raw in enumerate(lines or ()):
        s = (raw or "").strip()
        if not s:
            continue
        pos = s.find("Blocked in")
        if pos >= 0:
            blocked_text = s[pos:]
            blocked_idx = idx
            break
    if blocked_idx < 0:
        for idx, raw in enumerate(lines or ()):
            s = (raw or "").strip()
            if "WATCHDOG KILLING SYSTEM PROCESS" in s:
                blocked_text = s
                blocked_idx = idx
                break
    if blocked_idx >= 0:
        frame = _swt_top_frame_from_lines(lines, blocked_idx, blocked_text)
        if frame:
            blocked_text = "%s | at=%s" % (blocked_text, frame)
        return blocked_text[:600]
    for idx, raw in enumerate(lines or ()):
        s = (raw or "").strip()
        if s.startswith("Subject:"):
            frame = _swt_top_frame_from_lines(lines, idx)
            if frame:
                s = "%s | at=%s" % (s, frame)
            return s[:600]
    return ""


def _swt_caused_by_lines(package_dir, primary_lines, extra_lines):
    """SWT CausedBy 多源：detail/exp_detail → SYS_ANDROID_LOG。"""
    for src in (primary_lines, extra_lines or ()):
        if not src:
            continue
        caused = _extract_caused_by_swt(src)
        if caused:
            return caused
    alog = _read_uniview_basename(package_dir, "SYS_ANDROID_LOG")
    return _extract_caused_by_swt(alog)


def _read_uniview_basename(package_dir, basename, max_lines=None):
    """读 uniview 聚合包内具名文件（tar/展开目录/包根）。"""
    import tarfile

    direct = os.path.join(package_dir, basename)
    if os.path.isfile(direct):
        return _read_lines(direct, max_lines)
    if not os.path.isdir(package_dir):
        return []
    for name in os.listdir(package_dir):
        p = os.path.join(package_dir, name)
        try:
            if name.endswith(".tar.gz") and os.path.isfile(p):
                with tarfile.open(p, "r:gz") as tf:
                    for member in tf.getmembers():
                        if (member.name == basename
                                or member.name.endswith("/" + basename)):
                            f = tf.extractfile(member)
                            if f:
                                lines = f.read().decode("utf-8", "replace").splitlines()
                                return lines[:max_lines] if max_lines else lines
            elif os.path.isdir(p) and re.match(r"^\d+-", name):
                for root, _dirs, files in os.walk(p):
                    if basename in files:
                        return _read_lines(os.path.join(root, basename), max_lines)
        except (OSError, tarfile.TarError, EOFError):
            continue
    return []


def _read_uniview_log_lines(package_dir, max_lines=None):
    """读取 uniview 聚合包内 Android 日志：SYS_ANDROID_LOG 优先，兼容 SYS_ANDROID_LOG_L。"""
    for basename in ("SYS_ANDROID_LOG", "SYS_ANDROID_LOG_L"):
        lines = _read_uniview_basename(package_dir, basename, max_lines)
        if lines:
            return lines
    return []


def _read_anr_traces_from_pkg(package_dir):
    """uniview tar/展开目录内 DATA_ANR_TRACES/* 内容列表。"""
    import tarfile

    traces = []
    if not os.path.isdir(package_dir):
        return traces
    for name in os.listdir(package_dir):
        p = os.path.join(package_dir, name)
        try:
            if name.endswith(".tar.gz") and os.path.isfile(p):
                with tarfile.open(p, "r:gz") as tf:
                    for member in tf.getmembers():
                        if "/DATA_ANR_TRACES/" in member.name and not member.isdir():
                            f = tf.extractfile(member)
                            if f:
                                traces.append(
                                    f.read().decode("utf-8", "replace").splitlines())
            elif os.path.isdir(p) and re.match(r"^\d+-", name):
                for root, _dirs, files in os.walk(p):
                    if "DATA_ANR_TRACES" in root:
                        for fn in files:
                            try:
                                with open(os.path.join(root, fn),
                                          encoding="utf-8", errors="replace") as fh:
                                    traces.append(fh.read().splitlines())
                            except OSError:
                                continue
        except (OSError, tarfile.TarError, EOFError):
            continue
    return traces


def _detect_anr_subtype(lines):
    """ABPS ANR 7 子类型；无匹配返回 ''。"""
    for tag, pattern in anr_subtypes():
        for line in lines:
            if pattern in line:
                return tag
    return ""


def _lines_for_anr_subtype(package_dir, detail_lines, exp_detail):
    """ANR 子类型检测用行集合。"""
    lines = list(detail_lines)
    if exp_detail:
        lines.extend(exp_detail)
    trace = _find_file(package_dir, ("anr_trace.txt",))
    if trace:
        lines.extend(_read_lines(trace))
    for tr in _read_anr_traces_from_pkg(package_dir):
        lines.extend(tr)
    lines.extend(_read_uniview_log_lines(package_dir, max_lines=80000))
    return lines


def _extract_sysinfo_context(package_dir, max_per_kind=3):
    """ABPS sysinfo 上下文行（lmk/oom/io），写入 Detail 附录。"""
    found = []
    seen = set()
    for kind, pattern, log_name in sysinfo_patterns():
        if kind in seen:
            continue
        count = 0
        for line in _read_uniview_basename(package_dir, log_name, max_lines=80000):
            if pattern in line:
                found.append(line.strip())
                count += 1
                if count >= max_per_kind:
                    seen.add(kind)
                    break
    return found


def _extract_cpassert_context(package_dir, max_lines=5):
    """ABPS stab_cpassert 命中行，写入 Detail。"""
    out = []
    for line in _read_uniview_basename(package_dir, "SYS_ANDROID_LOG", max_lines=80000):
        if any(p in line for p in cpassert_patterns()):
            out.append(line.strip())
            if len(out) >= max_lines:
                break
    return out


def _extract_swt_half_note(package_dir):
    """SWT half（WAITED_HALF）说明，写入 Detail。"""
    for line in _read_uniview_basename(package_dir, "SYS_ANDROID_LOG", max_lines=80000):
        if "WAITED_HALF" in line:
            return "half watchdog (WAITED_HALF)"
    for line in _read_uniview_basename(package_dir, "exp_detail.txt", max_lines=5000):
        if "WAITED_HALF" in line:
            return "half watchdog (WAITED_HALF)"
    return ""


def _je_am_crash_exception(line):
    """解析 am_crash: [...,Exception,...] 中异常类（ABPS events.log / SYS_ANDROID_LOG）。"""
    m = _AM_CRASH_RE.search(line)
    if not m:
        return ""
    parts = m.group(1).split(",")
    if len(parts) < 5:
        return ""
    exc = parts[4].strip()
    if re.match(r"^(android\.|java\.|com\.|dalvik\.)\S*(Exception|Error)\b", exc):
        return exc
    if "." in exc and ("Exception" in exc or "Error" in exc):
        return exc
    return ""


def _je_caused_by_from_am_crash_lines(lines):
    for line in lines:
        exc = _je_am_crash_exception(line)
        if exc:
            return exc[:200]
    return ""


_ANDROID_RUNTIME_PREFIX_RE = re.compile(r"AndroidRuntime\s*:\s*(.*)$")
_JAVA_EXC_CLASS_RE = re.compile(
    r"^\s*(?:[a-zA-Z0-9_.$]+)?(?:Exception|Error)(?::|\s|$)"
)
_JE_EXC_LINE_RE = re.compile(
    r"^(?:[A-Za-z_$][\w$]*\.)*[A-Za-z_$][\w$]*(?:Exception|Error)(?:\$[\w$]+)?(?::.*|\s.*|)$"
)
_JE_AT_FRAME_RE = re.compile(r"^at\s+(.+)$")


def _strip_logcat_android_runtime(line):
    """剥离 logcat / ylog 行前缀（如 ``C135C9B 12-16 22:04:51.120 21826 21826 E AndroidRuntime: ...``）。"""
    m = _ANDROID_RUNTIME_PREFIX_RE.search(line)
    if m:
        return m.group(1).strip()
    return line.strip()


def _je_caused_by_from_lines(lines):
    """JE CausedBy：Caused by / Java 异常行 + 首个栈顶帧 / FATAL EXCEPTION / am_crash。

    兼容纯 dropbox 文本（无 logcat 前缀）以及 logcat / crash_logcat / ylog
    （带 ``E AndroidRuntime: `` 前缀）：优先取具体 ``Caused by:`` 或异常类名行，
    避免被 ``E AndroidRuntime: FATAL EXCEPTION: main`` 抢先匹配而丢失真正异常类；
    并附加该异常行后的首个 ``at ...`` 栈顶帧，输出 ``<异常行> | at=<帧>``。
    """
    caused_by_entries = []
    exc_entries = []
    fatal_entries = []
    current = None
    for raw in lines:
        s = _strip_logcat_android_runtime(raw).strip()
        if not s:
            continue
        if "Caused by:" in s:
            text = s if s.startswith("Caused by:") else s[s.index("Caused by:"):].strip()
            current = {"text": text, "frame": ""}
            caused_by_entries.append(current)
            continue
        if _JE_EXC_LINE_RE.match(s):
            current = {"text": s, "frame": ""}
            exc_entries.append(current)
            continue
        if s.startswith("FATAL EXCEPTION"):
            current = {"text": s, "frame": ""}
            fatal_entries.append(current)
            continue
        if current is not None and not current["frame"]:
            m = _JE_AT_FRAME_RE.match(s)
            if m:
                current["frame"] = m.group(1).strip()[:160]
                current = None
    entry = None
    if caused_by_entries:
        entry = caused_by_entries[-1]
    elif exc_entries:
        entry = exc_entries[0]
    elif fatal_entries:
        entry = fatal_entries[0]
    if entry is not None:
        text = entry["text"]
        if entry["frame"]:
            text = "%s | at=%s" % (text, entry["frame"])
        return text[:300]
    return _je_caused_by_from_am_crash_lines(lines)


_KE_SIGNAL_NAMES = {
    1: "SIGHUP", 2: "SIGINT", 3: "SIGQUIT", 4: "SIGILL", 5: "SIGTRAP",
    6: "SIGABRT", 7: "SIGBUS", 8: "SIGFPE", 9: "SIGKILL", 10: "SIGUSR1",
    11: "SIGSEGV", 12: "SIGUSR2", 13: "SIGPIPE", 14: "SIGALRM", 15: "SIGTERM",
    16: "SIGSTKFLT", 17: "SIGCHLD", 18: "SIGCONT", 19: "SIGSTOP", 20: "SIGTSTP",
    21: "SIGTTIN", 22: "SIGTTOU", 23: "SIGURG", 24: "SIGXCPU", 25: "SIGXFSZ",
    26: "SIGVTALRM", 27: "SIGPROF", 28: "SIGWINCH", 29: "SIGIO", 30: "SIGPWR",
    31: "SIGSYS",
}
_KE_BRACKET_FRAME_RE = re.compile(r"\[\s*<[0-9a-fA-Fx]+>\s*\]\s*(.+)$")
_KE_PC_IS_RE = re.compile(r"\bPC is at\s+(.+)$", re.I)
_KE_PC_LINE_RE = re.compile(r"\bpc\s*[:=]\s*(.+)$", re.I)
_KE_NATIVE_FRAME_RE = re.compile(r"#\d+\s+pc\s+[0-9a-fA-Fx]+.*", re.I)
_KE_CALL_SYMBOL_RE = re.compile(
    r"(\b[A-Za-z_][\w.$]*\+0x[0-9a-fA-F]+(?:/0x[0-9a-fA-F]+)?(?:\s*\[[^\]]+\])?)")


def _normalize_ke_signal_line(line):
    def repl(m):
        num = int(m.group(1))
        name = _KE_SIGNAL_NAMES.get(num)
        if name:
            return "killed by signal %d (%s)" % (num, name)
        return m.group(0)
    return re.sub(r"killed by signal\s+(\d+)\b", repl, line, flags=re.I)


def _ke_top_frame_from_lines(lines, start_idx):
    """KE 栈顶帧：cause 行后首个内核栈帧（去绝对地址，保留符号/偏移/模块）。"""
    if not lines or start_idx < 0:
        return ""
    in_call_trace = False
    for j in range(start_idx + 1, min(start_idx + 161, len(lines))):
        s = (lines[j] or "").strip()
        if not s:
            continue
        if re.search(
                r"\b(?:Kernel panic\b|Native hang monitor trigger\b)", s, re.I):
            break
        if re.search(r"\bCall trace:\s*$", s, re.I):
            in_call_trace = True
            continue
        m = _KE_BRACKET_FRAME_RE.search(s)
        if m:
            return m.group(1).strip()[:160]
        m = _KE_PC_IS_RE.search(s)
        if m:
            return m.group(1).strip()[:160]
        m = _KE_PC_LINE_RE.search(s)
        if m:
            return m.group(1).strip()[:160]
        m = _KE_NATIVE_FRAME_RE.search(s)
        if m:
            return m.group(0).strip()[:160]
        if in_call_trace:
            m = _KE_CALL_SYMBOL_RE.search(s)
            if m:
                return m.group(1).strip()[:160]
    return ""


def _ke_caused_by_from_lines(lines, rules=None):
    """KE CausedBy：NativeHang 优先，其次 panic，最后 killed by signal（ABPS kernelcommon）。

    panic 优先具体 ``Kernel panic`` 行；cause 后首个内核栈帧输出 ``| at=<栈顶帧>``。
    ``killed by signal <N>`` 附标准信号符号名，避免 dedup 去数字后串号误并。
    """
    ke_rules = (rules or get_active_rules()).get("KE", {})
    patterns = ke_rules.get("patterns", [
        "Native hang monitor trigger", "panic", "killed by signal"])
    lines = list(lines or ())
    for pat in patterns:
        if pat == "panic":
            idx = -1
            for i, line in enumerate(lines):
                if re.search(r"\bKernel panic\b", line or "", re.I):
                    idx = i
                    break
            if idx < 0:
                for i, line in enumerate(lines):
                    if "panic" in (line or "").lower():
                        idx = i
                        break
            if idx < 0:
                continue
            s = lines[idx].strip()
            m = re.search(r"(Kernel panic\b.*)$", s, re.I)
            cause = m.group(1).strip() if m else s
        elif pat == "killed by signal":
            idx = -1
            for i, line in enumerate(lines):
                if pat in (line or ""):
                    idx = i
                    break
            if idx < 0:
                continue
            cause = _normalize_ke_signal_line(lines[idx].strip())
        else:
            idx = -1
            for i, line in enumerate(lines):
                if pat in (line or ""):
                    idx = i
                    break
            if idx < 0:
                continue
            s = lines[idx].strip()
            m = re.search(r"(Native hang monitor trigger\b.*)$", s, re.I)
            cause = m.group(1).strip() if (pat == "Native hang monitor trigger" and m) else s
        frame = _ke_top_frame_from_lines(lines, idx)
        if frame:
            cause = "%s | at=%s" % (cause, frame)
        return cause[:400]
    return ""


def _detail_appendix(package_dir, expclass, detail_lines, exp_detail):
    """Detail 类型附加段（ANR 子类型 / SWT half / sysinfo / cpassert）。"""
    extra = []
    if expclass == "ANR":
        subtype = _detect_anr_subtype(_lines_for_anr_subtype(package_dir, detail_lines, exp_detail))
        if subtype:
            extra = ["--- ANR 子类型 ---", "ANR子类型: %s" % subtype]
    elif expclass == "SWT":
        half = _extract_swt_half_note(package_dir)
        if half:
            extra = ["--- SWT 状态 ---", half]
    sysinfo = _extract_sysinfo_context(package_dir)
    if sysinfo:
        extra += ["--- 系统态上下文 ---"] + sysinfo[:12]
    if expclass in ("Assert", "WCN", "MSP"):
        cpassert = _extract_cpassert_context(package_dir)
        if cpassert:
            extra += ["--- Assert/Modem 现场 ---"] + cpassert
    return extra


def _anr_main_stack_top(tr):
    """half ANR trace 的 main 线程栈顶帧（at 行），作为 ANR 去重特征。"""
    in_main = False
    for line in tr:
        s = line.strip()
        if s.startswith('"main"'):
            in_main = True
            continue
        if in_main:
            if s.startswith("at ") or re.match(r"^#\d+", s):
                return s[:120]
            if s.startswith('"'):
                break
    return ""


def _is_generic_anr_subject(text):
    """half ANR 的通用 Subject（含 pid/时间）不是根因，不能作为 ANR 指纹。"""
    return (text or "").strip().startswith("Half ANR dump")


_ANR_FOCUS_TIMEOUT_RE = re.compile(r"does not have a focused window", re.I)
_ANR_INTENT_ACT_RE = re.compile(r"\bact=([^\s}]+)")
_ANR_INTENT_CMP_RE = re.compile(r"\bcmp=([^\s}]+)")


def _normalize_anr_reason(reason):
    """规范化 ANR Subject/Reason：去动态 token/坐标等噪音，保留稳定根因短语。"""
    text = " ".join(str(reason or "").split())
    if not text:
        return ""
    low = text.lower()
    if "input dispatching timed out" in low:
        if _ANR_FOCUS_TIMEOUT_RE.search(text):
            return "Input dispatching timed out (Application does not have a focused window)."
        return "Input dispatching timed out"
    if "contentprovider not responding" in low or "content provider not responding" in low:
        return "ContentProvider not responding"
    if "broadcast of intent" in low:
        act = _ANR_INTENT_ACT_RE.search(text)
        cmp_ = _ANR_INTENT_CMP_RE.search(text)
        details = []
        if act:
            details.append("act=%s" % act.group(1))
        if cmp_:
            details.append("cmp=%s" % cmp_.group(1))
        if details:
            return ("Broadcast of Intent (%s)" % ", ".join(details))[:200]
        return "Broadcast of Intent"
    return text[:200]


def _anr_reason_from_lines(lines):
    """从已有 ANR 文本提取明确原因：Subject / Reason / am_anr reason。

    优先 Subject（exp_detail / dropbox 中的 ANR 原因），其次日志 Reason 行与 am_anr 载荷；
    忽略 Half ANR dump 这类通用 half 头；多次出现时取最后一条（日志中最新）。
    """
    subject = ""
    reason = ""
    for raw in lines or ():
        s = (raw or "").strip()
        if not s:
            continue
        if "Subject:" in s:
            val = s.split("Subject:", 1)[1].strip()
            if val and not _is_generic_anr_subject(val):
                subject = val
        elif "Reason:" in s:
            val = s.split("Reason:", 1)[1].strip()
            if val and not _is_generic_anr_subject(val):
                reason = val
        elif "am_anr" in s and "[" in s and "]" in s:
            payload = s[s.index("[") + 1:s.rindex("]")]
            parts = payload.split(",", 4)
            if len(parts) == 5:
                val = parts[4].strip()
                if val and not _is_generic_anr_subject(val):
                    reason = val
    return _normalize_anr_reason(subject or reason)


def _anr_activity_from_lines(lines):
    """从已有 ANR 文本提取 Activity 组件（exp_detail 的 Activity 行）。"""
    for raw in lines or ():
        s = (raw or "").strip()
        if "Activity:" not in s:
            continue
        val = s.split("Activity:", 1)[1].strip()
        if val and val.lower() not in ("none", "null", "unknown"):
            return val
    return ""


def _read_supplemental_sidecar_lines(package_dir, names, max_lines=4000):
    """读取发生目录内采集期侧车文件（dropbox_detail.txt / crash_logcat.txt / anr_trace.txt 等）。"""
    out = []
    for name in names:
        p = _find_file(package_dir, (name,))
        if p:
            out.extend(_read_lines(p, max_lines))
    return out


_NE_FRAME_LINE_RE = re.compile(r"^#\d+\s+pc\s+[0-9a-fA-Fx]+", re.I)


def _ne_top_frame_from_lines(lines):
    """NE CausedBy 栈顶帧：``backtrace:`` 后首条 ``#NN pc ...`` 帧行（含 pc/库/符号）。"""
    if not lines:
        return ""
    for i, line in enumerate(lines):
        if line.strip() != "backtrace:":
            continue
        first_nonempty = ""
        for j in range(i + 1, min(i + 20, len(lines))):
            s = lines[j].strip()
            if not s:
                continue
            if _NE_FRAME_LINE_RE.match(s):
                return s[:200]
            if not first_nonempty:
                first_nonempty = s
        if first_nonempty:
            return first_nonempty[:200]
    return ""


def _ne_caused_by_from_lines(lines):
    frame = _ne_top_frame_from_lines(lines)
    if frame:
        return frame
    for line in lines or ():
        m = _SIGNAL_RE.search(line)
        if m:
            return line.strip()[:200]
    return ""


def extract_caused_by(expclass, package_dir, extra_lines=None):
    """按 ExpClass 提取 CausedBy 关键行。

    extra_lines: 无 detail.txt 时兜底内容（uniview 包用 tar 内 exp_detail 行）。
    支持采集期侧车 ``dropbox_detail.txt`` / ``crash_logcat.txt``（应对 uniview 节流无 tar.gz 场景）。
    """
    detail = _find_file(package_dir, ("detail.txt", "dropbox_detail.txt"))
    if detail is None:
        lines = list(extra_lines or [])
    else:
        lines = _read_lines(detail)
    if expclass == "ANR":
        # 明确原因（Subject / Reason / am_anr）优先；half ANR（无明确原因）仍回退 main 栈顶帧
        meta_lines = list(lines)
        if detail is not None and extra_lines:
            meta_lines.extend(extra_lines)
        reason = _anr_reason_from_lines(meta_lines)
        activity = _anr_activity_from_lines(meta_lines)
        life_activity, life_root = _anr_lifecycle_from_dumpsys_lines(meta_lines)
        if not life_activity:
            life_activity, life_root = _anr_lifecycle_from_dumpsys_lines(
                _anr_lifecycle_dumpsys_lines(package_dir))
        if not activity:
            activity = life_activity
        root = ""
        if life_root and life_root != (life_activity or activity):
            root = life_root

        trace_sources = []
        for candidate in ("anr_trace.txt", "dropbox_detail.txt"):
            trace = _find_file(package_dir, (candidate,))
            if trace:
                trace_sources.append(_read_lines(trace))
        trace_sources.extend(_read_anr_traces_from_pkg(package_dir))
        top = ""
        for tr in trace_sources:
            top = _anr_main_stack_top(tr)
            if top:
                break
        if not top:
            top = _anr_main_stack_top(lines)
        if not top and detail is not None and extra_lines:
            top = _anr_main_stack_top(extra_lines)

        if not reason:
            for tr in trace_sources:
                reason = _anr_reason_from_lines(tr)
                if reason:
                    break
        if not reason:
            alog = _read_uniview_log_lines(package_dir, max_lines=80000)
            reason = _anr_reason_from_lines(alog)

        if reason:
            parts = [reason]
            if activity:
                parts.append("activity=%s" % activity)
            if root:
                parts.append("root=%s" % root)
            if top:
                parts.append("main=%s" % top)
            return " | ".join(parts)[:300]
        if top:
            if activity or root:
                # half ANR 有生命周期字段时以 activity/root 为准，不再拼接所有组共用的 main 栈帧，
                # 避免公共后缀稀释相似度导致不同页面被 dedup 误并。
                parts = []
                if activity:
                    parts.append("activity=%s" % activity)
                if root:
                    parts.append("root=%s" % root)
                return " | ".join(parts)[:300]
            return top
        subj = ""
        for line in meta_lines:
            if "Subject:" in line:
                subj = line.strip().split("Subject:", 1)[1].strip() or subj
        if subj:
            return subj[:200]
        return ""
    elif expclass_family(expclass) == "NE":
        # CausedBy：backtrace 首帧（含 pc + 库 + 符号），对齐金标准语义
        caused = _ne_caused_by_from_lines(lines)
        if caused:
            return caused
        # uniview 包（无 detail.txt）：从 exp_detail/tombstone 兜底提取
        if extra_lines and lines is not extra_lines:
            caused = _ne_caused_by_from_lines(extra_lines)
            if caused:
                return caused
        # 平台源 tombstone 包：包内 tombstone.txt（完整现场）兜底
        for fallback in ("tombstone.txt", "anr_trace.txt"):
            p = os.path.join(package_dir, fallback)
            if os.path.isfile(p):
                caused = _ne_caused_by_from_lines(_read_lines(p))
                if caused:
                    return caused
        return ""
    elif expclass == "SWT":
        return _swt_caused_by_lines(package_dir, lines, extra_lines)
    elif expclass == "KE":
        caused = _ke_caused_by_from_lines(lines)
        if caused:
            return caused
        if extra_lines and lines is not extra_lines:
            caused = _ke_caused_by_from_lines(extra_lines)
            if caused:
                return caused
        dump = _read_pkg_file(package_dir, "dump_report.txt")
        caused = _ke_caused_by_from_lines(dump)
        if caused:
            return caused
        for src in get_active_rules().get("KE", {}).get(
                "kernel_sources", ["SYS_KERNEL_LOG"]):
            klog = _read_uniview_basename(package_dir, src, max_lines=80000)
            caused = _ke_caused_by_from_lines(klog)
            if caused:
                return caused
        return ""
    elif expclass == "Jank":
        return _extract_caused_by_jank(package_dir, exp_detail=extra_lines)
    else:  # JE 等
        caused = _je_caused_by_from_lines(lines)
        if caused:
            return caused
        if extra_lines and lines is not extra_lines:
            caused = _je_caused_by_from_lines(extra_lines)
            if caused:
                return caused
        sidecar = _read_supplemental_sidecar_lines(
            package_dir, ("dropbox_detail.txt", "crash_logcat.txt"),
        )
        if sidecar:
            caused = _je_caused_by_from_lines(sidecar)
            if caused:
                return caused
        alog = _read_uniview_basename(package_dir, "SYS_ANDROID_LOG", max_lines=80000)
        caused = _je_caused_by_from_lines(alog)
        if caused:
            return caused
        for src in get_active_rules().get("JE", {}).get(
                "am_crash_sources", ["SYS_ANDROID_LOG", "events.log"]):
            if src == "SYS_ANDROID_LOG":
                continue
            log_lines = _read_uniview_basename(package_dir, src, max_lines=80000)
            caused = _je_caused_by_from_am_crash_lines(log_lines)
            if caused:
                return caused
        return ""
    return ""


def _read_pkg_file(package_dir, suffix):
    """读聚合包内匹配 suffix 的首个文件内容行：tar.gz 文件流式 / 展开目录直接读。

    展锐 Reboot 等类型聚合包在设备上即展开为目录（名 {seq}-{ts}.tar.gz，非压缩文件）。
    """
    import tarfile

    for name in os.listdir(package_dir):
        p = os.path.join(package_dir, name)
        if name.endswith(".tar.gz") and os.path.isfile(p):
            try:
                with tarfile.open(p, "r:gz") as tf:
                    for member in tf.getmembers():
                        if member.name.endswith(suffix):
                            f = tf.extractfile(member)
                            if f:
                                return f.read().decode("utf-8", "replace").splitlines()
            except (OSError, tarfile.TarError, EOFError):
                continue
        elif os.path.isdir(p):
            for root, _dirs, files in os.walk(p):
                for f in files:
                    if f.endswith(suffix):
                        try:
                            with open(os.path.join(root, f),
                                      encoding="utf-8", errors="replace") as fh:
                                return fh.read().splitlines()
                        except OSError:
                            continue
    return []


def _extract_tombstone_key(tb_lines):
    """tombstone 关键段：头部（Build/signal/Abort message/寄存器）+ backtrace 前 15 帧。"""
    out = []
    for i, line in enumerate(tb_lines[:80]):
        out.append(line)
        if line.strip() == "backtrace:":
            for j in range(i + 1, min(i + 16, len(tb_lines))):
                out.append(tb_lines[j])
            break
    return out


def _extract_subject(expclass, lines, ev):
    """Subject（一眼定位行，参照 MTK __exp_main 的 Subject 语义）。"""
    if expclass_family(expclass) == "NE":
        for line in lines:
            s = line.strip()
            if s.startswith("Abort message:"):
                return s
        for line in lines:
            m = _SIGNAL_RE.search(line)
            if m:
                return line.strip()
    elif expclass == "JE":
        for line in lines:
            s = line.strip()
            if s.startswith("Caused by:"):
                return s
        for line in lines:
            s = line.strip()
            if re.match(r"^(android\.|java\.|com\.|dalvik\.)\S*(Exception|Error)\b", s):
                return s
    elif expclass == "ANR":
        for line in lines:
            s = line.strip()
            if s.startswith("Subject:"):
                return s[len("Subject:"):].strip() or s
        for line in lines:
            if "not responding" in line.lower() or "am_anr" in line.lower():
                return line.strip()
    elif expclass == "SWT":
        for line in lines:
            if "watchdog" in line.lower() and ":" in line:
                return line.strip()
    elif expclass == "SR":
        if ev and ev.get("reboot_reason"):
            return "reboot_reason: %s" % ev["reboot_reason"].strip()
        for line in lines:
            if "bootcause" in line.lower() or "reboot" in line.lower():
                return line.strip()
    if ev:
        for key in ("event_name", "message"):
            if ev.get(key):
                return "%s: %s" % (key, ev[key])
    return ""


def _extract_frames(expclass, lines):
    """栈帧（MTK 风格：native 帧带 native: 前缀，Java 帧 at 原样），最多 20 行。"""
    frames = []
    if expclass_family(expclass) == "NE":
        in_bt = False
        for line in lines:
            s = line.strip()
            if s == "backtrace:":
                in_bt = True
                continue
            if in_bt:
                if re.match(r"^#\d+", s):
                    frames.append("native: %s" % s)
                elif not s:
                    break
    else:
        for line in lines:
            s = line.strip()
            if re.match(r"^at [\w.]+\(", s):
                frames.append(s)
            elif frames and not s:
                break
    return frames[:20]


def _build_detail(expclass, package_dir, exp_detail, ev, summary,
                  version, sn, package, pid, detail_lines):
    """Detail 主体（对齐 MTK 识别报告模板）。

    Device_id / 解析库版本 / 手机版本 / 异常包名（含应用版本）/ 异常进程 / pid /
    Backtrace（根因行 + 栈帧）+ 类型附加现场段（SR dump_report / NE tombstone 等）。
    """
    lines = exp_detail or []
    header = [
        "Device_id: %s" % sn,
        "解析库版本：%s" % _LIB_VERSION,
        "手机版本：['%s']" % version,
        "异常包名：['%s%s']" % (package, _pkg_version_suffix(detail_lines)),
        "异常进程：['%s']" % package,
    ]
    if pid:
        header.append("pid：['%s']" % pid)

    subject = _extract_subject(expclass, lines, ev)
    frames = _extract_frames(expclass, lines)
    bt = []
    if subject:
        bt.append(subject)
    bt.extend(frames)

    extra = []
    if expclass == "SR":
        dump = _read_pkg_file(package_dir, "dump_report.txt")
        if dump:
            extra = ["--- dump_report.txt（重启现场）---"] + dump[:60]
        else:
            klog = _read_pkg_file(package_dir, "SYS_KERNEL_LOG")
            if klog:
                extra = ["--- SYS_KERNEL_LOG 尾部（重启原因）---"] + klog[-60:]
            elif ev:
                # 设备空 tar 等：事件元信息（reboot_reason/file_path 线索）
                extra = ["--- unievent_info ---",
                         json.dumps(ev, ensure_ascii=False)]
    elif expclass in ("Jank", "Assert", "WCN"):
        em = _read_pkg_file(package_dir, "exp_main.txt")
        if em:
            extra = ["--- exp_main（事件描述）---"] + em
        if ev:
            extra += ["--- unievent_info ---",
                      json.dumps(ev, ensure_ascii=False)]
    elif expclass_family(expclass) == "NE" and not lines:
        tb_lines = _pick_tombstone_lines(package_dir, ev)
        if tb_lines:
            if not subject:
                subject = _extract_subject(expclass, tb_lines, ev)
            if not frames:
                frames = _extract_frames(expclass, tb_lines)
            extra = ["--- tombstone 关键段 ---"] + _extract_tombstone_key(tb_lines)[:60]
    elif expclass == "ANR" and not lines:
        trace = _find_file(package_dir, ("anr_trace.txt",))
        if trace:
            tr = _read_lines(trace)
            if not subject:
                subject = _extract_subject(expclass, tr, ev)
            if not frames:
                frames = _extract_frames(expclass, tr)
            extra = ["--- ANR trace 头部 ---"] + tr[:20]
    elif expclass == "JE" and not lines:
        detail = _find_file(package_dir, ("detail.txt",))
        if detail:
            dl = _read_lines(detail)
            if not subject:
                subject = _extract_subject(expclass, dl, ev)
            if not frames:
                frames = _extract_frames(expclass, dl)
    elif expclass == "SWT" and not lines:
        detail = _find_file(package_dir, ("detail.txt",))
        if detail:
            dl = _read_lines(detail)
            if not subject:
                subject = _extract_subject(expclass, dl, ev)
            if not frames:
                frames = _extract_frames(expclass, dl)

    appendix = _detail_appendix(package_dir, expclass, detail_lines, exp_detail)
    if appendix:
        if extra:
            extra.extend([""] + appendix)
        else:
            extra = appendix

    bt = []
    if subject:
        bt.append(subject)
    bt.extend(frames)
    parts = header + ["Backtrace："] + bt
    if extra:
        parts.append("")
        parts.extend(extra)
    # 统一 Device_id 模板：即使无现场也输出模板（不回退 summary）
    return _truncate("\n".join(parts))


def _has_abnormal_reboot_signal(package_dir, ev):
    """判断 Reboot 包是否存在异常重启信号（watchdog/panic/sysdump/minidump 等）。"""
    if ev:
        reasons = list(ev.get("reboot_reasons") or [])
        if ev.get("reboot_reason"):
            reasons.append(ev["reboot_reason"])
        for r in reasons:
            low = str(r).strip().lower()
            if any(kw in low for kw in _ABNORMAL_REBOOT_KEYWORDS):
                return True
        file_paths = ev.get("file_path") or []
        if isinstance(file_paths, str):
            file_paths = [file_paths]
        for fp in file_paths:
            low_fp = str(fp).lower()
            if any(kw in low_fp for kw in ("minidump", "sysdump", "ramdump")):
                return True

    dump = _read_pkg_file(package_dir, "dump_report.txt")
    if dump:
        dump_text = "\n".join(dump[:80]).lower()
        if any(kw in dump_text for kw in _ABNORMAL_REBOOT_KEYWORDS):
            return True
    return False


def _is_normal_reboot(package_dir, ev=None):
    """区分正常重启与异常重启：仅当存在明确正常重启信号且无异常信号时返回 True。"""
    if _has_abnormal_reboot_signal(package_dir, ev):
        return False

    if ev:
        reasons = list(ev.get("reboot_reasons") or [])
        if ev.get("reboot_reason"):
            reasons.append(ev["reboot_reason"])
        for r in reasons:
            low = str(r).strip().lower()
            if low in _NORMAL_REBOOT_EXACT or low.startswith("reboot into normal"):
                return True

    dump = _read_pkg_file(package_dir, "dump_report.txt")
    if dump:
        dump_text = "\n".join(dump[:80]).lower()
        if "reboot into normal" in dump_text:
            return True
    return False


def _extract_sr_reboot_reason(package_dir, ev=None):
    """提取 SR 异常重启原因：优先 unievent_info 主因，通用 sysdump 提示时回退 dump_report.txt。"""
    ev_reason = str((ev or {}).get("reboot_reason") or "").strip()
    if ev_reason and ev_reason.lower() not in _GENERIC_REBOOT_REASONS:
        return ev_reason
    dump = _read_pkg_file(package_dir, "dump_report.txt")
    if dump:
        for line in dump[:80]:
            m = re.search(r"exception_reboot_reason\s*(?:is|:)\s*(\S+)", line, re.IGNORECASE)
            if m:
                val = m.group(1).strip()
                if val and val.lower() not in _GENERIC_REBOOT_REASONS:
                    return val
    return ev_reason


_ADDR_BRACKET_RE = re.compile(r"\[<[0-9a-fA-Fx]+>\]\s*")
_SR_PANIC_CAUSED_BY_PREFIXES = ("exception_panic_reason:", "exception_pc_symbol:")


def _extract_sr_kernel_crash_caused_by(package_dir):
    """从 dump_report.txt 提取 kernel_crash / panic 稳定指纹作为 CausedBy，供同类内核崩溃去重合并。"""
    dump = _read_pkg_file(package_dir, "dump_report.txt")
    if not dump:
        return ""
    panic_reason = ""
    pc_symbol = ""
    stack_frames = []
    in_stack = False
    for raw in dump[:120]:
        s = raw.strip()
        if not s:
            in_stack = False
            continue
        if s.lower().startswith("-exception_panic_reason:"):
            panic_reason = s.split(":", 1)[1].strip()
            in_stack = False
        elif s.lower().startswith("-exception_pc_symbol:"):
            pc_symbol = _ADDR_BRACKET_RE.sub("", s.split(":", 1)[1]).strip()
            in_stack = False
        elif s.lower().startswith("-exception_stack_info:"):
            first = _ADDR_BRACKET_RE.sub("", s.split(":", 1)[1]).strip()
            if first:
                stack_frames.append(first)
            in_stack = True
        elif in_stack:
            if s.startswith("-"):
                in_stack = False
            elif len(stack_frames) < 4:
                cleaned = _ADDR_BRACKET_RE.sub("", s).strip()
                if cleaned:
                    stack_frames.append(cleaned)
    if not panic_reason and not pc_symbol:
        return ""
    parts = []
    if panic_reason:
        parts.append("exception_panic_reason: %s" % panic_reason)
    if pc_symbol:
        parts.append("exception_pc_symbol: %s" % pc_symbol)
    parts.extend(stack_frames[:4])
    return "\n".join(parts)


def _collect_package(package_dir, version, device):
    type_dash, ts = _parse_package_name(package_dir)
    exp_type = _UNIVIEW_EVENT_ID_SUFFIX_RE.sub("", type_dash)
    ev = _uniview_info(package_dir)
    exp_type = _resolve_uniview_exp_type(package_dir, exp_type, ev)
    expclass = classify(exp_type)
    if expclass == exp_type:
        # uniview 独有类型（Jank/Assert/WCN/Boot Category）在包名里
        base = os.path.basename(package_dir)
        for name, pat in (("Jank", _JANK_RE), ("Assert", _ASSERT_RE), ("WCN", _WCN_RE)):
            if pat.search(base):
                expclass = name
                break

    if expclass == "SR" and _is_normal_reboot(package_dir, ev):
        return None

    detail = _find_file(package_dir, ("detail.txt", "dropbox_detail.txt", "crash_logcat.txt"))
    detail_lines = _read_lines(detail) if detail else []
    package = _extract_package(detail_lines, package_dir)
    # exp_detail 先取（uniview 包 CausedBy/Detail 兜底，流式解包）
    exp_detail = _extract_exp_detail(package_dir)
    caused_by = extract_caused_by(expclass, package_dir, exp_detail)
    if not caused_by and expclass not in _SKIP_UNIVIEW_CAUSE_FALLBACK:
        # uniview：message/reboot_reason 可作弱兜底；不用 event_name（过粗）
        if ev:
            caused_by = (ev.get("message") or ev.get("reboot_reason") or "").strip()[:200]
    if expclass == "Jank":
        # 可去重：真实包名 + 稳定 event_name/id/component/root（focus timeout），不用随机兜底
        jank_pkg = _jank_package_name(ev, package)
        if jank_pkg:
            package = jank_pkg
        jank_cb = _extract_caused_by_jank(
            package_dir, ev=ev, exp_detail=exp_detail, package=package)
        if jank_cb:
            caused_by = jank_cb
        if not package:
            package = expclass
        _p, component = _parse_appname_identity(
            (ev or {}).get("appname") or (ev or {}).get("proc") or "")
        cur_process = component or package
    elif expclass in ("Assert", "WCN", "SR"):
        # 参照 MTK：特殊类型无法确定进程时，CurProcess/Package 直接填 ExpClass；
        # SR 若有明确的 reboot_reason（如 ap_watchdog_timeout），优先写入 CurProcess/Package。
        if expclass == "SR":
            sr_reason = _extract_sr_reboot_reason(package_dir, ev)
            package = sr_reason or expclass
        else:
            package = expclass
        cur_process = package
        if expclass in ("Assert", "WCN"):
            # 可去重：unievent.message 稳定根因串；不用 event_name，不用随机兜底
            assert_cb = _extract_caused_by_assert(
                package_dir, ev=ev, exp_detail=exp_detail)
            if assert_cb:
                caused_by = assert_cb
    else:
        cur_process = package
    if expclass == "SR":
        sr_cb = _extract_sr_kernel_crash_caused_by(package_dir)
        caused_by = sr_cb or _fallback_caused_by(expclass, package)
    elif not caused_by:
        # 其他类型无根因时防误合并
        caused_by = _fallback_caused_by(expclass, package)

    summary = _find_summary(package_dir)
    pid = _extract_pid(package_dir, ev, detail_lines)
    rom_ram = _extract_rom_ram(package_dir)
    # Detail 主体：MTK 识别报告模板（Device_id/版本/包名/进程/pid/Backtrace + 现场段）
    detail_text = _build_detail(expclass, package_dir, exp_detail, ev, summary,
                                version, device, package, pid, detail_lines)
    if not detail_text and detail:
        detail_text = "\n".join(detail_lines)[:2000]

    rec = {
        "Path": _abs_path(summary or detail or package_dir),
        "Version": version,
        "ExpTime": ts,
        "ExpType": exp_type,
        "CurProcess": cur_process,
        "Package": package,
        "Detail": detail_text,
        "CausedBy": caused_by,
        "extraTag": "",
        "sum": 1,
        "snNum": device,
        "ExpClass": expclass,
        "Rom_Ram": rom_ram,
        "_package_dir": package_dir,
    }
    return rec


def _apply_ylog_enrich(records, save_root, config=None):
    """设备级 ylog/ 方案 B enrich；失败单条不影响整体。"""
    if not records:
        return records
    cfg = (config or {}).get("ylog_enrich", {})
    if cfg.get("enabled", True) is False:
        TEST_LOGGER.info("ylog enrich 已关闭，跳过")
        return records
    from modules.ylog_enrich import enrich_record

    total = len(records)
    TEST_LOGGER.info("ylog enrich 开始（%d 条）" % total)
    out = []
    for idx, rec in enumerate(records, 1):
        pkg_dir = rec.pop("_package_dir", None)
        label = "%s/%s %s" % (
            rec.get("ExpClass", ""), rec.get("ExpTime", ""),
            os.path.basename(pkg_dir) if pkg_dir else "?")
        TEST_LOGGER.info("ylog enrich [%d/%d] %s" % (idx, total, label))
        if pkg_dir:
            try:
                enrich_record(rec, pkg_dir, save_root, config)
            except Exception as exc:
                TEST_LOGGER.warn("ylog enrich 失败: %s (%s)" % (label, exc))
        # SR 若已有来自 dump_report.txt 的稳定 panic 根因，保留不被随机兜底覆盖
        if rec.get("ExpClass") == "SR":
            if not str(rec.get("CausedBy") or "").startswith(_SR_PANIC_CAUSED_BY_PREFIXES):
                rec["CausedBy"] = _fallback_caused_by(rec["ExpClass"], rec.get("Package", ""))
        elif not rec.get("CausedBy"):
            rec["CausedBy"] = _fallback_caused_by(
                rec.get("ExpClass", ""), rec.get("Package", ""))
        out.append(rec)
    TEST_LOGGER.info("ylog enrich 完成")
    return out


def _abs_path(path):
    """相对/绝对路径统一为绝对路径；空则返回 ''。"""
    return os.path.abspath(path) if path else ""


def _internal_build_version_from_info(info):
    """从 rom_ram.json 取 ro.internal.build.version（表格 Version 优先源）。

    兼容键：`internal_build_version` / `ro.internal.build.version`。
    """
    if not isinstance(info, dict):
        return ""
    for key in ("internal_build_version", "ro.internal.build.version"):
        val = info.get(key)
        if isinstance(val, str) and val.strip():
            return val.strip()
    return ""


def _load_device_rom_ram(root):
    """第一阶段采集的设备级 rom_ram.json。

    返回 (rom_ram_map, internal_version_map)：
    - rom_ram_map: {device: '64GB+4GB'}
    - internal_version_map: {device: ro.internal.build.version}
    全部问题包统一使用设备级值（覆盖 dropbox/tombstone/小包等无聚合包的场景）。
    """
    rom_ram = {}
    internal_versions = {}
    try:
        for version in os.listdir(root):
            vpath = os.path.join(root, version)
            if not os.path.isdir(vpath):
                continue
            for device in os.listdir(vpath):
                p = os.path.join(vpath, device, "rom_ram.json")
                if not os.path.isfile(p):
                    continue
                try:
                    with open(p, encoding="utf-8") as f:
                        info = json.load(f)
                    parts = []
                    if info.get("rom"):
                        parts.append("%dGB" % int(info["rom"]))
                    if info.get("ram"):
                        parts.append("%dGB" % int(info["ram"]))
                    if parts:
                        rom_ram[device] = "+".join(parts)
                    ibv = _internal_build_version_from_info(info)
                    if ibv:
                        # 同 SN 多版本目录时保留首次非空；通常一树一版本
                        internal_versions.setdefault(device, ibv)
                except (OSError, ValueError, TypeError):
                    continue
    except OSError:
        pass
    return rom_ram, internal_versions


def collect_problems_with_stats(root, config=None):
    """扫描问题包目录，返回 (记录列表, 统计 dict)。"""
    root = os.path.abspath(root)
    set_active_rules(config)
    TEST_LOGGER.info("扫描根目录: %s" % root)
    packages = _find_problem_dirs(root)
    stats = {"scanned_packages": len(packages), "filtered_normal_reboots": 0}
    if not packages:
        TEST_LOGGER.warn("未发现问题包目录")
        return [], stats
    TEST_LOGGER.info("发现问题包: %d" % len(packages))
    device_rom_ram, device_internal_versions = _load_device_rom_ram(root)
    records = []
    total = len(packages)
    for idx, pkg in enumerate(packages, 1):
        device = os.path.basename(os.path.dirname(pkg))
        dir_version = os.path.basename(os.path.dirname(os.path.dirname(pkg)))
        # 表格 Version / Detail「手机版本」优先 ro.internal.build.version；
        # 目录名仍是 ro.build.display.id（路径隔离），缺省时回退目录名。
        version = device_internal_versions.get(device) or dir_version
        pkg_name = os.path.basename(pkg)
        TEST_LOGGER.info("采集 [%d/%d] %s/%s %s" % (idx, total, version, device, pkg_name))
        rec = _collect_package(pkg, version, device)
        if rec is None:
            stats["filtered_normal_reboots"] += 1
            TEST_LOGGER.info("  -> 跳过正常重启")
            continue
        if device in device_rom_ram:
            rec["Rom_Ram"] = device_rom_ram[device]
        records.append(rec)
        TEST_LOGGER.info("  -> ExpClass=%s Package=%s" % (
            rec.get("ExpClass"), rec.get("Package")))
    records = _apply_ylog_enrich(records, root, config)
    records.sort(key=lambda r: (r["ExpClass"], r["Package"], r["ExpTime"]))
    TEST_LOGGER.info("采集完成，共 %d 条记录" % len(records))
    return records, stats


def collect_problems(root, config=None):
    """扫描问题包目录，返回记录列表（12 列 dict，多设备支持）。"""
    records, _ = collect_problems_with_stats(root, config)
    return records
