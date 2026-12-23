# -*- coding: utf-8 -*-
"""成员关系 sidecar（stp.scan_membership v1.0）与空结果证明 summary（stp.scan_summary v1.0）。

对齐 stability-test-platform ADR-0062（阶段 C / D4.8–D4.9）与 start-log-scan 成员契约。
只依赖标准库。
"""

import datetime
import hashlib
import json
import os
import re
import subprocess

from modules.dedup import (
    BRANCH_FILTERED,
    BRANCH_SIMILARITY,
    BRANCH_SINGLETON,
    CAUSED_BY_TRUNCATE,
    normalize_caused_by,
    rule_descriptor,
    sha256_text,
)
from modules.version import VERSION

SCHEMA = "stp.scan_membership"
SCHEMA_VERSION = "1.0"
SUMMARY_SCHEMA = "stp.scan_summary"
TOOL_NAME = "scan-result-gt"

_TOOL_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _device_id(value):
    if value is None:
        return None
    text = str(value).strip()
    if not text or text.lower() in ("none", "undefined", "unknown_device_id", "discard_device_id"):
        return None
    return text


def _file_sha256(path):
    if not path or not os.path.isfile(path):
        return None
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def _git_commit():
    try:
        out = subprocess.run(
            ["git", "-C", _TOOL_ROOT, "rev-parse", "HEAD"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            timeout=5,
        )
        commit = out.stdout.decode().strip() if out.returncode == 0 else ""
        if not commit:
            return "unknown", None
        dirty = subprocess.run(
            ["git", "-C", _TOOL_ROOT, "status", "--porcelain", "--", "."],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            timeout=5,
        )
        return commit, bool(dirty.stdout.strip()) if dirty.returncode == 0 else None
    except Exception:
        return "unknown", None


def load_release_info():
    path = os.path.join(_TOOL_ROOT, "release.json")
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return None


def tool_meta():
    release = load_release_info()
    if release:
        version = release.get("version")
        commit = release.get("git_commit") or "unknown"
        dirty = release.get("git_dirty")
    else:
        match = re.match(r"[vV](\d+(?:\.\d+)*)", VERSION)
        version = match.group(1) if match else VERSION
        commit, dirty = _git_commit()
    return {
        "name": TOOL_NAME,
        "version": version,
        "version_string": VERSION,
        "git_commit": commit,
        "git_dirty": dirty,
        "release": release,
    }


def parsers_meta():
    return {"scan_result_gt": VERSION}


def build_meta(threshold, config=None, run=None, reports=None):
    meta = {
        "tool": tool_meta(),
        "parsers": parsers_meta(),
        "rule": rule_descriptor(threshold),
    }
    if config is not None:
        meta["config"] = config
    if run is not None:
        meta["run"] = run
    if reports is not None:
        meta["reports"] = reports
    return meta


def report_entry(path, rows):
    if not path:
        return None
    return {"file": os.path.basename(path), "sha256": _file_sha256(path), "rows": rows}


def build_sidecar(before, after, trace, meta, final_written=True):
    """按 stp.scan_membership v1.0 契约组装 sidecar dict。"""
    rows = []
    stats = {
        "rows": len(before),
        BRANCH_FILTERED: 0,
        BRANCH_SINGLETON: 0,
        BRANCH_SIMILARITY: 0,
        "groups": 0,
        "compare_errors": trace.compare_errors if trace else 0,
    }
    filter_reasons = {}

    for org_index, rec in enumerate(before):
        t = trace.rows.get(org_index) if trace else None
        if t is None:
            t = {
                "path_raw": rec.get("Path", ""),
                "branch": BRANCH_FILTERED,
                "filter_reason": "unassigned",
                "final_index": None,
                "is_representative": False,
                "similarity": None,
            }
        caused_by = str(rec.get("CausedBy") or "")
        group = None if t["final_index"] is None else "g{}".format(t["final_index"] + 1)
        rows.append({
            "org_row": org_index + 1,
            "path": rec.get("Path", ""),
            "path_raw": t["path_raw"],
            "device_id": _device_id(rec.get("snNum")),
            "branch": t["branch"],
            "filter_reason": t["filter_reason"],
            "group": group,
            "is_representative": bool(t["is_representative"]),
            "similarity_to_rep": t["similarity"],
            "signature": {
                "exp_class": str(rec.get("ExpClass") or ""),
                "exp_type": str(rec.get("ExpType") or ""),
                "package": str(rec.get("Package") or ""),
                "caused_by_sha256": sha256_text(caused_by),
                "caused_by_norm_sha256": sha256_text(normalize_caused_by(caused_by)),
            },
        })
        stats[t["branch"]] += 1
        if t["filter_reason"]:
            filter_reasons[t["filter_reason"]] = filter_reasons.get(t["filter_reason"], 0) + 1

    groups = []
    group_rows = trace.group_rows if trace else {}
    group_rep = trace.group_rep if trace else {}
    for final_index in sorted(group_rows):
        members = sorted(group_rows[final_index])
        rep_index = group_rep.get(final_index, members[0])
        rep_rec = before[rep_index]
        rep_caused_by = str(rep_rec.get("CausedBy") or "")[:CAUSED_BY_TRUNCATE]
        final_rec = after[final_index] if final_index < len(after) else None
        device_ids = sorted({
            d for d in (_device_id(before[m].get("snNum")) for m in members) if d
        })
        groups.append({
            "group": "g{}".format(final_index + 1),
            "final_row": final_index + 1 if (final_written and final_rec is not None) else None,
            "representative_row": rep_index + 1,
            "member_rows": [m + 1 for m in members],
            "count": int(final_rec.get("sum", len(members))) if final_rec is not None else len(members),
            "device_ids": device_ids,
            "entered_by": trace.rows[rep_index]["branch"],
            "representative_signature": {
                "exp_class": str(rep_rec.get("ExpClass") or ""),
                "exp_type": str(rep_rec.get("ExpType") or ""),
                "package": str(rep_rec.get("Package") or ""),
                "caused_by": rep_caused_by,
                "caused_by_norm": normalize_caused_by(rep_caused_by),
            },
        })

    stats["groups"] = len(groups)
    stats["filter_reasons"] = dict(sorted(filter_reasons.items()))
    return {
        "schema": SCHEMA,
        "schema_version": SCHEMA_VERSION,
        "meta": meta,
        "rows": rows,
        "groups": groups,
        "stats": stats,
    }


def build_summary(
    *,
    org_count,
    final_count,
    scanned_packages,
    filtered_normal_reboots,
    meta,
    parse_errors=0,
):
    """构造结构化扫描摘要（含空结果证明口径，对齐 Agent _fresh_zero_result_evidence）。"""
    return {
        "schema": SUMMARY_SCHEMA,
        "schema_version": SCHEMA_VERSION,
        "meta": meta,
        "counts": {
            "aee_result_org_count": int(org_count),
            "aee_result_final_count": int(final_count),
            "scanned_packages": int(scanned_packages),
            "filtered_normal_reboots": int(filtered_normal_reboots),
            "parse_errors": int(parse_errors),
        },
    }


def members_path_for(org_or_final_xls_path):
    """Result_…_org.xls / Result_….xls → Result_…_members.json"""
    base = os.path.basename(org_or_final_xls_path)
    stem = base[:-len("_org.xls")] if base.endswith("_org.xls") else os.path.splitext(base)[0]
    return os.path.join(os.path.dirname(org_or_final_xls_path), stem + "_members.json")


def summary_path_for(org_or_final_xls_path):
    """Result_…_org.xls / Result_….xls → Result_…_summary.json"""
    base = os.path.basename(org_or_final_xls_path)
    stem = base[:-len("_org.xls")] if base.endswith("_org.xls") else os.path.splitext(base)[0]
    return os.path.join(os.path.dirname(org_or_final_xls_path), stem + "_summary.json")


def write_sidecar(path, sidecar):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(sidecar, f, ensure_ascii=False, indent=1)
    os.replace(tmp, path)
    return path


def now_iso():
    return datetime.datetime.now().astimezone().isoformat(timespec="seconds")
