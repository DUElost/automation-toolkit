from __future__ import annotations

import re
from difflib import SequenceMatcher
from typing import Any, Dict, Sequence

from tinno_batch_jira_common import clean_cell_value
from tinno_regression_models import EXPECTED_REQUIRED_EXACT_FIELDS

_LINE_NUMBER_RE = re.compile(r":\d+")
_ADDRESS_RE = re.compile(r"0x[0-9a-fA-F]+")
_WHITESPACE_RE = re.compile(r"\s+")
_EXP_TYPE_LINE_RE = re.compile(r"^\s*\*ExpType:\*", flags=re.IGNORECASE)
# 新格式报错原因：旧格式原文 + " | key=value" 后缀，如 " | at=..."、" | id=... | component=..."
_CAUSE_SUFFIX_RE = re.compile(r"\s+\|\s+(?:at|id|component|root)=")
_LEGACY_CAUSE_LIMIT = 200


def normalize_caused_by(text: str) -> str:
    text = str(clean_cell_value(text) or "").strip()
    if not text:
        return ""

    text = _ADDRESS_RE.sub("", text)
    text = _LINE_NUMBER_RE.sub("", text)
    text = _WHITESPACE_RE.sub(" ", text)
    return text.strip()


def _normalized_text(value: Any) -> str:
    return str(clean_cell_value(value) or "").strip()


def _environment_without_exp_type(value: Any) -> str:
    lines = _normalized_text(value).splitlines()
    return "\n".join(line for line in lines if not _EXP_TYPE_LINE_RE.match(line)).strip()


def _align_caused_by_formats(current: str, history: str) -> tuple[str, str]:
    """新旧格式混比时只取旧格式原文；两边都是新格式时保留后缀。"""
    current_suffix = _CAUSE_SUFFIX_RE.search(current)
    history_suffix = _CAUSE_SUFFIX_RE.search(history)
    if bool(current_suffix) == bool(history_suffix):
        return current, history
    if current_suffix:
        new_base, legacy = current[: current_suffix.start()].strip(), history
    else:
        new_base, legacy = history[: history_suffix.start()].strip(), current
    if len(legacy) == _LEGACY_CAUSE_LIMIT and len(new_base) > _LEGACY_CAUSE_LIMIT:
        new_base = new_base[:_LEGACY_CAUSE_LIMIT]
    return (new_base, legacy) if current_suffix else (legacy, new_base)


def is_strong_match(
    current: Dict[str, Any],
    history: Dict[str, Any],
    cause_threshold: float,
    exact_fields: Sequence[str] = EXPECTED_REQUIRED_EXACT_FIELDS,
) -> bool:
    for field_name in exact_fields:
        normalize = _environment_without_exp_type if field_name == "environment" else _normalized_text
        if normalize(current.get(field_name)) != normalize(history.get(field_name)):
            return False

    try:
        similarity_threshold = float(cause_threshold)
    except (TypeError, ValueError):
        similarity_threshold = 0.9

    current_raw, history_raw = _align_caused_by_formats(
        _normalized_text(current.get("caused_by", "")),
        _normalized_text(history.get("caused_by", "")),
    )
    current_caused_by = normalize_caused_by(current_raw)
    history_caused_by = normalize_caused_by(history_raw)
    if not current_caused_by or not history_caused_by:
        return False
    similarity = SequenceMatcher(None, current_caused_by, history_caused_by).ratio()
    return similarity >= similarity_threshold
