import sys
import unittest
from pathlib import Path


TOOL_DIR = Path(__file__).resolve().parent.parent
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

import tinno_regression_executor as executor


class TinnoRegressionExecutorTest(unittest.TestCase):
    def test_strict_version_compare_only_applies_to_projects_from_config(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "VFFCA"},
            history={
                "status": "Resolved",
                "resolution": "完成",
                "fix_version": "MLD-LX2-16-260521V5",
                "build_version": "MLD-LX2-16-260512V2",
                "affect_project": "VFFCA",
            },
            current_version="MLD-LX2-16-260511V1",
            strict_version_project_keys=[],
        )

        self.assertEqual("RESOLVED_FIXED_WAIT_NEW_VERSION", decision.action)

    def test_vffca_strict_version_chain_decision_boundaries(self) -> None:
        history = {
            "status": "Resolved",
            "resolution": "完成",
            "fix_version": "MLD-LX2-16-260521V5",
            "build_version": "MLD-LX2-16-260512V2",
            "affect_project": "VFFCA",
        }
        cases = [
            ("MLD-LX2-16-260511V1", "MANUAL_REVIEW"),
            ("MLD-LX2-16-260512V2", "RESOLVED_FIXED_WAIT_NEW_VERSION"),
            ("MLD-LX2-16-260518V3", "RESOLVED_FIXED_WAIT_NEW_VERSION"),
            ("MLD-LX2-16-260521V5", "RESOLVED_FIXED_RECURRENCE_COMMENT"),
            ("MLD-LX2-16-260523V6", "RESOLVED_FIXED_RECURRENCE_COMMENT"),
        ]

        for current_version, expected_action in cases:
            with self.subTest(current_version=current_version):
                decision = executor.decide_action(
                    current_row={"project": "VFFCA"},
                    history=history,
                    current_version=current_version,
                    strict_version_project_keys=["VFFCA"],
                )
                self.assertEqual(expected_action, decision.action)

    def test_vffca_resolved_fixed_waits_for_new_version_when_between_build_and_fix(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "VFFCA"},
            history={
                "status": "Resolved",
                "resolution": "完成",
                "fix_version": "V552AA-16-260515V25",
                "build_version": "V552AA-16-260511V17",
                "affect_project": "VFFCA",
            },
            current_version="V552AA-16-260513V18",
            strict_version_project_keys=["VFFCA"],
        )

        self.assertEqual("RESOLVED_FIXED_WAIT_NEW_VERSION", decision.action)
        self.assertFalse(decision.manual_review)

    def test_vffca_fix_version_lx_mismatch_does_not_block_wait_new_version(self) -> None:
        """fix_version from Jira may mislabel LX2/LX3; compare vs current ignores board."""
        decision = executor.decide_action(
            current_row={"project": "VFFCA"},
            history={
                "status": "Resolved",
                "resolution": "完成",
                "fix_version": "MLD-LX2-16-260521V5",
                "build_version": "MLD-LX3-16-260512V2",
                "affect_project": "VFFCA",
            },
            current_version="MLD-LX3-16-260518V3",
            strict_version_project_keys=["VFFCA"],
        )

        self.assertEqual("RESOLVED_FIXED_WAIT_NEW_VERSION", decision.action)

    def test_compare_versions_by_date_ignores_lx_board(self) -> None:
        self.assertEqual(
            executor._compare_versions_by_date("MLD-LX2-16-260521V5", "MLD-LX3-16-260518V3"),
            1,
        )
        self.assertEqual(
            executor._compare_mld_versions(
                "MLD-LX3-16-260518V3",
                "MLD-LX2-16-260512V2",
                version_prefixes=["MLD-LX2", "MLD-LX3"],
            ),
            -1,
        )
        self.assertEqual(
            executor._compare_mld_versions(
                "MLD-NX3Carrier-16-261013V21",
                "MLD-NX2-16-261013V21",
                version_prefixes=["MLD-NX2", "MLD-NX3", "MLD-NX3Carrier"],
            ),
            -1,
        )
        self.assertEqual(
            executor._compare_versions_by_date("MLD-NX2-16-261013V21", "MLD-NX2-16-261010V9"),
            1,
        )

    def test_vffca_resolved_fixed_requires_build_version(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "VFFCA"},
            history={
                "status": "Resolved",
                "resolution": "完成",
                "fix_version": "V552AA-16-260515V25",
                "build_version": "",
                "affect_project": "VFFCA",
            },
            current_version="V552AA-16-260513V18",
            strict_version_project_keys=["VFFCA"],
        )

        self.assertEqual("MANUAL_REVIEW", decision.action)
        self.assertTrue(decision.manual_review)

    def test_vffca_resolved_fixed_requires_current_version_not_earlier_than_build(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "VFFCA"},
            history={
                "status": "Resolved",
                "resolution": "完成",
                "fix_version": "V552AA-16-260515V25",
                "build_version": "V552AA-16-260511V17",
                "affect_project": "VFFCA",
            },
            current_version="V552AA-16-260504V4",
            strict_version_project_keys=["VFFCA"],
        )

        self.assertEqual("MANUAL_REVIEW", decision.action)
        self.assertTrue(decision.manual_review)

    def test_vffca_resolved_fixed_requires_fix_version_after_build_version(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "VFFCA"},
            history={
                "status": "Resolved",
                "resolution": "完成",
                "fix_version": "V552AA-16-260511V17",
                "build_version": "V552AA-16-260511V17",
                "affect_project": "VFFCA",
            },
            current_version="V552AA-16-260513V18",
            strict_version_project_keys=["VFFCA"],
        )

        self.assertEqual("MANUAL_REVIEW", decision.action)

    def test_vffca_resolved_fixed_comments_when_current_version_reaches_fix(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "VFFCA"},
            history={
                "status": "Resolved",
                "resolution": "完成",
                "fix_version": "V552AA-16-260515V25",
                "build_version": "V552AA-16-260511V17",
                "affect_project": "VFFCA",
            },
            current_version="V552AA-16-260521V37",
            strict_version_project_keys=["VFFCA"],
        )

        self.assertEqual("RESOLVED_FIXED_RECURRENCE_COMMENT", decision.action)
        self.assertFalse(decision.manual_review)
        self.assertFalse(decision.update_jira)
        self.assertTrue(decision.comment_required)
        self.assertFalse(decision.recreate_issue)

    def test_in_progress_is_treated_as_open_like(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "VFFCA"},
            history={"status": "In Progress", "resolution": "", "fix_version": ""},
            current_version="V552AA-16-260521V37",
        )

        self.assertEqual("OPEN_LIKE_UPDATE", decision.action)
        self.assertTrue(decision.update_jira)

    def test_need_info_is_returned_to_in_progress(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "PFDCAA"},
            history={"status": "needInfo", "resolution": "", "fix_version": ""},
            current_version="P532AA_EVT_16.0_DailyBuild_userdebug_202612210001",
        )

        self.assertEqual("NEED_INFO_TO_IN_PROGRESS", decision.action)
        self.assertTrue(decision.update_jira)
        self.assertTrue(decision.comment_required)
        self.assertFalse(decision.recreate_issue)

    def test_non_strict_project_keeps_legacy_resolved_behavior(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "VCAME"},
            history={
                "status": "已解决",
                "resolution": "完成",
                "fix_version": "P2",
                "build_version": "",
                "affect_project": "VCAME",
            },
            current_version="P1",
        )

        self.assertEqual("RESOLVED_FIXED_WAIT_NEW_VERSION", decision.action)

    def test_duplicate_resolution_comments_when_current_version_is_newer_than_history_build(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "VFFCA"},
            history={
                "status": "Resolved",
                "resolution": "重复问题",
                "build_version": "MLD-LX2-16-260518V3",
                "affect_project": "VFFCA",
            },
            current_version="MLD-LX2-16-260523V6",
            strict_version_project_keys=["VFFCA"],
        )

        self.assertEqual("DUPLICATE_COMMENT", decision.action)
        self.assertFalse(decision.update_jira)
        self.assertTrue(decision.comment_required)
        self.assertFalse(decision.recreate_issue)

    def test_duplicate_resolution_compares_carrier_versions_by_date(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "PAANX"},
            history={
                "status": "Resolved",
                "resolution": "重复问题",
                "build_version": "MLD-NX3-Tigo-16-261218V178",
                "affect_project": "PAANX",
            },
            current_version="MLD-NX3-Claro-16-261222V188",
        )

        self.assertEqual("DUPLICATE_COMMENT", decision.action)

    def test_duplicate_resolution_does_not_recreate_when_current_version_not_newer_than_history_build(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "VFFCA"},
            history={
                "status": "Resolved",
                "resolution": "重复问题",
                "build_version": "MLD-LX2-16-260518V3",
                "affect_project": "VFFCA",
            },
            current_version="MLD-LX2-16-260518V3",
            strict_version_project_keys=["VFFCA"],
        )

        self.assertEqual("DUPLICATE_KEEP", decision.action)
        self.assertFalse(decision.update_jira)
        self.assertFalse(decision.comment_required)
        self.assertFalse(decision.recreate_issue)

    def test_duplicate_resolution_returns_manual_review_when_build_version_is_not_comparable(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "VFFCA"},
            history={
                "status": "Resolved",
                "resolution": "重复问题",
                "build_version": "recognizeexception",
                "affect_project": "VFFCA",
            },
            current_version="MLD-LX2-16-260523V6",
            strict_version_project_keys=["VFFCA"],
        )

        self.assertEqual("MANUAL_REVIEW", decision.action)
        self.assertTrue(decision.manual_review)
        self.assertFalse(decision.comment_required)
        self.assertFalse(decision.recreate_issue)

    def test_regression_pass_skip_when_build_version_missing_for_vffca(self) -> None:
        decision = executor.evaluate_regression_pass(
            pass_count=0,
            required_versions=2,
            current_version="V552AA-16-260521V37",
            fix_version="V552AA-16-260515V25",
            already_verified=[],
            build_version="",
            project_key="VFFCA",
            strict_version_project_keys=["VFFCA"],
        )

        self.assertEqual("REGRESSION_PASS_SKIP", decision.action)
        self.assertEqual("BUILD_VERSION_EMPTY", decision.reason)

    def test_regression_pass_skip_when_current_version_before_build_version_for_vffca(self) -> None:
        decision = executor.evaluate_regression_pass(
            pass_count=0,
            required_versions=2,
            current_version="V552AA-16-260504V4",
            fix_version="V552AA-16-260515V25",
            already_verified=[],
            build_version="V552AA-16-260511V17",
            project_key="VFFCA",
            strict_version_project_keys=["VFFCA"],
        )

        self.assertEqual("REGRESSION_PASS_SKIP", decision.action)
        self.assertEqual("CURRENT_VERSION_BEFORE_BUILD_VERSION", decision.reason)

    def test_regression_pass_close_when_vffca_version_chain_is_valid(self) -> None:
        decision = executor.evaluate_regression_pass(
            pass_count=1,
            required_versions=2,
            current_version="V552AA-16-260521V37",
            fix_version="V552AA-16-260515V25",
            already_verified=["V552AA-16-260519V22"],
            build_version="V552AA-16-260511V17",
            project_key="VFFCA",
            strict_version_project_keys=["VFFCA"],
        )

        self.assertEqual("REGRESSION_PASS_CLOSE", decision.action)
        self.assertTrue(decision.close_issue)

    def test_vffca_strict_version_chain_regression_pass_boundaries(self) -> None:
        cases = [
            ("MLD-LX2-16-260511V1", 0, [], "REGRESSION_PASS_SKIP", "CURRENT_VERSION_BEFORE_BUILD_VERSION"),
            ("MLD-LX2-16-260512V2", 0, [], "REGRESSION_PASS_SKIP", "CURRENT_VERSION_BEFORE_FIX_VERSION"),
            ("MLD-LX2-16-260518V3", 0, [], "REGRESSION_PASS_SKIP", "CURRENT_VERSION_BEFORE_FIX_VERSION"),
            ("MLD-LX2-16-260521V5", 0, [], "REGRESSION_PASS_PROGRESS", ""),
            ("MLD-LX2-16-260523V6", 1, ["MLD-LX2-16-260521V5"], "REGRESSION_PASS_CLOSE", ""),
        ]

        for current_version, pass_count, verified_versions, expected_action, expected_reason in cases:
            with self.subTest(current_version=current_version):
                decision = executor.evaluate_regression_pass(
                    pass_count=pass_count,
                    required_versions=2,
                    current_version=current_version,
                    fix_version="MLD-LX2-16-260521V5",
                    already_verified=verified_versions,
                    build_version="MLD-LX2-16-260512V2",
                    project_key="VFFCA",
                    strict_version_project_keys=["VFFCA"],
                )
                self.assertEqual(expected_action, decision.action)
                self.assertEqual(expected_reason, decision.reason)

    def test_sprd_532_project_compares_by_date_ignoring_middle_tokens(self) -> None:
        decision = executor.decide_action(
            current_row={"project": "PFDCAA"},
            history={
                "status": "Resolved",
                "resolution": "Done",
                "fix_version": "P532AA_EVT_16.0_user_202611200000",
                "affect_project": "PFDCAA",
            },
            current_version="P532AA_EVT_16.0_DailyBuild_userdebug_202611240000",
            sprd_version_project_keys=["PFDCAA"],
        )
        self.assertEqual("RESOLVED_FIXED_RECURRENCE_COMMENT", decision.action)

        pass_decision = executor.evaluate_regression_pass(
            pass_count=0,
            required_versions=2,
            current_version="P532AA_EVT_16.0_DailyBuild_userdebug_202611240000",
            fix_version="P532AA_EVT_16.0_user_202611200000",
            already_verified=[],
            project_key="PFDCAA",
            sprd_version_project_keys=["PFDCAA"],
        )
        self.assertEqual("REGRESSION_PASS_PROGRESS", pass_decision.action)

        skip_decision = executor.evaluate_regression_pass(
            pass_count=0,
            required_versions=2,
            current_version="P532AA_EVT_16.0_DailyBuild_userdebug_202611190000",
            fix_version="P532AA_EVT_16.0_user_202611200000",
            already_verified=[],
            project_key="PFDCAA",
            sprd_version_project_keys=["PFDCAA"],
        )
        self.assertEqual("REGRESSION_PASS_SKIP", skip_decision.action)
        self.assertEqual("CURRENT_VERSION_BEFORE_FIX_VERSION", skip_decision.reason)

        # 非 SPRD 项目不走 SPRD 分支，保持原默认规则
        non_sprd_decision = executor.evaluate_regression_pass(
            pass_count=0,
            required_versions=2,
            current_version="P532AA_EVT_16.0_DailyBuild_userdebug_202611240000",
            fix_version="P532AA_EVT_16.0_user_202611200000",
            already_verified=[],
            project_key="PFDFAA",
            sprd_version_project_keys=["PFDCAA"],
        )
        self.assertEqual("REGRESSION_PASS_SKIP", non_sprd_decision.action)
        self.assertEqual("CURRENT_VERSION_BEFORE_FIX_VERSION", non_sprd_decision.reason)

    def test_sprd_532_short_version_equals_dailybuild_on_same_date(self) -> None:
        short_version = "P532A-16-1221V231"
        dailybuild_version = "P532AA_EVT_16.0_DailyBuild_userdebug_202612210001"
        self.assertEqual(0, executor._compare_sprd_versions(short_version, dailybuild_version))
        self.assertEqual(0, executor._compare_sprd_versions(dailybuild_version, short_version))

        pass_decision = executor.evaluate_regression_pass(
            pass_count=0,
            required_versions=2,
            current_version=dailybuild_version,
            fix_version="P532AA_EVT_16.0_DailyBuild_user_202612201200_FLASHER",
            already_verified=[],
            build_version=short_version,
            project_key="PFDCAA",
            sprd_version_project_keys=["PFDCAA"],
        )
        self.assertEqual("REGRESSION_PASS_PROGRESS", pass_decision.action)

    def test_sprd_532_compares_short_version_by_calendar_date_only(self) -> None:
        self.assertLess(
            executor._compare_sprd_versions(
                "P532A-16-1221V231",
                "P532AA_EVT_16.0_DailyBuild_userdebug_202612220001",
            ),
            0,
        )
        self.assertGreater(
            executor._compare_sprd_versions(
                "P532A-16-1222V231",
                "P532AA_EVT_16.0_DailyBuild_userdebug_202612210001",
            ),
            0,
        )

    def test_non_sprd_project_does_not_treat_532_short_version_as_dailybuild(self) -> None:
        self.assertNotEqual(
            0,
            executor._compare_versions_by_date(
                "P532AA_EVT_16.0_DailyBuild_userdebug_202612210001",
                "P532A-16-1221V231",
            ),
        )


if __name__ == "__main__":
    unittest.main()
