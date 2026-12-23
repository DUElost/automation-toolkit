# -*- coding: utf-8 -*-
"""设备级 ylog 目录关联 enrich（方案 B：以问题 ExpTime 为锚）。

读取第一阶段落盘：{save}/{version}/{device}/ylog/
  - ap/*.ylog（按分段名匹配时间窗）
  - fwreboot/**/android.log、kernel.log
  - lastkernel.log / dmesg.log 等文本

用途：丰富 Detail；CausedBy 为空或 MTK 随机兜底时，复用 collect.extract_caused_by 补充。
"""

import os
import re
import struct
import zlib
from datetime import datetime, timedelta

from modules.caused_by_rules import sysinfo_patterns, ylog_patterns_for
from modules.collect import (
    _detect_anr_subtype,
    _extract_caused_by_swt,
    _je_caused_by_from_lines,
    _ke_caused_by_from_lines,
    extract_caused_by,
)

_AP_RE = re.compile(r"^(\d+)-(\d{4})_(\d{6})(?:--(\d{4})_(\d{6}))?(?:_\w+)?\.ylog$")
_LOG_TS_RE = re.compile(
    r"(?:^|\s)(\d{4}-)?(\d{2}-\d{2})\s+(\d{2}:\d{2}:\d{2})(?:\.\d+)?")
_KERNEL_BRACKET_TS = re.compile(
    r"\[(?:Mon|Tue|Wed|Thu|Fri|Sat|Sun)\s+(\w+)\s+(\d+)\s+(\d{2}:\d{2}:\d{2})\s+(\d{4})\]")
# 充电/温控等误命中 watchdog 关键字的噪音行
_YLOG_NOISE_RE = re.compile(
    r"charger_feed_watchdog|bq2560x_charger|ThermalAction|sqc_abnormal|"
    r"UnisocWatchdog:\s*UNISOCWATCHDOG_MESSAGE",
    re.IGNORECASE)
_SWT_FRAME_HINT_RE = re.compile(
    r"(?:^|\s)at\s+[\w.$]+\([^)]*\)|(?:native:\s*)?#\d+\s+pc\s+",
    re.IGNORECASE)
_KE_FRAME_HINT_RE = re.compile(
    r"\[\s*<[0-9a-fA-Fx]+>\s*\]|\bPC is at\b|\bpc\s*[:=]\s*[0-9a-fA-Fx]"
    r"|#\d+\s+pc\s+[0-9a-fA-Fx]+|\bCall trace:\s*$|[A-Za-z_][\w.$]*\+0x[0-9a-fA-F]+/",
    re.IGNORECASE)
_FRAME_FOLLOW_LINES = 200
_FALLBACK_MARK = "未获取到详细信息格式"

# 展锐专有 YLOG-ZIP 二进制容器结构（与设备 /data/ylog/ap/analyzer.py 完全对齐）：
# FileHeader = ('m', c_int), ('r', c_char*64), ('v', c_int), ('re', c_char*24) => 96 bytes
# BlockHeader = ('m', c_int), ('seq', c_uint), ('l', c_int), ('z', c_int), ('t', c_char) + 3 pad => 20 bytes
# FileTail = ('m', c_int), ('seq', c_uint), ('l', c_int), ('v', c_int), ('r', c_char*64), ('re', c_char*24) => 104 bytes
_YLOG_ZIP_MARKER = b"YLOG-ZIP:"
_YLOG_FILE_HDR_SIZE = 96
_YLOG_BLK_HDR_FMT = "<iIiic3x"
_YLOG_BLK_HDR_SIZE = struct.calcsize(_YLOG_BLK_HDR_FMT)
_YLOG_TAIL_SIZE = 104
_YLOG_MAX_BLOCK_LEN = 64 * 1024 * 1024
_YLOG_ANDROID_CHANNEL_TARGETS = {
    "JE": ("android.log",),
    "Jank": ("android.log",),
    "ANR": ("android.log",),
    "NE": ("android.log",),
    "FATAL.NE": ("android.log",),
    "SWT": ("android.log",),
    "Assert": ("android.log",),
    "WCN": ("android.log",),
    "MSP": ("android.log",),
    "SSP": ("android.log",),
    "KE": ("kernel.log", "android.log"),
    "SR": ("kernel.log", "android.log"),
}


