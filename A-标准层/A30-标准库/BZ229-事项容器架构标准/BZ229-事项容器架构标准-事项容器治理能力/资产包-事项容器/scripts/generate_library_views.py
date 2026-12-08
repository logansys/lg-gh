#!/usr/bin/env python3
"""Generate optional BZ229 file-library views from a v2 or legacy v1 registry."""

from __future__ import annotations

import argparse
import json
import os
import re
from collections import defaultdict
from pathlib import Path

from validate_item_container import display_name, parse_registry


VIEWS = {
    "按业务主题": "业务主题",
    "按资料类型": "资料类型",
    "按来源": "来源",
    "按时间": "内容日期",
    "按状态": "状态",
}


def tags_from(cell: str) -> list[str]:
    return [tag.lstrip("#") for tag in re.findall(r"#[^\s|]+", cell)]


def facet_value(row: dict[str, str], facet: str) -> list[str]:
    if facet == "来源":
        return [display_name(row["来源"]) or "unknown"]
    if facet == "内容日期":
        return [row["内容日期"].strip("`") or "unknown"]
    if facet == "状态":
        return [row["状态"].strip("`") or "unknown"]
    prefix = "业务域/" if facet == "业务主题" else "资料类型/"
    values = [tag.split("/", 1)[1] for tag in tags_from(row["标签"]) if tag.startswith(prefix)]
    if not values and facet == "资料类型":
        object_name = display_name(row["资料对象"])
        suffix = Path(object_name).suffix.lstrip(".").upper()
        values = [suffix or "文件夹"]
    return values or ["未分类"]


def bullet(row: dict[str, str], item_root: Path, view_dir: Path) -> str:
    group = display_name(row.get("话题文件夹") or row.get("资料组") or "")
    obj = display_name(row["资料对象"])
    target = item_root / f"{item_root.name}-70-文件库" / f"{item_root.name}-{group}" / obj
    relative = Path(os.path.relpath(target, start=view_dir.parent))
    source = display_name(row["来源"]) or "未提供"
    summary = row["摘要"].strip() or "无摘要"
    related = (row.get("关联章节") or row.get("关联文档") or "").strip() or "未关联"
    status = row["状态"].strip("`") or "unknown"
    return f"- [{obj}](<{relative.as_posix()}>) · {source} · {row['内容日期']} · {status} · {summary} · 关联 {related}"


def write_view(
    path: Path,
    title: str,
    rows: list[dict[str, str]],
    facet: str,
    item_root: Path,
    registry_label: str,
) -> None:
    grouped: dict[str, list[dict[str, str]]] = defaultdict(list)
    for row in rows:
        if row["状态"].strip("`") not in {"active", "pending"}:
            continue
        for value in facet_value(row, facet):
            grouped[value].append(row)

    lines = [
        f"# {title}",
        "",
        f"> 自动生成，请勿手工维护。事实源为 `{registry_label}`。",
        "",
    ]
    if not grouped:
        lines.append("暂无资料。")
    for value in sorted(grouped):
        lines.extend([f"## {value}", ""])
        for row in sorted(grouped[value], key=lambda item: (item["内容日期"], item["资料对象"])):
            lines.append(bullet(row, item_root, path))
        lines.append("")
    path.write_text("\ufeff" + "\n".join(lines), encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--item-root", required=True, type=Path)
    parser.add_argument("--output-dir", type=Path)
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()

    item_root = args.item_root.resolve()
    compact_registry = item_root / f"{item_root.name}-文件库注册表.md"
    legacy_registry = (
        item_root
        / f"{item_root.name}-50-文件库注册表"
        / f"{item_root.name}-50-文件库注册表.md"
    )
    registry_path = compact_registry if compact_registry.is_file() else legacy_registry
    if not registry_path.is_file():
        raise SystemExit(f"BLOCKED: registry not found: {registry_path}")
    rows, errors = parse_registry(registry_path)
    if errors:
        raise SystemExit("BLOCKED: " + "; ".join(errors))

    if args.output_dir is not None:
        output_dir = args.output_dir.resolve()
    elif registry_path == legacy_registry:
        output_dir = (item_root / f"{item_root.name}-60-文件库导航表").resolve()
    else:
        raise SystemExit(
            "BLOCKED: BZ229-v2 does not embed a navigation directory; "
            "pass --output-dir for an optional external view"
        )
    output_dir.mkdir(parents=True, exist_ok=True)
    registry_label = (
        "根级文件库注册表" if registry_path == compact_registry else "50-文件库注册表"
    )
    outputs = []
    for suffix, facet in VIEWS.items():
        path = output_dir / f"{item_root.name}-60-{suffix}.md"
        write_view(
            path,
            f"{item_root.name}-60-{suffix}",
            rows,
            facet,
            item_root,
            registry_label,
        )
        outputs.append(str(path))

    index_path = output_dir / f"{item_root.name}-60-文件库导航.md"
    index_lines = [
        f"# {item_root.name}-60-文件库导航",
        "",
        "> 自动生成，请勿手工维护。",
        "",
    ]
    for suffix in VIEWS:
        index_lines.append(f"- [{suffix}](<{item_root.name}-60-{suffix}.md>)")
    index_lines.append("")
    index_path.write_text("\ufeff" + "\n".join(index_lines), encoding="utf-8")
    outputs.insert(0, str(index_path))

    result = {
        "item_root": str(item_root),
        "registry": str(registry_path),
        "rows": len(rows),
        "outputs": outputs,
    }
    if args.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
