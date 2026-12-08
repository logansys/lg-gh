#!/usr/bin/env python3
"""Validate BZ229-v2 item containers and legacy BZ229-v1 file libraries."""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path
from typing import Any


ITEM_RE = re.compile(r"^(SX\d+)-(.+)$")
ASSET_GROUP_RE = re.compile(r"^(?P<date>\d{6})-(?P<topic>.+)$")
TABLE_HEADER_V2 = [
    "话题文件夹",
    "资料对象",
    "来源",
    "内容日期",
    "登记时间",
    "标签",
    "摘要",
    "关联章节",
    "状态",
]
TABLE_HEADER_V1 = [
    "资料组",
    "资料对象",
    "来源",
    "内容日期",
    "登记时间",
    "标签",
    "摘要",
    "关联文档",
    "状态",
]
STATUSES = {"pending", "active", "missing", "superseded", "archived"}
MODES = {"init", "runtime"}
KEY_SYNTHESIS_HEADING = re.compile(r"(?m)^##\s+(?:\d+\.\s*)?关键归纳\s*$")


def split_table_row(line: str) -> list[str]:
    body = line.strip()
    if body.startswith("|"):
        body = body[1:]
    if body.endswith("|"):
        body = body[:-1]
    cells = re.split(r"(?<!\\)\|", body)
    return [cell.strip().replace(r"\|", "|") for cell in cells]


def parse_frontmatter(text: str) -> dict[str, str]:
    if text.startswith("\ufeff"):
        text = text[1:]
    lines = text.splitlines()
    if not lines or lines[0].strip() != "---":
        return {}
    result: dict[str, str] = {}
    for line in lines[1:]:
        if line.strip() == "---":
            break
        if ":" not in line:
            continue
        key, value = line.split(":", 1)
        result[key.strip()] = value.strip().strip('"').strip("'")
    return result


def parse_registry(path: Path) -> tuple[list[dict[str, str]], list[str]]:
    text = path.read_text(encoding="utf-8-sig")
    lines = text.splitlines()
    header_index = next(
        (
            index
            for index, line in enumerate(lines)
            if line.strip().startswith("|")
            and ("话题文件夹" in line or "资料组" in line)
            and "资料对象" in line
        ),
        None,
    )
    if header_index is None:
        return [], ["registry_missing_header"]

    header = split_table_row(lines[header_index])
    expected = TABLE_HEADER_V2 if header and header[0] == "话题文件夹" else TABLE_HEADER_V1
    errors: list[str] = []
    if header != expected:
        errors.append(f"registry_header_mismatch:{header}")

    rows: list[dict[str, str]] = []
    for line in lines[header_index + 1 :]:
        if not line.strip().startswith("|"):
            break
        cells = split_table_row(line)
        if not cells or all(re.fullmatch(r":?-{3,}:?", cell or "") for cell in cells):
            continue
        if len(cells) != len(expected):
            errors.append(f"registry_column_count:{len(cells)}")
            continue
        rows.append(dict(zip(expected, cells)))
    return rows, errors


def registry_group(row: dict[str, str]) -> str:
    return display_name(row.get("话题文件夹") or row.get("资料组") or "")


def registry_related(row: dict[str, str]) -> str:
    return row.get("关联章节") or row.get("关联文档") or ""


def display_name(value: str) -> str:
    match = re.search(r"\[([^\]]+)\]", value)
    return (match.group(1) if match else value).strip().strip("`").strip("<>")


def direct_children(group: Path) -> list[Path]:
    ignored = {".DS_Store", ".gitkeep"}
    return sorted(path for path in group.iterdir() if path.name not in ignored)


def detect_profile(item_root: Path, metadata: dict[str, str]) -> str:
    profile = metadata.get("container_profile", "")
    if profile == "BZ229-v2" or (item_root / f"{item_root.name}-文件库注册表.md").is_file():
        return "v2"
    if profile == "BZ229-v1" or (item_root / f"{item_root.name}-10-主文档.md").is_file():
        return "v1"
    return "unknown"


