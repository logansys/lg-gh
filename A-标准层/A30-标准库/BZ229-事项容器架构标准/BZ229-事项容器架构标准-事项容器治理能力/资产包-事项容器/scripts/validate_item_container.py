#!/usr/bin/env python3
"""Validate BZ229 initialization or the file-library integrity of an item container.

`init` checks the default creation-time shape. `runtime` treats owner-directed
structural changes as valid and checks file-library data consistency only.
"""

from __future__ import annotations

import argparse
import json
import re
from pathlib import Path
from typing import Any


ITEM_RE = re.compile(r"^(SX\d+)-(.+)$")
ASSET_GROUP_RE = re.compile(r"^(?P<date>\d{6})-(?P<topic>.+)$")
TABLE_HEADER = [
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
CORE_SUFFIXES = [
    "-10-主文档.md",
    "-20-需求说明.md",
    "-30-待办任务.md",
    "-40-专属标准.md",
]
MODULE_SUFFIXES = [
    "-50-文件库注册表",
    "-60-文件库导航表",
    "-70-文件库",
]
STATUSES = {"pending", "active", "missing", "superseded", "archived"}
MODES = {"init", "runtime"}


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
            if line.strip().startswith("|") and "资料组" in line and "资料对象" in line
        ),
        None,
    )
    if header_index is None:
        return [], ["registry_missing_header"]

    header = split_table_row(lines[header_index])
    errors: list[str] = []
    if header != TABLE_HEADER:
        errors.append(f"registry_header_mismatch:{header}")

    rows: list[dict[str, str]] = []
    for line in lines[header_index + 1 :]:
        if not line.strip().startswith("|"):
            break
        cells = split_table_row(line)
        if not cells or all(re.fullmatch(r":?-{3,}:?", cell or "") for cell in cells):
            continue
        if len(cells) != len(TABLE_HEADER):
            errors.append(f"registry_column_count:{len(cells)}")
            continue
        rows.append(dict(zip(TABLE_HEADER, cells)))
    return rows, errors


def display_name(value: str) -> str:
    match = re.search(r"\[([^\]]+)\]", value)
    return (match.group(1) if match else value).strip().strip("`").strip("<>")


def direct_children(group: Path) -> list[Path]:
    ignored = {".DS_Store", ".gitkeep"}
    return sorted(path for path in group.iterdir() if path.name not in ignored)


def validate(item_root: Path, mode: str = "runtime") -> dict[str, Any]:
    """Validate one item container.

    Args:
        item_root: Directory named ``SX{n}-{事项名称}``.
        mode: ``init`` checks the default creation-time skeleton. ``runtime``
            does not require that skeleton, because owner-adjusted layouts are
            valid; it checks file-library integrity when the default registry
            and library locations are present.
    """
    if mode not in MODES:
        raise ValueError(f"unsupported validation mode: {mode}")

    errors: list[str] = []
    warnings: list[str] = []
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

    item_id = item_match.group(1)
    core_files = [item_root / f"{item_root.name}{suffix}" for suffix in CORE_SUFFIXES]
    module_dirs = [item_root / f"{item_root.name}{suffix}" for suffix in MODULE_SUFFIXES]
    main_path = core_files[0]
    main_text = main_path.read_text(encoding="utf-8-sig") if main_path.is_file() else ""
    metadata = parse_frontmatter(main_text)
    exception = metadata.get("architecture_exception", "false").lower() == "true"
    approved = metadata.get("architecture_approved_by", "") == "主人"
    owner_custom = exception and approved

    if exception and not approved:
        warnings.append("architecture_exception_without_owner_approval_recorded")

    default_core = [path.name for path in core_files if path.is_file()]
    default_modules = [path.name for path in module_dirs if path.is_dir()]
    if len(default_core) < len(core_files) or len(default_modules) < len(module_dirs):
        warnings.append("non_default_or_owner_adjusted_structure_observed")

    if mode == "init":
        for path in core_files:
            if not path.is_file():
                message = f"missing_core_document:{path.name}"
                if owner_custom:
                    warnings.append(message)
                else:
                    errors.append(message)
        for path in module_dirs:
            if not path.is_dir():
                message = f"missing_module_directory:{path.name}"
                if owner_custom:
                    warnings.append(message)
                else:
                    errors.append(message)
        if "BZ229-v1" not in metadata.get("container_profile", ""):
            message = "missing_or_unknown_container_profile"
            if owner_custom:
                warnings.append("owner_authorized_custom_container")
            else:
                errors.append(message)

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

    registry_dir = module_dirs[0]
    library_dir = module_dirs[2]
    registry_path = registry_dir / f"{registry_dir.name}.md"
    rows: list[dict[str, str]] = []
    registry_present = registry_path.is_file()

    if registry_present:
        rows, row_errors = parse_registry(registry_path)
        errors.extend(row_errors)
    elif mode == "init":
        message = f"missing_registry_file:{registry_path.name}"
        if owner_custom:
            warnings.append(message)
        else:
            errors.append(message)

    keys: set[tuple[str, str]] = set()
    active_records: dict[tuple[str, str], dict[str, str]] = {}
    for row in rows:
        group_value = display_name(row["资料组"])
        object_name = display_name(row["资料对象"])
        if not group_value or not object_name:
            errors.append("registry_empty_key")
            continue
        key = (group_value, object_name)
        if key in keys:
            errors.append(f"duplicate_registry_key:{group_value}::{object_name}")
        keys.add(key)
        status = row["状态"].strip(" `")
        if status not in STATUSES:
            errors.append(f"invalid_status:{group_value}::{object_name}:{status}")
        if status == "active":
            active_records[key] = row

    discovered: set[tuple[str, str]] = set()
    if library_dir.is_dir():
        for group in sorted(path for path in library_dir.iterdir() if path.is_dir()):
            prefix = f"{item_root.name}-"
            if not group.name.startswith(prefix):
                warnings.append(f"unrecognized_library_group:{group.name}")
                continue
            group_display = group.name[len(prefix) :]
            if not ASSET_GROUP_RE.fullmatch(group_display):
                warnings.append(f"unrecognized_library_group:{group.name}")
                continue
            for child in direct_children(group):
                discovered.add((group_display, child.name))

    if discovered and not registry_present:
        errors.append(f"missing_registry_file:{registry_path.name}")

    missing_registration = sorted(discovered - set(active_records))
    missing_object = sorted(set(active_records) - discovered)
    for group, name in missing_registration:
        errors.append(f"missing_registration:{group}::{name}")
    for group, name in missing_object:
        errors.append(f"missing_object:{group}::{name}")

    return {
        "ok": not errors,
        "mode": mode,
        "item_root": str(item_root),
        "item_id": item_id,
        "container_profile": metadata.get("container_profile"),
        "architecture_exception": exception,
        "default_core_documents": len(default_core),
        "default_module_directories": len(default_modules),
        "registry_rows": len(rows),
        "active_records": len(active_records),
        "discovered_objects": len(discovered),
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
        help="init checks the default creation-time skeleton; runtime checks data integrity without enforcing a fixed shape",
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
