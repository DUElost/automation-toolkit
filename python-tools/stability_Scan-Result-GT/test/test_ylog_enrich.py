# -*- coding: utf-8 -*-
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from modules.ylog_enrich import enrich_record, _find_ap_segment, _parse_exp_time, _line_in_window
from modules.collect import collect_problems

VERSION = "MyOS16.0.0_Z2581_GEN_AF"
DEVICE = "6R0A57SSAE6000218"


def test_parse_exp_time():
    dt = _parse_exp_time("2026-08-12-092852")
    assert dt.strftime("%Y-%m-%d %H:%M:%S") == "2026-08-12 09:28:52"


def test_find_ap_segment(tmp_path):
    ylog = tmp_path / "ylog"
    ylog.mkdir()
    # 段覆盖 09:28:00 - 09:29:00
    (ylog / "010-0812_092800--0812_093000.ylog").write_bytes(b"")
    seg = _find_ap_segment(str(ylog), _parse_exp_time("2026-08-12-092852"))
    assert seg == "010-0812_092800--0812_093000.ylog"


def test_ylog_fwreboot_enrich_detail_and_caused_by(tmp_path):
    """设备 ylog/fwreboot：按时间窗 enrich Detail，MTK 兜底 CausedBy 可被 SWT Blocked in 替换。"""
    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "SWT_2026-08-12-092852")
    os.makedirs(pkg, exist_ok=True)
    ylog_fw = os.path.join(str(tmp_path), VERSION, DEVICE, "ylog", "fwreboot", "001")
    os.makedirs(ylog_fw, exist_ok=True)
    with open(os.path.join(ylog_fw, "android.log"), "w", encoding="utf-8") as f:
        f.write("08-12 09:28:40.413  1568  1857 I watchdog: Blocked in monitor "
                "com.android.server.am.UFwActivityManagerServiceImpl "
                "on monitor thread (watchdog.monitor) for 105s\n")

    config = {"ylog_enrich": {"enabled": True, "window_seconds": 120}}
    records = collect_problems(str(tmp_path), config)
    assert len(records) == 1
    r = records[0]
    assert "ylog 设备关联" in r["Detail"]
    assert "Blocked in monitor" in r["Detail"]
    assert r["CausedBy"].startswith("Blocked in monitor")


def test_ylog_enrich_disabled(tmp_path):
    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "SWT_2026-08-12-092852")
    os.makedirs(pkg, exist_ok=True)
    ylog_fw = os.path.join(str(tmp_path), VERSION, DEVICE, "ylog", "fwreboot", "001")
    os.makedirs(ylog_fw, exist_ok=True)
    with open(os.path.join(ylog_fw, "android.log"), "w", encoding="utf-8") as f:
        f.write("08-12 09:28:40.413 I watchdog: Blocked in monitor foo for 105s\n")
    config = {"ylog_enrich": {"enabled": False}}
    records = collect_problems(str(tmp_path), config)
    assert "ylog 设备关联" not in records[0]["Detail"]


def test_ylog_noise_filtered(tmp_path):
    """充电/温控 watchdog 噪音不应进入 ylog enrich Detail。"""
    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "SWT_2026-08-12-092852")
    os.makedirs(pkg, exist_ok=True)
    ylog_fw = os.path.join(str(tmp_path), VERSION, DEVICE, "ylog", "fwreboot", "001")
    os.makedirs(ylog_fw, exist_ok=True)
    with open(os.path.join(ylog_fw, "android.log"), "w", encoding="utf-8") as f:
        f.write(
            "08-12 09:28:41.000  1234  5678 I bq2560x_charger_feed_watchdog: feed watchdog\n"
            "08-12 09:28:42.000  1234  5678 I watchdog: Blocked in monitor "
            "com.android.server.am.UFwActivityManagerServiceImpl for 105s\n"
        )
    config = {"ylog_enrich": {"enabled": True, "window_seconds": 120}}
    records = collect_problems(str(tmp_path), config)
    assert "charger_feed_watchdog" not in records[0]["Detail"]
    assert "Blocked in monitor" in records[0]["Detail"]


