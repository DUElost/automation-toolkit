# -*- coding: utf-8 -*-
"""跨主机 *_org.xls 合并与去重（不修改/删除任何输入原件）。"""

import json
import os
import re
from datetime import datetime

from modules.dedup import DEFAULT_THRESHOLD, dedup_with_trace
from modules.export import export_xls
from modules.logger import TEST_LOGGER
from modules.membership import (
    build_meta,
    build_sidecar,
    members_path_for,
    now_iso,
    report_entry,
    write_sidecar,
)

_PACKAGE_DIR_RE = re.compile(r"^(.+)[_-](\d{4}-\d{2}-\d{2}-\d{6})(?:_s\d+)?$")
_DEVICE_ID_RE = re.compile(r"(?im)^\s*Device_id\s*:\s*([^\s\r\n]+)")
_INVALID_DEVICE_IDS = frozenset({"none", "undefined", "unknown_device_id", "discard_device_id"})
_CONFIG_PATH = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "config.json")

_STRING_COLUMNS = (
    "Path",
    "Version",
    "ExpTime",
    "ExpClass",
    "ExpType",
    "CurProcess",
    "Package",
    "Detail",
    "CausedBy",
    "extraTag",
    "Activity",
    "Rom_Ram",
)
_REQUIRED_COLUMNS = ("expclass", "package", "causedby")

MERGE_OUTPUT_FILENAME = "Result_MergeFiles.xls"


class MergeInputError(Exception):
    """清单或输入 *_org.xls 缺失、不可读或格式非法。"""


def read_list_file(list_path):
    """读取 UTF-8 清单文件（一行一个 *_org.xls 路径，忽略空行）。"""
    if not list_path or not os.path.isfile(list_path):
        raise MergeInputError("清单文件不存在: %s" % list_path)
    try:
        with open(list_path, "r", encoding="utf-8-sig") as f:
            raw_lines = f.read().splitlines()
    except (OSError, UnicodeError) as exc:
        raise MergeInputError("读取清单文件失败 %s: %s" % (list_path, exc))

    base_dir = os.path.dirname(os.path.abspath(list_path))
    paths = []
    for line in raw_lines:
        entry = line.strip()
        if not entry:
            continue
        if os.path.isabs(entry) or os.path.exists(entry):
            paths.append(os.path.abspath(entry))
        else:
            rel_to_list = os.path.join(base_dir, entry)
            if os.path.exists(rel_to_list):
                paths.append(os.path.abspath(rel_to_list))
            else:
                paths.append(os.path.abspath(entry))
    if not paths:
        raise MergeInputError("清单文件为空: %s" % list_path)
    return paths


def _extract_sn(detail, path, version=""):
    """从 Detail 的 Device_id 行提取设备序列号；缺省回退 Path 中 {version}/{device}/{pkg_ts}。"""
    m = _DEVICE_ID_RE.search(detail or "")
    if m:
        return m.group(1)
    norm_path = (path or "").replace("\\", "/")
    parts = [p for p in norm_path.split("/") if p]
    for idx, part in enumerate(parts):
        if _PACKAGE_DIR_RE.match(part) and idx >= 2:
            candidate = parts[idx - 1]
            if (
                candidate
                and candidate != version
                and not re.match(r"^[A-Za-z]:$", candidate)
            ):
                return candidate
    return ""


def _cell_text(ws, row, col):
    import xlrd

    ctype = ws.cell_type(row, col)
    val = ws.cell_value(row, col)
    if ctype in (xlrd.XL_CELL_EMPTY, xlrd.XL_CELL_BLANK) or val is None:
        return ""
    if ctype == xlrd.XL_CELL_NUMBER:
        if val == int(val):
            return str(int(val))
        return str(val)
    if ctype == xlrd.XL_CELL_BOOLEAN:
        return str(bool(val))
    return str(val)


def _parse_int_cell(raw_val, field_name, xls_path, row_idx, default=1):
    s = (raw_val or "").strip()
    if not s:
        return default
    try:
        parsed = int(float(s))
    except (ValueError, TypeError):
        raise MergeInputError(
            "输入文件 %s 第 %d 行 %s 值非法: %r" % (xls_path, row_idx + 1, field_name, raw_val)
        )
    if parsed < 0:
        raise MergeInputError(
            "输入文件 %s 第 %d 行 %s 不能为负: %r" % (xls_path, row_idx + 1, field_name, raw_val)
        )
    return parsed