def _parse_exp_time(exp_time):
    """问题包 ExpTime：YYYY-MM-DD-HHMMSS -> datetime。"""
    m = re.match(r"^(\d{4}-\d{2}-\d{2})-(\d{6})$", exp_time or "")
    if not m:
        return None
    d, t = m.groups()
    try:
        return datetime.strptime(
            "%s %s:%s:%s" % (d, t[0:2], t[2:4], t[4:6]), "%Y-%m-%d %H:%M:%S")
    except ValueError:
        return None


def _interpret_seg_time(mmdd, hhmmss, anchor):
    """ap 分段名 MMdd_HHmmss 补全年份（对齐一阶段 dropbox_monitor）。"""
    now = datetime.now()
    dt = datetime(anchor.year, int(mmdd[:2]), int(mmdd[2:4]),
                  int(hhmmss[:2]), int(hhmmss[2:4]), int(hhmmss[4:6]))
    if dt > now:
        dt = datetime(anchor.year - 1, dt.month, dt.day, dt.hour, dt.minute, dt.second)
    elif dt < now - timedelta(days=365):
        dt = datetime(anchor.year + 1, dt.month, dt.day, dt.hour, dt.minute, dt.second)
    return dt


def _find_ap_segment(ylog_root, anchor_dt):
    """设备 ylog/ 下覆盖 anchor_dt 的 ap 分段文件名；无则 None。"""
    if not os.path.isdir(ylog_root):
        return None
    ts_str = anchor_dt.strftime("%Y-%m-%d %H:%M:%S")
    segs = []
    for name in os.listdir(ylog_root):
        m = _AP_RE.match(name)
        if m and os.path.isfile(os.path.join(ylog_root, name)):
            segs.append((int(m.group(1)), m))
    if not segs:
        return None
    segs.sort()
    for i, (_seq, m) in enumerate(segs):
        try:
            start = _interpret_seg_time(m.group(2), m.group(3), anchor_dt)
            if start > anchor_dt:
                continue
            if m.group(4):
                end = _interpret_seg_time(m.group(4), m.group(5), anchor_dt)
                if anchor_dt > end:
                    continue
            elif i + 1 < len(segs):
                next_m = segs[i + 1][1]
                end = _interpret_seg_time(next_m.group(2), next_m.group(3), anchor_dt)
                if anchor_dt > end:
                    continue
        except ValueError:
            continue
        return m.group(0)
    return None


def _parse_line_time(line, anchor_dt):
    """从 logcat / kernel 括号时间戳解析 datetime；无法解析返回 None。"""
    m = _LOG_TS_RE.search(line)
    if m:
        year = anchor_dt.year
        if m.group(1):
            year = int(m.group(1).rstrip("-"))
        try:
            line_dt = datetime.strptime(
                "%04d-%s %s" % (year, m.group(2), m.group(3)), "%Y-%m-%d %H:%M:%S")
            for y in (anchor_dt.year, anchor_dt.year - 1, anchor_dt.year + 1):
                if y != year:
                    try:
                        alt = datetime.strptime(
                            "%04d-%s %s" % (y, m.group(2), m.group(3)), "%Y-%m-%d %H:%M:%S")
                        if abs((alt - anchor_dt).total_seconds()) < abs((line_dt - anchor_dt).total_seconds()):
                            line_dt = alt
                    except ValueError:
                        pass
            return line_dt
        except ValueError:
            pass
    m = _KERNEL_BRACKET_TS.search(line)
    if m:
        try:
            return datetime.strptime(
                "%s %s %s %s" % (m.group(4), m.group(1), m.group(2), m.group(3)),
                "%Y %b %d %H:%M:%S")
        except ValueError:
            pass
    return None


def _line_in_window(line, anchor_dt, window_sec):
    """logcat/kernel 行时间是否在 anchor ± window 内；无时间戳则丢弃。"""
    line_dt = _parse_line_time(line, anchor_dt)
    if line_dt is None:
        return False
    return abs((line_dt - anchor_dt).total_seconds()) <= window_sec


def _is_ylog_noise(line):
    return bool(_YLOG_NOISE_RE.search(line))


