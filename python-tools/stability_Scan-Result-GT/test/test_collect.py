# -*- coding: utf-8 -*-
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from modules.collect import collect_problems, extract_caused_by, _uniview_info, SUMMARY_FILENAME

VERSION = "MyOS16.0.0_Z2581_GEN_AF"
DEVICE = "6R0A57SSAE6000218"


def _make_package(root, type_dash, ts, detail_lines=None, summary=None, anr_trace=None):
    pkg = os.path.join(root, VERSION, DEVICE, f"{type_dash}_{ts}")
    os.makedirs(pkg, exist_ok=True)
    if detail_lines is not None:
        with open(os.path.join(pkg, "detail.txt"), "w", encoding="utf-8") as f:
            f.write("\n".join(detail_lines) + "\n")
    if summary is not None:
        with open(os.path.join(pkg, SUMMARY_FILENAME), "w", encoding="utf-8") as f:
            f.write(summary)
    if anr_trace is not None:
        with open(os.path.join(pkg, "anr_trace.txt"), "w", encoding="utf-8") as f:
            f.write(anr_trace)
    return pkg


def test_collect_je_package(tmp_path):
    detail = [
        "2026-08-05 17:13:10 system_app_crash (text, 1181 bytes)",
        "Process: com.android.systemui",
        "PID: 16220",
        "Timestamp: 2026-08-05 17:13:10.262+0800",
        "",
        "android.app.RemoteServiceException: shell-induced crash",
        "  at android.app.ActivityThread.throwRemoteServiceException(...)",
        "Caused by: android.os.RemoteException",
    ]
    _make_package(str(tmp_path), "system-app-crash", "2026-08-05-171310",
                  detail_lines=detail, summary="类型: system_app_crash  场景: FC\n")

    records = collect_problems(str(tmp_path))
    assert len(records) == 1
    r = records[0]
    assert r["Version"] == VERSION
    assert r["snNum"] == DEVICE
    assert r["ExpTime"] == "2026-08-05-171310"
    assert r["ExpType"] == "system_app_crash"
    assert r["ExpClass"] == "JE"
    assert r["Package"] == "com.android.systemui"
    assert "Caused by" in r["CausedBy"]
    # MTK 识别报告模板
    assert r["Detail"].startswith("Device_id: " + DEVICE)
    assert "解析库版本：scan_result_GT v1.0" in r["Detail"]
    assert "手机版本：['%s']" % VERSION in r["Detail"]
    assert "异常包名：['com.android.systemui" in r["Detail"]
    assert "异常进程：['com.android.systemui']" in r["Detail"]
    assert "pid：['16220']" in r["Detail"]
    assert "Backtrace：" in r["Detail"]
    assert "at android.app.ActivityThread.throwRemoteServiceException" in r["Detail"]


def test_collect_anr_package(tmp_path):
    pkg = _make_package(str(tmp_path), "data-app-anr", "2026-08-04-205510",
                        detail_lines=["2026-08-04 20:55:10 data_app_anr (text, 100 bytes)"],
                        anr_trace='Subject: Half ANR dump\n'
                                  'Cmd line: com.zte.mifavor.launcher\n'
                                  'DALVIK THREADS:\n'
                                  '"main" prio=5 tid=1 Native\n'
                                  '| group="main" sCount=1 flags=1\n'
                                  'at android.os.MessageQueue.nativePollOnce(Native method)\n')
    records = collect_problems(str(tmp_path))
    assert len(records) == 1
    r = records[0]
    assert r["ExpClass"] == "ANR"
    assert r["Package"] == "com.zte.mifavor.launcher"
    # half ANR 去重特征 = main 线程栈顶帧（进程/Subject/pid 为通用格式噪音）
    assert r["CausedBy"] == "at android.os.MessageQueue.nativePollOnce(Native method)"


def test_extract_caused_by_ne(tmp_path):
    pkg = _make_package(str(tmp_path), "SYSTEM-TOMBSTONE", "2026-08-05-171914",
                        detail_lines=["*** ***", "pid: 630",
                                      "signal 11 (SIGSEGV), code 0",
                                      "backtrace:", "      #00 pc 00000000",
                                      "      #01 pc 00000001"])
    caused = extract_caused_by("NE", pkg)
    assert "pc 00000000" in caused  # backtrace 首帧


def test_extract_caused_by_ne_uniview_fallback(tmp_path):
    """uniview NE 包（无 detail.txt）：CausedBy 从 tar 内 exp_detail 兜底提取。"""
    import tarfile
    import io

    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "native-crash_2026-07-01-121713")
    os.makedirs(pkg, exist_ok=True)
    data = (
        "*** *** ***\n"
        "pid: 2451, tid: 2451, name: com.android.bluetooth\n"
        "signal 11 (SIGSEGV), code 1\n"
        "backtrace:\n"
        "      #00 pc 00000000000dddc8  /apex/com.android.runtime/lib64/bionic/libc.so\n"
    ).encode()
    with tarfile.open(os.path.join(pkg, "001-2026-07-01_12-17-13.tar.gz"), "w:gz") as tf:
        info = tarfile.TarInfo("exp_detail.txt")
        info.size = len(data)
        tf.addfile(info, io.BytesIO(data))
    caused = extract_caused_by("NE", pkg, data.decode().splitlines())
    assert "pc 00000000000dddc8" in caused


def test_extract_caused_by_ne_tombstone_fallback(tmp_path):
    """FATAL.NE 类：exp_main 仅元信息，backtrace 在 tar 内 DATA_TOMBSTONES/tombstone_*。"""
    import tarfile
    import io

    pkg = os.path.join(str(tmp_path), VERSION, DEVICE,
                       "native-crash_2026-08-05-091230")
    os.makedirs(pkg, exist_ok=True)
    with tarfile.open(os.path.join(pkg, "001-2026-08-05_09-12-30.tar.gz"), "w:gz") as tf:
        info = tarfile.TarInfo("001-2026-08-05_09-12-30/exp_main.txt")
        data = b'{"kick_datetime":"2026-08-05_09-12-30.666"}\n'
        info.size = len(data)
        tf.addfile(info, io.BytesIO(data))
        tb = (
            "*** *** ***\n"
            "Timestamp: 2026-08-05 09:12:27.104+0800\n"
            "pid: 1642, tid: 1642, name: system_server\n"
            "signal 11 (SIGSEGV)\n"
            "backtrace:\n"
            "      #00 pc 00000000000ab888  /system/lib64/libutils.so\n"
        ).encode()
        info = tarfile.TarInfo("001-2026-08-05_09-12-30/DATA_TOMBSTONES/tombstone_07")
        info.size = len(tb)
        tf.addfile(info, io.BytesIO(tb))
    from modules.collect import _extract_exp_detail
    lines = _extract_exp_detail(pkg)
    assert any("backtrace:" in l for l in lines)
    caused = extract_caused_by("NE", pkg, lines)
    assert "pc 00000000000ab888" in caused


def test_fatal_ne_picks_matching_tombstone_by_pid(tmp_path):
    """FATAL.NE 多 tombstone：按 unievent pid/时间选本次事件，非 tombstone_00 历史残留。"""
    import tarfile
    import io
    import json as _json

    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "FATAL.NE_2026-08-12-093004")
    os.makedirs(pkg, exist_ok=True)
    with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
        _json.dump({"kick_datetime": "2026-08-12_09:30:04.605",
                    "pid": "1568", "proc": "system_server", "tag": "native_crash"}, f)
    with tarfile.open(os.path.join(pkg, "001-2026-08-12_09-30-04.tar.gz"), "w:gz") as tf:
        info = tarfile.TarInfo("001-2026-08-12_09-30-04/exp_main.txt")
        data = b'{"event_name":"Native Crash"}\n'
        info.size = len(data)
        tf.addfile(info, io.BytesIO(data))
        tb_old = (
            "*** *** ***\n"
            "Timestamp: 2026-08-12 09:26:25.359+0800\n"
            "Cmdline: com.android.systemui\n"
            "pid: 2251, tid: 2251, name: ndroid.systemui\n"
            "signal 11 (SIGSEGV)\n"
            "backtrace:\n"
            "      #00 pc 00000000000dfe08  /apex/com.android.runtime/lib64/bionic/libc.so\n"
        ).encode()
        info = tarfile.TarInfo("001-2026-08-12_09-30-04/DATA_TOMBSTONES/tombstone_00")
        info.size = len(tb_old)
        tf.addfile(info, io.BytesIO(tb_old))
        tb_new = (
            "*** *** ***\n"
            "Timestamp: 2026-08-12 09:30:02.056+0800\n"
            "Cmdline: system_server\n"
            "pid: 1568, tid: 1568, name: system_server\n"
            "signal 11 (SIGSEGV)\n"
            "backtrace:\n"
            "      #00 pc 00000000000ab888  /system/lib64/libutils.so\n"
        ).encode()
        info = tarfile.TarInfo("001-2026-08-12_09-30-04/DATA_TOMBSTONES/tombstone_01")
        info.size = len(tb_new)
        tf.addfile(info, io.BytesIO(tb_new))

    records = collect_problems(str(tmp_path))
    assert len(records) == 1
    r = records[0]
    assert r["ExpType"] == "FATAL.NE"
    assert r["ExpClass"] == "FATAL.NE"
    assert r["Package"] == "system_server"
    assert "pc 00000000000ab888" in r["CausedBy"]
    assert "systemui" not in r["Detail"].lower()


def test_fatal_ne_single_tombstone_cmdline(tmp_path):
    """仅一份 tombstone 时仍用其 Cmdline（单 tombstone 场景不变）。"""
    import tarfile
    import io
    import json as _json

    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "FATAL.NE_2026-08-12-093004")
    os.makedirs(pkg, exist_ok=True)
    with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
        _json.dump({"kick_datetime": "2026-08-12_09:30:04.605",
                    "pid": "2251", "proc": "com.android.systemui"}, f)
    with tarfile.open(os.path.join(pkg, "001-2026-08-12_09-30-04.tar.gz"), "w:gz") as tf:
        tb = (
            "*** *** ***\n"
            "Timestamp: 2026-08-12 09:30:02.056+0800\n"
            "Cmdline: com.android.systemui\n"
            "pid: 2251, tid: 2251, name: ndroid.systemui\n"
            "signal 11 (SIGSEGV)\n"
            "backtrace:\n"
            "      #00 pc 00000000000dfe08  /apex/com.android.runtime/lib64/bionic/libc.so\n"
        ).encode()
        info = tarfile.TarInfo("001-2026-08-12_09-30-04/DATA_TOMBSTONES/tombstone_00")
        info.size = len(tb)
        tf.addfile(info, io.BytesIO(tb))

    records = collect_problems(str(tmp_path))
    r = records[0]
    assert r["Package"] == "com.android.systemui"
    assert "pc 00000000000dfe08" in r["CausedBy"]


