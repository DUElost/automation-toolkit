# -*- coding: utf-8 -*-
"""问题包汇总与去重（第二阶段主入口，输出对齐 MTK 工具）。

用法：
    python scan_result.py -d <第一阶段保存根目录> [--threshold 0.9] [--allow-empty]
    python scan_result.py -merge_files_list <org_xls清单文件> [-o <输出目录>] [--threshold 0.9]
    python scan_result.py -match_issues <request.json> -o <result.json> [--threshold 0.9]

-d 模式产物生成在 -d 目录下：
    Result_None_None_MonkeyAEE_SPRD_{时间戳}.xls          （去重后）
    Result_None_None_MonkeyAEE_SPRD_{时间戳}_org.xls      （去重前）
    Result_None_None_MonkeyAEE_SPRD_{时间戳}_members.json （成员关系 sidecar）
    Result_None_None_MonkeyAEE_SPRD_{时间戳}_summary.json （结构化扫描计数）

-merge_files_list 模式产物（默认在当前工作目录下 merge_result/{时间戳}/）：
    Result_MergeFiles.xls                                （跨主机合并去重终表）
    Result_MergeFiles_members.json                       （成员关系 sidecar）

-match_issues 模式产物：
    <result.json>                                        （stp.issue_match_result 1.0）
"""

import argparse
import json
import os
import sys
from datetime import datetime

from modules.collect import collect_problems_with_stats
from modules.dedup import DEFAULT_THRESHOLD, UnisocMembershipTrace, dedup_with_trace
from modules.export import export_xls
from modules.logger import TEST_LOGGER
from modules.match_cli import run_cli_files
from modules.membership import (
    build_meta,
    build_sidecar,
    build_summary,
    members_path_for,
    now_iso,
    report_entry,
    summary_path_for,
    write_sidecar,
)
from modules.merge import MergeInputError, merge_org_files

CONFIG_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "config.json")


def load_config():
    with open(CONFIG_PATH, encoding="utf-8") as f:
        return json.load(f)


def _build_parser():
    parser = argparse.ArgumentParser(description="问题包汇总与去重（第二阶段）")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument(
        "-d", "--dir",
        help="第一阶段保存根目录（含 {version}/{device}/；产物也生成在此）",
    )
    mode.add_argument(
        "-merge_files_list", "--merge-files-list",
        dest="merge_files_list",
        metavar="LISTFILE",
        help="UTF-8 清单文件路径（一行一个 *_org.xls 路径，忽略空行），合并去重为终表",
    )
    mode.add_argument(
        "-match_issues", "--match-issues",
        dest="match_issues",
        metavar="INPUT_JSON",
        help="stp.issue_match_request JSON 路径，对已有问题代表做只读归并匹配（需配合 -o）",
    )
    parser.add_argument(
        "-o", "--output-dir", "--output",
        dest="output_dir",
        default=None,
        help="-merge_files_list：输出目录；-match_issues：输出 JSON 文件路径",
    )
    parser.add_argument(
        "-threshold", "--threshold",
        dest="threshold",
        type=float,
        default=None,
        help="去重相似度阈值（覆盖 config，范围 (0, 1]）",
    )
    parser.add_argument(
        "--allow-empty",
        action="store_true",
        default=False,
        help="仅用于 -d：无问题包时退出 0 并输出结构化空结果证明（*_members.json + *_summary.json）",
    )
    return parser


