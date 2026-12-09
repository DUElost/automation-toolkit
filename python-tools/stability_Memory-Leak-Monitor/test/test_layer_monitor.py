"""v13 SurfaceFlinger 图层泄露监测测试（全主机侧只读采样 + 超阈值双写快照，不触碰真实 adb/15.4）。"""
import hashlib
import json
import re
import sys
import tempfile
import time
from datetime import datetime
from pathlib import Path
from unittest.mock import patch

import pytest

TOOL_DIR = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOL_DIR))

import memleak_monitor_2d as mon  # noqa: E402

DEV_A = "AT7QNX6B02000070"
DEV_B = "AT7QNX6B02000076"


@pytest.fixture(autouse=True)
def _reset_layer_state():
    mon.layer_series_last_write.clear()
    mon.last_layer_snap_times.clear()
    mon.last_layer_snap_count_by_day.clear()
    mon.last_execution_times.clear()
    yield
    mon.layer_series_last_write.clear()
    mon.last_layer_snap_times.clear()
    mon.last_layer_snap_count_by_day.clear()
    mon.last_execution_times.clear()


def test_layer_and_window_count_parsing():
    def fake_raw(dev, cmd, timeout=30):
        if cmd == "dumpsys SurfaceFlinger --list":
            return 0, "LayerA\nLayerB\n\nLayerC\n"
        if cmd == "dumpsys window windows":
            return 0, "WINDOW MANAGER WINDOWS\n"
        if cmd == "dumpsys window":
            return 0, "  Window #0 Window{111}:\n  Window #1 Window{222}:\n"
        return 1, ""

    with patch.object(mon, "_adb_shell_raw", side_effect=fake_raw):
        assert mon._read_surfaceflinger_layer_count(DEV_A) == 3
        assert mon._read_window_count(DEV_A) == 2


def test_layer_count_returns_none_on_adb_failure():
    with patch.object(mon, "_adb_shell_raw", return_value=(1, "")):
        assert mon._read_surfaceflinger_layer_count(DEV_A) is None


def test_layer_series_format_and_throttle():
    with tempfile.TemporaryDirectory() as tmp:
        log_dir = Path(tmp) / "MLD-NX3_16_261208V1_261208_Systeminfo" / DEV_A
        with patch.object(mon, "_read_surfaceflinger_layer_count", return_value=1234), \
                patch.object(mon, "_read_window_count", return_value=28), \
                patch.object(mon, "_trigger_layer_snapshot") as snap:
            mon.check_surfaceflinger_layers(DEV_A, str(log_dir))
            mon.check_surfaceflinger_layers(DEV_A, str(log_dir))  # 30s 内节流
        rows = (log_dir / mon.LAYER_SERIES_FILENAME).read_text(encoding="utf-8").splitlines()
        assert len(rows) == 1
        assert re.match(r"^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2} \| layers=1234 \| windows=28$", rows[0])
        snap.assert_not_called()


def test_snapshot_triggers_above_threshold_and_mirrors_without_dumpheap():
    cmds_seen = []

    def fake_raw(dev, cmd, timeout=30):
        cmds_seen.append(cmd)
        if cmd == "dumpsys SurfaceFlinger --list":
            return 0, "L1\nL2\n"
        if cmd == "dumpsys SurfaceFlinger":
            return 0, "SF full dump\n"
        if cmd == "dumpsys window windows":
            return 0, "  Window #0 Window{1}:\n"
        return 0, f"ok:{cmd}\n"

    with tempfile.TemporaryDirectory() as tmp:
        staging_root = Path(tmp) / "staging"
        share_dir = Path(tmp) / "share" / "MLD-NX3_16_261208V1_261208_Systeminfo" / DEV_A
        with patch.object(mon, "LOCAL_HPROF_STAGING_ROOT", str(staging_root)), \
                patch.object(mon, "_adb_shell_raw", side_effect=fake_raw), \
                patch.object(mon.shutil, "disk_usage",
                             lambda p: type("U", (), {"free": 500 * 1024 ** 3})()):
            mon._trigger_layer_snapshot(DEV_A, str(share_dir), 3600, 30)

        assert not any("dumpheap" in c for c in cmds_seen)
        snaps_share = list(share_dir.glob("layer_snap_*"))
        assert len(snaps_share) == 1
        snap_dir = snaps_share[0]
        assert (snap_dir / "sflist.txt").read_text(encoding="utf-8") == "L1\nL2\n"
        assert (snap_dir / "sf_full.txt").read_text(encoding="utf-8") == "SF full dump\n"
        assert "layers=3600" in (snap_dir / "meta.txt").read_text(encoding="utf-8")