def test_kernel_bracket_timestamp_in_window():
    anchor = _parse_exp_time("2026-08-12-092852")
    line = "[Wed Aug 12 09:28:47 2026] I watchdog: Blocked in monitor foo"
    assert _line_in_window(line, anchor, 120)
    old = "[Wed Aug 12 09:20:00 2026] I watchdog: Blocked in monitor foo"
    assert not _line_in_window(old, anchor, 120)


def _make_ylog_zip(path, *, android_text, kernel_text="kernel noise\n"):
    """构造最小合法的展锐 YLOG-ZIP 二进制测试样本（FileHeader + TAGS + 压缩通道块）。"""
    import struct
    import zlib

    hdr = struct.pack("<i64si24s", 0x2E2E, b"YLOG-ZIP:run 'python analyzer.py' to unzip me", 1, b"")
    blk_fmt = "<iIiic3x"

    def _blk(seq, tag_ch, payload, compress=True):
        body = zlib.compress(payload) if compress else payload
        return struct.pack(blk_fmt, 0x5A5A, seq, len(body), 1 if compress else 0, tag_ch) + body

    meta = b"VERSION:5.0.0\nTAGS:A:android.log;K:kernel.log;\n"
    data = (
        hdr
        + _blk(1, b"\x00", meta, compress=False)
        + _blk(2, b"K", kernel_text.encode("utf-8"), compress=True)
        + _blk(3, b"A", android_text.encode("utf-8"), compress=True)
    )
    path.write_bytes(data)


def test_ylog_zip_streaming_je_caused_by_and_dedup(tmp_path):
    """展锐 YLOG-ZIP 压缩分段：流式仅解 android.log crash 通道并精准还原节流无 tar JE 的 CausedBy。"""
    pkg = tmp_path / VERSION / DEVICE / "system-app-crash_2026-12-16-220451"
    pkg.mkdir(parents=True)
    (pkg / "unievent_info.json").write_text(
        '{"kick_datetime": "2026-12-16_22-04-51.199", "pid": "21826", '
        '"proc": "com.android.music", "tag": "system_app_crash", "uniview_type_dir": "JE"}',
        encoding="utf-8",
    )
    ylog_dir = tmp_path / VERSION / DEVICE / "ylog"
    ylog_dir.mkdir(parents=True)
    android_text = (
        "M135C7C  12-16 22:04:51.087  1297  1366 W BestClock: noise\n"
        "C135C9B  12-16 22:04:51.120 21826 21826 E AndroidRuntime: FATAL EXCEPTION: main\n"
        "C135C9B  12-16 22:04:51.120 21826 21826 E AndroidRuntime: Process: com.android.music, PID: 21826\n"
        "C135C9B  12-16 22:04:51.120 21826 21826 E AndroidRuntime: "
        "android.app.ForegroundServiceStartNotAllowedException: "
        "Service.startForeground() not allowed due to mAllowStartForeground false: "
        "service com.android.music/.MediaPlaybackService\n"
        "C135C9B  12-16 22:04:51.120 21826 21826 E AndroidRuntime: \tat android.app.Service.startForeground(Service.java:776)\n"
    )
    _make_ylog_zip(
        ylog_dir / "000-1216_123734--1217_010950_poweron.ylog",
        android_text=android_text,
    )

    # 故意设置极小 max_file_bytes（16 bytes）验证 YLOG-ZIP 流式通道不受纯文本整读上限阻断
    config = {"ylog_enrich": {"enabled": True, "window_seconds": 120, "max_file_bytes": 16}}
    records = collect_problems(str(tmp_path), config)
    assert len(records) == 1
    r = records[0]
    assert r["ExpClass"] == "JE"
    assert r["Package"] == "com.android.music"
    assert r["CausedBy"].startswith("android.app.ForegroundServiceStartNotAllowedException:")
    assert "未获取到详细信息格式" not in r["CausedBy"]


