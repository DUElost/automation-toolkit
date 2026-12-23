# -*- coding: utf-8 -*-
"""ADR-0062 阶段 C（U0）机器契约测试：stp.scan_membership、-match_issues、--allow-empty、immutable dir。"""

import hashlib
import json
import os
import subprocess
import sys
from pathlib import Path

import xlrd
import xlwt

GT_ROOT = Path(__file__).resolve().parents[1]
SCRIPT_PATH = GT_ROOT / "scan_result.py"
CONFIG_PATH = GT_ROOT / "config.json"

if str(GT_ROOT) not in sys.path:
    sys.path.insert(0, str(GT_ROOT))

from modules.dedup import RULE_ID, RULE_VERSION, dedup_with_trace  # noqa: E402
from modules.export import export_xls  # noqa: E402
from modules.version import VERSION  # noqa: E402


def _load_config():
    with open(CONFIG_PATH, encoding="utf-8") as f:
        return json.load(f)


def _run_cli(args, cwd=None):
    env = os.environ.copy()
    existing_pp = env.get("PYTHONPATH", "")
    extra = [p for p in sys.path if p]
    env["PYTHONPATH"] = os.pathsep.join(extra + ([existing_pp] if existing_pp else []))
    return subprocess.run(
        [sys.executable, str(SCRIPT_PATH)] + list(args),
        cwd=str(cwd or GT_ROOT),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        env=env,
    )