def test_extract_caused_by_ne_tombstone_file(tmp_path):
    """平台源 tombstone 包（无 detail.txt）：CausedBy 从包内 tombstone.txt 提取。"""
    pkg = _make_package(str(tmp_path), "SYSTEM-TOMBSTONE", "2026-07-01-121751",
                        summary="类型: SYSTEM_TOMBSTONE  场景: FC\n")
    with open(os.path.join(pkg, "tombstone.txt"), "w", encoding="utf-8") as f:
        f.write("*** *** ***\n"
                "pid: 1342, tid: 1342, name: com.android.bluetooth\n"
                "signal 6 (SIGABRT), code -1\n"
                "Abort message: 'stack.cc:149 StartEverything'\n"
                "backtrace:\n"
                "      #00 pc 00000000000729fc  /apex/com.android.runtime/lib64/bionic/libc.so\n")
    caused = extract_caused_by("NE", pkg)
    assert "pc 00000000000729fc" in caused


def test_uniview_type_package(tmp_path):
    """无 unievent 身份时仍可识别 Jank；Package 回退类型名，CausedBy 不写随机串也可为空后兜底。"""
    _make_package(str(tmp_path), "Jank", "2026-08-04-205511",
                  detail_lines=["focus timeout", "appname: launcher"])
    records = collect_problems(str(tmp_path))
    assert len(records) == 1
    r = records[0]
    assert r["ExpClass"] == "Jank"
    # detail 无 Process: / 无 unievent → Package 回退 ExpClass
    assert r["Package"] == "Jank"
    assert r["CurProcess"] == "Jank"


def test_jank_focus_timeout_stable_fingerprint(tmp_path):
    """Jank/focus timeout：Package=真实包名，CausedBy=稳定复合指纹（无 id/root 时仅 component）。"""
    import json as _json

    appname = (
        "ActivityRecord{150074856 u0 com.android.settings/.SubSettings t6470 d0}"
    )
    samples = (
        ("2026-11-12-034705", "2026-11-12_03:47:05.822"),
        ("2026-11-12-035235", "2026-11-12_03:52:35.274"),
    )
    for ts, kick in samples:
        pkg = _make_package(str(tmp_path), "Jank", ts, summary="类型: Jank\n")
        with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
            _json.dump({
                "kick_datetime": kick,
                "appname": appname,
                "halfAnrPid": 20498,
                "event_name": "focus timeout",
                "uniview_type_dir": "Jank",
            }, f)

    records = collect_problems(str(tmp_path))
    assert len(records) == 2
    for r in records:
        assert r["ExpClass"] == "Jank"
        assert r["Package"] == "com.android.settings"
        assert r["CurProcess"] == "com.android.settings/.SubSettings"
        assert r["CausedBy"] == (
            "focus timeout | component=com.android.settings/.SubSettings")
        assert not r["CausedBy"].startswith("class:[")
        assert "pid：['20498']" in r["Detail"]

    from modules.dedup import dedup
    _before, after = dedup(records)
    assert len(after) == 1
    assert after[0]["sum"] == 2


def test_jank_focus_timeout_from_exp_main_jsonl(tmp_path):
    """第一阶段仅落 occurrence 行时，仍可从 exp_main 取 event_name。"""
    import json as _json
    import tarfile
    import io

    ts = "2026-11-12-034705"
    pkg = _make_package(str(tmp_path), "Jank", ts, summary="类型: Jank\n")
    with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
        _json.dump({
            "kick_datetime": "2026-11-12_03:47:05.822",
            "appname": (
                "ActivityRecord{150074856 u0 com.android.settings/.SubSettings "
                "t6470 d0}"
            ),
            "halfAnrPid": 20498,
            "uniview_type_dir": "Jank",
        }, f)
    exp_main = (
        '{"event_id":"102200004","event_type":"FAULT","event_level":"DEBUG",'
        '"event_name":"focus timeout"}\n'
        '{"kick_datetime":"2026-11-12_03:47:05.822","appname":'
        '"ActivityRecord{150074856 u0 com.android.settings/.SubSettings '
        't6470 d0}","halfAnrPid":20498}\n'
    )
    with tarfile.open(os.path.join(pkg, "001-2026-11-12_03-47-05.tar.gz"), "w:gz") as tf:
        data = exp_main.encode()
        info = tarfile.TarInfo("001-2026-11-12_03-47-05/exp_main.txt")
        info.size = len(data)
        tf.addfile(info, io.BytesIO(data))

    records = collect_problems(str(tmp_path))
    assert len(records) == 1
    r = records[0]
    assert r["Package"] == "com.android.settings"
    assert r["CausedBy"] == (
        "focus timeout | id=102200004 | component=com.android.settings/.SubSettings")


def test_jank_task_root_distinguishes_subsettings_and_same_root_merges(tmp_path):
    """已有 DUMPSYS_ACTIVITY 可提取 Task 根 Activity，区分同组件的不同 Settings 入口；
    归一化输出不含 task id，同 component+root 跨次仍可合并。"""
    import json as _json
    import tarfile
    import io
    from modules.dedup import dedup

    def make_event(ts, task_id, root_component, device=DEVICE):
        pkg = os.path.join(str(tmp_path), VERSION, device,
                           "Jank_%s" % ts)
        os.makedirs(pkg, exist_ok=True)
        with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
            _json.dump({
                "kick_datetime": "2026-11-12_03:47:05.822",
                "appname": (
                    "ActivityRecord{1 u0 com.android.settings/.SubSettings "
                    "t%s d0}" % task_id
                ),
                "uniview_type_dir": "Jank",
            }, f)
        exp_main = (
            '{"event_id":"102200004","event_type":"FAULT","event_level":"DEBUG",'
            '"event_name":"focus timeout"}\n'
        )
        dumpsys_activity = (
            "ACTIVITY MANAGER ACTIVITIES (dumpsys activity activities)\n"
            "Display #0 (activities from top to bottom):\n"
            "  * Task{d93183 #%s type=standard A=1000:com.android.settings "
            "U=0 visible=true visibleRequested=true mode=fullscreen "
            "translucent=false sz=2}\n"
            "    topResumedActivity=ActivityRecord{1 u0 "
            "com.android.settings/.SubSettings t%s d0}\n"
            "        Hist  #1: ActivityRecord{1 u0 "
            "com.android.settings/.SubSettings t%s d0}\n"
            "        Hist  #0: ActivityRecord{2 u0 %s t%s d0}\n"
            % (task_id, task_id, task_id, root_component, task_id)
        )
        with tarfile.open(os.path.join(pkg, "001-%s.tar.gz" % ts), "w:gz") as tf:
            for name, text in (("exp_main.txt", exp_main),
                               ("DUMPSYS_ACTIVITY", dumpsys_activity)):
                data = text.encode()
                info = tarfile.TarInfo("001-%s/%s" % (ts, name))
                info.size = len(data)
                tf.addfile(info, io.BytesIO(data))
        return pkg

    network = "com.android.settings/.Settings$NetworkProviderSettingsActivity"
    homepage = "com.android.settings/.homepage.SettingsHomepageActivity"
    make_event("2026-11-12-034705", "6470", network)
    make_event("2026-11-12-035235", "6470", network)
    make_event("2026-11-11-181902", "6947", homepage,
               device="MSW000003J6AU00029")
    records = collect_problems(str(tmp_path))
    assert len(records) == 3
    cbs = {r["CausedBy"] for r in records}
    assert cbs == {
        "focus timeout | id=102200004 | component=com.android.settings/.SubSettings"
        " | root=com.android.settings/.Settings$NetworkProviderSettingsActivity",
        "focus timeout | id=102200004 | component=com.android.settings/.SubSettings"
        " | root=com.android.settings/.homepage.SettingsHomepageActivity",
    }
    assert all("t6470" not in cb and "t6947" not in cb for cb in cbs)
    _before, after = dedup(records)
    assert len(after) == 2
    counts = sorted(a["sum"] for a in after)
    assert counts == [1, 2]


def test_jank_caused_by_fallback_component_only_when_root_missing_or_same(tmp_path):
    """DUMPSYS_ACTIVITY 缺失或根即顶层时省略 root；不伪造区分段。"""
    import json as _json
    import tarfile
    import io
    from modules.collect import _collect_package

    pkg = _make_package(str(tmp_path), "Jank", "2026-11-12-034705",
                        summary="类型: Jank\n")
    with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
        _json.dump({
            "kick_datetime": "2026-11-12_03:47:05.822",
            "appname": "ActivityRecord{1 u0 com.android.settings/.SubSettings t6470 d0}",
            "event_name": "focus timeout",
            "event_id": "102200004",
        }, f)
    rec = _collect_package(pkg, VERSION, DEVICE)
    assert rec["CausedBy"] == (
        "focus timeout | id=102200004 | component=com.android.settings/.SubSettings")

    dumpsys_activity = (
        "ACTIVITY MANAGER ACTIVITIES (dumpsys activity activities)\n"
        "Display #0 (activities from top to bottom):\n"
        "  * Task{1 #6470 type=standard A=1000:com.android.settings ... sz=1}\n"
        "    topResumedActivity=ActivityRecord{1 u0 "
        "com.android.settings/.SubSettings t6470 d0}\n"
        "        Hist  #0: ActivityRecord{1 u0 "
        "com.android.settings/.SubSettings t6470 d0}\n"
    )
    with tarfile.open(os.path.join(pkg, "001-2026-11-12-034705.tar.gz"), "w:gz") as tf:
        data = dumpsys_activity.encode()
        info = tarfile.TarInfo("001-2026-11-12-034705/DUMPSYS_ACTIVITY")
        info.size = len(data)
        tf.addfile(info, io.BytesIO(data))
    rec = _collect_package(pkg, VERSION, DEVICE)
    assert rec["CausedBy"] == (
        "focus timeout | id=102200004 | component=com.android.settings/.SubSettings")