def test_collect_je_and_anr_from_sidecar_dropbox_and_crash_logcat(tmp_path):
    """无 tar.gz 节流事件通过采集期侧车 dropbox_detail.txt / crash_logcat.txt 提取真实 CausedBy。"""
    je_dropbox_pkg = tmp_path / VERSION / DEVICE / "JE.103000004-2026-12-19-061458"
    je_dropbox_pkg.mkdir(parents=True)
    (je_dropbox_pkg / "unievent_info").write_text(
        '{"kick_datetime":"2026-12-19_06-14-58.435","pid":"22341","proc":"com.android.launcher3","tag":"system_app_crash"}\n',
        encoding="utf-8",
    )
    (je_dropbox_pkg / "dropbox_detail.txt").write_text(
        "Process: com.android.launcher3\nPID: 22341\n\n"
        "java.lang.NullPointerException: Attempt to invoke virtual method 'int android.view.ViewGroup.getVisibility()' on a null object reference\n"
        "\tat com.android.launcher3.QuickstepAtomicAnimationFactory.prepare(QuickstepAtomicAnimationFactory.java:164)\n",
        encoding="utf-8",
    )

    je_logcat_pkg = tmp_path / VERSION / DEVICE / "JE.103000004-2026-12-19-061510"
    je_logcat_pkg.mkdir(parents=True)
    (je_logcat_pkg / "unievent_info").write_text(
        '{"kick_datetime":"2026-12-19_06-15-10.100","pid":"23000","proc":"com.android.music","tag":"system_app_crash"}\n',
        encoding="utf-8",
    )
    (je_logcat_pkg / "crash_logcat.txt").write_text(
        "12-19 06:15:10.090 23000 23000 E AndroidRuntime: FATAL EXCEPTION: main\n"
        "12-19 06:15:10.090 23000 23000 E AndroidRuntime: Process: com.android.music, PID: 23000\n"
        "12-19 06:15:10.090 23000 23000 E AndroidRuntime: android.app.ForegroundServiceStartNotAllowedException: service com.android.music/.MediaPlaybackService\n",
        encoding="utf-8",
    )

    anr_dropbox_pkg = tmp_path / VERSION / DEVICE / "ANR.103000005-2026-12-18-043218"
    anr_dropbox_pkg.mkdir(parents=True)
    (anr_dropbox_pkg / "unievent_info").write_text(
        '{"kick_datetime":"2026-12-18_04-32-18.244","pid":"21064","proc":"com.android.launcher3","tag":"system_app_anr"}\n',
        encoding="utf-8",
    )
    (anr_dropbox_pkg / "dropbox_detail.txt").write_text(
        'Subject: Input dispatching timed out\n\n'
        '"main" prio=5 tid=1 Native\n'
        '  | group="main" sCount=1\n'
        '  at android.os.MessageQueue.nativePollOnce(Native method)\n',
        encoding="utf-8",
    )

    records = collect_problems(str(tmp_path), {"ylog_enrich": {"enabled": False}})
    by_pkg = {os.path.basename(os.path.dirname(r["Path"]) if os.path.isfile(r["Path"]) else r["Path"]): r for r in records}
    assert by_pkg["JE.103000004-2026-12-19-061458"]["CausedBy"].startswith("java.lang.NullPointerException:")
    assert by_pkg["JE.103000004-2026-12-19-061510"]["CausedBy"].startswith("android.app.ForegroundServiceStartNotAllowedException:")
    assert by_pkg["ANR.103000005-2026-12-18-043218"]["CausedBy"] == (
        "Input dispatching timed out | main=at "
        "android.os.MessageQueue.nativePollOnce(Native method)")


