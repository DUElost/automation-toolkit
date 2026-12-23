# -*- coding: utf-8 -*-
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from modules.dedup import dedup


def _rec(expclass, package, caused, ts):
    return {
        "Path": f"p/{package}_{ts}",
        "Version": "V1",
        "ExpTime": ts,
        "ExpType": "x",
        "CurProcess": package,
        "Package": package,
        "Detail": "",
        "CausedBy": caused,
        "extraTag": "",
        "sum": 1,
        "snNum": "SN1",
        "ExpClass": expclass,
    }


def test_identical_causedby_merged():
    records = [
        _rec("JE", "com.foo", "Caused by: java.lang.NPE", "2026-08-05-110000"),
        _rec("JE", "com.foo", "Caused by: java.lang.NPE", "2026-08-05-120000"),
    ]
    before, after = dedup(records)
    assert len(before) == 2
    assert len(after) == 1
    assert after[0]["sum"] == 2
    assert after[0]["ExpTime"] == "2026-08-05-110000"  # 最早为代表


def test_different_causedby_kept():
    records = [
        _rec("JE", "com.foo", "Caused by: java.lang.NPE", "2026-08-05-110000"),
        _rec("JE", "com.foo", "Caused by: java.lang.OOM", "2026-08-05-120000"),
    ]
    before, after = dedup(records)
    assert len(after) == 2
    assert all(r["sum"] == 1 for r in after)


def test_similar_causedby_merged():
    records = [
        _rec("JE", "com.camera2", "Caused by: java.lang.IllegalStateException at Camera.open() line 1", "2026-08-05-100000"),
        _rec("JE", "com.camera2", "Caused by: java.lang.IllegalStateException at Camera.open() line 2", "2026-08-05-110000"),
    ]
    before, after = dedup(records)
    assert len(after) == 1
    assert after[0]["sum"] == 2


def test_threshold_config():
    records = [
        _rec("JE", "com.foo", "A B C D E F G H", "2026-08-05-100000"),
        _rec("JE", "com.foo", "A B C D E F G X", "2026-08-05-110000"),
    ]
    _, after_loose = dedup(records, {"dedup": {"similarity_threshold": 0.5}})
    assert len(after_loose) == 1
    _, after_strict = dedup(records, {"dedup": {"similarity_threshold": 0.99}})
    assert len(after_strict) == 2


def test_digit_only_difference_merged():
    """MTK 清洗：仅数字不同（阻塞秒数/行号）视为同根因。"""
    records = [
        _rec("SWT", "system_server",
             "Blocked in monitor com.android.server.am.UFwActivityManagerServiceImpl on monitor thread (watchdog.monitor) for 365s",
             "2026-08-11-141439"),
        _rec("SWT", "system_server",
             "Blocked in monitor com.android.server.am.UFwActivityManagerServiceImpl on monitor thread (watchdog.monitor) for 31s",
             "2026-08-11-141606"),
    ]
    before, after = dedup(records)
    assert len(after) == 1
    assert after[0]["sum"] == 2


def test_swt_searching_line_fallback_not_merged():
    """SWT 仅 Searching 行（无阻塞详情）：清洗后为纯类型文本，走兜底各自保留。"""
    from modules.collect import _fallback_caused_by
    records = [
        _rec("SWT", "system_server", _fallback_caused_by("SWT", "system_server"),
             "2026-08-11-141313"),
        _rec("SWT", "system_server", _fallback_caused_by("SWT", "system_server"),
             "2026-08-12-092852"),
    ]
    before, after = dedup(records)
    assert len(after) == 2


def test_jank_focus_timeout_cross_device_merged():
    """Jank focus timeout：同 Package + 同 CausedBy 跨设备归并。"""
    a = _rec("Jank", "com.android.settings", "focus timeout", "2026-11-12-034705")
    a["snNum"] = "MSW000003J6AU0000D"
    b = _rec("Jank", "com.android.settings", "focus timeout", "2026-11-12-041535")
    b["snNum"] = "MSW000003J6AU00042"
    before, after = dedup([a, b])
    assert len(after) == 1
    assert after[0]["sum"] == 2
    assert after[0]["DeviceCount"] == 2