def test_jank_different_packages_not_merged(tmp_path):
    """不同应用的 focus timeout 不得并成一条。"""
    import json as _json
    from modules.dedup import dedup

    cases = (
        ("2026-11-12-034705",
         "ActivityRecord{1 u0 com.android.settings/.SubSettings t1 d0}"),
        ("2026-11-12-035235",
         "ActivityRecord{2 u0 com.android.chrome/.Main t2 d0}"),
    )
    for ts, appname in cases:
        pkg = _make_package(str(tmp_path), "Jank", ts, summary="类型: Jank\n")
        with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
            _json.dump({
                "kick_datetime": "2026-11-12_03:47:05.822",
                "appname": appname,
                "event_name": "focus timeout",
            }, f)

    records = collect_problems(str(tmp_path))
    assert {r["Package"] for r in records} == {
        "com.android.settings", "com.android.chrome"}
    _before, after = dedup(records)
    assert len(after) == 2


def test_detail_sr_dump_report(tmp_path):
    """SR：Detail 从 tar 内 dump_report.txt 提取重启现场。"""
    import tarfile
    import io
    import json as _json

    pkg = _make_package(str(tmp_path), "Reboot", "2026-05-24-155653",
                        summary="类型: Reboot  场景: SR\n")
    with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
        _json.dump({"kick_datetime": "2026-05-24_15:56:53.146",
                    "reboot_reason": " kernel_crash"}, f)
    with tarfile.open(os.path.join(pkg, "001-2026-05-24_15-56-53.tar.gz"), "w:gz") as tf:
        data = ("-reboot reg is 2080\n"
                "-reset mode is d\n"
                "-bootcause_cmdline is Reboot into panic\n").encode()
        info = tarfile.TarInfo("001-2026-05-24_15-56-53/dump_report.txt")
        info.size = len(data)
        tf.addfile(info, io.BytesIO(data))

    records = collect_problems(str(tmp_path))
    assert len(records) == 1
    r = records[0]
    assert r["ExpClass"] == "SR"
    assert "bootcause_cmdline is Reboot into panic" in r["Detail"]
    # SR 严重重启：CausedBy 走 MTK 兜底（每个问题单独看待，不按 reboot_reason 合并）
    assert r["CausedBy"].startswith("class:[SR]")


def test_sr_caused_by_fallback_not_merged(tmp_path):
    """SR 兜底：两条同 reboot_reason 的 SR 不合并（随机串防误归一类）。"""
    from modules.dedup import dedup
    import json as _json

    for i, ts in (("1", "2026-05-24-155653"), ("2", "2026-05-24-183943")):
        pkg = _make_package(str(tmp_path), "Reboot", ts,
                            summary="类型: Reboot  场景: SR\n")
        with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
            _json.dump({"kick_datetime": "2026-05-24_15:56:53.146",
                        "reboot_reason": " kernel_crash"}, f)
    records = collect_problems(str(tmp_path))
    assert len(records) == 2
    before, after = dedup(records)
    assert len(after) == 2  # 兜底随机串：不合并


def test_swt_caused_by_blocked_in(tmp_path):
    """SWT：CausedBy 取 Blocked in 阻塞详情（Subject 行），而非 Searching for 头行。"""
    pkg = _make_package(str(tmp_path), "system-server-watchdog", "2026-08-04-210108",
                        detail_lines=[
                            "Searching for: system_server_watchdog 2026-08-04 21:01:08",
                            "Subject: Blocked in monitor com.android.server.am.UFwActivityManagerServiceImpl "
                            "on monitor thread (watchdog.monitor) for 105s",
                        ])
    from modules.collect import extract_caused_by
    caused = extract_caused_by("SWT", pkg)
    assert caused.startswith("Blocked in monitor com.android.server.am")


def test_jank_caused_by_fallback(tmp_path):
    """Jank 无根因：CausedBy 走 MTK 兜底（随机串防误合并），Detail 保留事件描述。"""
    _make_package(str(tmp_path), "Jank", "2026-08-04-205511",
                  detail_lines=["focus timeout", "appname: launcher"])
    records = collect_problems(str(tmp_path))
    assert len(records) == 1
    r = records[0]
    assert r["ExpClass"] == "Jank"
    assert r["CausedBy"].startswith("class:[Jank]")


def test_assert_cp2_message_stable_fingerprint(tmp_path):
    """Assert/CP2：CausedBy=unievent.message，同根因跨设备归并；不同 message 不并。"""
    import json as _json
    from modules.dedup import dedup

    cases = (
        ("2026-11-16-161849", "2026-11-16_16:18:49.698",
         "WCN-CP2-EXCEPTION [CMD] CMD_SET_ROAM_OFFLOAD, [REASON] CMD_RSP_TIMEOUT_ERROR"),
        ("2026-11-17-035604", "2026-11-17_03:56:04.512",
         "WCN-CP2-EXCEPTION [CMD] CMD_SET_ROAM_OFFLOAD, [REASON] CMD_RSP_TIMEOUT_ERROR"),
        ("2026-11-16-042127", "2026-11-16_04:21:27.054",
         "WCN-CP2-EXCEPTION WCN loopcheck erro!"),
        ("2026-11-16-094132", "2026-11-16_09:41:32.362",
         "WCN-CP2-EXCEPTION WCN loopcheck erro!"),
    )
    for ts, kick, message in cases:
        pkg = _make_package(str(tmp_path), "Assert", ts, summary="类型: Assert\n")
        with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
            _json.dump({
                "kick_datetime": kick,
                "event_name": "CP2 Assert",
                "event_id": "109000001",
                "type": "wcn assert",
                "message": message,
            }, f)

    records = collect_problems(str(tmp_path))
    assert len(records) == 4
    for r in records:
        assert r["ExpClass"] == "Assert"
        assert r["Package"] == "Assert"
        assert not r["CausedBy"].startswith("class:[")
        assert r["CausedBy"].startswith("WCN-CP2-EXCEPTION")

    _before, after = dedup(records)
    assert len(after) == 2
    counts = sorted(x["sum"] for x in after)
    assert counts == [2, 2]


def test_assert_message_from_exp_main_jsonl(tmp_path):
    """unievent 无 message 时，仍可从 exp_main JSON 行取根因。"""
    import json as _json
    import tarfile
    import io

    ts = "2026-11-17-190828"
    pkg = _make_package(str(tmp_path), "Assert", ts, summary="类型: Assert\n")
    with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
        _json.dump({
            "kick_datetime": "2026-11-17_19:08:28.046",
            "event_name": "CP2 Assert",
            "type": "wcn assert",
        }, f)
    exp_main = (
        '{"event_id":"109000001","event_type":"FAULT","event_level":"GENERAL",'
        '"event_name":"CP2 Assert"}\n'
        '{"kick_datetime":"2026-11-17_19:08:28.046","type":"wcn assert",'
        '"message":"WCN-CP2-EXCEPTION [CMD] CMD_SET_ROAM_OFFLOAD, '
        '[REASON] CMD_RSP_TIMEOUT_ERROR"}\n'
    )
    with tarfile.open(os.path.join(pkg, "001-2026-11-17_19-08-28.tar.gz"), "w:gz") as tf:
        data = exp_main.encode()
        info = tarfile.TarInfo("001-2026-11-17_19-08-28/exp_main.txt")
        info.size = len(data)
        tf.addfile(info, io.BytesIO(data))

    records = collect_problems(str(tmp_path))
    assert len(records) == 1
    assert records[0]["CausedBy"] == (
        "WCN-CP2-EXCEPTION [CMD] CMD_SET_ROAM_OFFLOAD, [REASON] CMD_RSP_TIMEOUT_ERROR"
    )


def test_assert_without_message_keeps_fallback(tmp_path):
    """Assert 无 message：仍走随机兜底，避免仅凭 event_name=CP2 Assert 误并。"""
    import json as _json
    from modules.dedup import dedup

    for ts, kick in (
        ("2026-11-16-161849", "2026-11-16_16:18:49.698"),
        ("2026-11-17-035604", "2026-11-17_03:56:04.512"),
    ):
        pkg = _make_package(str(tmp_path), "Assert", ts, summary="类型: Assert\n")
        with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
            _json.dump({
                "kick_datetime": kick,
                "event_name": "CP2 Assert",
                "type": "wcn assert",
            }, f)

    records = collect_problems(str(tmp_path))
    assert len(records) == 2
    for r in records:
        assert r["CausedBy"].startswith("class:[Assert]")
    _before, after = dedup(records)
    assert len(after) == 2


def test_detail_ne_tombstone_key(tmp_path):
    """NE（tombstone 包）：Detail 含 tombstone 头部 + backtrace 段。"""
    pkg = _make_package(str(tmp_path), "SYSTEM-TOMBSTONE", "2026-07-01-121751",
                        summary="类型: SYSTEM_TOMBSTONE  场景: FC\n")
    with open(os.path.join(pkg, "tombstone.txt"), "w", encoding="utf-8") as f:
        f.write("*** *** ***\n"
                "Build fingerprint: 'ZTE/P615F03/P615F03:16/...'\n"
                "pid: 1342, tid: 1342, name: com.android.bluetooth\n"
                "signal 6 (SIGABRT), code -1\n"
                "Abort message: 'stack.cc:149 StartEverything'\n"
                "backtrace:\n"
                "      #00 pc 00000000000729fc  /apex/com.android.runtime/lib64/bionic/libc.so\n"
                "      #01 pc 00000000008a1534  /apex/com.android.art/lib64/libart.so\n"
                "      #02 pc 0000000000016188  /apex/com.android.art/lib64/libbase.so\n")
    records = collect_problems(str(tmp_path))
    assert len(records) == 1
    r = records[0]
    assert "Abort message" in r["Detail"]
    assert "#00 pc 00000000000729fc" in r["Detail"]