def _iter_ylog_sources(ylog_root, package_dir, anchor_dt):
    """(label, path) 待检索文件列表。"""
    sources = []
    if os.path.isdir(ylog_root):
        seg = _find_ap_segment(ylog_root, anchor_dt)
        if seg:
            sources.append(("ap/%s" % seg, os.path.join(ylog_root, seg)))
        for name in sorted(os.listdir(ylog_root)):
            p = os.path.join(ylog_root, name)
            # dmesg/lastkernel 多为启动相对时间戳，日历窗过滤无效，跳过
            if name in ("dmesg.log", "lastkernel.log") and os.path.isfile(p):
                continue
            if name.endswith(".log") and os.path.isfile(p):
                sources.append((name, p))
        fw = os.path.join(ylog_root, "fwreboot")
        if os.path.isdir(fw):
            for root, _dirs, files in os.walk(fw):
                for fn in files:
                    if fn in ("android.log", "kernel.log"):
                        rel = os.path.relpath(os.path.join(root, fn), ylog_root)
                        sources.append((rel.replace("\\", "/"), os.path.join(root, fn)))
    ylog_ap = os.path.join(package_dir, "ylog_ap")
    if os.path.isdir(ylog_ap):
        for fn in sorted(os.listdir(ylog_ap)):
            if fn.endswith(".ylog"):
                sources.append(("ylog_ap/%s" % fn, os.path.join(ylog_ap, fn)))
    return sources


def _is_ylog_zip(path):
    """快速探测文件头是否属于展锐 YLOG-ZIP 压缩容器。"""
    try:
        with open(path, "rb") as f:
            head = f.read(_YLOG_FILE_HDR_SIZE)
    except OSError:
        return False
    return len(head) >= _YLOG_FILE_HDR_SIZE and _YLOG_ZIP_MARKER in head


def _iter_ylog_zip_lines(path, target_channels=("android.log",), android_prefixes=None):
    """流式解压展锐 YLOG-ZIP，仅解压目标通道（如 android.log），常数内存支持 256MB+ 分段。

    ``android_prefixes`` 非空时（如 ``(b"C",)``），仅输出对应 Android log buffer 令牌的行
    或含 ``AndroidRuntime:`` 的行，跳过无关 main/radio 噪音以大幅提速。
    """
    target_set = set(target_channels or ("android.log",))
    try:
        f = open(path, "rb")
    except OSError:
        return
    with f:
        hdr = f.read(_YLOG_FILE_HDR_SIZE)
        if len(hdr) < _YLOG_FILE_HDR_SIZE:
            return
        tag_bytes = set()
        android_tag = None
        tags_parsed = False
        seeking = False
        while True:
            b = f.read(_YLOG_BLK_HDR_SIZE)
            if len(b) < _YLOG_BLK_HDR_SIZE:
                break
            magic, seq, length, zflag, tag_b = struct.unpack(_YLOG_BLK_HDR_FMT, b)
            if magic != 0x5A5A:
                if magic == 0xB5B5:
                    f.seek(_YLOG_TAIL_SIZE - _YLOG_BLK_HDR_SIZE, 1)
                elif magic == 0x2E2E:
                    f.seek(_YLOG_FILE_HDR_SIZE - _YLOG_BLK_HDR_SIZE, 1)
                else:
                    f.seek(1 - _YLOG_BLK_HDR_SIZE, 1)
                    seeking = True
                continue
            if seeking:
                if seq > 0 and length > 0 and zflag in (0, 1):
                    seeking = False
                else:
                    continue
            if length < 0 or length > _YLOG_MAX_BLOCK_LEN:
                break
            if not tags_parsed:
                raw = f.read(length)
                if zflag == 1:
                    try:
                        raw = zlib.decompress(raw)
                    except zlib.error:
                        raw = b""
                tags_parsed = True
                txt = raw.decode("utf-8", errors="ignore")
                idx = txt.find("TAGS:")
                if idx != -1:
                    seg = txt[idx + 5:idx + 261]
                    for entry in seg.split(";"):
                        if ":" in entry:
                            k, v = entry.split(":", 1)
                            v_clean = v.strip()
                            if k and v_clean in target_set:
                                kb = k.encode("latin1")[:1]
                                tag_bytes.add(kb)
                                if v_clean == "android.log":
                                    android_tag = kb
                continue
            if tag_bytes and tag_b not in tag_bytes:
                f.seek(length, 1)
                continue
            raw = f.read(length)
            if zflag == 1:
                try:
                    raw = zlib.decompress(raw)
                except zlib.error:
                    continue
            is_android = (android_tag is not None and tag_b == android_tag)
            for line_b in raw.splitlines():
                if not line_b:
                    continue
                if is_android and android_prefixes:
                    if (
                        line_b[:1] not in android_prefixes
                        and b"AndroidRuntime:" not in line_b
                    ):
                        continue
                yield line_b.decode("utf-8", errors="replace")


