#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
plan-session-reprojection.py
============================
会话存档「重投影预检」工具（**只读**，默认只输出到终端）。

定位：
  2026-09-22 统一 frontmatter Schema（session-archive/1.0）后，库外会话归档
  仍为旧格式。本工具扫描存量、定位每份归档的源 JSONL、判定能否用转换器重新
  投影，并输出「哪些文件会被改、改成什么样」的清单供主人确认。

  **本工具永不修改/删除归档文件**；只有 `--write-report` 会在指定审计目录
  下新建一份报告。实际重投影由后续执行器（另议）完成。

用法：
  python plan-session-reprojection.py --session-root DIR [--report DIR]
                                      [--write-report] [--csv PATH] [--limit N]

分类口径：
  REPROJECT   源 JSONL 可得且平台可识别 → 可自动重投影（文件名保持不变）
  NO_SOURCE   源 JSONL 找不到 → 需人工决定（保留旧格式或手工补）
  NOT_ARCHIVE 非转换器产物（网页会话导出/手工整理等）→ 不在本次范围
  ALREADY_OK  已符合 session-archive/1.0
"""

import argparse
import csv
import importlib.util
import io
import os
import re
import sys
from collections import Counter, defaultdict
from datetime import datetime, timedelta, timezone
from pathlib import Path

BJ = timezone(timedelta(hours=8))
VALIDATOR = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                         "validate-session-frontmatter.py")

TARGET_FIELDS = [
    "id", "type", "version", "creator", "commander", "parent_standard",
    "schema_version", "extractor", "content_hash", "source", "format",
]

CODEX_ROOT = os.path.join(os.path.expanduser("~"), ".codex", "sessions")
WB_ROOT = os.path.join(os.path.expanduser("~"), ".workbuddy", "projects")


def load_validator():
    spec = importlib.util.spec_from_file_location("validator", VALIDATOR)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def norm_path(value):
    if not value:
        return None
    value = value.strip().strip('"').strip("'")
    value = value.replace("\\\\?\\", "").replace("\\", "/")
    return value


def basename_of(path):
    return os.path.basename(path.replace("\\", "/")) if path else ""


def find_source(fields, md_path):
    """返回 (源JSONL路径 或 None, 定位方式)。"""
    # 1) frontmatter 记录
    candidate = norm_path(fields.get("source_jsonl_path"))
    if candidate and os.path.isfile(candidate):
        return candidate, "frontmatter"
    # 2) 同目录 JSONL 备份（文件名前缀匹配）
    md_dir = os.path.dirname(md_path)
    md_base = os.path.basename(md_path)[:-3]
    for name in os.listdir(md_dir):
        if not name.lower().endswith(".jsonl"):
            continue
        if md_base.startswith(name[:-6]) or name[:-6].startswith(md_base):
            return os.path.join(md_dir, name), "same-dir"
    # 3) 平台原始目录按 thread_id 检索
    thread = fields.get("source_thread_id") or fields.get("session_id") or ""
    if thread:
        for name in os.listdir(md_dir):
            if thread in name and name.lower().endswith(".jsonl"):
                return os.path.join(md_dir, name), "same-dir-thread"
        hit = search_platform(thread)
        if hit:
            return hit[0], hit[1]
    return None, "missing"


def search_platform(thread):
    if not thread:
        return None
    uuid_tail = thread[-36:] if len(thread) >= 36 else thread
    index = _platform_index()
    hit = index.get(uuid_tail.lower())
    return hit


_PLATFORM_CACHE = None


def _platform_index():
    """一次性建立 {uuid小写: (路径, 来源标签)} 索引，避免逐文件重复遍历。"""
    global _PLATFORM_CACHE
    if _PLATFORM_CACHE is not None:
        return _PLATFORM_CACHE
    index = {}
    for root, label in ((CODEX_ROOT, "platform-codex"), (WB_ROOT, "platform-workbuddy")):
        if not os.path.isdir(root):
            continue
        for cur, _dirs, files in os.walk(root):
            for name in files:
                if not name.endswith(".jsonl"):
                    continue
                stem = name[:-6]
                key = stem[-36:] if len(stem) >= 36 else stem
                index.setdefault(key.lower(), (os.path.join(cur, name), label))
    _PLATFORM_CACHE = index
    return index


def detect_platform(fields, md_name):
    fmt = (fields.get("format") or fields.get("originator") or fields.get("ai_tool") or "").strip()
    if fmt.lower().startswith("codex"):
        return "Codex"
    if fmt.lower().startswith("workbuddy"):
        return "WorkBuddy"
    if fmt.lower().startswith("qclaw"):
        return "QClaw"
    if md_name.startswith("rollout-"):
        return "Codex"
    if md_name.startswith("logan-workbuddy-"):
        return "WorkBuddy"
    return "unknown"


def main():
    ap = argparse.ArgumentParser(description="会话存档重投影预检（只读）")
    ap.add_argument("--session-root", required=True, help="Logan 库外会话归档根目录")
    ap.add_argument("--report", default=None, help="报告输出目录，仅 --write-report 时需要")
    ap.add_argument("--write-report", action="store_true", help="写出 Markdown 报告到审计目录")
    ap.add_argument("--csv", default=None, help="同时导出 CSV 明细路径")
    ap.add_argument("--limit", type=int, default=0, help="只处理前 N 个（调试用）")
    args = ap.parse_args()
    if "H-会话层" in Path(args.session_root).parts:
        raise SystemExit("H-会话层 is retired; use an external session archive root")
    if args.write_report and not args.report:
        raise SystemExit("--report is required with --write-report")

    validator = load_validator()
    root = args.session_root
    if not os.path.isdir(root):
        sys.stderr.write("会话库不存在：%s\n" % root)
        return 2

    records = []
    for cur, dirs, files in os.walk(root):
        dirs[:] = [d for d in dirs if "历史版本" not in d and not d.startswith("98-")]
        for name in sorted(files):
            if not name.lower().endswith(".md"):
                continue
            path = os.path.join(cur, name)
            with open(path, "r", encoding="utf-8-sig", errors="replace") as fh:
                text = fh.read()
            fields, err = validator.parse_frontmatter(text)
            if fields is None:
                records.append({"path": path, "decision": "NOT_ARCHIVE", "reason": err,
                                "platform": "-", "source": "", "source_how": "missing",
                                "missing": "", "change": ""})
                continue

            status, _reasons = validator.validate_file(path)
            rel = os.path.relpath(path, root).replace("\\", "/")
            platform = detect_platform(fields, name)

            if status == "PASS":
                records.append({"path": rel, "decision": "ALREADY_OK", "reason": "",
                                "platform": platform, "source": "", "source_how": "-",
                                "missing": "", "change": ""})
                continue

            if platform == "unknown" and not name.startswith(("rollout-", "logan-workbuddy-")):
                records.append({"path": rel, "decision": "NOT_ARCHIVE",
                                "reason": "非转换器产物（无平台标识）", "platform": platform,
                                "source": "", "source_how": "missing", "missing": "", "change": ""})
                continue

            src, how = find_source(fields, path)
            missing = [f for f in TARGET_FIELDS if f not in fields or fields.get(f, "") == ""]
            change = []
            if fields.get("type") not in (None, "session_archive"):
                change.append("type:%s→session_archive" % fields.get("type"))
            if (fields.get("id") or "").startswith("q10-"):
                change.append("id:q10-→session-{日期}-{线程}")
            if fields.get("version") not in (None, "1.00"):
                change.append("version:%s→1.00" % fields.get("version"))

            if src:
                decision, reason = "REPROJECT", "源可用（%s）" % how
            else:
                decision, reason = "NO_SOURCE", "源 JSONL 未找到"
            records.append({"path": rel, "decision": decision, "reason": reason,
                            "platform": platform, "source": src or "",
                            "source_how": how, "missing": ",".join(missing),
                            "change": ";".join(change)})
            if args.limit and len(records) >= args.limit:
                break
        if args.limit and len(records) >= args.limit:
            break

    counts = Counter(r["decision"] for r in records)
    total = len(records)
    print("重投影预检（只读）：共扫描 %d 份归档" % total)
    for key in ("ALREADY_OK", "REPROJECT", "NO_SOURCE", "NOT_ARCHIVE"):
        print("  %-11s %d" % (key, counts.get(key, 0)))

    reproject = [r for r in records if r["decision"] == "REPROJECT"]
    by_platform = Counter(r["platform"] for r in reproject)
    print("  可重投影按平台：" + "，".join("%s=%d" % kv for kv in by_platform.most_common()))

    if args.csv:
        with open(args.csv, "w", encoding="utf-8-sig", newline="") as fh:
            writer = csv.DictWriter(fh, fieldnames=["path", "decision", "platform", "source",
                                                    "source_how", "missing", "change", "reason"])
            writer.writeheader()
            writer.writerows(records)
        print("  CSV 明细：%s" % args.csv)

    if args.write_report:
        if not os.path.isdir(args.report):
            os.makedirs(args.report, exist_ok=True)
        stamp = datetime.now(BJ).strftime("%Y%m%d-%H%M")
        out = os.path.join(args.report, "会话存档重投影预检-%s.md" % stamp)
        buf = io.StringIO()
        now = datetime.now(BJ).strftime("%Y-%m-%d %H:%M")
        buf.write("---\n")
        buf.write('title: "会话存档重投影预检-%s"\n' % stamp)
        buf.write('id: "h90-reprojection-plan-%s"\n' % stamp)
        buf.write('type: "预检报告"\nstatus: "current"\nversion: "1.00"\n')
        buf.write('created: "%s"\nupdated: "%s"\n' % (now, now))
        buf.write('creator: "logan-codex-260704"\nowner: "主人"\n')
        buf.write('source_ref: "BZ134-会话管理标准-会话管理skill/scripts/plan-session-reprojection.py"\n')
        buf.write("---\n\n# 会话存档重投影预检\n\n")
        buf.write("> **只读预检**：本报告由 `plan-session-reprojection.py` 生成，"
                  "**未修改任何归档文件**。用于确认「哪些文件会被改、改成什么样」。\n")
        buf.write("> 生成时间：%s；扫描范围：`%s`（不含历史版本）。\n\n" % (now, root.replace("\\", "/")))
        buf.write("## 1. 汇总\n\n| 分类 | 数量 | 说明 |\n|---|---:|---|\n")
        labels = {
            "ALREADY_OK": "已符合 session-archive/1.0",
            "REPROJECT": "可自动重投影（源 JSONL 可得）",
            "NO_SOURCE": "源 JSONL 未找到，需人工决定",
            "NOT_ARCHIVE": "非转换器产物（网页会话/手工整理）",
        }
        for key in ("ALREADY_OK", "REPROJECT", "NO_SOURCE", "NOT_ARCHIVE"):
            buf.write("| %s | %d | %s |\n" % (key, counts.get(key, 0), labels[key]))
        buf.write("| **合计** | **%d** | |\n\n" % total)
        buf.write("可重投影平台分布：" + "，".join("%s %d" % kv for kv in by_platform.most_common()) + "\n\n")
        for key in ("REPROJECT", "NO_SOURCE", "NOT_ARCHIVE"):
            rows = [r for r in records if r["decision"] == key]
            if not rows:
                continue
            buf.write("## 2.%s %s（%d）\n\n" % ("1" if key == "REPROJECT" else ("2" if key == "NO_SOURCE" else "3"), labels[key], len(rows)))
            if key == "REPROJECT":
                buf.write("字段改动：补 `" + "`、`".join(TARGET_FIELDS) + "`（以实际缺失为准）；"
                          "**文件名保持不变**（原地覆盖，改前备份）。\n\n")
            buf.write("| # | 归档（相对归档根） | 平台 | 源 JSONL 定位 | 将变更 |\n|---:|---|---|---|---|\n")
            for idx, r in enumerate(rows, 1):
                buf.write("| %d | `%s` | %s | %s | %s |\n"
                          % (idx, r["path"], r["platform"], r["source_how"], r["change"] or "-"))
            buf.write("\n")
        buf.write("## 3. 变更记录\n\n")
        buf.write("- v1.00 (%s): 首次重投影预检（只读）。\n" % now)
        with open(out, "w", encoding="utf-8-sig", newline="\n") as fh:
            fh.write(buf.getvalue())
        print("  报告：%s" % out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