def test_swt_uniview_sys_android_log_blocked_in(tmp_path):
    """SWT uniview：从 SYS_ANDROID_LOG 提取 Blocked in，不用 event_name 粗兜底。"""
    import json as _json

    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "SWT_2026-08-12-092852")
    inner = os.path.join(pkg, "001-2026-08-12_09-28-52")
    os.makedirs(inner, exist_ok=True)
    with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
        _json.dump({"proc": "system_server", "event_name": "watchdog",
                    "tag": "system_server_watchdog"}, f)
    with open(os.path.join(inner, "exp_detail.txt"), "w", encoding="utf-8") as f:
        f.write("Process: system_server\nCPU usage from 372ms to 11990ms later\n")
    with open(os.path.join(inner, "SYS_ANDROID_LOG"), "w", encoding="utf-8") as f:
        f.write("E line I watchdog: Blocked in monitor com.android.server.am.UFwActivityManagerServiceImpl "
                "on monitor thread (watchdog.monitor) for 105s\n")

    records = collect_problems(str(tmp_path))
    r = records[0]
    assert r["ExpClass"] == "SWT"
    assert r["CausedBy"].startswith("Blocked in monitor com.android.server.am")
    assert r["extraTag"] == ""
    assert r["CausedBy"] != "watchdog"


def test_anr_subtype_in_detail_not_extratag(tmp_path):
    """ANR 子类型写入 Detail，extraTag 恒空。"""
    pkg = _make_package(str(tmp_path), "data-app-anr", "2026-08-04-205510",
                        detail_lines=["2026-08-04 20:55:10 data_app_anr"],
                        anr_trace='Cmd line: com.foo\n"main" prio=5 tid=1\n'
                                  'at android.os.MessageQueue.nativePollOnce(Native method)\n')
    inner = os.path.join(pkg, "001-2026-08-04_20-55-10")
    os.makedirs(inner, exist_ok=True)
    with open(os.path.join(inner, "SYS_ANDROID_LOG"), "w", encoding="utf-8") as f:
        f.write("E ActivityManager: Input dispatching timed out\n")

    records = collect_problems(str(tmp_path))
    r = records[0]
    assert r["ExpClass"] == "ANR"
    assert r["extraTag"] == ""
    assert "ANR子类型: InputDispatchTimeout" in r["Detail"]


def test_anr_trace_from_data_anr_traces(tmp_path):
    """ANR：tar 内 DATA_ANR_TRACES 提取 main at 顶帧。"""
    import tarfile
    import io

    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "ANR_2026-08-12-092840")
    os.makedirs(pkg, exist_ok=True)
    trace = ('"main" prio=5 tid=1 Native\n'
             'at com.example.Foo.bar(Foo.java:10)\n').encode()
    with tarfile.open(os.path.join(pkg, "001-2026-08-12_09-28-40.tar.gz"), "w:gz") as tf:
        info = tarfile.TarInfo("001-2026-08-12_09-28-40/DATA_ANR_TRACES/anr_001")
        info.size = len(trace)
        tf.addfile(info, io.BytesIO(trace))
    caused = extract_caused_by("ANR", pkg)
    assert caused == "at com.example.Foo.bar(Foo.java:10)"


def test_anr_caused_by_reason_activity_and_cross_subtype_split(tmp_path):
    """ANR 明确原因（Subject/Activity）优先，且不再把 system/data ANR 误并。"""
    import json as _json
    import tarfile
    import io
    from modules.dedup import dedup

    ts = "2026-11-11-012429"
    pkg = _make_package(str(tmp_path), "system-app-anr", ts,
                        summary="类型: ANR\n")
    with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
        _json.dump({
            "kick_datetime": "2026-11-11_01:24:29.638",
            "pid": "20122",
            "proc": "com.android.settings",
            "tag": "system_app_anr",
        }, f)
    detail = (
        "Process: com.android.settings\n"
        "PID: 20122\n"
        "Activity: com.android.settings/.Settings\n"
        "Subject: Input dispatching timed out "
        "(Application does not have a focused window).\n"
        '"main" prio=5 tid=1 Native\n'
        "at android.os.MessageQueue.nativePollOnce(Native method)\n"
    )
    trace = (
        '"main" prio=5 tid=1 Native\n'
        "at android.os.MessageQueue.nativePollOnce(Native method)\n"
    )
    with tarfile.open(os.path.join(pkg, "001-2026-11-11_01-24-29.tar.gz"),
                      "w:gz") as tf:
        for name, text in (
            ("001-2026-11-11_01-24-29/exp_detail.txt", detail),
            ("001-2026-11-11_01-24-29/DATA_ANR_TRACES/anr_001", trace),
        ):
            data = text.encode()
            info = tarfile.TarInfo(name)
            info.size = len(data)
            tf.addfile(info, io.BytesIO(data))

    pkg2 = _make_package(str(tmp_path), "data-app-anr", "2026-11-11-010456")
    with open(os.path.join(pkg2, "anr_trace.txt"), "w", encoding="utf-8") as f:
        f.write("Subject: Half ANR dump----- dumping pid: 11460 at 170637932\n"
                "Cmd line: com.android.settings\n"
                '"main" prio=5 tid=1 Native\n'
                "at android.os.MessageQueue.nativePollOnce(Native method)\n")

    records = collect_problems(str(tmp_path))
    assert len(records) == 2
    by_ts = {r["ExpTime"]: r for r in records}
    system = by_ts["2026-11-11-012429"]
    data = by_ts["2026-11-11-010456"]
    assert system["ExpClass"] == "ANR"
    assert system["Package"] == "com.android.settings"
    assert system["CausedBy"] == (
        "Input dispatching timed out (Application does not have a focused window)."
        " | activity=com.android.settings/.Settings"
        " | main=at android.os.MessageQueue.nativePollOnce(Native method)")
    assert data["CausedBy"] == (
        "at android.os.MessageQueue.nativePollOnce(Native method)")
    _before, after = dedup(records)
    assert len(after) == 2


def test_anr_caused_by_reason_stable_merge_and_different_reason_split(tmp_path):
    """同包同 Subject 归并；同包不同 Subject 不再因 main 栈顶相同而误并。"""
    import json as _json
    import tarfile
    import io
    import collections
    from modules.dedup import dedup

    def make_pkg(ts, device, subject):
        pkg = os.path.join(str(tmp_path), VERSION, device,
                           "system-app-anr_%s" % ts)
        os.makedirs(pkg, exist_ok=True)
        with open(os.path.join(pkg, "unievent_info.json"), "w",
                  encoding="utf-8") as f:
            _json.dump({
                "kick_datetime": "2026-11-11_08:20:56.413",
                "pid": "20655",
                "proc": "android.process.media",
                "tag": "system_app_anr",
            }, f)
        detail = (
            "Process: android.process.media\n"
            "PID: 20655\n"
            "Subject: %s\n"
            '"main" prio=5 tid=1 Native\n'
            "at android.os.MessageQueue.nativePollOnce(Native method)\n"
            % subject
        )
        trace = (
            '"main" prio=5 tid=1 Native\n'
            "at android.os.MessageQueue.nativePollOnce(Native method)\n"
        )
        with tarfile.open(os.path.join(pkg, "001-%s.tar.gz" % ts), "w:gz") as tf:
            for name, text in (
                ("001-%s/exp_detail.txt" % ts, detail),
                ("001-%s/DATA_ANR_TRACES/anr_001" % ts, trace),
            ):
                data = text.encode()
                info = tarfile.TarInfo(name)
                info.size = len(data)
                tf.addfile(info, io.BytesIO(data))

    make_pkg("2026-11-11-082056", "DEV1", "ContentProvider not responding")
    make_pkg("2026-11-11-063836", "DEV2", "ContentProvider not responding")
    make_pkg("2026-11-11-090000", "DEV3", "executing service com.foo/.Svc")
    records = collect_problems(str(tmp_path))
    assert len(records) == 3
    counts = collections.Counter(r["CausedBy"] for r in records)
    assert counts[("ContentProvider not responding | main=at "
                   "android.os.MessageQueue.nativePollOnce(Native method)")] == 2
    assert counts[("executing service com.foo/.Svc | main=at "
                   "android.os.MessageQueue.nativePollOnce(Native method)")] == 1
    _before, after = dedup(records)
    assert len(after) == 2


def test_anr_caused_by_reason_from_sys_android_log(tmp_path):
    """exp_detail 缺失时，从 tar 内 SYS_ANDROID_LOG 的 Reason 行补 ANR 原因。"""
    import tarfile
    import io

    ts = "2026-11-11-082056"
    pkg = _make_package(str(tmp_path), "system-app-anr", ts,
                        summary="类型: ANR\n")
    with tarfile.open(os.path.join(pkg, "001-2026-11-11_08-20-56.tar.gz"),
                      "w:gz") as tf:
        for name, text in (
            ("001-2026-11-11_08-20-56/SYS_ANDROID_LOG",
             "E ActivityManager: Reason: ContentProvider not responding\n"),
            ("001-2026-11-11_08-20-56/DATA_ANR_TRACES/anr_001",
             '"main" prio=5 tid=1 Native\n'
             "at android.os.MessageQueue.nativePollOnce(Native method)\n"),
        ):
            data = text.encode()
            info = tarfile.TarInfo(name)
            info.size = len(data)
            tf.addfile(info, io.BytesIO(data))
    caused = extract_caused_by("ANR", pkg)
    assert caused == (
        "ContentProvider not responding | main=at "
        "android.os.MessageQueue.nativePollOnce(Native method)")