def main(argv=None):
    parser = _build_parser()
    args = parser.parse_args(argv)
    if args.output_dir and args.dir:
        parser.error("-o/--output-dir 仅支持与 -merge_files_list 或 -match_issues 搭配使用")
    if args.allow_empty and not args.dir:
        parser.error("--allow-empty 仅支持与 -d/--dir 搭配使用")

    config = load_config()
    if args.threshold is not None:
        config["dedup"]["similarity_threshold"] = args.threshold
        TEST_LOGGER.info("去重阈值: %s" % args.threshold)
    threshold = config.get("dedup", {}).get("similarity_threshold", DEFAULT_THRESHOLD)

    if args.match_issues:
        return run_cli_files(args.match_issues, args.output_dir, threshold=threshold)

    if args.merge_files_list:
        list_path = os.path.abspath(args.merge_files_list)
        TEST_LOGGER.info("跨主机 org 表合并开始")
        TEST_LOGGER.info("清单文件: %s" % list_path)
        try:
            before_cnt, after_cnt, out_path = merge_org_files(
                list_path, output_dir=args.output_dir, config=config
            )
        except MergeInputError as exc:
            TEST_LOGGER.error(str(exc))
            print("ERROR: %s" % exc, file=sys.stderr)
            return 1
        TEST_LOGGER.info("汇总: %d 条（合并前）-> %d 条（去重后）" % (before_cnt, after_cnt))
        TEST_LOGGER.info("输出: %s" % out_path)
        return 0

    data_dir = os.path.abspath(args.dir)
    TEST_LOGGER.info("第二阶段汇总开始")
    TEST_LOGGER.info("输入目录: %s" % data_dir)

    started_at = now_iso()
    records, collect_stats = collect_problems_with_stats(data_dir, config)
    ts = datetime.now().strftime("%Y%m%d_%H%M%S")
    exp = config["export"]
    after_name = exp["output_after"].replace("{ts}", ts)
    before_name = exp["output_before"].replace("{ts}", ts)
    after_path = os.path.join(data_dir, after_name)
    before_path = os.path.join(data_dir, before_name)

    if not records:
        if not args.allow_empty:
            TEST_LOGGER.warn("未找到问题包（需 {version}/{device}/ 结构）")
            return 1
        meta = build_meta(
            threshold,
            config={"similarity_threshold": threshold},
            run={
                "mode": "dir",
                "input_dir": data_dir,
                "started_at": started_at,
                "finished_at": now_iso(),
                "empty_result": True,
            },
            reports={"org_xls": None, "final_xls": None},
        )
        sidecar = build_sidecar(
            [], [], UnisocMembershipTrace(threshold), meta, final_written=False
        )
        summary = build_summary(
            org_count=0,
            final_count=0,
            scanned_packages=collect_stats["scanned_packages"],
            filtered_normal_reboots=collect_stats["filtered_normal_reboots"],
            meta=meta,
        )
        members_path = members_path_for(before_path)
        summary_path = summary_path_for(before_path)
        write_sidecar(members_path, sidecar)
        write_sidecar(summary_path, summary)
        TEST_LOGGER.info("无问题包（--allow-empty）：已写出空结果证明 %s" % members_path)
        return 0

    TEST_LOGGER.info("开始去重（%d 条）" % len(records))
    before, after, trace = dedup_with_trace(records, config)
    TEST_LOGGER.info("去重完成: %d -> %d" % (len(before), len(after)))

    TEST_LOGGER.info("导出 Excel（去重后）: %s" % after_path)
    export_xls(after, after_path, config)
    TEST_LOGGER.info("导出 Excel（去重前）: %s" % before_path)
    export_xls(before, before_path, config)

    meta = build_meta(
        threshold,
        config={"similarity_threshold": threshold},
        run={
            "mode": "dir",
            "input_dir": data_dir,
            "started_at": started_at,
            "finished_at": now_iso(),
            "empty_result": False,
        },
        reports={
            "org_xls": report_entry(before_path, len(before)),
            "final_xls": report_entry(after_path, len(after)),
        },
    )
    sidecar = build_sidecar(before, after, trace, meta, final_written=True)
    summary = build_summary(
        org_count=len(before),
        final_count=len(after),
        scanned_packages=collect_stats["scanned_packages"],
        filtered_normal_reboots=collect_stats["filtered_normal_reboots"],
        meta=meta,
    )
    members_path = members_path_for(before_path)
    summary_path = summary_path_for(before_path)
    write_sidecar(members_path, sidecar)
    write_sidecar(summary_path, summary)

    TEST_LOGGER.info("汇总: %d 条（去重前）-> %d 条（去重后）" % (len(before), len(after)))
    TEST_LOGGER.info("输出: %s" % after_path)
    TEST_LOGGER.info("      %s" % before_path)
    TEST_LOGGER.info("      %s" % members_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
