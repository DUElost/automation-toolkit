# -*- coding: utf-8 -*-
"""去重：同根因归并（唯一实现，供 -d / -merge_files_list / -match_issues 共用）。

只依赖标准库，控制面可在无 xlrd/xlwt 环境下直接调用 -match_issues。

分组规则（rule id = unisoc-ylog-dedup，version 见 RULE_VERSION）：
1. 前置条件：ExpClass + ExpType + Package 相同（不同类/子类型/包不比较）。
2. 无 CausedBy：不参与相似度归并；仅在扫描内同秒（uniview + dropbox 双写）合并，
   -match_issues 中按 singleton 独立成组。
3. 指纹优先：NE / FATAL.NE 类 CausedBy 提取 pc 地址指纹（pc 0000...），同 pc 才合并——
   不同 pc 的 backtrace 首帧因公共前后缀占比高，SequenceMatcher 会误并。
4. 无指纹（JE 异常行 / SWT Blocked in / Assert / WCN / Jank / SR 等）：
   清洗（去除 0x 地址 / @ 符号 / 数字）后用 SequenceMatcher.ratio() >= threshold 入组。
5. 组保留 ExpTime 最早的代表条目，sum = 组内条数；DeviceCount = 组内不同设备数。

改动任何语义都必须提升 RULE_VERSION。
"""

import hashlib
import json
import re
from difflib import SequenceMatcher

from modules.classify import expclass_family

RULE_ID = "unisoc-ylog-dedup"
RULE_VERSION = "3"
DEFAULT_THRESHOLD = 0.9
CAUSED_BY_TRUNCATE = 10000

BRANCH_SIMILARITY = "similarity"
BRANCH_SINGLETON = "singleton"
BRANCH_FILTERED = "filtered"

_PC_RE = re.compile(r"pc\s+[0-9a-fA-F]{6,}")
_RE_HEX = re.compile(r"0x[a-zA-Z0-9]+")
_RE_AT = re.compile(r"@[a-zA-Z0-9]+")
_RE_DIGIT = re.compile(r"\d")


def _clean_for_compare(text):
    """MTK get_str_similar 清洗（format_str）：去除数字/0x 地址/@ 符号。

    用于 SequenceMatcher 比较前——141439（for 365s）与 141606（for 31s）
    仅阻塞秒数不同，清洗后一致才可归为同类。
    """
    text = _RE_HEX.sub("", text or "")
    text = _RE_AT.sub("", text)
    return _RE_DIGIT.sub("", text)


def normalize_caused_by(text):
    """比较前的归一化文本（与 _clean_for_compare 同源）。"""
    return _clean_for_compare(str(text or ""))


def sha256_text(text):
    return hashlib.sha256(str(text).encode("utf-8")).hexdigest()


_NE_PC_RE = re.compile(r"\bpc\s+([0-9a-fA-F]{6,})\b", re.I)
_NE_LIB_RE = re.compile(r"(?:^|[\s/])([^\s/]+\.so(?:\.[0-9]+)?)\b")
_NE_PATH_RE = re.compile(r"(?:^|\s)(/[^\s]+)")
_NE_SYMBOL_RE = re.compile(r"\(([^()]+)\)")


def _ne_frame_fingerprint(caused):
    """NE 栈顶帧指纹：pc + 库 basename + 符号名（符号偏移/行号不计）。"""
    m = _NE_PC_RE.search(caused)
    if not m:
        return ""
    pc = m.group(1).lower()
    after = caused[m.end():]
    lib = ""
    ml = _NE_LIB_RE.search(caused)
    if ml:
        lib = ml.group(1)
    else:
        mp = _NE_PATH_RE.search(after)
        if mp:
            path = mp.group(1).rstrip(").,;")
            lib = path.rstrip("/").rsplit("/", 1)[-1]
    sym = ""
    ms = _NE_SYMBOL_RE.search(after)
    if ms:
        raw_sym = ms.group(1).strip()
        if raw_sym.lower().startswith(("buildid", "deleted")):
            raw_sym = ""
        if "+" in raw_sym:
            raw_sym = raw_sym.split("+", 1)[0].strip()
        sym = _clean_for_compare(raw_sym)
    parts = [part for part in (lib, pc, sym) if part]
    return "|".join(parts)