def test_anr_caused_by_reason_from_sys_android_log_l_dump_dir(tmp_path):
    """展开的 dump 目录：SYS_ANDROID_LOG_L 补 ANR 原因，DUMPSYS_ACTIVITY 补 activity。"""
    ts = "2026-12-23-102054"
    pkg = _make_package(str(tmp_path), "system-app-anr", ts,
                        summary="类型: ANR\n")
    dump = os.path.join(pkg, "007-2026-12-23_10-20-54")
    os.makedirs(dump, exist_ok=True)
    with open(os.path.join(dump, "SYS_ANDROID_LOG_L"), "w", encoding="utf-8") as f:
        f.write(
            "S00A913  12-23 10:20:54.470  1208  1603 I WindowManager: "
            "ANR in Window{1 u0 com.android.settings/com.android.settings.Settings}. "
            "Reason:Input dispatching timed out "
            "(Application does not have a focused window).\n"
            "E00A9A1  12-23 10:20:54.545  1208 15716 I am_anr  : "
            "[0,17681,com.android.settings,952876613,"
            "Input dispatching timed out "
            "(Application does not have a focused window).]\n"
        )
    with open(os.path.join(dump, "DUMPSYS_ACTIVITY"), "w", encoding="utf-8") as f:
        f.write(
            "  topResumedActivity=ActivityRecord{204652325 u0 "
            "com.android.settings/.Settings t8697 d0}\n"
        )
    caused = extract_caused_by("ANR", pkg)
    assert caused == (
        "Input dispatching timed out (Application does not have a focused window)."
        " | activity=com.android.settings/.Settings")


def test_anr_input_dispatch_reason_normalized(tmp_path):
    """InputDispatchTimeout 去掉随机 token/MotionEvent 细节，保留稳定原因与 Activity。"""
    pkg = _make_package(
        str(tmp_path), "system-app-anr", "2026-11-11-090000",
        detail_lines=[
            "Subject: Input dispatching timed out (cb7bc62 "
            "com.foo/.Bar is not responding. Waited 5000ms for "
            "MotionEvent(deviceId=-1, eventTime=367832274000000, "
            "source=TOUCHSCREEN, displayId=0, action=UP, "
            "pointers=[0: (567.0, 1268.0)]), policyFlags=0x6b000000).",
            "Activity: com.foo/.Bar",
        ],
        anr_trace='"main" prio=5 tid=1 Native\n'
                  "at android.os.MessageQueue.nativePollOnce(Native method)\n")
    caused = extract_caused_by("ANR", pkg)
    assert caused == (
        "Input dispatching timed out | activity=com.foo/.Bar"
        " | main=at android.os.MessageQueue.nativePollOnce(Native method)")


def test_anr_broadcast_reason_normalized_keeps_action_component(tmp_path):
    """BroadcastTimeout 只保留稳定 Intent action/component，丢弃随机 flags/extra。"""
    pkg = _make_package(
        str(tmp_path), "system-app-anr", "2026-11-11-090001",
        detail_lines=[
            "Subject: Broadcast of Intent { "
            "act=com.foo.action.REFRESH flg=0x10000010 xflg=0x4 "
            "pkg=com.foo cmp=com.foo/.Receiver (has extras) }",
        ],
        anr_trace='"main" prio=5 tid=1 Native\n'
                  "at android.os.MessageQueue.nativePollOnce(Native method)\n")
    caused = extract_caused_by("ANR", pkg)
    assert caused == (
        "Broadcast of Intent (act=com.foo.action.REFRESH, cmp=com.foo/.Receiver)"
        " | main=at android.os.MessageQueue.nativePollOnce(Native method)")


def test_je_caused_by_sys_android_log(tmp_path):
    """JE：无 detail 时从 SYS_ANDROID_LOG 提取 FATAL EXCEPTION。"""
    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "JE_2026-08-12-091310")
    inner = os.path.join(pkg, "001-2026-08-12_09-13-10")
    os.makedirs(inner, exist_ok=True)
    with open(os.path.join(inner, "SYS_ANDROID_LOG"), "w", encoding="utf-8") as f:
        f.write("E AndroidRuntime: FATAL EXCEPTION: main\n"
                "E AndroidRuntime: Process: com.foo, PID: 123\n")

    caused = extract_caused_by("JE", pkg)
    assert "FATAL EXCEPTION" in caused


def test_ke_native_hang_from_dump_report(tmp_path):
    """KE：dump_report Native hang monitor trigger。"""
    import tarfile
    import io

    pkg = _make_package(str(tmp_path), "Reboot", "2026-05-24-155653",
                        summary="类型: Reboot  场景: KE\n")
    data = b"Native hang monitor trigger: system_server\n"
    with tarfile.open(os.path.join(pkg, "001.tar.gz"), "w:gz") as tf:
        info = tarfile.TarInfo("001/dump_report.txt")
        info.size = len(data)
        tf.addfile(info, io.BytesIO(data))
    # Reboot maps to SR in classify - use KERNEL_PANIC for KE test
    pkg2 = _make_package(str(tmp_path), "KERNEL-PANIC", "2026-05-24-160000",
                         summary="类型: KERNEL_PANIC\n")
    with tarfile.open(os.path.join(pkg2, "001.tar.gz"), "w:gz") as tf:
        info = tarfile.TarInfo("001/dump_report.txt")
        info.size = len(data)
        tf.addfile(info, io.BytesIO(data))
    caused = extract_caused_by("KE", pkg2)
    assert "Native hang monitor trigger" in caused


def test_native_crash_fatal_ne_from_summary_scene(tmp_path):
    """native-crash 包名 + FATAL.NE 源目录：summary 场景 FATAL -> ExpClass=FATAL.NE。"""
    import tarfile
    import io
    import json as _json

    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "native-crash_2026-08-05-091230")
    os.makedirs(pkg, exist_ok=True)
    with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
        _json.dump({"kick_datetime": "2026-08-05_09-12-30.666",
                    "pid": "1642", "proc": "system_server", "tag": "native_crash"}, f)
    with open(os.path.join(pkg, SUMMARY_FILENAME), "w", encoding="utf-8") as f:
        f.write("类型: native_crash  场景: FATAL\n")
    with tarfile.open(os.path.join(pkg, "001-2026-08-05_09-12-30.tar.gz"), "w:gz") as tf:
        info = tarfile.TarInfo("001-2026-08-05_09-12-30/exp_main.txt")
        data = b'{"event_name":"FATAL"}\n'
        info.size = len(data)
        tf.addfile(info, io.BytesIO(data))
        tb = (
            "*** *** ***\n"
            "Timestamp: 2026-08-05 09:12:27.104+0800\n"
            "Cmdline: system_server\n"
            "pid: 1642, tid: 1642, name: system_server\n"
            "signal 11 (SIGSEGV)\n"
            "backtrace:\n"
            "      #00 pc 00000000000ab888  /system/lib64/libutils.so\n"
        ).encode()
        info = tarfile.TarInfo("001-2026-08-05_09-12-30/DATA_TOMBSTONES/tombstone_07")
        info.size = len(tb)
        tf.addfile(info, io.BytesIO(tb))

    records = collect_problems(str(tmp_path))
    assert len(records) == 1
    r = records[0]
    assert r["ExpType"] == "FATAL.NE"
    assert r["ExpClass"] == "FATAL.NE"
    assert r["Package"] == "system_server"


def test_rom_ram_extract(tmp_path):
    """Rom_Ram：SYS_FILE_SYSTEMS /data 分区（ROM）+ SYS_PROPERTIES ddrsize（RAM）。"""
    import tarfile
    import io

    pkg = _make_package(str(tmp_path), "native-crash", "2026-08-05-091230",
                        summary="类型: native_crash  场景: NE\n")
    with tarfile.open(os.path.join(pkg, "001-2026-08-05_09-12-30.tar.gz"), "w:gz") as tf:
        fs = ("Filesystem            1K-blocks     Used Available Use% Mounted on\n"
              "/dev/block/dm-51     45582336 12967764  32614572  29% /data\n"
              "/dev/block/mmcblk0p55   63488    44120     19368  70% /metadata\n").encode()
        info = tarfile.TarInfo("001-2026-08-05_09-12-30/SYS_FILE_SYSTEMS")
        info.size = len(fs)
        tf.addfile(info, io.BytesIO(fs))
        prop = ("[ro.boot.ddrsize]: [4096M]\n"
                "[ro.boot.ddr_size]: [4096M]\n").encode()
        info = tarfile.TarInfo("001-2026-08-05_09-12-30/SYS_PROPERTIES")
        info.size = len(prop)
        tf.addfile(info, io.BytesIO(prop))
    from modules.collect import _extract_rom_ram
    assert _extract_rom_ram(pkg) == "64GB+4GB"


def test_version_prefers_internal_build_version(tmp_path):
    """Version / Detail 手机版本优先 rom_ram.json 的 internal_build_version。"""
    import json

    internal = "P532AA_EVT_16.0_DailyBuild_userdebug_202611090000"
    _make_package(str(tmp_path), "system-app-crash", "2026-08-05-171310",
                  detail_lines=[
                      "Process: com.android.systemui",
                      "PID: 100",
                      "android.app.RemoteServiceException: boom",
                      "Caused by: android.os.RemoteException",
                  ],
                  summary="类型: system_app_crash  场景: FC\n")
    props = os.path.join(str(tmp_path), VERSION, DEVICE, "rom_ram.json")
    with open(props, "w", encoding="utf-8") as f:
        json.dump({"rom": 64, "ram": 4, "internal_build_version": internal}, f)

    records = collect_problems(str(tmp_path))
    assert len(records) == 1
    r = records[0]
    assert r["Version"] == internal
    assert "手机版本：['%s']" % internal in r["Detail"]
    assert r["Rom_Ram"] == "64GB+4GB"
    # 目录名（display.id）不得误写入 Version
    assert r["Version"] != VERSION


def test_uniview_info_jsonl_matches_exp_time(tmp_path):
    """unievent_info.json JSONL：按包 ExpTime 匹配 kick_datetime 对应事件行。"""
    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "SWT_2026-08-12-092852")
    os.makedirs(pkg, exist_ok=True)
    jsonl = (
        '{"software_version":"v1","event_count":2}\n'
        '{"kick_datetime":"2026-08-12_09:30:04.100","proc":"com.wrong.app",'
        '"reboot_reason":"fatal"}\n'
        '{"kick_datetime":"2026-08-12_09:28:52.511","proc":"system_server",'
        '"reboot_reason":"watchdog"}\n'
    )
    with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
        f.write(jsonl)
    ev = _uniview_info(pkg)
    assert ev["proc"] == "system_server"
    assert ev["reboot_reason"] == "watchdog"


