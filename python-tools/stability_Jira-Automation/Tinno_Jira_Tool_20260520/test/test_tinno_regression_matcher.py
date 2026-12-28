import sys
import unittest
from pathlib import Path


TOOL_DIR = Path(__file__).resolve().parent.parent
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

from tinno_regression_matcher import is_strong_match


def _row(caused_by, exp_type="NE", package="com.android.systemui", exp_class="NE"):
    return {
        "affect_project": "PFDCAA",
        "environment": (
            f"*Package:* ['{package}']\n"
            f"*ExpClass:* {exp_class}\n"
            f"*ExpType:* {exp_type}\n"
            f"*CurProcess:* ['{package}']"
        ),
        "exp_class": exp_class,
        "caused_by": caused_by,
    }


class TinnoRegressionMatcherTest(unittest.TestCase):
    def test_environment_match_ignores_exp_type(self) -> None:
        cause = "#00 pc 00000000000729fc  /apex/com.android.runtime/lib64/bionic/libc.so (abort+156)"
        self.assertTrue(is_strong_match(_row(cause, "NE"), _row(cause, "native_crash"), 0.9))

    def test_environment_match_still_requires_same_package(self) -> None:
        cause = "#00 pc 00000000000729fc  /apex/com.android.runtime/lib64/bionic/libc.so (abort+156)"
        self.assertFalse(
            is_strong_match(_row(cause, "NE"), _row(cause, "native_crash", package="zygote64"), 0.9)
        )

    def test_new_je_cause_matches_legacy_cause(self) -> None:
        legacy = "java.lang.NullPointerException: Attempt to invoke virtual method 'int android.view.ViewGroup.getVisibility()' on a null object reference"
        new = legacy + " | at=com.android.launcher3.uioverrides.states.QuickstepAtomicAnimationFactory.prepareForAtomicAnimation(QuickstepAtomicAnimationFactory.java:164)"
        current = _row(new, "JE", "com.android.launcher3", "JE")
        history = _row(legacy, "system_app_crash", "com.android.launcher3", "JE")
        self.assertTrue(is_strong_match(current, history, 0.9))
        self.assertTrue(is_strong_match(history, current, 0.9))

    def test_new_jank_cause_matches_legacy_cause(self) -> None:
        new = "focus timeout | id=102200004 | component=com.android.dialer/.calldetails.OldCallDetailsActivity | root=com.android.dialer/.main.impl.MainActivity"
        self.assertTrue(
            is_strong_match(
                _row(new, "Jank", "com.android.dialer", "Jank"),
                _row("focus timeout", "Jank", "com.android.dialer", "Jank"),
                0.9,
            )
        )

    def test_new_format_causes_keep_their_suffixes(self) -> None:
        first = "focus timeout | id=102200004 | component=com.android.dialer/.main.impl.MainActivity"
        second = "focus timeout | id=102200004 | component=com.android.dialer/.app.calllog.CallLogActivity"
        self.assertFalse(
            is_strong_match(
                _row(first, "Jank", "com.android.dialer", "Jank"),
                _row(second, "Jank", "com.android.dialer", "Jank"),
                0.9,
            )
        )

    def test_new_cause_aligns_with_truncated_legacy_cause(self) -> None:
        base = "java.lang.IllegalStateException: " + "abcdefghijklmnopqrstuvwxyz" * 12
        legacy = base[:200]
        new = base + " | at=com.example.Foo.bar(Foo.java:12)"
        self.assertTrue(
            is_strong_match(_row(new, "JE", "com.example", "JE"), _row(legacy, "JE", "com.example", "JE"), 0.9)
        )

    def test_different_base_cause_does_not_match(self) -> None:
        new = "java.lang.NullPointerException: missing view | at=com.example.Foo.bar(Foo.java:12)"
        legacy = "android.os.DeadObjectException: Transaction failed on small parcel"
        self.assertFalse(
            is_strong_match(_row(new, "JE", "com.example", "JE"), _row(legacy, "JE", "com.example", "JE"), 0.9)
        )


if __name__ == "__main__":
    unittest.main()