def validate_v2(item_root: Path, mode: str, owner_custom: bool) -> tuple[list[str], list[str], dict[str, Any]]:
    errors: list[str] = []
    warnings: list[str] = []
    item_id = ITEM_RE.fullmatch(item_root.name).group(1)  # type: ignore[union-attr]

    workbench = item_root / f"{item_root.name}-事项工作台.md"
    registry = item_root / f"{item_root.name}-文件库注册表.md"
    library = item_root / f"{item_root.name}-70-文件库"

    if mode == "init" and not owner_custom:
        for path, label in (
            (workbench, "workbench"),
            (registry, "registry"),
            (library, "library"),
        ):
            expected_dir = label == "library"
            if expected_dir and not path.is_dir():
                errors.append(f"missing_v2_{label}:{path.name}")
            if not expected_dir and not path.is_file():
                errors.append(f"missing_v2_{label}:{path.name}")

    if workbench.is_file():
        workbench_text = workbench.read_text(encoding="utf-8-sig")
        metadata = parse_frontmatter(workbench_text)
        if metadata.get("container_profile") != "BZ229-v2":
            message = "missing_or_unknown_container_profile"
            (warnings if owner_custom else errors).append(message)
        if metadata.get("doc_scope") != "item":
            errors.append("workbench_doc_scope_not_item")
        if not KEY_SYNTHESIS_HEADING.search(workbench_text):
            errors.append("item_workbench_missing_key_synthesis")
    elif mode == "init" and not owner_custom:
        errors.append(f"missing_v2_workbench:{workbench.name}")

    rows: list[dict[str, str]] = []
    if registry.is_file():
        rows, row_errors = parse_registry(registry)
        errors.extend(row_errors)
    elif mode == "init" and not owner_custom:
        errors.append(f"missing_v2_registry:{registry.name}")

    keys: set[tuple[str, str]] = set()
    active_records: dict[tuple[str, str], dict[str, str]] = {}
    for row in rows:
        group = registry_group(row)
        obj = display_name(row.get("资料对象", ""))
        if not group or not obj:
            errors.append("registry_empty_key")
            continue
        key = (group, obj)
        if key in keys:
            errors.append(f"duplicate_registry_key:{group}::{obj}")
        keys.add(key)
        status = row.get("状态", "").strip(" `")
        if status not in STATUSES:
            errors.append(f"invalid_status:{group}::{obj}:{status}")
        if status == "active":
            active_records[key] = row

    discovered: set[tuple[str, str]] = set()
    topic_dirs = 0
    if library.is_dir():
        prefix = f"{item_root.name}-"
        for child in direct_children(library):
            if not child.is_dir():
                errors.append(f"library_direct_file_forbidden:{child.name}")
                continue
            topic_dirs += 1
            if not child.name.startswith(prefix):
                errors.append(f"unrecognized_library_topic:{child.name}")
                continue
            group_display = child.name[len(prefix) :]
            if not ASSET_GROUP_RE.fullmatch(group_display):
                errors.append(f"unrecognized_library_topic:{child.name}")
                continue

            topic_workbench = child / f"{child.name}-话题工作台.md"
            if not topic_workbench.is_file():
                errors.append(f"missing_topic_workbench:{child.name}")
            else:
                topic_text = topic_workbench.read_text(encoding="utf-8-sig")
                topic_meta = parse_frontmatter(topic_text)
                if topic_meta.get("container_profile") != "BZ229-v2":
                    errors.append(f"topic_workbench_profile_invalid:{child.name}")
                if topic_meta.get("doc_scope") != "topic":
                    errors.append(f"topic_workbench_scope_invalid:{child.name}")
                if topic_meta.get("parent_item") != item_id:
                    errors.append(f"topic_workbench_parent_invalid:{child.name}")
                if not KEY_SYNTHESIS_HEADING.search(topic_text):
                    errors.append(f"topic_workbench_missing_key_synthesis:{child.name}")

            for obj in direct_children(child):
                discovered.add((group_display, obj.name))

    if discovered and not registry.is_file():
        errors.append(f"missing_v2_registry:{registry.name}")

    for group, name in sorted(discovered - set(active_records)):
        errors.append(f"missing_registration:{group}::{name}")
    for group, name in sorted(set(active_records) - discovered):
        errors.append(f"missing_object:{group}::{name}")

    stats = {
        "container_profile": "BZ229-v2",
        "workbench": workbench.name if workbench.is_file() else None,
        "registry_rows": len(rows),
        "active_records": len(active_records),
        "topic_directories": topic_dirs,
        "discovered_objects": len(discovered),
    }
    return errors, warnings, stats


