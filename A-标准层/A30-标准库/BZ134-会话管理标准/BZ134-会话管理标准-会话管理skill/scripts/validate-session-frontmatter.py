#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
validate-session-frontmatter.py
===============================
会话存档 frontmatter Schema 校验器（schema_version = session-archive/1.0）。

定位：
  `BZ134-会话管理标准/模板/会话存档.md` §0 是字段定义的唯一来源（SSOT）；
  本脚本是它的可执行版本。Codex / WorkBuddy 转换器的输出 MUST 通过本校验，
  校验不通过不得归档（依据 BZ134 MUST-A08b：模板 ↔ 转换脚本 ↔ 实际产物 三方不得漂移）。

背景（2026-09-22 统一）：
  此前模板、Codex 产物、WorkBuddy 产物三方字段口径不一致——模板要求 id/creator/
  commander/template_of，Codex 产物无 id，WorkBuddy 产物用旧 q10- 前缀与
  type: AI会话存档。本校验器用于防止该类漂移再次发生。

用法：
  python validate-session-frontmatter.py <文件或目录> [选项]

选项：
  --json      以 JSON 输出结果（便于机器消费）
  --quiet     只输出汇总
  --all       不跳过"看起来不是会话存档"的文件（默认跳过无 frontmatter 或
              非 session_archive 且文件名不以 rollout-/logan-workbuddy- 开头的文件）

退出码：
  0 = 全部通过（可含 SKIP）
  1 = 存在 FAIL
  2 = 用法错误（路径不存在等）