def _read_hits(path, patterns, anchor_dt, window_sec, max_hits, max_bytes,
               expclass="", target_proc=""):
    """从文本或展锐 YLOG-ZIP 中按模式+时间窗提取命中行。

    YLOG-ZIP 采用按通道流式解压，不受 40MB 文本整读上限限制（可直扫 256MB 分段）；
    JE 仅扫描 crash 通道 + AndroidRuntime 异常行，保证毫秒~亚秒级解析与高精准度。
    """
    hits = []
    is_zip = _is_ylog_zip(path)
    if is_zip:
        channels = _YLOG_ANDROID_CHANNEL_TARGETS.get(expclass, ("android.log",))
        android_prefixes = (b"C",) if expclass == "JE" else None
        line_iter = _iter_ylog_zip_lines(
            path, target_channels=channels, android_prefixes=android_prefixes,
        )
        # JE 异常行（如 `android.app.ForegroundServiceStartNotAllowedException:`）常不带 `Caused by:`，
        # 对 crash 通道额外放行带 `AndroidRuntime:` 的同时间窗行以还原完整异常签名。
        effective_patterns = list(patterns)
        if expclass == "JE" and "AndroidRuntime:" not in effective_patterns:
            effective_patterns.append("AndroidRuntime:")
        proc_narrow = (expclass == "JE" and bool(target_proc))
        block_lines = []
        frame_follow = 0
        for line in line_iter:
            if _is_ylog_noise(line):
                continue
            if expclass in ("SWT", "KE") and frame_follow > 0:
                frame_follow -= 1
                hint = (_SWT_FRAME_HINT_RE if expclass == "SWT" else _KE_FRAME_HINT_RE)
                if (hint.search(line)
                        and _line_in_window(line, anchor_dt, window_sec)):
                    s = line.strip()
                    if s:
                        block_lines.append(s)
                    frame_follow = 0
                    if len(block_lines) >= max_hits * 8:
                        break
                    continue
            if not any(p in line for p in effective_patterns):
                continue
            if not _line_in_window(line, anchor_dt, window_sec):
                continue
            s = line.strip()
            if s:
                block_lines.append(s)
                if ((expclass == "SWT" and "Blocked in" in s)
                        or (expclass == "KE" and (
                            "Native hang monitor trigger" in s
                            or "killed by signal" in s
                            or "panic" in s.lower()))):
                    frame_follow = _FRAME_FOLLOW_LINES
            if len(block_lines) >= max_hits * 8:
                break
        if proc_narrow and block_lines:
            # 优先挑选命中目标进程 PID/包名的崩溃段落，防止 ±window 内其他进程崩溃串扰
            matched_pids = set()
            for s in block_lines:
                if target_proc in s:
                    m_pid = re.search(r"\bPID:\s*(\d+)\b", s)
                    if m_pid:
                        matched_pids.add(m_pid.group(1))
            if matched_pids:
                filtered = [
                    s for s in block_lines
                    if any(re.search(r"\b%s\b" % re.escape(pid), s) for pid in matched_pids)
                ]
                if filtered:
                    block_lines = filtered
        limit = max_hits + 1 if expclass in ("SWT", "KE") else max_hits
        return block_lines[:limit]

    try:
        size = os.path.getsize(path)
        if size > max_bytes:
            return hits
        with open(path, "rb") as f:
            raw = f.read()
    except OSError:
        return hits
    text = raw.decode("utf-8", errors="replace")
    frame_follow = 0
    for line in text.splitlines():
        if _is_ylog_noise(line):
            continue
        if expclass in ("SWT", "KE") and frame_follow > 0:
            frame_follow -= 1
            hint = (_SWT_FRAME_HINT_RE if expclass == "SWT" else _KE_FRAME_HINT_RE)
            if (hint.search(line)
                    and _line_in_window(line, anchor_dt, window_sec)):
                s = line.strip()
                if s:
                    hits.append(s)
                frame_follow = 0
                if len(hits) >= max_hits:
                    break
                continue
        if not any(p in line for p in patterns):
            continue
        if not _line_in_window(line, anchor_dt, window_sec):
            continue
        s = line.strip()
        if s:
            hits.append(s)
            if ((expclass == "SWT" and "Blocked in" in s)
                    or (expclass == "KE" and (
                        "Native hang monitor trigger" in s
                        or "killed by signal" in s
                        or "panic" in s.lower()))):
                frame_follow = _FRAME_FOLLOW_LINES
        if len(hits) >= max_hits and not frame_follow:
            break
    limit = max_hits + 1 if expclass in ("SWT", "KE") else max_hits
    return hits[:limit]