def read_org_xls(xls_path):
    """只读方式解析单个 *_org.xls 的 aeeexp 工作表为 dedup 记录列表。"""
    import xlrd

    if not os.path.isfile(xls_path):
        raise MergeInputError("输入文件不存在: %s" % xls_path)
    try:
        wb = xlrd.open_workbook(xls_path)
    except (OSError, xlrd.XLRDError, ValueError) as exc:
        raise MergeInputError("读取输入 Excel 失败 %s: %s" % (xls_path, exc))

    if wb.nsheets == 0:
        raise MergeInputError("输入 Excel 无工作表: %s" % xls_path)
    ws = wb.sheet_by_name("aeeexp") if "aeeexp" in wb.sheet_names() else wb.sheet_by_index(0)
    if ws.nrows < 1 or ws.ncols < 1:
        raise MergeInputError("输入 Excel 工作表为空（缺少表头）: %s" % xls_path)

    col_map = {}
    for c in range(ws.ncols):
        header = str(ws.cell_value(0, c)).lstrip("\ufeff").strip().lower()
        if header and header not in col_map:
            col_map[header] = c

    missing = [req for req in _REQUIRED_COLUMNS if req not in col_map]
    if missing:
        raise MergeInputError("输入 Excel 缺少必需列 %s: %s" % (",".join(missing), xls_path))

    records = []
    for r in range(1, ws.nrows):
        rec = {}
        non_empty = False
        for col_name in _STRING_COLUMNS:
            idx = col_map.get(col_name.lower())
            val = _cell_text(ws, r, idx) if idx is not None else ""
            if val.strip():
                non_empty = True
            rec[col_name] = val

        count_idx = col_map.get("count")
        raw_count = _cell_text(ws, r, count_idx) if count_idx is not None else ""
        dev_idx = col_map.get("devicecount")
        raw_dev_count = _cell_text(ws, r, dev_idx) if dev_idx is not None else ""
        dev_id_idx = col_map.get("deviceid")
        raw_dev_id = _cell_text(ws, r, dev_id_idx).strip() if dev_id_idx is not None else ""

        if not non_empty and not raw_count.strip() and not raw_dev_count.strip():
            continue

        rec["sum"] = _parse_int_cell(raw_count, "Count", xls_path, r, default=1)
        rec["DeviceCount"] = _parse_int_cell(
            raw_dev_count, "DeviceCount", xls_path, r, default=1
        )
        if raw_dev_id and raw_dev_id.lower() not in _INVALID_DEVICE_IDS:
            rec["snNum"] = raw_dev_id
        else:
            rec["snNum"] = _extract_sn(rec["Detail"], rec["Path"], rec["Version"])
        records.append(rec)
    return records


def _resolve_output_dir(output_dir):
    if output_dir:
        out_dir = os.path.abspath(output_dir)
        os.makedirs(out_dir, exist_ok=True)
        return out_dir

    merge_root = os.path.join(os.getcwd(), "merge_result")
    ts = datetime.now().strftime("%Y_%m_%d_%H_%M_%S")
    candidate = os.path.join(merge_root, ts)
    suffix = 1
    while os.path.exists(candidate):
        candidate = os.path.join(merge_root, "%s_%d" % (ts, suffix))
        suffix += 1
    os.makedirs(candidate, exist_ok=True)
    return candidate


def _load_default_config():
    """加载与 CLI load_config() 同路径的默认 config.json。"""
    with open(_CONFIG_PATH, encoding="utf-8") as f:
        return json.load(f)


def merge_org_files(list_path, output_dir=None, config=None):
    """合并清单内全部 *_org.xls 并去重，输出 Result_MergeFiles.xls。"""
    if config is None:
        # 直接模块调用时勿传空 dict：export_xls 会写出 0 列空表
        config = _load_default_config()
    xls_paths = read_list_file(list_path)
    TEST_LOGGER.info("待合并文件数: %d" % len(xls_paths))

    records = []
    total = len(xls_paths)
    for idx, xls_path in enumerate(xls_paths, 1):
        rows = read_org_xls(xls_path)
        TEST_LOGGER.info("读取输入 [%d/%d]: %s (%d 条)" % (idx, total, xls_path, len(rows)))
        records.extend(rows)

    TEST_LOGGER.info("开始去重（%d 条）" % len(records))
    before, after, trace = dedup_with_trace(records, config)
    TEST_LOGGER.info("去重完成: %d -> %d" % (len(records), len(after)))

    out_dir = _resolve_output_dir(output_dir)
    out_path = os.path.join(out_dir, MERGE_OUTPUT_FILENAME)
    TEST_LOGGER.info("导出 Excel（去重后）: %s" % out_path)
    export_xls(after, out_path, config)

    threshold = config.get("dedup", {}).get("similarity_threshold", DEFAULT_THRESHOLD)
    meta = build_meta(
        threshold,
        config={"similarity_threshold": threshold},
        run={
            "mode": "merge_files_list",
            "input_files": len(xls_paths),
            "finished_at": now_iso(),
        },
        reports={
            "org_xls": None,
            "final_xls": report_entry(out_path, len(after)),
        },
    )
    sidecar = build_sidecar(before, after, trace, meta, final_written=True)
    sidecar_path = members_path_for(out_path)
    write_sidecar(sidecar_path, sidecar)
    TEST_LOGGER.info("导出成员关系: %s" % sidecar_path)
    return len(records), len(after), out_path