def test_path_is_absolute_with_relative_root(tmp_path, monkeypatch):
    """Path 无论 -d 相对/绝对，均输出完整绝对路径。"""
    _make_package(str(tmp_path), "JE", "2026-08-12-091310",
                  detail_lines=["Process: com.foo", "PID: 1"])
    monkeypatch.chdir(tmp_path)
    records = collect_problems(".")
    assert len(records) == 1
    path = records[0]["Path"]
    assert os.path.isabs(path)
    assert path.endswith("detail.txt")
    assert os.path.isfile(path)


def test_je_caused_by_am_crash_sys_android_log(tmp_path):
    """JE：无 FATAL EXCEPTION 时从 SYS_ANDROID_LOG 解析 am_crash 异常类。"""
    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "JE_2026-08-12-091310")
    inner = os.path.join(pkg, "001-2026-08-12_09-13-10")
    os.makedirs(inner, exist_ok=True)
    with open(os.path.join(inner, "SYS_ANDROID_LOG"), "w", encoding="utf-8") as f:
        f.write("I am_crash: [4262,0,com.android.settings,684441157,"
                "android.app.RemoteServiceException$CrashedByAdbException,"
                "shell-induced crash,ActivityThread.java,2712,0]\n")
    from modules.caused_by_rules import set_active_rules
    set_active_rules()
    caused = extract_caused_by("JE", pkg)
    assert caused == "android.app.RemoteServiceException$CrashedByAdbException"


def test_je_caused_by_am_crash_events_log(tmp_path):
    """JE：events.log 中 am_crash 异常类兜底。"""
    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "JE_2026-08-12-091311")
    inner = os.path.join(pkg, "001-2026-08-12_09-13-11")
    os.makedirs(inner, exist_ok=True)
    with open(os.path.join(inner, "events.log"), "w", encoding="utf-8") as f:
        f.write("am_crash: [100,0,com.foo,0,java.lang.NullPointerException,msg,Foo.java,1,0]\n")
    from modules.caused_by_rules import set_active_rules
    set_active_rules()
    caused = extract_caused_by("JE", pkg)
    assert caused == "java.lang.NullPointerException"


def test_ke_killed_by_signal_from_kernel_log(tmp_path):
    """KE：无 panic 时从 SYS_KERNEL_LOG killed by signal 弱兜底。"""
    pkg = os.path.join(str(tmp_path), VERSION, DEVICE, "KERNEL-PANIC_2026-05-24-160001")
    inner = os.path.join(pkg, "001-2026-05-24_16-00-01")
    os.makedirs(inner, exist_ok=True)
    with open(os.path.join(inner, "SYS_KERNEL_LOG"), "w", encoding="utf-8") as f:
        f.write("kernel: foo process 1234 (system_server) killed by signal 9\n")
    from modules.caused_by_rules import set_active_rules
    set_active_rules()
    caused = extract_caused_by("KE", pkg)
    assert "killed by signal" in caused


def test_reboot_dup_key_ap_watchdog_timeout_and_normal_reboot_filter(tmp_path):
    """unievent_info 重复 reboot_reason 保留主因，并区分正常重启与异常重启。"""
    unievent_raw = (
        '{"sn":"0010NX26BE009600","software_version":"MLY-LX3-16-261119V343","event_count":"2"}\n'
        '{"event_id":"103000002","event_type":"FAULT","event_level":"GENERAL","event_name":"Boot Category"}\n'
        '{"kick_datetime":"1970-01-01_00:06:02.276","event_time":362276,"reboot_reason":"unknow_reboot",'
        '"pwroff_reason":"device power down","reboot_reason":"Reboot into normal due to download finish"}\n'
        '{"kick_datetime":"2026-11-20_09:18:36.055","event_options":64,"event_time":1795137516055,'
        '"file_path":["/data/minidump/1/"],"reboot_reason":" ap_watchdog_timeout",'
        '"pwroff_reason":"device power down","reboot_reason":"Reboot due to sysdump finish"}\n'
        '{"kick_datetime":"2026-11-28_11:30:42.529","event_time":1795836642529,"reboot_reason":"normalboot",'
        '"pwroff_reason":"device power down","reboot_reason":"Reboot into normal"}\n'
        '{"kick_datetime":"2026-12-02_21:02:41.333","event_options":64,"event_time":1796216561333,'
        '"file_path":["/data/minidump/1/"],"reboot_reason":" ap_watchdog_timeout",'
        '"pwroff_reason":"device power down","reboot_reason":"Reboot due to sysdump finish"}\n'
    )
    for ts in (
        "1970-01-01-000602",
        "2026-11-20-091836",
        "2026-11-28-113042",
        "2026-12-02-210241",
    ):
        pkg = _make_package(str(tmp_path), "Reboot", ts, summary="类型: Reboot  场景: SR\n")
        with open(os.path.join(pkg, "unievent_info"), "w", encoding="utf-8") as f:
            f.write(unievent_raw)

    records = collect_problems(str(tmp_path))
    assert len(records) == 2
    assert [r["ExpTime"] for r in records] == ["2026-11-20-091836", "2026-12-02-210241"]
    for r in records:
        assert r["ExpClass"] == "SR"
        assert r["ExpType"] == "Reboot"
        assert r["Package"] == "ap_watchdog_timeout"
        assert r["CurProcess"] == "ap_watchdog_timeout"
        assert "ap_watchdog_timeout" in r["Detail"]
        assert r["CausedBy"].startswith("class:[SR]")


def test_reboot_normal_dump_report_filtered(tmp_path):
    """dump_report.txt 明确为 Reboot into normal 且无异常信号时跳过。"""
    import tarfile
    import io

    pkg = _make_package(str(tmp_path), "Reboot", "2026-11-28-113042",
                        summary="类型: Reboot  场景: SR\n")
    with tarfile.open(os.path.join(pkg, "001-2026-11-28_11-30-42.tar.gz"), "w:gz") as tf:
        data = b"-bootcause_cmdline is Reboot into normal\n"
        info = tarfile.TarInfo("001-2026-11-28_11-30-42/dump_report.txt")
        info.size = len(data)
        tf.addfile(info, io.BytesIO(data))

    records = collect_problems(str(tmp_path))
    assert records == []


def test_sr_kernel_crash_dump_report_dedup_and_distinguish(tmp_path):
    """SR kernel_crash：从 dump_report.txt 提取稳定 panic 指纹去重，不同原因不误并。"""
    import io
    import json as _json
    import tarfile
    from modules.dedup import dedup

    samples = (
        (
            "DEV1",
            "2026-12-04-161222",
            "sysrq triggered crash",
            "[<ffffffd07ba05de4>] sysdump_panic_event+0x208/0x710 [sysdump]",
            "[<ffffffd07ba04234>] get_exception_stack_info+0x11c/0x2d0 [sysdump]\n"
            "[<ffffffd08057a850>] notifier_call_chain+0x90/0x174\n",
        ),
        (
            "DEV2",
            "2026-12-04-124103",
            "sysrq triggered crash",
            "[<ffffffd07e555de4>] sysdump_panic_event+0x208/0x710 [sysdump]",
            "[<ffffffd07e554234>] get_exception_stack_info+0x11c/0x2d0 [sysdump]\n"
            "[<ffffffd080282850>] notifier_call_chain+0x90/0x174\n",
        ),
        (
            "DEV3",
            "2026-12-04-191236",
            "Unable to handle kernel NULL pointer dereference at virtual address 00000018",
            "[<ffffffd080112234>] foo_driver_probe+0x44/0x120 [foo]",
            "[<ffffffd080112234>] foo_driver_probe+0x44/0x120 [foo]\n"
            "[<ffffffd080334455>] platform_probe+0x68/0xc0\n",
        ),
    )

    for dev, ts, panic_reason, pc_sym, stack in samples:
        pkg = os.path.join(str(tmp_path), "VER1", dev, f"Reboot_{ts}")
        os.makedirs(pkg, exist_ok=True)
        with open(os.path.join(pkg, "summary.txt"), "w", encoding="utf-8") as f:
            f.write("类型: Reboot  场景: SR\n")
        with open(os.path.join(pkg, "unievent_info.json"), "w", encoding="utf-8") as f:
            _json.dump({
                "kick_datetime": ts.replace("-", "_", 2).replace("-", ":"),
                "reboot_reason": " kernel_crash",
            }, f)
        dump_txt = (
            "-reason is kernel_crash\n"
            "-bootcause_cmdline is Reboot into panic\n"
            "-exception_reboot_reason: kernel_crash\n"
            f"-exception_panic_reason:{panic_reason}\n"
            f"-exception_pc_symbol:{pc_sym}\n"
            f"-exception_stack_info:{stack}"
        ).encode("utf-8")
        with tarfile.open(os.path.join(pkg, f"001-{ts}.tar.gz"), "w:gz") as tf:
            info = tarfile.TarInfo(f"001-{ts}/dump_report.txt")
            info.size = len(dump_txt)
            tf.addfile(info, io.BytesIO(dump_txt))

    records = collect_problems(str(tmp_path))
    assert len(records) == 3
    for r in records:
        assert r["ExpClass"] == "SR"
        assert r["Package"] == "kernel_crash"
        assert r["CurProcess"] == "kernel_crash"
        assert r["CausedBy"].startswith("exception_panic_reason:")

    _before, after = dedup(records)
    assert len(after) == 2
    by_reason = {r["CausedBy"].splitlines()[0]: r for r in after}
    sysrq_row = by_reason["exception_panic_reason: sysrq triggered crash"]
    assert sysrq_row["sum"] == 2
    assert sysrq_row["DeviceCount"] == 2