def _is_mtk_fallback(caused_by):
    return bool(caused_by and _FALLBACK_MARK in caused_by)


def _caused_by_from_ylog_lines(expclass, lines):
    """对 ylog 命中行复用 collect 提取链。"""
    if not lines:
        return ""
    if expclass == "SWT":
        return _extract_caused_by_swt(lines)
    if expclass == "KE":
        return _ke_caused_by_from_lines(lines)
    if expclass in ("JE", "Jank"):
        return _je_caused_by_from_lines(lines)
    if expclass == "ANR":
        subtype = _detect_anr_subtype(lines)
        if subtype:
            return ""  # 子类型仅 Detail，不当作 CausedBy
    return ""


def enrich_record(rec, package_dir, save_root, config=None):
    """就地更新 rec 的 Detail / CausedBy（设备 ylog 关联）。"""
    cfg = (config or {}).get("ylog_enrich", {})
    if cfg.get("enabled", True) is False:
        return rec
    anchor = _parse_exp_time(rec.get("ExpTime"))
    if anchor is None:
        return rec
    # ylog 路径按第一阶段目录名（ro.build.display.id），不取表格 Version
    # （表格 Version 可为 ro.internal.build.version）。
    if package_dir:
        device = os.path.basename(os.path.dirname(package_dir))
        version = os.path.basename(os.path.dirname(os.path.dirname(package_dir)))
    else:
        version = rec.get("Version", "")
        device = rec.get("snNum", "")
    ylog_root = os.path.join(save_root, version, device, "ylog")
    pkg_ylog_ap = os.path.join(package_dir, "ylog_ap") if package_dir else ""
    if not os.path.isdir(ylog_root) and not (pkg_ylog_ap and os.path.isdir(pkg_ylog_ap)):
        return rec

    window = int(cfg.get("window_seconds", 120))
    max_hits = int(cfg.get("max_hits_per_file", 8))
    max_bytes = int(cfg.get("max_file_bytes", 40 * 1024 * 1024))
    expclass = rec.get("ExpClass", "")
    target_proc = (rec.get("Package") or rec.get("CurProcess") or "").strip()

    patterns = list(ylog_patterns_for(expclass))
    for _kind, pat, _log in sysinfo_patterns():
        patterns.append(pat)
    patterns = list(dict.fromkeys(patterns))

    detail_blocks = []
    all_hits = []
    for label, path in _iter_ylog_sources(ylog_root, package_dir, anchor):
        hits = _read_hits(
            path, patterns, anchor, window, max_hits, max_bytes,
            expclass=expclass, target_proc=target_proc,
        )
        if hits:
            detail_blocks.append("[%s]" % label)
            detail_blocks.extend(hits[:max_hits])
            all_hits.extend(hits)

    if detail_blocks:
        block = "--- ylog 设备关联 (±%ds) ---" % window + "\n" + "\n".join(detail_blocks)
        rec["Detail"] = (rec.get("Detail") or "").rstrip() + "\n\n" + block

    caused = rec.get("CausedBy") or ""
    need_cb = (not caused) or _is_mtk_fallback(caused)
    if need_cb and expclass != "SR":
        cb = _caused_by_from_ylog_lines(expclass, all_hits)
        if not cb:
            cb = extract_caused_by(expclass, package_dir, all_hits)
        if cb:
            rec["CausedBy"] = cb[:600] if expclass in ("SWT", "KE", "JE") else cb[:200]

    return rec