def _sha256_file(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def test_d_mode_emits_membership_sidecar_and_summary_with_immutable_dirs(tmp_path):
    """-d 支持 {orig_dir}-{ts}[_s{seq}] 目录，产出 stp.scan_membership 1.0 + stp.scan_summary 1.0。"""
    root = tmp_path / "staging"
    # 同秒两次 Assert（_s1 / _s2） + 一条不同设备的同指纹 Assert + 一条 NE
    for sn, name in (
        ("SN_U1", "Assert.110000001-2026-12-18-100001_s1"),
        ("SN_U1", "Assert.110000001-2026-12-18-100001_s2"),
        ("SN_U2", "Assert.110000001-2026-12-18-100005"),
    ):
        pkg = root / "V_BUILD" / sn / name
        pkg.mkdir(parents=True)
        (pkg / "unievent_info").write_text(
            json.dumps({
                "event_name": "CP2 Assert",
                "event_id": "110000001",
                "message": "WCN-CP2-EXCEPTION WCN loopcheck erro!",
                "kick_datetime": "2026-12-18_10:00:01.100",
            }) + "\n",
            encoding="utf-8",
        )
        (pkg / "summary.txt").write_text("assert", encoding="utf-8")

    ne_pkg = root / "V_BUILD" / "SN_U1" / "NE.103000003-2026-12-18-100010"
    ne_pkg.mkdir(parents=True)
    (ne_pkg / "tombstone.txt").write_text(
        "Cmdline: /vendor/bin/camera\n"
        "pid: 1234, tid: 1234\n"
        "signal 11 (SIGSEGV), code 1\n"
        "backtrace:\n"
        "    #00 pc 00000000000abc12  /vendor/lib64/libcam.so (foo+12)\n",
        encoding="utf-8",
    )
    (ne_pkg / "summary.txt").write_text("ne", encoding="utf-8")

    proc = _run_cli(["-d", str(root)])
    assert proc.returncode == 0, proc.stderr

    org_xls = list(root.glob("Result_*_org.xls"))[0]
    final_xls = [p for p in root.glob("Result_*.xls") if not p.name.endswith("_org.xls")][0]
    members_json = list(root.glob("Result_*_members.json"))[0]
    summary_json = list(root.glob("Result_*_summary.json"))[0]

    sidecar = json.loads(members_json.read_text(encoding="utf-8"))
    summary = json.loads(summary_json.read_text(encoding="utf-8"))

    assert sidecar["schema"] == "stp.scan_membership"
    assert sidecar["schema_version"] == "1.0"
    assert sidecar["meta"]["tool"]["name"] == "scan-result-gt"
    assert sidecar["meta"]["tool"]["version_string"] == VERSION
    assert sidecar["meta"]["rule"]["id"] == RULE_ID
    assert sidecar["meta"]["rule"]["version"] == RULE_VERSION
    assert sidecar["meta"]["reports"]["org_xls"]["sha256"] == _sha256_file(org_xls)
    assert sidecar["meta"]["reports"]["final_xls"]["sha256"] == _sha256_file(final_xls)

    wb = xlrd.open_workbook(str(org_xls))
    ws = wb.sheet_by_name("aeeexp")
    org_paths = [str(ws.cell_value(r, 1)) for r in range(1, ws.nrows)]
    assert len(org_paths) == 4
    assert len(sidecar["rows"]) == 4
    for i, row in enumerate(sidecar["rows"], 1):
        assert row["org_row"] == i
        assert row["path"] == org_paths[i - 1]
        assert row["device_id"] in {"SN_U1", "SN_U2"}
        assert row["branch"] in {"similarity", "singleton"}

    assert len(sidecar["groups"]) == 2
    assert all("exp_type" in row["signature"] for row in sidecar["rows"])
    by_class = {g["representative_signature"]["exp_class"]: g for g in sidecar["groups"]}
    assert all("exp_type" in g["representative_signature"] for g in sidecar["groups"])
    assert by_class["Assert"]["representative_signature"]["exp_type"] == "Assert"
    assert by_class["Assert"]["count"] == 3
    assert by_class["Assert"]["device_ids"] == ["SN_U1", "SN_U2"]
    assert len(by_class["Assert"]["member_rows"]) == 3
    assert by_class["Assert"]["representative_row"] in by_class["Assert"]["member_rows"]
    assert by_class["NE"]["count"] == 1
    assert by_class["NE"]["device_ids"] == ["SN_U1"]

    assert summary["schema"] == "stp.scan_summary"
    assert summary["counts"]["aee_result_org_count"] == 4
    assert summary["counts"]["aee_result_final_count"] == 2
    assert summary["counts"]["scanned_packages"] == 4
    assert summary["counts"]["filtered_normal_reboots"] == 0


def test_d_mode_allow_empty_proof_on_empty_and_normal_reboot_only(tmp_path):
    """--allow-empty 在空目录与仅正常重启过滤为空时退出 0 并输出结构化零结果证明。"""
    empty_dir = tmp_path / "empty"
    empty_dir.mkdir()
    assert _run_cli(["-d", str(empty_dir)]).returncode == 1

    proc = _run_cli(["-d", str(empty_dir), "--allow-empty"])
    assert proc.returncode == 0, proc.stderr
    assert list(empty_dir.glob("*.xls")) == []
    members = json.loads(list(empty_dir.glob("*_members.json"))[0].read_text(encoding="utf-8"))
    summary = json.loads(list(empty_dir.glob("*_summary.json"))[0].read_text(encoding="utf-8"))
    assert members["schema"] == "stp.scan_membership"
    assert members["rows"] == []
    assert members["groups"] == []
    assert members["meta"]["run"]["empty_result"] is True
    assert summary["counts"]["aee_result_org_count"] == 0
    assert summary["counts"]["aee_result_final_count"] == 0
    assert summary["counts"]["scanned_packages"] == 0

    # 仅包含正常重启 Reboot.103000002 目录
    rb_dir = tmp_path / "normal_reboot_only"
    pkg = rb_dir / "V1" / "SN_U1" / "Reboot.103000002-2026-12-18-100000"
    pkg.mkdir(parents=True)
    (pkg / "unievent_info").write_text(
        json.dumps({"reboot_reason": "normalboot", "kick_datetime": "2026-12-18_10:00:00.000"}) + "\n",
        encoding="utf-8",
    )
    proc_rb = _run_cli(["-d", str(rb_dir), "--allow-empty"])
    assert proc_rb.returncode == 0, proc_rb.stderr
    summary_rb = json.loads(list(rb_dir.glob("*_summary.json"))[0].read_text(encoding="utf-8"))
    assert summary_rb["counts"]["scanned_packages"] == 1
    assert summary_rb["counts"]["filtered_normal_reboots"] == 1
    assert summary_rb["counts"]["aee_result_org_count"] == 0


def test_match_issues_cli_parity_with_dedup_rules(tmp_path):
    """-match_issues 复现 NE pc 指纹、JE 清洗相似度、Assert、空 CausedBy singleton 及新组串并。"""
    req = {
        "schema": "stp.issue_match_request",
        "schema_version": "1.0",
        "existing": [
            {
                "issue_id": "101",
                "exp_class": "NE",
                "package": "/vendor/bin/cam",
                "caused_by": "#00 pc 00000000000abc12  /vendor/lib64/libcam.so (foo+12)",
            },
            {
                "issue_id": "102",
                "exp_class": "SWT",
                "package": "system_server",
                "caused_by": "Blocked in monitor com.android.server.am.AMS on thread (watchdog) for 365s",
            },
        ],
        "rows": [
            # 同 pc 命中已有 101
            {
                "ref": "r1",
                "exp_class": "NE",
                "package": "/vendor/bin/cam",
                "caused_by": "#00 pc 00000000000abc12  /vendor/lib64/libcam.so (foo+99)",
                "path": "/p/1",
            },
            # 不同 pc 不得误并到 101 -> 新组 n1
            {
                "ref": "r2",
                "exp_class": "NE",
                "package": "/vendor/bin/cam",
                "caused_by": "#00 pc 00000000000def99  /vendor/lib64/libcam.so (foo+12)",
                "path": "/p/2",
            },
            # 仅秒数不同命中已有 102
            {
                "ref": "r3",
                "exp_class": "SWT",
                "package": "system_server",
                "caused_by": "Blocked in monitor com.android.server.am.AMS on thread (watchdog) for 31s",
                "path": "/p/3",
            },
            # 新 Assert -> n2，后续同指纹 Assert -> 并入 n2
            {
                "ref": "r4",
                "exp_class": "Assert",
                "package": "Assert",
                "caused_by": "WCN-CP2-EXCEPTION loopcheck!",
                "path": "/p/4",
            },
            {
                "ref": "r5",
                "exp_class": "Assert",
                "package": "Assert",
                "caused_by": "WCN-CP2-EXCEPTION loopcheck!",
                "path": "/p/5",
            },
            # 空 CausedBy -> singleton，各自独立 n3 / n4
            {
                "ref": "r6",
                "exp_class": "JE",
                "package": "com.empty",
                "caused_by": "",
                "path": "/p/6",
            },
            {
                "ref": "r7",
                "exp_class": "JE",
                "package": "com.empty",
                "caused_by": "",
                "path": "/p/7",
            },
        ],
    }
    inp = tmp_path / "req.json"
    out = tmp_path / "out.json"
    inp.write_text(json.dumps(req, ensure_ascii=False), encoding="utf-8")

    proc = _run_cli(["-match_issues", str(inp), "-o", str(out)])
    assert proc.returncode == 0, proc.stderr
    res = json.loads(out.read_text(encoding="utf-8"))
    assert res["schema"] == "stp.issue_match_result"
    assert res["schema_version"] == "1.0"
    assert res["meta"]["rule"]["id"] == RULE_ID

    by_ref = {r["ref"]: r for r in res["results"]}
    assert by_ref["r1"]["matched_issue_id"] == "101"
    assert by_ref["r1"]["new_group"] is None
    assert by_ref["r1"]["branch"] == "similarity"
    assert by_ref["r1"]["similarity"] == 1.0

    assert by_ref["r2"]["matched_issue_id"] is None
    assert by_ref["r2"]["new_group"] == "n1"

    assert by_ref["r3"]["matched_issue_id"] == "102"
    assert by_ref["r3"]["branch"] == "similarity"

    assert by_ref["r4"]["new_group"] == "n2"
    assert by_ref["r5"]["matched_issue_id"] is None
    assert by_ref["r5"]["new_group"] == "n2"

    assert by_ref["r6"]["branch"] == "singleton"
    assert by_ref["r7"]["branch"] == "singleton"
    assert by_ref["r6"]["new_group"] != by_ref["r7"]["new_group"]
    assert res["stats"]["matched_existing"] == 2
    assert res["stats"]["new_groups"] == 4


def test_match_issues_invalid_input_returns_exit_code_2(tmp_path):
    bad = tmp_path / "bad.json"
    bad.write_text(json.dumps({"schema": "wrong", "schema_version": "1.0"}), encoding="utf-8")
    out = tmp_path / "out.json"
    proc = _run_cli(["-match_issues", str(bad), "-o", str(out)])
    assert proc.returncode == 2
    assert not out.exists()

    # 缺少 -o 返回 2
    proc_no_o = _run_cli(["-match_issues", str(bad)])
    assert proc_no_o.returncode == 2


def test_merge_files_list_emits_members_sidecar_and_reads_device_id_column(tmp_path):
    """-merge_files_list 写出 Result_MergeFiles_members.json，正确选取最早 ExpTime 代表并支持 DeviceId 列。"""
    cfg = _load_config()
    p1 = tmp_path / "h1_org.xls"
    p2 = tmp_path / "h2_org.xls"

    # p1 故意比 p2 晚发生，检验 representative_row 指向第 2 行（最早 ExpTime）
    wb1 = xlwt.Workbook()
    ws1 = wb1.add_sheet("aeeexp")
    cols = list(cfg["export"]["columns"]) + ["DeviceId"]
    for c, name in enumerate(cols):
        ws1.write(0, c, name)
    vals1 = [
        1, "/v/SN_LATE/Assert.110000001-2026-12-18-120000_s1/summary.txt",
        "V1", "2026-12-18-120000", "Assert", "Assert", "Assert", "Assert",
        "no device id in detail", "WCN-CP2-EXCEPTION boom", "", 1, "None", 1, "64GB+4GB",
        "SN_LATE",
    ]
    for c, v in enumerate(vals1):
        ws1.write(1, c, v)
    wb1.save(str(p1))

    export_xls(
        [{
            "Path": "/v/SN_EARLY/Assert.110000001-2026-12-18-100000_s1/summary.txt",
            "Version": "V1",
            "ExpTime": "2026-12-18-100000",
            "ExpClass": "Assert",
            "ExpType": "Assert",
            "CurProcess": "Assert",
            "Package": "Assert",
            "Detail": "Device_id: SN_EARLY",
            "CausedBy": "WCN-CP2-EXCEPTION boom",
            "extraTag": "",
            "sum": 1,
            "Activity": "None",
            "DeviceCount": 1,
            "Rom_Ram": "64GB+4GB",
        }],
        str(p2),
        cfg,
    )
    listfile = tmp_path / "list.txt"
    listfile.write_text(f"{p1}\n{p2}\n", encoding="utf-8")
    out_dir = tmp_path / "out"
    proc = _run_cli(["-merge_files_list", str(listfile), "-o", str(out_dir)])
    assert proc.returncode == 0, proc.stderr

    sidecar = json.loads((out_dir / "Result_MergeFiles_members.json").read_text(encoding="utf-8"))
    assert sidecar["schema"] == "stp.scan_membership"
    assert len(sidecar["rows"]) == 2
    assert len(sidecar["groups"]) == 1
    g = sidecar["groups"][0]
    assert g["representative_row"] == 2
    assert g["member_rows"] == [1, 2]
    assert g["count"] == 2
    assert g["device_ids"] == ["SN_EARLY", "SN_LATE"]
    assert sidecar["rows"][1]["is_representative"] is True
    assert sidecar["rows"][0]["is_representative"] is False


def test_match_issues_exp_type_key_split_and_missing_type_isolated(tmp_path):
    """-match_issues：exp_type 参与前置键；缺省空类型不与带具体类型行交叉匹配。"""
    req = {
        "schema": "stp.issue_match_request",
        "schema_version": "1.0",
        "existing": [
            {"issue_id": "201", "exp_class": "ANR", "exp_type": "data_app_anr",
             "package": "com.android.settings", "caused_by": "same fingerprint"},
            {"issue_id": "202", "exp_class": "ANR", "exp_type": "system_app_anr",
             "package": "com.android.settings", "caused_by": "same fingerprint"},
        ],
        "rows": [
            {"ref": "r1", "exp_class": "ANR", "exp_type": "data_app_anr",
             "package": "com.android.settings", "caused_by": "same fingerprint",
             "path": "/p/1"},
            {"ref": "r2", "exp_class": "ANR", "exp_type": "system_app_anr",
             "package": "com.android.settings", "caused_by": "same fingerprint",
             "path": "/p/2"},
            {"ref": "r3", "exp_class": "ANR", "exp_type": "other_anr",
             "package": "com.android.settings", "caused_by": "same fingerprint",
             "path": "/p/3"},
        ],
    }
    inp = tmp_path / "req_exp_type.json"
    out = tmp_path / "out_exp_type.json"
    inp.write_text(json.dumps(req, ensure_ascii=False), encoding="utf-8")
    proc = _run_cli(["-match_issues", str(inp), "-o", str(out)])
    assert proc.returncode == 0, proc.stderr
    res = json.loads(out.read_text(encoding="utf-8"))
    assert res["meta"]["rule"]["params"]["key_fields"] == [
        "exp_class", "exp_type", "package"]
    by_ref = {r["ref"]: r for r in res["results"]}
    assert by_ref["r1"]["matched_issue_id"] == "201"
    assert by_ref["r2"]["matched_issue_id"] == "202"
    assert by_ref["r3"]["matched_issue_id"] is None
    assert by_ref["r3"]["new_group"] == "n1"

    # 缺省 exp_type 的一方视为空类型：两侧都缺省仍可匹配
    legacy = {
        "schema": "stp.issue_match_request",
        "schema_version": "1.0",
        "existing": [{"issue_id": "301", "exp_class": "JE",
                      "package": "com.foo", "caused_by": "same"}],
        "rows": [{"ref": "old", "exp_class": "JE", "package": "com.foo",
                  "caused_by": "same", "path": "/p/old"}],
    }
    inp2 = tmp_path / "req_legacy.json"
    out2 = tmp_path / "out_legacy.json"
    inp2.write_text(json.dumps(legacy, ensure_ascii=False), encoding="utf-8")
    proc2 = _run_cli(["-match_issues", str(inp2), "-o", str(out2)])
    assert proc2.returncode == 0, proc2.stderr
    res2 = json.loads(out2.read_text(encoding="utf-8"))
    assert res2["results"][0]["matched_issue_id"] == "301"

    # 旧请求（无 exp_type）不得匹配到已有具体 ExpType 的问题
    mixed = {
        "schema": "stp.issue_match_request",
        "schema_version": "1.0",
        "existing": [{"issue_id": "302", "exp_class": "JE",
                      "exp_type": "system_app_crash",
                      "package": "com.foo", "caused_by": "same"}],
        "rows": [{"ref": "old", "exp_class": "JE", "package": "com.foo",
                  "caused_by": "same", "path": "/p/old"}],
    }
    inp3 = tmp_path / "req_mixed.json"
    out3 = tmp_path / "out_mixed.json"
    inp3.write_text(json.dumps(mixed, ensure_ascii=False), encoding="utf-8")
    proc3 = _run_cli(["-match_issues", str(inp3), "-o", str(out3)])
    assert proc3.returncode == 0, proc3.stderr
    res3 = json.loads(out3.read_text(encoding="utf-8"))
    assert res3["results"][0]["matched_issue_id"] is None
    assert res3["results"][0]["new_group"] == "n1"
