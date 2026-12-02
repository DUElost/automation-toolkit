# -*- coding: utf-8 -*-
"""问题包汇总与去重（第二阶段主入口，输出对齐 MTK 工具）。

用法：
    python scan_result.py -d <第一阶段保存根目录> [--threshold 0.9]
    python scan_result.py -merge_files_list <org_xls清单文件> [-o <输出目录>] [--threshold 0.9]

-d 模式产物生成在 -d 目录下：
    Result_None_None_MonkeyAEE_SPRD_{时间戳}.xls        （去重后）
    Result_None_None_MonkeyAEE_SPRD_{时间戳}_org.xls    （去重前）

-merge_files_list 模式产物（默认在当前工作目录下 merge_result/{时间戳}/）：
    Result_MergeFiles.xls                              （跨主机合并去重终表）
"""

import argparse
import json
import os
import sys
from datetime import datetime

from modules.collect import collect_problems
from modules.dedup import dedup
from modules.export import export_xls
from modules.logger import TEST_LOGGER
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
    parser.add_argument(
        "-o", "--output-dir",
        dest="output_dir",
        default=None,
        help="仅用于 -merge_files_list：输出目录（默认当前工作目录下 merge_result/{时间戳}/）",
    )
    parser.add_argument("--threshold", type=float, default=None, help="去重相似度阈值（覆盖 config）")
    return parser


def main():
    parser = _build_parser()
    args = parser.parse_args()
    if args.output_dir and not args.merge_files_list:
        parser.error("-o/--output-dir 仅支持与 -merge_files_list 搭配使用")

    config = load_config()
    if args.threshold is not None:
        config["dedup"]["similarity_threshold"] = args.threshold
        TEST_LOGGER.info("去重阈值: %s" % args.threshold)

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

    records = collect_problems(data_dir, config)
    if not records:
        TEST_LOGGER.warn("未找到问题包（需 {version}/{device}/ 结构）")
        return 1

    TEST_LOGGER.info("开始去重（%d 条）" % len(records))
    before, after = dedup(records, config)
    TEST_LOGGER.info("去重完成: %d -> %d" % (len(before), len(after)))

    ts = datetime.now().strftime("%Y%m%d_%H%M%S")
    exp = config["export"]
    after_name = exp["output_after"].replace("{ts}", ts)
    before_name = exp["output_before"].replace("{ts}", ts)
    after_path = os.path.join(data_dir, after_name)
    before_path = os.path.join(data_dir, before_name)

    TEST_LOGGER.info("导出 Excel（去重后）: %s" % after_path)
    export_xls(after, after_path, config)
    TEST_LOGGER.info("导出 Excel（去重前）: %s" % before_path)
    export_xls(before, before_path, config)

    TEST_LOGGER.info("汇总: %d 条（去重前）-> %d 条（去重后）" % (len(before), len(after)))
    TEST_LOGGER.info("输出: %s" % after_path)
    TEST_LOGGER.info("      %s" % before_path)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