def test_snapshot_cooldown_and_repeat_gain_gate():
    with tempfile.TemporaryDirectory() as tmp:
        staging_root = Path(tmp) / "staging"
        share_dir = Path(tmp) / "share" / "MLD-NX3_16_261208V1_261208_Systeminfo" / DEV_A
        with patch.object(mon, "LOCAL_HPROF_STAGING_ROOT", str(staging_root)), \
                patch.object(mon, "_adb_shell_raw", return_value=(0, "ok\n")), \
                patch.object(mon.shutil, "disk_usage",
                             lambda p: type("U", (), {"free": 500 * 1024 ** 3})()):
            mon._trigger_layer_snapshot(DEV_A, str(share_dir), 3500, 20)
            assert len(list(share_dir.glob("layer_snap_*"))) == 1

            # 冷却期内不抓
            mon._trigger_layer_snapshot(DEV_A, str(share_dir), 4200, 20)
            assert len(list(share_dir.glob("layer_snap_*"))) == 1

            # 过了冷却期但只涨 50 层（< 200），不重复刷盘
            mon.last_layer_snap_times[DEV_A] = time.time() - mon.LAYER_SNAP_COOLDOWN_SECONDS - 1
            mon._trigger_layer_snapshot(DEV_A, str(share_dir), 3550, 20)
            assert len(list(share_dir.glob("layer_snap_*"))) == 1

            # 再涨 250 层（>= 200），允许再次抓取（避开同秒目录名冲突）
            mon.last_layer_snap_times[DEV_A] = time.time() - mon.LAYER_SNAP_COOLDOWN_SECONDS - 1
            with patch.object(mon, "datetime") as mock_dt:
                mock_dt.now.return_value = datetime(2026, 12, 8, 23, 59, 59)
                mon._trigger_layer_snapshot(DEV_A, str(share_dir), 3800, 20)
            assert len(list(share_dir.glob("layer_snap_*"))) == 2


def test_snapshot_disk_watermarks():
    with tempfile.TemporaryDirectory() as tmp:
        staging_root = Path(tmp) / "staging"
        share_dir = Path(tmp) / "share" / "MLD-NX3_16_261208V1_261208_Systeminfo" / DEV_A

        # 本地盘低于 10GB：直接跳过
        with patch.object(mon, "LOCAL_HPROF_STAGING_ROOT", str(staging_root)), \
                patch.object(mon, "_adb_shell_raw", return_value=(0, "ok\n")) as raw, \
                patch.object(mon.shutil, "disk_usage",
                             lambda p: type("U", (), {"free": 5 * 1024 ** 3})()):
            mon._trigger_layer_snapshot(DEV_A, str(share_dir), 3600, 20)
        raw.assert_not_called()
        assert list(share_dir.glob("layer_snap_*")) == []

        # 本地充足、15.4 低于 20GB：只写本地不写 share
        def usage(path):
            free_gb = 15 if "share" in path else 200
            return type("U", (), {"free": free_gb * 1024 ** 3})()

        with patch.object(mon, "LOCAL_HPROF_STAGING_ROOT", str(staging_root)), \
                patch.object(mon, "_adb_shell_raw", return_value=(0, "ok\n")), \
                patch.object(mon.shutil, "disk_usage", side_effect=usage):
            mon._trigger_layer_snapshot(DEV_A, str(share_dir), 3600, 20)
        assert len(list((staging_root / "MLD-NX3_16_261208V1_261208_Systeminfo" / DEV_A).glob("layer_snap_*"))) == 1
        assert list(share_dir.glob("layer_snap_*")) == []


def test_layer_monitor_disabled_flag():
    with patch.object(mon, "LAYER_MONITOR_ENABLED", False), \
            patch.object(mon, "_adb_shell_raw") as raw:
        mon.check_surfaceflinger_layers(DEV_A, "/tmp/unused")
    raw.assert_not_called()


def test_layer_exception_does_not_break_memory_leak_collection():
    with tempfile.TemporaryDirectory() as tmp:
        with patch.object(mon, "check_for_memory_leaks") as mem_chk, \
                patch.object(mon, "check_surfaceflinger_layers", side_effect=RuntimeError("boom")), \
                patch.object(mon, "_monkey_patrol"):
            ok = mon.collect_device_logs(DEV_A, tmp)
    assert ok is True
    mem_chk.assert_called_once_with(DEV_A, tmp)


def test_readme_and_config_stay_aligned_with_v13():
    py_path = TOOL_DIR / "memleak_monitor_2d.py"
    digest = hashlib.sha256(py_path.read_bytes()).hexdigest()[:8]
    line_count = len(py_path.read_text(encoding="utf-8").splitlines())
    readme = (TOOL_DIR / "readme.txt").read_text(encoding="utf-8")
    assert digest in readme and f"{line_count} 行" in readme and "为 v13" in readme

    cfg = json.loads((TOOL_DIR / "config.json.example").read_text(encoding="utf-8"))
    lm = cfg["layer_monitor"]
    assert lm["threshold"] == mon.LAYER_SNAP_THRESHOLD
    assert lm["cooldown_seconds"] == mon.LAYER_SNAP_COOLDOWN_SECONDS
    assert lm["repeat_min_gain"] == mon.LAYER_SNAP_REPEAT_MIN_GAIN
    assert lm["series_filename"] == mon.LAYER_SERIES_FILENAME
