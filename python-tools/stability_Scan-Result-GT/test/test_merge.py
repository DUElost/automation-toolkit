# -*- coding: utf-8 -*-
"""跨主机 *_org.xls 合并（-merge_files_list）与 -d 回归测试。"""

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

from modules.export import export_xls  # noqa: E402


def _load_config():
    with open(CONFIG_PATH, encoding="utf-8") as f:
        return json.load(f)


def _run_cli(args, cwd=None):
    env = os.environ.copy()
    existing_pp = env.get("PYTHONPATH", "")
    # 将当前进程可见的站点包路径透传给子进程，兼容 --target 测试环境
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


def _read_xls(path):
    wb = xlrd.open_workbook(str(path))
    ws = wb.sheet_by_index(0)
    headers = [str(ws.cell_value(0, c)).strip() for c in range(ws.ncols)]
    rows = [
        {headers[c]: ws.cell_value(r, c) for c in range(ws.ncols)}
        for r in range(1, ws.nrows)
    ]
    return ws.name, headers, rows


def _org_record(
    *,
    expclass,
    exptype,
    package,
    caused_by,
    exptime,
    sn,
    rom_ram="64GB+4GB",
    version="V1_INTERNAL",
    activity="None",
    count=1,
    device_count=1,
    with_device_id=True,
):
    detail = f"Device_id: {sn}\n异常包名：['{package}']" if with_device_id else "raw detail"
    path = (
        f"/data/{version}/{sn}/{exptype}_{exptime}/summary.txt"
        if sn
        else "/agent/h/.stp-scan/e/aee_exp/db/main.dbg"
    )
    return {
        "Path": path,
        "Version": version,
        "ExpTime": exptime,
        "ExpClass": expclass,
        "ExpType": exptype,
        "CurProcess": package,
        "Package": package,
        "Detail": detail,
        "CausedBy": caused_by,
        "extraTag": "",
        "sum": count,
        "Activity": activity,
        "DeviceCount": device_count,
        "Rom_Ram": rom_ram,
    }


def test_help_lists_merge_files_list():
    proc = _run_cli(["-h"])
    assert proc.returncode == 0
    assert "-merge_files_list" in proc.stdout
    assert "--merge-files-list" in proc.stdout
    assert "--output-dir" in proc.stdout