def _fingerprint_fields(exp_class, caused_by):
    """去重指纹：NE 族取栈顶帧（pc+库+符号）；JE 含栈顶帧时取异常行+帧。

    其余（或 JE 未带 ``| at=`` 栈顶帧）无指纹走相似度。
    """
    caused = caused_by or ""
    if expclass_family(exp_class) == "NE":
        fp = _ne_frame_fingerprint(caused)
        return ("pc", fp) if fp else ("raw", caused)
    if exp_class == "JE":
        m = re.search(r"^(.*?)\s*\|\s*at=(.+)$", caused, re.S)
        if m:
            # 根因既可能来自 "Caused by:" 行也可能来自顶层异常行；比较时忽略该前缀
            head = re.sub(r"^\s*Caused by:\s*", "", m.group(1))
            fp = _clean_for_compare(head) + " | at=" + _clean_for_compare(m.group(2))
            return ("je_frame", fp)
    if exp_class == "SWT":
        m = re.search(r"^(.*?)\s*\|\s*at=(.+)$", caused, re.S)
        if m:
            fp = _clean_for_compare(m.group(1)) + " | at=" + _clean_for_compare(m.group(2))
            return ("swt_frame", fp)
    if exp_class == "KE":
        m = re.search(r"^(.*?)\s*\|\s*at=(.+)$", caused, re.S)
        if m:
            fp = _clean_for_compare(m.group(1)) + " | at=" + _clean_for_compare(m.group(2))
            return ("ke_frame", fp)
    return ("raw", caused)


def _fingerprint(rec):
    return _fingerprint_fields(rec.get("ExpClass"), rec.get("CausedBy", ""))


def _safe_int(val, default=1):
    if val is None or val == "":
        return default
    return int(val)


def rule_params(threshold=DEFAULT_THRESHOLD):
    return {
        "key_fields": ["exp_class", "exp_type", "package"],
        "ne_family_pc_fingerprint": True,
        "similarity": "difflib.ratio",
        "normalize": ["strip:0x[0-9a-zA-Z]+", "strip:@[0-9a-zA-Z]+", "strip:digits"],
        "threshold": threshold,
        "caused_by_truncate": CAUSED_BY_TRUNCATE,
        "match": "first_hit_in_order",
        "empty_caused_by": "same_second_only_in_scan_else_singleton",
    }


