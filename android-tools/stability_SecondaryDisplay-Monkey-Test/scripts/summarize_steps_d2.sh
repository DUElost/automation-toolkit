#!/usr/bin/env bash
# 离线汇总 steps.jsonl（可选 coverage.json）：按页停留/有效率/动作饱和状态 + 最近 N 步轨迹
# 用法: ./scripts/summarize_steps_d2.sh --steps=FILE [--coverage=FILE] [--out=FILE] [--format=json|text] [--limit=N]
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"
# shellcheck source=../tools/toolchain.sh
source "$ROOT/tools/toolchain.sh"
ARGS="$*"
if [ -z "${JAVAC:-}" ] || [ -z "${JAVA:-}" ]; then
  echo "缺少 JDK（JAVAC/JAVA）" >&2
  exit 1
fi
CLASSES="$(mktemp -d "${TMPDIR:-/tmp}/controlmonkey_steps.XXXXXX")"
cleanup() { rm -rf "$CLASSES"; }
trap cleanup EXIT
"$JAVAC" -d "$CLASSES" \
  "$ROOT/src/java/controlmonkey/Json.java" \
  "$ROOT/src/java/controlmonkey/StepAnalyzer.java" \
  "$ROOT/src/java/controlmonkey/StepSummaryCli.java"
# shellcheck disable=SC2086
"$JAVA" -cp "$CLASSES" controlmonkey.StepSummaryCli $ARGS