def test_merge_three_hosts_planrun_1750_assert_count_572_devcount_9(tmp_path):
    """PlanRun 1750 口径回放：3 host org 表共 619 行 -> 37 条，Assert=1/Count=572/DeviceCount=9。"""
    cfg = _load_config()
    sns = [f"SN_UNISOC_{i:02d}" for i in range(1, 10)]  # 9 台唯一设备

    # 构造 572 条同指纹 Assert（分布于 3 台 host、覆盖 9 台设备，含同一设备跨 host 出现）
    assert_rows = []
    for idx in range(572):
        sn = sns[idx % 9]
        sec = idx % 60
        minute = (idx // 60) % 60
        exptime = f"2026-11-24-10{minute:02d}{sec:02d}"
        rr = "64GB+4GB" if idx % 2 == 0 else "128GB+6GB"
        assert_rows.append(
            _org_record(
                expclass="Assert",
                exptype="Assert",
                package="Assert",
                caused_by="WCN-CP2-EXCEPTION WCN loopcheck erro!",
                exptime=exptime,
                sn=sn,
                rom_ram=rr,
            )
        )

    # 再加 47 条非 Assert，按 36 个不同根因分布（其中 11 条两两同根因归并）-> 36 条非 Assert
    other_rows = []
    for i in range(36):
        # 前 11 个根因各写 2 次（共 22 条 -> 11 条），后 25 个各写 1 次 -> 共 47 条 -> 36 条
        repeats = 2 if i < 11 else 1
        for rep in range(repeats):
            other_rows.append(
                _org_record(
                    expclass="JE",
                    exptype="data_app_crash",
                    package=f"com.app.p{i:02d}",
                    caused_by=f"java.lang.IllegalStateException: boom_{i:02d}",
                    exptime=f"2026-11-24-11{i:02d}{rep:02d}",
                    sn=sns[(i + rep) % 9],
                )
            )
    assert len(assert_rows) + len(other_rows) == 619

    # 拆成 3 个 host *_org.xls（行数分别为 47, 453, 119，含表头即 48, 454, 120）
    all_rows = assert_rows + other_rows
    host_slices = [all_rows[:47], all_rows[47:500], all_rows[500:]]
    assert [len(s) for s in host_slices] == [47, 453, 119]

    in_dir = tmp_path / "inputs"
    in_dir.mkdir()
    org_paths = []
    original_bytes = {}
    for host_idx, rows in enumerate(host_slices, 1):
        p = in_dir / f"host-{host_idx}_org.xls"
        export_xls(rows, str(p), cfg)
        org_paths.append(p)
        original_bytes[p] = p.read_bytes()

    listfile = tmp_path / "org_list.txt"
    # 包含 UTF-8 BOM、空行与首尾空格
    listfile.write_text(
        "\ufeff\n  " + str(org_paths[0]) + "  \n\n"
        + str(org_paths[1]) + "\n   \n"
        + str(org_paths[2]) + "\n",
        encoding="utf-8",
    )

    out_dir = tmp_path / "out"
    proc = _run_cli(["-merge_files_list", str(listfile), "-o", str(out_dir)])
    assert proc.returncode == 0, proc.stderr
    assert proc.stderr == ""

    # 输入原件字节完全不变，且输入目录无新增文件
    for p, blob in original_bytes.items():
        assert p.read_bytes() == blob
    assert sorted(in_dir.iterdir()) == sorted(org_paths)

    out_files = list(out_dir.glob("*.xls"))
    assert len(out_files) == 1
    assert out_files[0].name == "Result_MergeFiles.xls"

    sheet_name, headers, rows = _read_xls(out_files[0])
    assert sheet_name == "aeeexp"
    assert headers == cfg["export"]["columns"]
    assert len(rows) == 37
    assert [int(r["Id"]) for r in rows] == list(range(1, 38))

    asserts = [r for r in rows if r["ExpClass"] == "Assert"]
    assert len(asserts) == 1
    assert int(asserts[0]["Count"]) == 572
    assert int(asserts[0]["DeviceCount"]) == 9
    assert asserts[0]["ExpTime"] == "2026-11-24-100000"
    assert asserts[0]["Rom_Ram"] == "64GB+4GB/128GB+6GB"


def test_merge_preaggregated_counts_without_device_id(tmp_path):
    """无 Device_id 预汇总行（Count=300/DeviceCount=5 + Count=272/DeviceCount=4）精确累加。"""
    cfg = _load_config()
    p1 = tmp_path / "host-a_org.xls"
    p2 = tmp_path / "host-b_org.xls"
    export_xls(
        [
            _org_record(
                expclass="Assert",
                exptype="assert",
                package="android",
                caused_by="Check failed: mNative == 1",
                exptime="2026-11-24-100000",
                sn="",
                count=300,
                device_count=5,
                with_device_id=False,
            )
        ],
        str(p1),
        cfg,
    )
    export_xls(
        [
            _org_record(
                expclass="Assert",
                exptype="assert",
                package="android",
                caused_by="Check failed: mNative == 1",
                exptime="2026-11-24-100500",
                sn="",
                count=272,
                device_count=4,
                with_device_id=False,
            )
        ],
        str(p2),
        cfg,
    )
    listfile = tmp_path / "list.txt"
    listfile.write_text(f"{p1}\n{p2}\n", encoding="utf-8")
    out_dir = tmp_path / "out"
    proc = _run_cli(["--merge-files-list", str(listfile), "--output-dir", str(out_dir)])
    assert proc.returncode == 0, proc.stderr
    _, _, rows = _read_xls(out_dir / "Result_MergeFiles.xls")
    assert len(rows) == 1
    assert int(rows[0]["Count"]) == 572
    assert int(rows[0]["DeviceCount"]) == 9


def test_merge_org_files_loads_default_config_when_none(tmp_path):
    """直接调用 merge_org_files(config=None) 须加载默认 15 列，不得写出 0 列空表。"""
    from modules.merge import merge_org_files

    cfg = _load_config()
    p = tmp_path / "a_org.xls"
    export_xls(
        [
            _org_record(
                expclass="JE",
                exptype="data_app_crash",
                package="com.demo",
                caused_by="java.lang.NullPointerException",
                exptime="2026-11-24-090000",
                sn="SN1",
            )
        ],
        str(p),
        cfg,
    )
    listfile = tmp_path / "list.txt"
    listfile.write_text(str(p) + "\n", encoding="utf-8")
    out_dir = tmp_path / "out"
    before_cnt, after_cnt, out_path = merge_org_files(str(listfile), output_dir=str(out_dir))
    assert before_cnt == 1 and after_cnt == 1
    sheet_name, headers, rows = _read_xls(out_path)
    assert sheet_name == "aeeexp"
    assert headers == cfg["export"]["columns"]
    assert len(rows) == 1


def test_merge_header_only_alongside_non_empty(tmp_path):
    """含只有表头的 *_org.xls 时正常合并非空行。"""
    cfg = _load_config()
    empty_xls = tmp_path / "empty_org.xls"
    full_xls = tmp_path / "full_org.xls"
    export_xls([], str(empty_xls), cfg)
    export_xls(
        [
            _org_record(
                expclass="NE",
                exptype="system_tombstone",
                package="/system/bin/mediaserver",
                caused_by="pc 0000deadbeef  /system/lib64/libfoo.so",
                exptime="2026-11-24-120000",
                sn="SN_A",
            )
        ],
        str(full_xls),
        cfg,
    )
    listfile = tmp_path / "list.txt"
    listfile.write_text(f"{empty_xls}\n{full_xls}\n", encoding="utf-8")
    out_dir = tmp_path / "out"
    proc = _run_cli(["-merge_files_list", str(listfile), "-o", str(out_dir)])
    assert proc.returncode == 0, proc.stderr
    _, _, rows = _read_xls(out_dir / "Result_MergeFiles.xls")
    assert len(rows) == 1
    assert rows[0]["ExpClass"] == "NE"
    assert int(rows[0]["Count"]) == 1
    assert int(rows[0]["DeviceCount"]) == 1


def test_merge_all_header_only_writes_valid_empty_table(tmp_path):
    """全部输入仅表头时退出 0 并输出合法空终表（保留 15 列头）。"""
    cfg = _load_config()
    p1 = tmp_path / "h1_org.xls"
    p2 = tmp_path / "h2_org.xls"
    export_xls([], str(p1), cfg)
    export_xls([], str(p2), cfg)
    listfile = tmp_path / "list.txt"
    listfile.write_text(f"{p1}\n{p2}\n", encoding="utf-8")
    out_dir = tmp_path / "out"
    proc = _run_cli(["-merge_files_list", str(listfile), "-o", str(out_dir)])
    assert proc.returncode == 0, proc.stderr
    sheet_name, headers, rows = _read_xls(out_dir / "Result_MergeFiles.xls")
    assert sheet_name == "aeeexp"
    assert headers == cfg["export"]["columns"]
    assert rows == []


def test_merge_default_output_layout_under_cwd(tmp_path):
    """省略 -o 时写到当前工作目录 merge_result/{时间戳}/Result_MergeFiles.xls。"""
    cfg = _load_config()
    p = tmp_path / "a_org.xls"
    export_xls(
        [
            _org_record(
                expclass="JE",
                exptype="data_app_crash",
                package="com.demo",
                caused_by="java.lang.NullPointerException",
                exptime="2026-11-24-090000",
                sn="SN1",
            )
        ],
        str(p),
        cfg,
    )
    listfile = tmp_path / "list.txt"
    listfile.write_text(str(p) + "\n", encoding="utf-8")
    work_dir = tmp_path / "workdir"
    work_dir.mkdir()

    proc1 = _run_cli(["-merge_files_list", str(listfile)], cwd=work_dir)
    proc2 = _run_cli(["-merge_files_list", str(listfile)], cwd=work_dir)
    assert proc1.returncode == 0, proc1.stderr
    assert proc2.returncode == 0, proc2.stderr

    outputs = sorted((work_dir / "merge_result").glob("*/Result_MergeFiles.xls"))
    assert len(outputs) == 2


def test_merge_error_cases_exit_nonzero_with_stderr(tmp_path):
    """缺失清单、空清单、缺失输入、损坏 xls、缺列 xls 均返回非 0 且 stderr 有明确报错。"""
    # 1. 清单不存在
    proc = _run_cli(["-merge_files_list", str(tmp_path / "missing.txt")])
    assert proc.returncode != 0
    assert "ERROR:" in proc.stderr

    # 2. 清单为空（仅空白）
    empty_list = tmp_path / "empty.txt"
    empty_list.write_text("\n   \n\t\n", encoding="utf-8")
    proc = _run_cli(["-merge_files_list", str(empty_list)])
    assert proc.returncode != 0
    assert "ERROR:" in proc.stderr

    # 3. 输入 xls 不存在
    missing_xls_list = tmp_path / "missing_xls.txt"
    missing_xls_list.write_text(str(tmp_path / "nope_org.xls") + "\n", encoding="utf-8")
    proc = _run_cli(["-merge_files_list", str(missing_xls_list)])
    assert proc.returncode != 0
    assert "ERROR:" in proc.stderr

    # 4. 损坏的 xls 文件
    bad_xls = tmp_path / "corrupt_org.xls"
    bad_xls.write_bytes(b"not an excel workbook")
    bad_list = tmp_path / "bad_list.txt"
    bad_list.write_text(str(bad_xls) + "\n", encoding="utf-8")
    proc = _run_cli(["-merge_files_list", str(bad_list)])
    assert proc.returncode != 0
    assert "ERROR:" in proc.stderr

    # 5. 缺少必需列的 xls 文件
    wrong_cols = tmp_path / "wrong_cols_org.xls"
    wb = xlwt.Workbook()
    ws = wb.add_sheet("aeeexp")
    ws.write(0, 0, "Id")
    ws.write(0, 1, "Path")
    wb.save(str(wrong_cols))
    wrong_list = tmp_path / "wrong_list.txt"
    wrong_list.write_text(str(wrong_cols) + "\n", encoding="utf-8")
    proc = _run_cli(["-merge_files_list", str(wrong_list)])
    assert proc.returncode != 0
    assert "ERROR:" in proc.stderr


def test_cli_mutually_exclusive_and_output_dir_guard(tmp_path):
    listfile = tmp_path / "list.txt"
    listfile.write_text("a.xls\n", encoding="utf-8")

    proc_both = _run_cli(["-d", str(tmp_path), "-merge_files_list", str(listfile)])
    assert proc_both.returncode != 0

    proc_out_with_d = _run_cli(["-d", str(tmp_path), "-o", str(tmp_path / "out")])
    assert proc_out_with_d.returncode != 0


def test_d_mode_directory_scan_regression(tmp_path):
    """既有 -d 目录扫描模式回归：生成去重前后两份 xls，空目录仍退出 1。"""
    empty_dir = tmp_path / "empty"
    empty_dir.mkdir()
    proc_empty = _run_cli(["-d", str(empty_dir)])
    assert proc_empty.returncode == 1

    root = tmp_path / "scan_root"
    for idx, sn in enumerate(("SN_DEV_1", "SN_DEV_2")):
        pkg = root / "V1" / sn / f"data_app_crash_2026-11-24-10000{idx}"
        pkg.mkdir(parents=True)
        (pkg / "detail.txt").write_text(
            "Process: com.demo.app\n"
            "FATAL EXCEPTION: main\n"
            "java.lang.NullPointerException: missing\n"
            "\tat com.demo.app.Main.onCreate(Main.java:10)\n",
            encoding="utf-8",
        )
        (pkg / "summary.txt").write_text("crash", encoding="utf-8")

    proc = _run_cli(["-d", str(root)])
    assert proc.returncode == 0, proc.stderr

    org_files = list(root.glob("Result_*_org.xls"))
    after_files = [p for p in root.glob("Result_*.xls") if not p.name.endswith("_org.xls")]
    assert len(org_files) == 1
    assert len(after_files) == 1

    _, _, before_rows = _read_xls(org_files[0])
    _, _, after_rows = _read_xls(after_files[0])
    assert len(before_rows) == 2
    assert len(after_rows) == 1
    assert int(after_rows[0]["Count"]) == 2
    assert int(after_rows[0]["DeviceCount"]) == 2