def rule_descriptor(threshold=DEFAULT_THRESHOLD):
    params = rule_params(threshold)
    canonical = json.dumps(params, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return {
        "id": RULE_ID,
        "version": RULE_VERSION,
        "params": params,
        "params_sha256": sha256_text(canonical),
    }


def match_pair(
    rep_exp_class,
    rep_package,
    rep_caused_by,
    rec_exp_class,
    rec_package,
    rec_caused_by,
    threshold=DEFAULT_THRESHOLD,
    *,
    rep_exp_time="",
    rec_exp_time="",
    rep_exp_type="",
    rec_exp_type="",
):
    """判定待比较行是否归并到已有代表。

    基本键：ExpClass + ExpType + Package；缺省 ExpType 视为空子类型，
    不与带具体 ExpType 的行交叉归并。
    返回 ``(matched: bool, ratio: float | None)``。
    """
    rep_type = str(rep_exp_type or "").strip()
    rec_type = str(rec_exp_type or "").strip()
    if (rep_exp_class, rep_type, rep_package) != (rec_exp_class, rec_type, rec_package):
        return False, None

    rep_caused = rep_caused_by or ""
    rec_caused = rec_caused_by or ""
    if not rec_caused or not rep_caused:
        # 均无关键行：仅同秒视为同一事件（uniview 包 + dropbox 包同秒双写）
        if rec_caused == rep_caused and rec_exp_time and rec_exp_time == rep_exp_time:
            return True, 1.0
        return False, None

    fp_kind, fp_val = _fingerprint_fields(rec_exp_class, rec_caused)
    rfp_kind, rfp_val = _fingerprint_fields(rep_exp_class, rep_caused)
    if fp_kind == "pc" and rfp_kind == "pc":
        # NE 族：pc 地址相同才合并（不同崩溃点不并）
        if fp_val == rfp_val:
            return True, 1.0
        return False, None
    if (fp_kind in ("je_frame", "swt_frame", "ke_frame")
            or rfp_kind in ("je_frame", "swt_frame", "ke_frame")):
        # JE/SWT/KE 带栈顶帧：原因行+栈顶帧精确匹配；不因公共前缀落入相似度误并
        if fp_kind == rfp_kind and fp_val == rfp_val:
            return True, 1.0
        return False, None

    # 非 NE（或无 pc 指纹）：清洗（去数字/0x/@）后比较，阻塞秒数等动态值不干扰
    c1 = _clean_for_compare(rep_caused)
    c2 = _clean_for_compare(rec_caused)
    if c1 and c2:
        ratio = SequenceMatcher(None, c1, c2).ratio()
        if ratio >= threshold:
            return True, ratio
    else:
        ratio = SequenceMatcher(None, rep_caused, rec_caused).ratio()
        if ratio >= threshold:
            return True, ratio
    return False, None


class UnisocMembershipTrace(object):
    """dedup_with_trace 一次调用内每个 org 行的去向。下标均为 0 起。"""

    def __init__(self, threshold):
        self.threshold = threshold
        self.rows = {}          # org_index -> dict
        self.group_rows = {}    # final_index -> [org_index, ...]
        self.group_rep = {}     # final_index -> best org_index
        self.compare_errors = 0


def dedup_with_trace(records, config=None):
    """records: 12 列 dict 列表 -> (before, after, trace)。"""
    threshold = DEFAULT_THRESHOLD
    if config:
        threshold = config.get("dedup", {}).get("similarity_threshold", threshold)

    before = [
        dict(
            r,
            sum=_safe_int(r.get("sum"), 1),
            DeviceCount=_safe_int(r.get("DeviceCount"), 1),
        )
        for r in records
    ]

    trace = UnisocMembershipTrace(threshold)
    raw_groups = []  # [(anchor_rec, [(org_index, rec, ratio)])]
    for org_index, rec in enumerate(records):
        matched_group = None
        matched_ratio = None
        for g in raw_groups:
            rep = g[0]
            try:
                ok, ratio = match_pair(
                    rep.get("ExpClass"),
                    rep.get("Package"),
                    rep.get("CausedBy", ""),
                    rec.get("ExpClass"),
                    rec.get("Package"),
                    rec.get("CausedBy", ""),
                    threshold,
                    rep_exp_time=rep.get("ExpTime", ""),
                    rec_exp_time=rec.get("ExpTime", ""),
                    rep_exp_type=rep.get("ExpType", ""),
                    rec_exp_type=rec.get("ExpType", ""),
                )
            except Exception:
                trace.compare_errors += 1
                ok, ratio = False, None
            if ok:
                matched_group = g
                matched_ratio = ratio
                # 保持原逻辑：无关键行/NE pc 路径遍历不中断与首命中一致（同键互斥），
                # 相似度命中即 break；此处统一取首个命中。
                break
        if matched_group is None:
            raw_groups.append((rec, [(org_index, rec, None)]))
        else:
            matched_group[1].append((org_index, rec, matched_ratio))

    summarized = []  # [(out_dict, best_org_index, member_entries)]
    for rep, member_entries in raw_groups:
        best_org_index, best, _ = member_entries[0]
        for org_index, m, _ in member_entries:
            if m.get("ExpTime") and (not best.get("ExpTime") or m["ExpTime"] < best["ExpTime"]):
                best = m
                best_org_index = org_index
        members = [m for _, m, _ in member_entries]
        out = dict(best)
        out["sum"] = sum(_safe_int(m.get("sum"), 1) for m in members)
        # DeviceCount：有 snNum 按唯一设备计数；无 snNum 才累加成员 DeviceCount。
        # 输入须为逐条 org 行（每行 1 次出现）或不含 Device_id 的预汇总行——
        # 若混入已去重终表行（Detail 仍带 Device_id 且 DeviceCount>1），会按 1 台计。
        sns = {m.get("snNum", "") for m in members if m.get("snNum")}
        no_sn_dev_counts = [
            _safe_int(m["DeviceCount"], 1)
            for m in members
            if not m.get("snNum") and "DeviceCount" in m and m["DeviceCount"] is not None
        ]
        out["DeviceCount"] = len(sns) + sum(no_sn_dev_counts)
        # Rom_Ram：组内唯一配置集合（跨设备配置不同时拼接，如 64GB+4GB/128GB+4GB）。
        # 跳过 export 占位符 "/"，避免跨主机合并拼出 "//64GB+4GB"；全空时由 export_xls 兜底 "/"。
        rr_set = []
        for m in members:
            rr = m.get("Rom_Ram")
            if rr and rr != "/" and rr not in rr_set:
                rr_set.append(rr)
        if rr_set:
            out["Rom_Ram"] = "/".join(rr_set)
        summarized.append((out, best_org_index, member_entries))

    summarized.sort(
        key=lambda item: (
            item[0].get("ExpClass") or "",
            item[0].get("Package") or "",
            item[0].get("ExpTime") or "",
        )
    )

    after = []
    for final_index, (out, best_org_index, member_entries) in enumerate(summarized):
        after.append(out)
        trace.group_rows[final_index] = sorted(idx for idx, _, _ in member_entries)
        trace.group_rep[final_index] = best_org_index
        for org_index, rec, ratio in member_entries:
            caused = rec.get("CausedBy", "") or ""
            if ratio is not None:
                branch = BRANCH_SIMILARITY
                sim_val = round(float(ratio), 4)
            else:
                branch = BRANCH_SINGLETON if not caused else BRANCH_SIMILARITY
                sim_val = None
            trace.rows[org_index] = {
                "path_raw": rec.get("Path", ""),
                "branch": branch,
                "filter_reason": None,
                "final_index": final_index,
                "is_representative": org_index == best_org_index,
                "similarity": sim_val,
            }

    return before, after, trace


def dedup(records, config=None):
    """records: 12 列 dict 列表 -> (before, after)。"""
    before, after, _ = dedup_with_trace(records, config)
    return before, after


def match_issues(existing, rows, threshold=DEFAULT_THRESHOLD):
    """把待匹配行对已有问题代表做归并（stp.issue_match_request → results）。

    :param existing: [{"issue_id", "exp_class", "package", "caused_by", "exp_type"?}]，按比较顺序
    :param rows: [{"ref", "exp_class", "package", "caused_by", "path"?, "exp_type"?}]，按处理顺序
    :return: (results, compare_errors)
    """
    reps = [
        (e["exp_class"], e["package"], str(e["caused_by"])[:CAUSED_BY_TRUNCATE],
         str(e.get("exp_type", "")))
        for e in existing
    ]
    owners = [("issue", e["issue_id"]) for e in existing]
    results = []
    errors = 0
    new_count = 0

    for row in rows:
        exp_class = row["exp_class"]
        package = row["package"]
        exp_type = str(row.get("exp_type", ""))
        caused_by = str(row["caused_by"])[:CAUSED_BY_TRUNCATE]

        if not caused_by:
            new_count += 1
            new_id = "n{}".format(new_count)
            reps.append((exp_class, package, caused_by, exp_type))
            owners.append(("new", new_id))
            results.append({
                "ref": row["ref"],
                "branch": BRANCH_SINGLETON,
                "matched_issue_id": None,
                "similarity": None,
                "new_group": new_id,
            })
            continue

        matched_index = None
        matched_ratio = None
        for index, (rep_class, rep_pkg, rep_caused, rep_type) in enumerate(reps):
            try:
                ok, ratio = match_pair(
                    rep_class, rep_pkg, rep_caused,
                    exp_class, package, caused_by,
                    threshold,
                    rep_exp_type=rep_type,
                    rec_exp_type=exp_type,
                )
            except Exception:
                errors += 1
                ok, ratio = False, None
            if ok:
                matched_index = index
                matched_ratio = ratio
                break

        if matched_index is not None:
            kind, ident = owners[matched_index]
            results.append({
                "ref": row["ref"],
                "branch": BRANCH_SIMILARITY,
                "matched_issue_id": ident if kind == "issue" else None,
                "similarity": round(float(matched_ratio), 4) if matched_ratio is not None else None,
                "new_group": ident if kind == "new" else None,
            })
            continue

        new_count += 1
        new_id = "n{}".format(new_count)
        reps.append((exp_class, package, caused_by, exp_type))
        owners.append(("new", new_id))
        results.append({
            "ref": row["ref"],
            "branch": BRANCH_SIMILARITY,
            "matched_issue_id": None,
            "similarity": None,
            "new_group": new_id,
        })

    return results, errors