def test_ylog_swt_captures_top_frame_after_blocked_in(tmp_path):
    """SWT ylog：Blocked in 后的 Watchdog 栈顶帧需进入 CausedBy。"""
    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "SWT_2026-08-12-092852")
    os.makedirs(pkg, exist_ok=True)
    ylog_fw = os.path.join(str(tmp_path), VERSION, DEVICE, "ylog", "fwreboot", "001")
    os.makedirs(ylog_fw, exist_ok=True)
    with open(os.path.join(ylog_fw, "android.log"), "w", encoding="utf-8") as f:
        f.write(
            "08-12 09:28:40.413  1568  1857 I watchdog: Blocked in monitor "
            "com.android.server.am.UFwActivityManagerServiceImpl "
            "on monitor thread (watchdog.monitor) for 105s\n"
            "08-12 09:28:40.414  1568  1857 I Watchdog:     at "
            "com.android.server.Watchdog.run(Watchdog.java:123)\n"
        )
    config = {"ylog_enrich": {"enabled": True, "window_seconds": 120}}
    records = collect_problems(str(tmp_path), config)
    assert len(records) == 1
    r = records[0]
    assert r["CausedBy"] == (
        "Blocked in monitor com.android.server.am.UFwActivityManagerServiceImpl "
        "on monitor thread (watchdog.monitor) for 105s"
        " | at=com.android.server.Watchdog.run(Watchdog.java:123)")


def test_ylog_ke_panic_captures_pc_stack_frame(tmp_path):
    """KE ylog：Kernel panic 后的 PC is at 栈顶帧进入 CausedBy。"""
    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "KE_2026-08-12-092852")
    os.makedirs(pkg, exist_ok=True)
    ylog_fw = os.path.join(str(tmp_path), VERSION, DEVICE, "ylog", "fwreboot", "001")
    os.makedirs(ylog_fw, exist_ok=True)
    with open(os.path.join(ylog_fw, "kernel.log"), "w", encoding="utf-8") as f:
        f.write(
            "08-12 09:28:40.413  0  0 E kernel: Kernel panic - not syncing: oops\n"
            "08-12 09:28:40.414  0  0 I kernel: PC is at foo_driver_probe+0x1c/0x120\n"
        )
    config = {"ylog_enrich": {"enabled": True, "window_seconds": 120}}
    records = collect_problems(str(tmp_path), config)
    assert len(records) == 1
    r = records[0]
    assert r["ExpClass"] == "KE"
    assert r["CausedBy"] == (
        "Kernel panic - not syncing: oops"
        " | at=foo_driver_probe+0x1c/0x120")


def test_ylog_zip_swt_captures_blocked_top_frame(tmp_path):
    """YLOG-ZIP 通道：SWT Blocked in 后栈顶帧进入 CausedBy。"""
    pkg = tmp_path / VERSION / DEVICE / "SWT_2026-12-16-220451"
    pkg.mkdir(parents=True)
    ylog_dir = tmp_path / VERSION / DEVICE / "ylog"
    ylog_dir.mkdir(parents=True)
    _make_ylog_zip(
        ylog_dir / "000-1216_123734--1217_010950_poweron.ylog",
        android_text=(
            "M000001  12-16 22:04:51.087  1018  1547 W watchdog: Blocked in monitor "
            "com.android.server.wm.Foo on monitor thread (watchdog.monitor) for 105s\n"
            "M000002  12-16 22:04:51.100  1018  1547 W Watchdog:     at "
            "com.android.server.wm.Foo.run(Foo.java:12)\n"
        ),
    )
    config = {"ylog_enrich": {"enabled": True, "window_seconds": 120}}
    records = collect_problems(str(tmp_path), config)
    assert len(records) == 1
    r = records[0]
    assert r["CausedBy"] == (
        "Blocked in monitor com.android.server.wm.Foo on monitor thread (watchdog.monitor) for 105s"
        " | at=com.android.server.wm.Foo.run(Foo.java:12)")