def test_rom_ram_placeholder_slash_skipped_on_merge():
    """已导出 *_org.xls 的 Rom_Ram=\"/\" 占位符不得拼进 \"//64GB+4GB\"。"""
    a = _rec("JE", "com.foo", "Caused by: java.lang.NPE", "2026-08-05-110000")
    a["Rom_Ram"] = "/"
    b = _rec("JE", "com.foo", "Caused by: java.lang.NPE", "2026-08-05-120000")
    b["Rom_Ram"] = "64GB+4GB"
    b["snNum"] = "SN2"
    _, after = dedup([a, b])
    assert len(after) == 1
    assert after[0]["Rom_Ram"] == "64GB+4GB"


def test_exp_type_is_dedup_key_and_rule_version_bumped():
    from modules.dedup import rule_params, RULE_VERSION

    assert RULE_VERSION == "3"
    assert rule_params()["key_fields"] == ["exp_class", "exp_type", "package"]

    a = _rec("ANR", "com.android.settings", "same caused_by", "2026-11-11-010456")
    a["ExpType"] = "data_app_anr"
    b = _rec("ANR", "com.android.settings", "same caused_by", "2026-11-11-011156")
    b["ExpType"] = "system_app_anr"
    _, after = dedup([a, b])
    assert len(after) == 2
    assert all(r["sum"] == 1 for r in after)

    b["ExpType"] = "data_app_anr"
    _, after = dedup([a, b])
    assert len(after) == 1
    assert after[0]["sum"] == 2


def test_exp_type_missing_is_not_cross_merged():
    """缺省 ExpType 视为空子类型，不得与带具体 ExpType 的行交叉归并。"""
    a = _rec("JE", "com.foo", "Caused by: java.lang.NullPointerException", "2026-08-05-110000")
    b = _rec("JE", "com.foo", "Caused by: java.lang.NullPointerException", "2026-08-05-120000")
    a["ExpType"] = ""
    b["ExpType"] = "system_app_crash"
    _, after = dedup([a, b])
    assert len(after) == 2

    # 两侧都缺省时同为空子类型，仍可比较（不额外放行到其他 ExpType）
    c = _rec("JE", "com.foo", "Caused by: java.lang.NullPointerException", "2026-08-05-130000")
    c["ExpType"] = ""
    _, after_same = dedup([a, c])
    assert len(after_same) == 1


def test_je_frame_fingerprint_exact_and_digit_normalized():
    tpl = "java.lang.NullPointerException: Attempt to invoke virtual method"
    a = _rec("JE", "com.foo", "%s | at=com.foo.A.run(A.java:1)" % tpl, "2026-08-05-100000")
    b = _rec("JE", "com.foo", "%s | at=com.foo.A.run(A.java:99)" % tpl, "2026-08-05-110000")
    _, after = dedup([a, b])
    assert len(after) == 1
    assert after[0]["sum"] == 2

    c = _rec("JE", "com.foo", "%s | at=com.foo.B.run(B.java:2)" % tpl, "2026-08-05-120000")
    _, after = dedup([a, c])
    assert len(after) == 2

    d = _rec("JE", "com.foo", tpl, "2026-08-05-130000")
    _, after = dedup([a, d])
    assert len(after) == 2


def test_je_frame_fingerprint_ignores_caused_by_prefix():
    """同异常+同栈顶帧仅 "Caused by:" 前缀不同时应归并（RULE_VERSION=3）。"""
    frame = "| at=java.lang.reflect.Constructor.newInstance(Native Method)"
    msg = "java.lang.OutOfMemoryError: Failed to allocate a byte allocation"
    a = _rec("JE", "com.android.launcher3", "Caused by: %s %s" % (msg, frame),
             "2026-08-05-100000")
    b = _rec("JE", "com.android.launcher3", "%s %s" % (msg, frame),
             "2026-08-05-110000")
    _, after = dedup([a, b])
    assert len(after) == 1
    assert after[0]["sum"] == 2

    c = _rec("JE", "com.android.launcher3",
             "Caused by: %s | at=com.foo.Other.run(Other.java:1)" % msg,
             "2026-08-05-120000")
    _, after = dedup([a, c])
    assert len(after) == 2


