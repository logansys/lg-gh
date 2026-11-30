#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
plan-session-dedup.py
=====================
会话存档「去重预检」工具（**只读**，不移动/删除任何文件）。

定位：
  2026-09-22 统一 frontmatter Schema 后，库外会话归档出现三代命名并存
  （日期前缀版 / AI 关键词版 / 纯会话 ID 版），同一场会话存在多份副本。
  依据外部成熟做法（Single-Instance Storage 的对象级去重 + ISO 15489
  的生命周期处置），同一 SessionId 只应保留一份投影；陈旧副本应移入隔离区
  而非直接删除。本工具产出待处置清单，供主人确认后执行。

用法：
  python plan-session-dedup.py --session-root DIR [--outdir DIR]
                               [--write-report] [--csv PATH]

分组键（会话身份）优先级：
  1) frontmatter.source_thread_id
  2) frontmatter.session_id 中的 UUID
  3) 文件名中的 UUID
  4) 无身份键 → 单独归类（早期手写记录）
"""

import argparse
import csv
import io
import os
import re
import sys
from collections import defaultdict
from datetime import datetime, timedelta, timezone
from pathlib import Path

BJ = timezone(timedelta(hours=8))
UUID_RE = re.compile(r"[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-"
                     r"[0-9a-fA-F]{4}-[0-9a-fA-F]{12}")
SCHEMA_MARK = "session-archive/1.0"
EXEMPT_NAMES = {"2026-07-22-current-codex-jsonl.md"}


def parse_frontmatter(path):
    with open(path, "r", encoding="utf-8-sig", errors="replace") as fh:
        lines = fh.read().split("\n")
    if not lines or lines[0].strip() != "---":
        return None
    fields = {}
    for line in lines[1:]:
        if line.strip() == "---":
            return fields
        if ":" in line:
            k, _, v = line.partition(":")
            fields[k.strip()] = v.strip().strip('"').strip("'")
    return fields


def session_key(name, fields):
    if fields:
        tid = fields.get("source_thread_id") or ""
        if UUID_RE.fullmatch(tid.strip()):
            return tid.strip().lower(), "frontmatter.thread"
        sid = fields.get("session_id") or ""
        m = UUID_RE.search(sid)
        if m:
            return m.group(0).lower(), "frontmatter.session"
    m = UUID_RE.search(name)
    if m:
        return m.group(0).lower(), "filename.uuid"
    return None, "none"


def generation(name):
    stem = name[:-3]
    if UUID_RE.search(stem):
        suffix = stem[UUID_RE.search(stem).end():]
        if suffix.startswith("-") and suffix.strip("-"):
            return "二代·AI关键词"
        return "三代·纯会话ID"
    if re.match(r"^\d{4}-\d{2}-\d{2}-", stem):
        return "一代·日期前缀"
    return "早期·手写"


def main():
    ap = argparse.ArgumentParser(description="会话存档去重预检（只读）")
    ap.add_argument("--session-root", required=True, help="Logan 库外会话归档根目录")
    ap.add_argument("--outdir", default=None, help="报告输出目录，仅 --write-report 时需要")
    ap.add_argument("--write-report", action="store_true")
    ap.add_argument("--csv", default=None)
    args = ap.parse_args()
    if "H-会话层" in Path(args.session_root).parts:
        raise SystemExit("H-会话层 is retired; use an external session archive root")
    if args.write_report and not args.outdir:
        raise SystemExit("--outdir is required with --write-report")

    root = args.session_root
    groups = defaultdict(list)
    orphans = []
    exempt = []
    total = 0
    for cur, dirs, files in os.walk(root):
        dirs[:] = [d for d in dirs if "历史版本" not in d and not d.startswith("98-")]
        for name in sorted(files):
            if not name.lower().endswith(".md"):
                continue
            total += 1
            path = os.path.join(cur, name)
            rel = os.path.relpath(path, root).replace("\\", "/")
            fields = parse_frontmatter(path) or {}
            if name in EXEMPT_NAMES:
                exempt.append(rel)
                continue
            key, how = session_key(name, fields)
            rec = {
                "path": rel,
                "dir": os.path.relpath(cur, root).replace("\\", "/"),
                "name": name,
                "gen": generation(name),
                "size_kb": round(os.path.getsize(path) / 1024, 1),
                "mtime": datetime.fromtimestamp(os.path.getmtime(path), BJ).strftime("%Y-%m-%d %H:%M"),
                "schema": "OK" if fields.get("schema_version") == SCHEMA_MARK else "旧",
                "msg": fields.get("message_count", ""),
                "key_how": how,
            }
            if key:
                groups[key].append(rec)
            else:
                orphans.append(rec)

    multi = {k: v for k, v in groups.items() if len(v) > 1}
    single = {k: v for k, v in groups.items() if len(v) == 1}
    dup_files = sum(len(v) - 1 for v in multi.values())

    print("库外会话归档去重预检（只读）")
    print("  MD 总数            : %d" % total)
    print("  有身份键的会话数    : %d" % len(groups))
    print("  ├ 多副本会话       : %d（多余副本 %d 份）" % (len(multi), dup_files))
    print("  └ 单副本会话       : %d" % len(single))
    print("  无身份键（手写）    : %d" % len(orphans))
    print("  豁免               : %d" % len(exempt))
    wb_single = [v[0] for v in single.values() if v[0]["name"].startswith("logan-workbuddy-")]
    print("  其中 WorkBuddy 单副本（待改纯ID）: %d" % len(wb_single))

    if args.csv:
        with open(args.csv, "w", encoding="utf-8-sig", newline="") as fh:
            w = csv.writer(fh)
            w.writerow(["group", "copies", "path", "generation", "schema", "message_count",
                        "size_kb", "mtime", "action"])
            for k, v in sorted(multi.items()):
                keep = [r for r in v if r["schema"] == "OK"]
                keep_path = max(keep, key=lambda r: r["size_kb"])["path"] if keep else ""
                for r in v:
                    w.writerow([k, len(v), r["path"], r["gen"], r["schema"], r["msg"],
                                r["size_kb"], r["mtime"],
                                "保留" if r["path"] == keep_path else "移Z隔离"])
            for v in single.values():
                r = v[0]
                w.writerow(["-", 1, r["path"], r["gen"], r["schema"], r["msg"],
                            r["size_kb"], r["mtime"], "保留"])
            for r in orphans:
                w.writerow(["-", 1, r["path"], r["gen"], r["schema"], r["msg"],
                            r["size_kb"], r["mtime"], "待人工判断"])
        print("  CSV 明细           : %s" % args.csv)

    if args.write_report:
        os.makedirs(args.outdir, exist_ok=True)
        stamp = datetime.now(BJ).strftime("%Y%m%d-%H%M")
        now = datetime.now(BJ).strftime("%Y-%m-%d %H:%M")
        out = os.path.join(args.outdir, "会话存档去重预检-%s.md" % stamp)
        b = io.StringIO()
        b.write("---\n")
        b.write('title: "会话存档去重预检-%s"\n' % stamp)
        b.write('id: "h90-dedup-plan-%s"\n' % stamp)
        b.write('type: "预检报告"\nstatus: "current"\nversion: "1.00"\n')
        b.write('created: "%s"\nupdated: "%s"\n' % (now, now))
        b.write('creator: "logan-codex-260704"\nowner: "主人"\n')
        b.write('source_ref: "BZ134-会话管理标准-会话管理skill/scripts/plan-session-dedup.py"\n')
        b.write("---\n\n# 会话存档去重预检\n\n")
        b.write("> **只读预检**：本报告由 `plan-session-dedup.py` 生成，"
                "**未移动或删除任何文件**。依据 Single-Instance Storage 的对象级去重"
                "与 ISO 15489 的处置原则：同一会话只保留一份投影，陈旧副本移入隔离区。\n")
        b.write("> 生成时间：%s\n\n" % now)
        b.write("## 1. 汇总\n\n| 项目 | 数量 |\n|---|---:|\n")
        b.write("| 库外归档 MD 总数 | %d |\n| 有身份键的会话 | %d |\n" % (total, len(groups)))
        b.write("| ├ 多副本会话 | %d |\n| └ 单副本会话 | %d |\n" % (len(multi), len(single)))
        b.write("| **多余副本（待隔离）** | **%d** |\n" % dup_files)
        b.write("| 无身份键（早期手写） | %d |\n| 豁免 | %d |\n\n" % (len(orphans), len(exempt)))
        b.write("## 2. 多副本会话明细（%d 组 / %d 份文件）\n\n" % (len(multi), sum(len(v) for v in multi.values())))
        b.write("判据：保留带 `schema_version: session-archive/1.0` 且体积最大的那份。\n\n")
        b.write("| 组 | 会话ID | 文件 | 代次 | Schema | 消息数 | 大小KB | 建议 |\n|---:|---|---|---|:--:|---:|---:|---|\n")
        gi = 0
        for k, v in sorted(multi.items()):
            gi += 1
            keep = [r for r in v if r["schema"] == "OK"]
            keep_path = max(keep, key=lambda r: r["size_kb"])["path"] if keep else ""
            for r in sorted(v, key=lambda x: x["path"]):
                act = "**保留**" if r["path"] == keep_path else "移Z隔离"
                b.write("| %d | `%s` | `%s` | %s | %s | %s | %s | %s |\n"
                        % (gi, k[:8], r["path"], r["gen"], r["schema"], r["msg"], r["size_kb"], act))
        b.write("\n## 3. 单副本待整改（命名代次非纯ID）\n\n")
        b.write("| 文件 | 代次 | Schema | 建议 |\n|---|---|:--:|---|\n")
        for k, v in sorted(single.items()):
            r = v[0]
            if r["gen"] in ("三代·纯会话ID",):
                continue
            act = "改写为纯会话ID（需同步转换器+cursor）" if r["name"].startswith("logan-workbuddy-") else "改名为纯会话ID"
            b.write("| `%s` | %s | %s | %s |\n" % (r["path"], r["gen"], r["schema"], act))
        b.write("\n## 4. 无身份键记录（早期手写，需人工判断）\n\n")
        b.write("| 文件 | 大小KB | 修改时间 | 建议 |\n|---|---:|---|---|\n")
        for r in sorted(orphans, key=lambda x: x["path"]):
            b.write("| `%s` | %s | %s | 内容不可重建，建议保留并标 legacy |\n"
                    % (r["path"], r["size_kb"], r["mtime"]))
        b.write("\n## 5. 豁免\n\n")
        for p in exempt:
            b.write("- `%s`（非 Codex/WorkBuddy 信封，转换器无法识别，保持原样）\n" % p)
        b.write("\n## 6. 变更记录\n\n- v1.00 (%s): 首次去重预检（只读）。\n" % now)
        with open(out, "w", encoding="utf-8-sig", newline="\n") as fh:
            fh.write(b.getvalue())
        print("  报告               : %s" % out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