def _write_sibling_jank_dumpsys(root, ts, top_component, root_component,
                                task_id="6470"):
    import tarfile
    import io

    pkg = os.path.join(root, VERSION, DEVICE, "Jank_%s" % ts)
    os.makedirs(pkg, exist_ok=True)
    dumpsys = (
        "ACTIVITY MANAGER ACTIVITIES (dumpsys activity activities)\n"
        "Display #0 (activities from top to bottom):\n"
        "  * Task{d93183 #%s type=standard A=1000:com.android.settings sz=2}\n"
        "    topResumedActivity=ActivityRecord{1 u0 %s t%s d0}\n"
        "    ResumedActivity: ActivityRecord{1 u0 %s t%s d0}\n"
        "        Hist  #1: ActivityRecord{1 u0 %s t%s d0}\n"
        "        Hist  #0: ActivityRecord{2 u0 %s t%s d0}\n"
        % (task_id, top_component, task_id, top_component, task_id,
           top_component, task_id, root_component, task_id)
    )
    with tarfile.open(os.path.join(pkg, "001-%s.tar.gz" % ts), "w:gz") as tf:
        data = dumpsys.encode()
        info = tarfile.TarInfo("001-%s/DUMPSYS_ACTIVITY" % ts)
        info.size = len(data)
        tf.addfile(info, io.BytesIO(data))
    return pkg


def test_anr_half_dump_lifecycle_fields_from_sibling_dumpsys_split_groups(tmp_path):
    """Half ANR 无 Activity 时从同时间戳配对 Jank 的 DUMPSYS_ACTIVITY 补生命周期字段。"""
    from modules.dedup import dedup

    base = str(tmp_path)
    homepage = "com.android.settings/.homepage.SettingsHomepageActivity"
    network = "com.android.settings/.Settings$NetworkProviderSettingsActivity"
    cases = (
        ("2026-11-11-181902", homepage, "6947"),
        ("2026-11-11-182432", homepage, "6947"),
        ("2026-11-12-034705", network, "6470"),
    )
    for ts, root_comp, task_id in cases:
        _write_sibling_jank_dumpsys(
            base, ts, "com.android.settings/.SubSettings", root_comp, task_id)
        _make_package(
            base, "data-app-anr", ts,
            anr_trace="Subject: Half ANR dump----- dumping pid: 10630 at 1\n"
                      "Cmd line: com.android.settings\n"
                      '"main" prio=5 tid=1 Native\n'
                      "at android.os.MessageQueue.nativePollOnce(Native method)\n")

    records = collect_problems(base, {"ylog_enrich": {"enabled": False}})
    anr = [r for r in records if r["ExpClass"] == "ANR"]
    assert len(anr) == 3
    cbs = {r["CausedBy"] for r in anr}
    assert cbs == {
        "activity=com.android.settings/.SubSettings"
        " | root=com.android.settings/.homepage.SettingsHomepageActivity",
        "activity=com.android.settings/.SubSettings"
        " | root=com.android.settings/.Settings$NetworkProviderSettingsActivity",
    }
    _before, after = dedup(anr)
    assert sorted(a["sum"] for a in after) == [1, 2]


def test_anr_lifecycle_prefers_local_dumpsys_and_omits_same_root(tmp_path):
    """包内自带 DUMPSYS_ACTIVITY 优先于配对包；根即顶层时省略 root。"""
    base = str(tmp_path)
    ts = "2026-11-11-010456"
    # 配对 Jank 给出不同根，验证本地 dump 优先
    _write_sibling_jank_dumpsys(
        base, ts, "com.android.settings/.SubSettings",
        "com.android.settings/.homepage.SettingsHomepageActivity", "6947")
    pkg = _make_package(
        base, "data-app-anr", ts,
        anr_trace="Subject: Half ANR dump----- dumping pid: 11460 at 1\n"
                  "Cmd line: com.android.settings\n"
                  '"main" prio=5 tid=1 Native\n'
                  "at android.os.MessageQueue.nativePollOnce(Native method)\n")
    vpn = "com.android.settings/.Settings$VpnSettingsActivity"
    with open(os.path.join(pkg, "DUMPSYS_ACTIVITY"), "w", encoding="utf-8") as f:
        f.write(
            "ACTIVITY MANAGER ACTIVITIES (dumpsys activity activities)\n"
            "  * Task{1 #4078 type=standard A=1000:com.android.settings sz=1}\n"
            "    topResumedActivity=ActivityRecord{1 u0 %s t4078 d0}\n"
            "        Hist  #0: ActivityRecord{1 u0 %s t4078 d0}\n" % (vpn, vpn)
        )
    records = collect_problems(base, {"ylog_enrich": {"enabled": False}})
    anr = [r for r in records if r["ExpClass"] == "ANR"]
    assert len(anr) == 1
    assert anr[0]["CausedBy"] == (
        "activity=com.android.settings/.Settings$VpnSettingsActivity")


def test_anr_weak_anchor_four_way_split_via_lifecycle_anchors(tmp_path):
    """弱锚点 half ANR：四类 Settings 页面按生命周期 activity/root 拆成 4 组；
    相似度高的 VPN vs DataUsage 不得因 main 公共后缀误并，同 root 事件仍归并。"""
    from modules.dedup import dedup

    base = str(tmp_path)
    cases = (
        ("2026-11-11-010456", "com.android.settings/.Settings$VpnSettingsActivity",
         "com.android.settings/.Settings$VpnSettingsActivity", "4078"),
        ("2026-11-11-181331", "com.android.settings/.Settings$DataUsageSummaryActivity",
         "com.android.settings/.Settings$DataUsageSummaryActivity", "6481"),
        ("2026-11-11-181902", "com.android.settings/.SubSettings",
         "com.android.settings/.homepage.SettingsHomepageActivity", "6947"),
        ("2026-11-11-182432", "com.android.settings/.SubSettings",
         "com.android.settings/.homepage.SettingsHomepageActivity", "6947"),
        ("2026-11-12-034705", "com.android.settings/.SubSettings",
         "com.android.settings/.Settings$NetworkProviderSettingsActivity", "6470"),
    )
    for ts, top_comp, root_comp, task_id in cases:
        _write_sibling_jank_dumpsys(base, ts, top_comp, root_comp, task_id)
        _make_package(
            base, "data-app-anr", ts,
            anr_trace="Subject: Half ANR dump----- dumping pid: 10630 at 1\n"
                      "Cmd line: com.android.settings\n"
                      '"main" prio=5 tid=1 Native\n'
                      "at android.os.MessageQueue.nativePollOnce(Native method)\n")

    records = collect_problems(base, {"ylog_enrich": {"enabled": False}})
    anr = [r for r in records if r["ExpClass"] == "ANR"]
    assert len(anr) == 5
    assert {r["CausedBy"] for r in anr} == {
        "activity=com.android.settings/.Settings$VpnSettingsActivity",
        "activity=com.android.settings/.Settings$DataUsageSummaryActivity",
        "activity=com.android.settings/.SubSettings"
        " | root=com.android.settings/.homepage.SettingsHomepageActivity",
        "activity=com.android.settings/.SubSettings"
        " | root=com.android.settings/.Settings$NetworkProviderSettingsActivity",
    }
    assert all("main=" not in r["CausedBy"] for r in anr)
    _before, after = dedup(anr)
    assert len(after) == 4
    assert sorted(a["sum"] for a in after) == [1, 1, 1, 2]


def test_anr_lifecycle_sibling_requires_same_timestamp(tmp_path):
    """设备目录内不同时间戳 Jank 包的 DUMPSYS_ACTIVITY 不得被当作该 ANR 的生命周期。"""
    base = str(tmp_path)
    _write_sibling_jank_dumpsys(
        base, "2026-11-11-010000", "com.android.settings/.SubSettings",
        "com.android.settings/.homepage.SettingsHomepageActivity", "6947")
    _make_package(
        base, "data-app-anr", "2026-11-11-181902",
        anr_trace="Subject: Half ANR dump----- dumping pid: 10630 at 1\n"
                  "Cmd line: com.android.settings\n"
                  '"main" prio=5 tid=1 Native\n'
                  "at android.os.MessageQueue.nativePollOnce(Native method)\n")
    records = collect_problems(base, {"ylog_enrich": {"enabled": False}})
    anr = [r for r in records if r["ExpClass"] == "ANR"]
    assert len(anr) == 1
    assert anr[0]["CausedBy"] == (
        "at android.os.MessageQueue.nativePollOnce(Native method)")


def test_je_caused_by_extracts_root_causedby_frame_and_custom_exception(tmp_path):
    """JE：优先取最后一个 Caused by 根因，并附其首个栈顶帧；自定义异常类也识别。"""
    detail = [
        "Process: com.foo",
        "java.lang.RuntimeException: top-level wrapper",
        "\tat com.foo.Top.run(Top.java:10)",
        "Caused by: vendor.acme.MyCustomException: boom",
        "\tat com.foo.Root.load(Root.java:99)",
        "\tat android.app.Activity.performCreate(Activity.java:1)",
    ]
    pkg = _make_package(str(tmp_path), "JE", "2026-08-05-100000",
                        detail_lines=detail, summary="类型: JE\n")
    caused = extract_caused_by("JE", pkg)
    assert caused == (
        "Caused by: vendor.acme.MyCustomException: boom"
        " | at=com.foo.Root.load(Root.java:99)")


def test_je_same_exception_different_frames_split_by_top_frame(tmp_path):
    """JE：同异常行但栈顶帧不同不得误并。"""
    from modules.dedup import dedup

    def make(ts, frame):
        pkg = _make_package(str(tmp_path), "JE", ts, summary="类型: JE\n")
        with open(os.path.join(pkg, "detail.txt"), "w", encoding="utf-8") as f:
            f.write("Process: com.foo\n"
                    "java.lang.NullPointerException: Attempt to invoke virtual method\n"
                    "\tat %s\n"
                    "\tat android.app.Activity.performCreate(Activity.java:1)\n" % frame)
        return pkg

    make("2026-08-05-100000", "com.foo.A.run(A.java:1)")
    make("2026-08-05-110000", "com.foo.B.run(B.java:2)")
    records = collect_problems(str(tmp_path), {"ylog_enrich": {"enabled": False}})
    assert len(records) == 2
    assert {r["CausedBy"] for r in records} == {
        "java.lang.NullPointerException: Attempt to invoke virtual method"
        " | at=com.foo.A.run(A.java:1)",
        "java.lang.NullPointerException: Attempt to invoke virtual method"
        " | at=com.foo.B.run(B.java:2)",
    }
    _before, after = dedup(records)
    assert len(after) == 2