def test_ne_frame_fingerprint_includes_library_and_symbol():
    frame_a = "#00 pc 00000000000abc12  /vendor/lib64/libA.so (foo+12)"
    frame_b = "#00 pc 00000000000abc12  /vendor/lib64/libB.so (bar+12)"
    frame_a2 = "#00 pc 00000000000abc12  /vendor/lib64/libA.so (foo+99)"
    frame_a3 = "#00 pc 00000000000abc12  /vendor/lib64/libA.so (bar+12)"
    rec_a = _rec("NE", "/vendor/bin/cam", frame_a, "2026-08-05-100000")
    rec_b = _rec("NE", "/vendor/bin/cam", frame_b, "2026-08-05-110000")
    rec_a2 = _rec("NE", "/vendor/bin/cam", frame_a2, "2026-08-05-120000")
    rec_a3 = _rec("NE", "/vendor/bin/cam", frame_a3, "2026-08-05-130000")

    _, after = dedup([rec_a, rec_b])
    assert len(after) == 2  # 同 pc 不同库不得误并

    _, after = dedup([rec_a, rec_a2])
    assert len(after) == 1  # 同帧符号偏移差异归并
    assert after[0]["sum"] == 2

    _, after = dedup([rec_a, rec_a3])
    assert len(after) == 2  # 同 pc/库但符号不同拆组


def test_swt_frame_fingerprint_exact_and_digit_normalized():
    prefix = ("Blocked in monitor com.android.server.am.AMS on monitor thread "
              "(watchdog.monitor) for 60s")
    a = _rec("SWT", "system_server", prefix + " | at=com.android.server.am.AMS.waitA(AMS.java:10)", "2026-08-05-100000")
    b = _rec("SWT", "system_server", prefix + " | at=com.android.server.am.AMS.waitA(AMS.java:99)", "2026-08-05-110000")
    _, after = dedup([a, b])
    assert len(after) == 1
    assert after[0]["sum"] == 2

    c = _rec("SWT", "system_server", prefix + " | at=com.android.server.am.AMS.waitB(AMS.java:20)", "2026-08-05-120000")
    _, after = dedup([a, c])
    assert len(after) == 2

    d = _rec("SWT", "system_server", prefix, "2026-08-05-130000")
    _, after = dedup([a, d])
    assert len(after) == 2


def test_ke_frame_fingerprint_and_signal_symbols():
    prefix = "Kernel panic - not syncing: oops"
    a = _rec("KE", "kernel_crash", prefix + " | at=foo_driver+0x1c/0x120 [m]", "2026-08-05-100000")
    b = _rec("KE", "kernel_crash", prefix + " | at=foo_driver+0x20/0x200 [m]", "2026-08-05-110000")
    _, after = dedup([a, b])
    assert len(after) == 1  # 同符号/模块，偏移数字清洗等价
    assert after[0]["sum"] == 2

    c = _rec("KE", "kernel_crash", prefix + " | at=bar_driver+0x1c/0x120 [m]", "2026-08-05-120000")
    _, after = dedup([a, c])
    assert len(after) == 2  # 不同栈顶符号拆组

    d = _rec("KE", "kernel_crash", prefix, "2026-08-05-130000")
    _, after = dedup([a, d])
    assert len(after) == 2  # 缺栈顶帧不与带帧误并

    s9 = _rec("KE", "kernel_crash", "killed by signal 9 (SIGKILL)", "2026-08-05-140000")
    s11 = _rec("KE", "kernel_crash", "killed by signal 11 (SIGSEGV)", "2026-08-05-150000")
    _, after = dedup([s9, s11])
    assert len(after) == 2  # 信号符号名不同不被去数字误并


def test_ne_fingerprint_path_fallback_and_nonframe_fallback():
    from modules.dedup import _fingerprint_fields, _ne_frame_fingerprint

    assert _ne_frame_fingerprint("signal 11 (SIGSEGV)") == ""
    assert _ne_frame_fingerprint(
        "#00 pc 00000000000abc12 /vendor/bin/app_process64 (main+12)"
    ) == "app_process64|00000000000abc12|main"

    a = _rec("NE", "p", "#00 pc 00000000000abc12 /vendor/bin/app_process64 (main+12)", "2026-08-05-100000")
    b = _rec("NE", "p", "#00 pc 00000000000abc12 /vendor/bin/other_bin (main+12)", "2026-08-05-110000")
    _, after = dedup([a, b])
    assert len(after) == 2
    assert _fingerprint_fields("NE", "no pc here") == ("raw", "no pc here")
