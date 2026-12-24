# -*- coding: utf-8 -*-
import fcntl
import hashlib
import os
import runpy
import shutil
import stat
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parents[1]
SCRIPT_PATH = REPO_ROOT / "start_log_scan.py"
if str(REPO_ROOT) not in sys.path:
    sys.path.insert(0, str(REPO_ROOT))

from modules.common.GlobalAttrs import (
    EXIT_CODE_DISK_FULL,
    EXIT_CODE_LOCK_CONFLICT,
    SCAN_MODE_AEE_TNE,
)
from modules.common.Path import PathManager
from modules.common.Utils import aee_extract
from modules.dedup.aee_rule import find_first_match
from modules.mode.BaseScan import FallbackAeeResult
from modules.mode.ScanAeeTne import ScanAeeTne


def _make_scanner(scan_dir, **kwargs):
    scanner = ScanAeeTne(
        SCAN_MODE_AEE_TNE,
        "SH",
        -1,
        str(scan_dir),
        str(REPO_ROOT),
        False,
        True,
        **kwargs,
    )
    scanner._is_network_connected = False
    scanner._pkglist = ["com.demo.app", "com.android.systemui"]
    return scanner


def _write_fake_extract_tool(tool_path: Path, script_body: str) -> Path:
    tool_path.write_text("#!/bin/sh\n" + script_body, encoding="utf-8")
    tool_path.chmod(tool_path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
    return tool_path


class _NormalDummyAee:
    def __init__(self, path, exp_class, package, caused_by, device_id="DEV1"):
        self._attrs = [
            path,
            "BUILD-V1",
            "2026-12-14 10:00:00",
            exp_class,
            "system_app_crash",
            package,
            package,
            f"Device_id: {device_id}",
            caused_by,
            "",
            1,
            "MainActivity",
            device_id,
            False,
            "",
        ]

    def get_aee_attrs(self):
        return list(self._attrs)

    @property
    def recognize_exception_rlt(self):
        return True

    @property
    def handle_recognize_rlt(self):
        return True

    def is_ignore_ke_ne_hwasan(self):
        return False

    def is_ne_system_issue(self):
        return False


class SafeExtractAndDedupTest(unittest.TestCase):
    def test_aee_extract_detects_enospc_and_logs_stderr(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            dbg = tmp_path / "db.00.JE.dbg"
            dbg.write_bytes(b"abc")
            tool = _write_fake_extract_tool(
                tmp_path / "fake_aee_enospc.sh",
                'echo "write failed: No space left on device" >&2\nexit 255\n',
            )
            res = aee_extract(str(tool), str(dbg), timeout=10)
            self.assertIsInstance(res, dict)
            self.assertEqual("extract_enospc", res["reason_code"])
            self.assertIn("No space left on device", res["detail"])

    def test_aee_extract_nonzero_captures_stderr_detail(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            dbg = tmp_path / "db.01.JE.dbg"
            dbg.write_bytes(b"abc")
            tool = _write_fake_extract_tool(
                tmp_path / "fake_aee_err.sh",
                'echo "mtk warning minor" >&2\nexit 255\n',
            )
            res = aee_extract(str(tool), str(dbg), timeout=10)
            self.assertEqual("extract_returncode_nonzero", res["reason_code"])
            self.assertIn("mtk warning minor", res["detail"])

    def test_disk_precheck_blocks_when_insufficient_and_allows_clean_dec(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            dbg = tmp_path / "big.dbg"
            dbg.write_bytes(b"x" * (1024 * 1024))  # 1 MiB -> est 8 MiB full vs 10 MiB clean

            # Fake disk with 2.005 GiB free, min_free_gb=2.0 -> 5 MiB headroom < 8 MiB needed
            fake_usage = shutil._ntuple_diskusage(
                total=10 * 1024**3,
                used=8 * 1024**3 - 5 * 1024 * 1024,
                free=2 * 1024**3 + 5 * 1024 * 1024,
            )
            scanner_full = _make_scanner(tmp_path, clean_dec=False, min_free_gb=2.0)
            with mock.patch("shutil.disk_usage", return_value=fake_usage):
                with self.assertRaises(SystemExit) as ctx:
                    scanner_full._check_extract_disk_space([str(dbg)], target_dir=str(tmp_path))
            self.assertEqual(EXIT_CODE_DISK_FULL, ctx.exception.code)

            # With clean_dec=True and 100 MiB headroom, peak 1*10*1 = 10 MiB passes
            fake_usage_ok = shutil._ntuple_diskusage(
                total=10 * 1024**3,
                used=7 * 1024**3,
                free=2 * 1024**3 + 100 * 1024 * 1024,
            )
            scanner_clean = _make_scanner(tmp_path, extract_workers=1, clean_dec=True, min_free_gb=2.0)
            with mock.patch("shutil.disk_usage", return_value=fake_usage_ok):
                scanner_clean._check_extract_disk_space([str(dbg)], target_dir=str(tmp_path))

    def test_extract_dbg_enospc_fail_fast_stops_remaining(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            dbgs = []
            for i in range(6):
                d = tmp_path / f"ev{i}"
                d.mkdir()
                p = d / f"db.0{i}.JE.dbg"
                p.write_bytes(b"x")
                dbgs.append(str(p))

            calls = []

            def fake_extract(tool, dbg_file, timeout=300):
                calls.append(dbg_file)
                return {"dbg_file": dbg_file, "reason_code": "extract_enospc", "detail": "No space left on device"}

            scanner = _make_scanner(tmp_path, extract_workers=1, min_free_gb=0)
            scanner._aee_extract = "/fake/aee_extract"
            with mock.patch("modules.mode.BaseScan.aee_extract", side_effect=fake_extract):
                with self.assertRaises(SystemExit) as ctx:
                    scanner._extract_dbg(dbgs)
            self.assertEqual(EXIT_CODE_DISK_FULL, ctx.exception.code)
            self.assertEqual(1, len(calls))

    def test_stream_extract_clean_dec_and_work_dir_rewrites_path_and_cleans(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            src_root = tmp_path / "src"
            work_dir = tmp_path / "work"
            ev_dir = src_root / "SN12345678" / "aee_exp" / "2026_1214_db.00.JE"
            ev_dir.mkdir(parents=True)
            dbg = ev_dir / "db.00.JE.dbg"
            dbg.write_bytes(b"payload")

            tool = _write_fake_extract_tool(
                tmp_path / "fake_extract_ok.sh",
                (
                    'dec="${1}.DEC"\n'
                    'mkdir -p "$dec"\n'
                    'printf "Exception Class: Java (JE)\\n" > "$dec/__exp_main.txt"\n'
                    'printf "JE,1,2,3,4,5,6,com.demo.app\\n" > "$dec/ZZ_INTERNAL"\n'
                    'printf "[ro.build.display.id]: [TEST-V1]\\n" > "$dec/SYS_PROPERTIES"\n'
                    'exit 255\n'
                ),
            )

            # Pre-existing stale/incomplete .DEC must be cleaned up by --clean-dec
            stale = Path(str(dbg) + ".DEC")
            stale.mkdir()
            (stale / "__exp_main.txt").write_text("stale", encoding="utf-8")

            class _FakeAnalyzed:
                def __init__(self, exp_main_path):
                    self._Aee__exp_main_path = exp_main_path

            seen_logical = {}

            def fake_analyse(exp_main_file, to_rec, extra_tag, use_bi_hash=False,
                             logical_exp_main_path=None):
                self.assertTrue(os.path.isfile(exp_main_file))
                self.assertTrue(str(exp_main_file).startswith(str(work_dir)))
                seen_logical["path"] = logical_exp_main_path
                return (True, exp_main_file, _FakeAnalyzed(exp_main_file), None, None)

            scanner = _make_scanner(
                src_root,
                extract_workers=2,
                clean_dec=True,
                extract_work_dir=str(work_dir),
                min_free_gb=0,
            )
            scanner._aee_extract = str(tool)
            with mock.patch("modules.mode.BaseScan.analyse_aee", side_effect=fake_analyse):
                results, failed = scanner._stream_extract_and_analyse([str(dbg)])

            self.assertEqual([], failed)
            self.assertEqual(1, len(results))
            expected_logical = os.path.join(str(dbg) + ".DEC", "__exp_main.txt")
            self.assertEqual(expected_logical, results[0]._Aee__exp_main_path)
            self.assertEqual(expected_logical, seen_logical["path"])
            # Clean-dec mode leaves zero .DEC in src (including stale) and zero temp dirs in work_dir
            self.assertFalse((ev_dir / "db.00.JE.dbg.DEC").exists())
            self.assertEqual([], list(work_dir.iterdir()))

    def test_stream_work_dir_replaces_incomplete_dec_and_converges(self):
        """--work-dir 回写须替换残缺旧 .DEC，使后续扫描不再重复解析同一 dbg。"""
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            src_root = tmp_path / "src"
            work_dir = tmp_path / "work"
            ev_dir = src_root / "SN12345678" / "aee_exp" / "2026_1214_db.00.JE"
            ev_dir.mkdir(parents=True)
            dbg = ev_dir / "db.00.JE.dbg"
            dbg.write_bytes(b"payload")
            stale = Path(str(dbg) + ".DEC")
            stale.mkdir()
            (stale / "__exp_main.txt").write_text("stale", encoding="utf-8")
            tool = _write_fake_extract_tool(
                tmp_path / "fake_extract_ok2.sh",
                (
                    'dec="${1}.DEC"\n'
                    'mkdir -p "$dec"\n'
                    'printf "Exception Class: Java (JE)\\n" > "$dec/__exp_main.txt"\n'
                    'printf "JE,1,2,3,4,5,6,com.demo.app\\n" > "$dec/ZZ_INTERNAL"\n'
                    'printf "[ro.build.display.id]: [TEST-V1]\\n" > "$dec/SYS_PROPERTIES"\n'
                    'exit 255\n'
                ),
            )

            class _FakeAnalyzed:
                def __init__(self, exp_main_path):
                    self._Aee__exp_main_path = exp_main_path

            def fake_analyse(exp_main_file, to_rec, extra_tag, use_bi_hash=False,
                             logical_exp_main_path=None):
                return (True, exp_main_file, _FakeAnalyzed(logical_exp_main_path), None, None)

            scanner = _make_scanner(
                src_root,
                extract_workers=1,
                clean_dec=False,
                extract_work_dir=str(work_dir),
                min_free_gb=0,
            )
            scanner._aee_extract = str(tool)
            with mock.patch("modules.mode.BaseScan.analyse_aee", side_effect=fake_analyse):
                results, failed = scanner._stream_extract_and_analyse([str(dbg)])

            self.assertEqual([], failed)
            self.assertEqual(1, len(results))
            self.assertTrue(stale.is_dir())
            for name in ("__exp_main.txt", "ZZ_INTERNAL", "SYS_PROPERTIES"):
                self.assertTrue((stale / name).is_file(), name)
            self.assertNotEqual("stale", (stale / "__exp_main.txt").read_text(encoding="utf-8"))
            # Complete .DEC now exists -> dbg not re-listed for parsing
            self.assertEqual([], scanner._ScanAeeTne__get_dbg_list([str(dbg)]))
            self.assertEqual([], list(work_dir.iterdir()))

    def test_scan_dir_lock_prevents_concurrent_duplicate(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            real_dir = os.path.realpath(str(tmp_path))
            lock_key = hashlib.sha256(real_dir.encode("utf-8")).hexdigest()[:24]
            os.makedirs(PathManager.tmp_folder, exist_ok=True)
            lock_path = os.path.join(PathManager.tmp_folder, f".scan_dir_{lock_key}.lock")
            fd = os.open(lock_path, os.O_CREAT | os.O_RDWR, 0o644)
            try:
                fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
                scanner = _make_scanner(tmp_path, no_lock=False)
                with self.assertRaises(SystemExit) as ctx:
                    with scanner._acquire_scan_dir_lock():
                        self.fail("should not enter locked region")
                self.assertEqual(EXIT_CODE_LOCK_CONFLICT, ctx.exception.code)

                # --no-lock bypasses lock check
                scanner_nolock = _make_scanner(tmp_path, no_lock=True)
                entered = False
                with scanner_nolock._acquire_scan_dir_lock():
                    entered = True
                self.assertTrue(entered)
            finally:
                fcntl.flock(fd, fcntl.LOCK_UN)
                os.close(fd)
                if os.path.exists(lock_path):
                    os.unlink(lock_path)

    def test_fallback_skips_similarity_and_normal_matches_aee_rule(self):
        with tempfile.TemporaryDirectory() as tmp:
            scanner = _make_scanner(tmp)
            results = []
            # 120 FallbackAeeResult rows with identical package
            for i in range(120):
                results.append(
                    FallbackAeeResult(
                        f"/p/SN1/aee_exp/ev_{i}/db.00.JE.dbg",
                        "BUILD-V1",
                        "2026-12-14 10:00:00",
                        "Java (JE)",
                        "system_app_crash",
                        "com.demo.app",
                        "com.demo.app",
                        "Device_id: SN1",
                        f"当前类型没有获取详细信息方式：\nRANDOM_{i}_" + ("A" * 180),
                        device_id="SN1",
                    )
                )
            # Normal rows that should merge and a singleton row
            results.append(_NormalDummyAee("/p/SN1/ev_n1/__exp_main.txt", "Java (JE)", "com.demo.app", "NullPointer at Foo.java:10 addr=0x1234", "SN1"))
            results.append(_NormalDummyAee("/p/SN2/ev_n2/__exp_main.txt", "Java (JE)", "com.demo.app", "NullPointer at Foo.java:99 addr=0xabcd", "SN2"))
            results.append(_NormalDummyAee("/p/SN3/fatal_1/__exp_main.txt", "Native (NE)", "com.demo.app", "detailToBeDone_123", "SN3"))
            results.append(_NormalDummyAee("/p/SN4/ev_n4/__exp_main.txt", "Native (NE)", "com.demo.app", "detailToBeDone_456", "SN4"))

            with mock.patch(
                "modules.mode.BaseScan.str_similar_pre_normalized",
                wraps=__import__("modules.dedup.aee_rule", fromlist=["str_similar_pre_normalized"]).str_similar_pre_normalized,
            ) as spy:
                org, final, _ = scanner._aee_to_data_list(results, replace_path=False)

            self.assertEqual(124, len(org))
            # 120 fallbacks (distinct) + 1 merged JE group + 1 merged singleton/NE group = 122
            self.assertEqual(122, len(final))
            # Fallback rows never entered similarity comparisons: only 2 comparisons (n2 vs n1, n4 vs fatal_1)
            self.assertEqual(2, spy.call_count)
            # Cross-check normal rows against find_first_match
            idx, ratio, _ = find_first_match(
                [("Java (JE)", "com.demo.app", "NullPointer at Foo.java:10 addr=0x1234")],
                "Java (JE)",
                "com.demo.app",
                "NullPointer at Foo.java:99 addr=0xabcd",
                90,
            )
            self.assertEqual(0, idx)
            self.assertGreaterEqual(ratio, 90)

    def test_get_blacklist_offline_does_not_truncate_local_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            bl = Path(tmp) / "blacklist.txt"
            bl.write_text("com.bad.one\ncom.bad.two\n", encoding="utf-8")
            scanner = _make_scanner(tmp)
            scanner._is_network_connected = False
            loaded = scanner._get_blacklist(str(bl))
            self.assertEqual(["com.bad.one", "com.bad.two"], loaded)
            # File content untouched
            self.assertEqual("com.bad.one\ncom.bad.two\n", bl.read_text(encoding="utf-8"))

    def test_aee_build_version_falls_back_to_logical_path_in_stream(self):
        """流式模式分析临时目录时，版本兜底仍应使用逻辑（原始）路径。"""
        from modules.analyse.aee.AnalyseAee import Aee

        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            actual = tmp_path / "work" / ".sls_dec_x" / "db.00.JE.dbg.DEC" / "__exp_main.txt"
            actual.parent.mkdir(parents=True)
            actual.write_text("", encoding="utf-8")
            logical = (tmp_path / "MLY-LX2-16-261126V361" / "aee_exp"
                       / "db.00.JE.dbg.DEC" / "__exp_main.txt")
            aee = Aee(str(actual), logical_exp_main_path=str(logical))
            aee._Aee__get_build_version()
            self.assertEqual("MLY-LX2-16-261126V361", aee._Aee__version)

            aee_tmp = Aee(str(actual))
            aee_tmp._Aee__get_build_version()
            self.assertIsNone(aee_tmp._Aee__version)

    def test_cli_flags_apply_to_non_aeetne_mode(self):
        """非 AEE/TNE 模式也应接受并发数/磁盘水位参数，并忽略流式专属参数。"""
        scanner_instance = mock.Mock()
        scanner_ctor = mock.Mock(return_value=scanner_instance)
        with tempfile.TemporaryDirectory() as tmp:
            argv = [
                str(SCRIPT_PATH),
                "-m", "6",
                "-d", tmp,
                "-p", "SH",
                "-w", "3",
                "--min-free-gb", "0.25",
                "--clean-dec",
            ]
            with mock.patch.object(sys, "argv", argv):
                with mock.patch("modules.mode.ScanAeeDaily.ScanAeeDaily", scanner_ctor):
                    runpy.run_path(str(SCRIPT_PATH), run_name="__main__")

        self.assertTrue(scanner_ctor.called)
        scanner_instance.apply_extract_options.assert_called_once()
        kw = scanner_instance.apply_extract_options.call_args.kwargs
        self.assertEqual(3, kw["extract_workers"])
        self.assertAlmostEqual(0.25, kw["min_free_gb"])
        self.assertIsNone(kw["clean_dec"])

    def test_cli_flags_forwarded_to_scanaeetne(self):
        scanner_instance = mock.Mock()
        scanner_ctor = mock.Mock(return_value=scanner_instance)
        with tempfile.TemporaryDirectory() as tmp:
            work_dir = os.path.join(tmp, "work")
            argv = [
                str(SCRIPT_PATH),
                "-m", "0",
                "-d", tmp,
                "-p", "SH",
                "-w", "2",
                "--clean-dec",
                "--work-dir", work_dir,
                "--min-free-gb", "5.5",
                "--no-lock",
            ]
            with mock.patch.object(sys, "argv", argv):
                with mock.patch("modules.mode.ScanAeeTne.ScanAeeTne", scanner_ctor):
                    runpy.run_path(str(SCRIPT_PATH), run_name="__main__")

        self.assertTrue(scanner_ctor.called)
        kw = scanner_ctor.call_args.kwargs
        self.assertEqual(2, kw["extract_workers"])
        self.assertTrue(kw["clean_dec"])
        self.assertEqual(work_dir, kw["extract_work_dir"])
        self.assertAlmostEqual(5.5, kw["min_free_gb"])
        self.assertTrue(kw["no_lock"])


if __name__ == "__main__":
    unittest.main()