def test_ne_top_frame_skips_blanks_and_keeps_library_and_symbol(tmp_path):
    """NE：backtrace: 后跨过空行取首条 #00 pc 帧（含库/符号），不退回 signal 弱兜底。"""
    lines = [
        "*** *** ***",
        "pid: 630, tid: 630, name: /vendor/bin/cam",
        "signal 11 (SIGSEGV), code 1",
        "backtrace:",
    ] + [""] * 6 + [
        "      #00 pc 00000000000abc12  /vendor/lib64/libA.so (foo+12)",
        "      #01 pc 00000000000def34  /vendor/lib64/libA.so (bar+8)",
    ]
    pkg = _make_package(str(tmp_path), "SYSTEM-TOMBSTONE", "2026-08-05-171914",
                        detail_lines=lines)
    caused = extract_caused_by("NE", pkg)
    assert caused == (
        "#00 pc 00000000000abc12  /vendor/lib64/libA.so (foo+12)")


def test_swt_prefers_blocked_in_over_generic_header_and_extracts_frame(tmp_path):
    """SWT：泛化 WATCHDOG 头行先出现时仍取具体 Blocked in，并附阻塞线程栈顶帧。"""
    detail = [
        "WATCHDOG KILLING SYSTEM PROCESS:",
        "Subject: Blocked in monitor com.android.server.am.AMS on monitor thread (watchdog.monitor) for 105s",
        "WATCHDOG KILLING SYSTEM PROCESS: Blocked in monitor com.android.server.am.AMS on monitor thread (watchdog.monitor) for 105s",
        '"main" prio=5 tid=1 Blocked',
        "    at com.android.server.am.AMS.awaitLocked(AMS.java:42)",
        "    at com.android.server.am.AMS.blocked(AMS.java:99)",
    ]
    pkg = _make_package(str(tmp_path), "SWT", "2026-08-12-092852",
                        detail_lines=detail, summary="类型: SWT\n")
    caused = extract_caused_by("SWT", pkg)
    assert caused == (
        "Blocked in monitor com.android.server.am.AMS on monitor thread (watchdog.monitor) for 105s"
        " | at=com.android.server.am.AMS.awaitLocked(AMS.java:42)")


def test_swt_top_frame_splits_same_blocked_detail(tmp_path):
    """SWT：同 Blocked in 阻塞详情但栈顶帧不同，CausedBy 不同且 dedup 拆组。"""
    from modules.dedup import dedup

    def make(ts, frame):
        pkg = _make_package(str(tmp_path), "SWT", ts, summary="类型: SWT\n")
        with open(os.path.join(pkg, "detail.txt"), "w", encoding="utf-8") as f:
            f.write("Subject: Blocked in monitor com.android.server.am.AMS on monitor thread (watchdog.monitor) for 105s\n"
                    '"main" prio=5 tid=1 Blocked\n'
                    "    at %s\n" % frame)
        return pkg

    make("2026-08-12-092852", "com.android.server.am.AMS.waitA(AMS.java:10)")
    make("2026-08-12-093852", "com.android.server.am.AMS.waitB(AMS.java:20)")
    records = collect_problems(str(tmp_path), {"ylog_enrich": {"enabled": False}})
    assert len(records) == 2
    assert {r["CausedBy"] for r in records} == {
        "Blocked in monitor com.android.server.am.AMS on monitor thread (watchdog.monitor) for 105s"
        " | at=com.android.server.am.AMS.waitA(AMS.java:10)",
        "Blocked in monitor com.android.server.am.AMS on monitor thread (watchdog.monitor) for 105s"
        " | at=com.android.server.am.AMS.waitB(AMS.java:20)",
    }
    _before, after = dedup(records)
    assert len(after) == 2


def test_ke_panic_prefers_kernel_panic_and_extracts_top_frame(tmp_path):
    """KE：忽略泛化 panic 头，取 Kernel panic 原因行 + PC/内核栈顶帧。"""
    detail = [
        "Reboot into panic",
        "Kernel panic - not syncing: Unable to handle kernel NULL pointer dereference at virtual address 0000000000000018",
        "CPU: 0 PID: 123 Comm: kworker",
        "PC is at foo_driver_probe+0x1c/0x120",
        "Call trace:",
        " [<ffffff8008abcd12>] foo_driver_probe+0x1c/0x120 [mymod]",
    ]
    pkg = _make_package(str(tmp_path), "KE", "2026-08-12-092852",
                        detail_lines=detail, summary="类型: KE\n")
    caused = extract_caused_by("KE", pkg)
    assert caused == (
        "Kernel panic - not syncing: Unable to handle kernel NULL pointer dereference at virtual address 0000000000000018"
        " | at=foo_driver_probe+0x1c/0x120")


def test_ke_native_hang_bracket_frame_normalized(tmp_path):
    """KE NativeHang：Call trace 首帧去绝对地址，保留符号/偏移/模块。"""
    detail = [
        "Native hang monitor trigger: system_server",
        "Call trace:",
        " [<ffffff8008abcd12>] watchdog_loop+0x20/0x100 [kernel]",
        " [<ffffff8008abcd34>] next_frame+0x11/0x40 [kernel]",
    ]
    pkg = _make_package(str(tmp_path), "KE", "2026-08-12-092900",
                        detail_lines=detail, summary="类型: KE\n")
    caused = extract_caused_by("KE", pkg)
    assert caused == (
        "Native hang monitor trigger: system_server"
        " | at=watchdog_loop+0x20/0x100 [kernel]")


def test_ke_killed_by_signal_appends_symbolic_name(tmp_path):
    """KE killed by signal：补 SIG 符号名，避免 dedup 去数字后信号号丢失。"""
    pkg = _make_package(str(tmp_path), "KE", "2026-08-12-093000")
    with open(os.path.join(pkg, "detail.txt"), "w", encoding="utf-8") as f:
        f.write("kernel: foo process 1234 (system_server) killed by signal 9\n")
    caused = extract_caused_by("KE", pkg)
    assert caused == ("kernel: foo process 1234 (system_server) "
                      "killed by signal 9 (SIGKILL)")


def test_swt_native_frame_generic_watchdog_and_subject_fallback(tmp_path):
    """SWT：native 栈帧、无 Blocked in 的泛化 WATCHDOG 头、Subject 回退分支。"""
    pkg = _make_package(str(tmp_path), "SWT", "2026-08-12-092852",
                        detail_lines=[
                            "WATCHDOG KILLING SYSTEM PROCESS:",
                            "Subject: Blocked in handler on main thread (main) for 60s",
                            "native: #00 pc 00000000000abc12 /system/lib64/libwatchdog.so (Watchdog.run+12)",
                        ])
    assert extract_caused_by("SWT", pkg) == (
        "Blocked in handler on main thread (main) for 60s"
        " | at=native: #00 pc 00000000000abc12 /system/lib64/libwatchdog.so (Watchdog.run+12)")

    pkg2 = _make_package(str(tmp_path), "SWT", "2026-08-12-093000",
                         detail_lines=["WATCHDOG KILLING SYSTEM PROCESS: no blocked detail"])
    assert extract_caused_by("SWT", pkg2) == (
        "WATCHDOG KILLING SYSTEM PROCESS: no blocked detail")

    pkg3 = _make_package(str(tmp_path), "SWT", "2026-08-12-093100",
                         detail_lines=[
                             "Subject: Searching for system_server_watchdog",
                             "    at com.foo.fallback.Frame.run(Frame.java:1)",
                         ])
    assert extract_caused_by("SWT", pkg3) == (
        "Subject: Searching for system_server_watchdog"
        " | at=com.foo.fallback.Frame.run(Frame.java:1)")


def test_ne_top_frame_fallback_nonframe_and_signal_lines(tmp_path):
    """NE：无合法 #pc 帧时保留首行兜底；无 backtrace 时 signal 行兜底。"""
    pkg = _make_package(str(tmp_path), "SYSTEM-TOMBSTONE", "2026-08-05-171914",
                        detail_lines=["backtrace:", "non-frame fallback line"])
    assert extract_caused_by("NE", pkg) == "non-frame fallback line"

    pkg2 = _make_package(str(tmp_path), "SYSTEM-TOMBSTONE", "2026-08-05-171915",
                         detail_lines=["signal 11 (SIGSEGV), code 1"])
    assert extract_caused_by("NE", pkg2) == "signal 11 (SIGSEGV), code 1"


def test_ke_frame_variants_panic_fallback_and_cause_boundary(tmp_path):
    """KE：泛化 panic 兜底、下一个 cause 截断、pc:、native #pc、Call trace 裸符号。"""
    cases = (
        ("2026-08-12-094000", [
            "boot panic noted",
            "PC is at foo+0x1/0x2",
        ], "boot panic noted | at=foo+0x1/0x2"),
        ("2026-08-12-094100", [
            "Kernel panic - not syncing: first",
            "Kernel panic - not syncing: second",
            "PC is at late+0x1/0x2",
        ], "Kernel panic - not syncing: first"),
        ("2026-08-12-094200", [
            "Kernel panic - not syncing: pc variant",
            "",
            "pc : pc_frame+0x10/0x20",
        ], "Kernel panic - not syncing: pc variant | at=pc_frame+0x10/0x20"),
        ("2026-08-12-094300", [
            "Native hang monitor trigger: system_server",
            "#00 pc 00000000000abc12 /vendor/lib64/libfoo.so (foo+12)",
        ], "Native hang monitor trigger: system_server | at=#00 pc 00000000000abc12 /vendor/lib64/libfoo.so (foo+12)"),
        ("2026-08-12-094400", [
            "Native hang monitor trigger: system_server",
            "Call trace:",
            " next_frame+0x11/0x40 [mymod]",
        ], "Native hang monitor trigger: system_server | at=next_frame+0x11/0x40 [mymod]"),
    )
    for ts, lines, expected in cases:
        pkg = _make_package(str(tmp_path), "KE", ts, detail_lines=lines)
        assert extract_caused_by("KE", pkg) == expected


def test_ke_unknown_signal_number_keeps_raw_line(tmp_path):
    pkg = _make_package(str(tmp_path), "KE", "2026-08-12-094500",
                        detail_lines=["killed by signal 99"])
    assert extract_caused_by("KE", pkg) == "killed by signal 99"