def validate_v1(item_root: Path, mode: str, owner_custom: bool) -> tuple[list[str], list[str], dict[str, Any]]:
    errors: list[str] = []
    warnings: list[str] = []
    core_suffixes = ["-10-主文档.md", "-20-需求说明.md", "-30-待办任务.md", "-40-专属标准.md"]
    module_suffixes = ["-50-文件库注册表", "-60-文件库导航表", "-70-文件库"]
    core_files = [item_root / f"{item_root.name}{suffix}" for suffix in core_suffixes]
    module_dirs = [item_root / f"{item_root.name}{suffix}" for suffix in module_suffixes]

    if mode == "init" and not owner_custom:
        for path in core_files:
            if not path.is_file():
                errors.append(f"missing_legacy_core_document:{path.name}")
        for path in module_dirs:
            if not path.is_dir():
                errors.append(f"missing_legacy_module_directory:{path.name}")

    registry_dir = module_dirs[0]
    library_dir = module_dirs[2]
    registry_path = registry_dir / f"{registry_dir.name}.md"
    rows: list[dict[str, str]] = []
    if registry_path.is_file():
        rows, row_errors = parse_registry(registry_path)
        errors.extend(row_errors)
    elif mode == "init" and not owner_custom:
        errors.append(f"missing_legacy_registry:{registry_path.name}")

    active_records: dict[tuple[str, str], dict[str, str]] = {}
    keys: set[tuple[str, str]] = set()
    for row in rows:
        group = registry_group(row)
        obj = display_name(row.get("资料对象", ""))
        if not group or not obj:
            errors.append("registry_empty_key")
            continue
        key = (group, obj)
        if key in keys:
            errors.append(f"duplicate_registry_key:{group}::{obj}")
        keys.add(key)
        status = row.get("状态", "").strip(" `")
        if status not in STATUSES:
            errors.append(f"invalid_status:{group}::{obj}:{status}")
        if status == "active":
            active_records[key] = row

    discovered: set[tuple[str, str]] = set()
    if library_dir.is_dir():
        for group in sorted(path for path in library_dir.iterdir() if path.is_dir()):
            prefix = f"{item_root.name}-"
            if not group.name.startswith(prefix):
                warnings.append(f"unrecognized_legacy_group:{group.name}")
                continue
            group_display = group.name[len(prefix) :]
            if not ASSET_GROUP_RE.fullmatch(group_display):
                warnings.append(f"unrecognized_legacy_group:{group.name}")
                continue
            for child in direct_children(group):
                discovered.add((group_display, child.name))

    if discovered and not registry_path.is_file():
        errors.append(f"missing_legacy_registry:{registry_path.name}")
    for group, name in sorted(discovered - set(active_records)):
        errors.append(f"missing_registration:{group}::{name}")
    for group, name in sorted(set(active_records) - discovered):
        errors.append(f"missing_object:{group}::{name}")

    stats = {
        "container_profile": "BZ229-v1",
        "default_core_documents": sum(path.is_file() for path in core_files),
        "default_module_directories": sum(path.is_dir() for path in module_dirs),
        "registry_rows": len(rows),
        "active_records": len(active_records),
        "discovered_objects": len(discovered),
    }
    return errors, warnings, stats


def validate(item_root: Path, mode: str = "runtime") -> dict[str, Any]:
    if mode not in MODES:
        raise ValueError(f"unsupported validation mode: {mode}")

    item_root = item_root.resolve()
    item_match = ITEM_RE.fullmatch(item_root.name)
    if not item_match or not item_root.is_dir():
        return {
            "ok": False,
            "mode": mode,
            "item_root": str(item_root),
            "errors": ["invalid_item_directory"],
            "warnings": [],
        }

    profile = detect_profile(item_root, {})
    metadata: dict[str, str] = {}
    v2_workbench = item_root / f"{item_root.name}-事项工作台.md"
    v1_workbench = item_root / f"{item_root.name}-10-主文档.md"
    source = v2_workbench if v2_workbench.is_file() else v1_workbench
    if source.is_file():
        metadata = parse_frontmatter(source.read_text(encoding="utf-8-sig"))
        profile = detect_profile(item_root, metadata)

    exception = metadata.get("architecture_exception", "false").lower() == "true"
    approved = metadata.get("architecture_approved_by", "") == "主人"
    owner_custom = exception and approved

    errors: list[str] = []
    warnings: list[str] = []
    if exception and not approved:
        warnings.append("architecture_exception_without_owner_approval_recorded")
    if owner_custom:
        warnings.append("owner_authorized_custom_container")

    item_id = item_match.group(1)
    for path in item_root.iterdir():
        if path.name == "AGENTS.md":
            continue
        nested = re.match(r"^(SX\d+)-", path.name)
        if nested and nested.group(1) != item_id:
            message = f"nested_sx_number:{path.name}"
            if mode == "init" and not owner_custom:
                errors.append(message)
            else:
                warnings.append(message)

    if mode == "init" and profile == "unknown" and not owner_custom:
        errors.append("missing_or_unknown_container_profile")

    stats: dict[str, Any] = {}
    if profile == "v2":
        sub_errors, sub_warnings, stats = validate_v2(item_root, mode, owner_custom)
        errors.extend(sub_errors)
        warnings.extend(sub_warnings)
    elif profile == "v1":
        sub_errors, sub_warnings, stats = validate_v1(item_root, mode, owner_custom)
        errors.extend(sub_errors)
        warnings.extend(sub_warnings)
    elif mode == "runtime":
        warnings.append("unrecognized_container_structure")

    return {
        "ok": not errors,
        "mode": mode,
        "item_root": str(item_root),
        "item_id": item_id,
        "structure_profile": profile,
        "architecture_exception": exception,
        **stats,
        "errors": sorted(set(errors)),
        "warnings": sorted(set(warnings)),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--item-root", required=True, type=Path)
    parser.add_argument(
        "--mode",
        choices=sorted(MODES),
        default="runtime",
        help="init checks BZ229-v2 creation shape; runtime validates data integrity for v2 or legacy v1",
    )
    parser.add_argument("--json", action="store_true", help="emit JSON")
    args = parser.parse_args()

    result = validate(args.item_root, mode=args.mode)
    if args.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        print(f"{'PASS' if result['ok'] else 'FAIL'} [{result['mode']}] {result['item_root']}")
        for error in result["errors"]:
            print(f"ERROR {error}")
        for warning in result["warnings"]:
            print(f"WARN  {warning}")
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
