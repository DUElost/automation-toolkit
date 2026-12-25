# -*- coding: utf-8 -*-
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from bpm_login import is_bpm_notice_overlay_text


def test_notice_overlay_matches_tinno_popup_hint():
    assert is_bpm_notice_overlay_text("点击图片查看详情，或向下滚动继续查看") is True
    assert is_bpm_notice_overlay_text("TINNO 天珑\n2027 年全面预算启动通知") is False
    assert is_bpm_notice_overlay_text("审计通知书") is True


def test_notice_overlay_ignores_timesheet_windows():
    assert is_bpm_notice_overlay_text("工时提报项目选择器 项目编号") is False
    assert is_bpm_notice_overlay_text("项目成员工时提报") is False
    assert is_bpm_notice_overlay_text("加班餐预订流程") is False