"""

import argparse
import json
import os
import re
import sys

SCHEMA_VERSION = "session-archive/1.0"
PARENT_STANDARD = "BZ134-会话管理标准"

REQUIRED_FIELDS = [
    "title", "id", "type", "status", "version", "created", "updated",
    "creator", "commander", "parent_standard", "schema_version", "extractor",
    "source", "format", "session_id", "source_thread_id", "source_confidence",
    "originator", "ai_tool", "source_jsonl_path", "message_timezone",
    "archive_date", "message_count", "archive_generated_at", "last_byte_offset",
    "content_hash", "archive_complete",
]

OPTIONAL_FIELDS = [
    "scope", "user_count", "assistant_count", "tool_call_count",
    "excluded_technical_count",
]

FORBIDDEN_FIELDS = [
    "template_of", "source_standard_id", "source_standard_title",
    "source_standard_ref",
]

ENUMS = {
    "type": ["session_archive"],
    "schema_version": [SCHEMA_VERSION],
    "status": ["current", "draft"],
    "source": ["codex-jsonl", "workbuddy-jsonl", "qclaw-jsonl"],
    "format": ["Codex", "WorkBuddy", "QClaw"],
    "source_confidence": ["verified-main-thread", "unverified"],
    "message_timezone": ["Asia/Shanghai"],
}

SOURCE_FORMAT_PAIR = {
    "codex-jsonl": "Codex",
    "workbuddy-jsonl": "WorkBuddy",
    "qclaw-jsonl": "QClaw",
}

ID_RE = re.compile(r"^session-\d{4}-\d{2}-\d{2}-.+$")
HASH_RE = re.compile(r"^[0-9a-fA-F]{64}$")
DEPRECATED_MARKERS = ["q10-", "AI会话存档"]


def parse_frontmatter(text):
    """返回 (fields_dict, error)。字段值统一转为字符串（去引号）。"""
    if not text.startswith("\ufeff"):
        pass
    stripped = text.lstrip("\ufeff")
    lines = stripped.split("\n")
    if not lines or lines[0].strip() != "---":
        return None, "无 YAML frontmatter"
    fields = {}
    for line in lines[1:]:
        if line.strip() == "---":
            return fields, None
        if not line.strip():
            continue
        if ":" not in line:
            continue
        key, _, value = line.partition(":")
        key = key.strip()
        value = value.strip()
        if len(value) >= 2 and value[0] == value[-1] and value[0] in ("'", '"'):
            value = value[1:-1]
        fields[key] = value
    return None, "frontmatter 未闭合"


def validate_file(path, check_all=False):
    """返回 (status, reasons)。status in {PASS, FAIL, SKIP}"""
    try:
        with open(path, "r", encoding="utf-8-sig", errors="replace") as fh:
            text = fh.read()
    except OSError as exc:
        return "FAIL", ["无法读取：%s" % exc]

    fields, err = parse_frontmatter(text)
    if fields is None:
        return ("FAIL", [err]) if check_all else ("SKIP", [err])

    name = os.path.basename(path)
    looks_like_archive = (
        fields.get("type") == "session_archive"
        or name.startswith("rollout-")
        or name.startswith("logan-workbuddy-")
    )
    if not looks_like_archive and not check_all:
        return "SKIP", ["非会话存档文件"]

    reasons = []

    for field in FORBIDDEN_FIELDS:
        if field in fields:
            reasons.append("禁止字段 %s 存在（属模板自身元数据）" % field)

    for field in REQUIRED_FIELDS:
        if field not in fields or fields[field] == "":
            reasons.append("缺必填字段 %s" % field)

    for field, allowed in ENUMS.items():
        if field in fields and fields[field] not in allowed:
            reasons.append("%s 取值非法：%s（应为 %s）" % (field, fields[field], "/".join(allowed)))

    if "parent_standard" in fields and fields["parent_standard"] != PARENT_STANDARD:
        reasons.append("parent_standard 应为 %s" % PARENT_STANDARD)

    if "id" in fields and fields["id"] and not ID_RE.match(fields["id"]):
        reasons.append("id 格式非法：%s（应为 session-{YYYY-MM-DD}-{thread_id}）" % fields["id"])

    src = fields.get("source")
    fmt = fields.get("format")
    if src in SOURCE_FORMAT_PAIR and fmt and SOURCE_FORMAT_PAIR[src] != fmt:
        reasons.append("source/format 不匹配：%s 应对应 %s" % (src, SOURCE_FORMAT_PAIR[src]))

    if "originator" in fields and "ai_tool" in fields and fields["originator"] != fields["ai_tool"]:
        reasons.append("originator 与 ai_tool 不一致：%s / %s" % (fields["originator"], fields["ai_tool"]))

    for field in ("message_count", "last_byte_offset"):
        if field in fields and fields[field] != "":
            if not re.match(r"^\d+$", fields[field]):
                reasons.append("%s 应为整数：%s" % (field, fields[field]))

    if "content_hash" in fields and fields["content_hash"]:
        if not HASH_RE.match(fields["content_hash"]):
            reasons.append("content_hash 应为 64 位十六进制：%s" % fields["content_hash"])

    if "archive_complete" in fields and fields["archive_complete"] not in ("true", "false"):
        reasons.append("archive_complete 应为 true/false：%s" % fields["archive_complete"])

    for field, value in fields.items():
        for marker in DEPRECATED_MARKERS:
            if marker in value:
                reasons.append("字段 %s 含废弃标记 %s" % (field, marker))
                break

    known = set(REQUIRED_FIELDS) | set(OPTIONAL_FIELDS)
    for field in fields:
        if field not in known:
            reasons.append("未知字段 %s（未在 Schema 登记）" % field)

    return ("FAIL", reasons) if reasons else ("PASS", [])


def collect_files(path, check_all=False):
    if os.path.isfile(path):
        return [path]
    results = []
    for root, _dirs, files in os.walk(path):
        if "历史版本" in root or os.sep + "98-历史版本" in root:
            continue
        for name in sorted(files):
            if name.lower().endswith(".md"):
                results.append(os.path.join(root, name))
    return results


def main():
    ap = argparse.ArgumentParser(description="会话存档 frontmatter Schema 校验器")
    ap.add_argument("path", help="待校验的文件或目录")
    ap.add_argument("--json", action="store_true", help="以 JSON 输出")
    ap.add_argument("--quiet", action="store_true", help="只输出汇总")
    ap.add_argument("--all", action="store_true", help="不跳过非会话存档文件")
    args = ap.parse_args()

    if not os.path.exists(args.path):
        sys.stderr.write("路径不存在：%s\n" % args.path)
        return 2

    files = collect_files(args.path, args.all)
    records = []
    for path in files:
        status, reasons = validate_file(path, check_all=args.all)
        records.append({"path": path, "status": status, "reasons": reasons})

    passed = [r for r in records if r["status"] == "PASS"]
    failed = [r for r in records if r["status"] == "FAIL"]
    skipped = [r for r in records if r["status"] == "SKIP"]

    if args.json:
        print(json.dumps({
            "schema_version": SCHEMA_VERSION,
            "total": len(records),
            "pass": len(passed),
            "fail": len(failed),
            "skip": len(skipped),
            "records": records,
        }, ensure_ascii=False, indent=2))
    elif not args.quiet:
        for rec in records:
            if rec["status"] == "PASS":
                print("PASS  %s" % rec["path"])
            elif rec["status"] == "FAIL":
                print("FAIL  %s" % rec["path"])
                for reason in rec["reasons"]:
                    print("      - %s" % reason)
            else:
                print("SKIP  %s（%s）" % (rec["path"], rec["reasons"][0] if rec["reasons"] else ""))

    if not args.json:
        print("")
        print("校验汇总（schema=%s）：通过 %d / 失败 %d / 跳过 %d，共 %d"
              % (SCHEMA_VERSION, len(passed), len(failed), len(skipped), len(records)))
        if failed:
            print("存在 %d 个不符合 Schema 的归档，不得作为正式归档使用。" % len(failed))
    else:
        sys.stderr.write("校验汇总：通过 %d / 失败 %d / 跳过 %d，共 %d\n"
                         % (len(passed), len(failed), len(skipped), len(records)))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
