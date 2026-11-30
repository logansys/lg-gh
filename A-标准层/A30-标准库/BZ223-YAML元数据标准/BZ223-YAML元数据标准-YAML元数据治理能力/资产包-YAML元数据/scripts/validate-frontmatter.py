#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""BZ223 YAML 元数据标准 —— frontmatter 校验器。

用法：
  py -3 validate-frontmatter.py --path <文件或目录>
  py -3 validate-frontmatter.py --all --root D:\\知识库\\logan
  可选：--json 输出机器可读报告 / --quiet 只输出汇总 / --limit N 只报前 N 条明细
退出码：0 无 error / 1 存在 error。
严重级：error（阻塞） / warn（放行并记录） / migrate（可自动修复）
"""

import argparse
import json
import os
import re
import sys
from pathlib import Path

import yaml
from jsonschema import Draft202012Validator

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import logan_registry as lr  # noqa: E402

DATETIME_RE = re.compile(lr.DATETIME_PATTERN)
SEP = os.sep
EXCLUDE_PARTS = ()
PUA_RE = re.compile(r"[\ue000-\uf8ff]")
MOJIBAKE_RE = re.compile(r"\ufffd")
LEGACY_ALIAS_FIELDS = {
    "type": "kind",
    "depends_on": "relations",
    "depended_by": "relations",
    "data_type": "data_class",
    "related_standards": "relations",
    "related_skill": "relations",
    "related_matter": "relations",
    "related_matters": "relations",
    "related_refs": "relations",
    "supersedes": "relations",
    "parent_ref": "relations",
    "parent_standard": "relations",
    "topic": "legacy",
}
_VALIDATOR_CACHE = {}


def get_validator(kind):
    if kind not in _VALIDATOR_CACHE:
        if kind in lr.KIND_FIELDS:
            schema = lr.build_kind_schema(kind)
        else:
            schema = lr.build_envelope_schema()
        _VALIDATOR_CACHE[kind] = Draft202012Validator(schema)
    return _VALIDATOR_CACHE[kind]


def is_excluded(path):
    parts = path.split(SEP)
    for p in parts:
        if p in EXCLUDE_PARTS:
            return True
        if p.startswith("历史版本"):
            return True
    return False


def read_frontmatter(path):
    """返回 (fields, body_start_line, problems)。"""
    problems = []
    with open(path, "rb") as fh:
        raw = fh.read()
    if not raw.startswith(b"\xef\xbb\xbf"):
        problems.append(("error", "编码", "缺少 UTF-8 BOM"))
    if b"\r\n" in raw:
        problems.append(("warn", "编码", "存在 CRLF 换行（应统一 LF）"))
    text = raw.decode("utf-8-sig", errors="replace")
    if MOJIBAKE_RE.search(text):
        problems.append(("error", "编码", "存在替换字符 U+FFFD"))
    if PUA_RE.search(text):
        problems.append(("error", "编码", "存在 PUA 私用区字符"))

    lines = text.split("\n")
    if not lines or lines[0].strip() != "---":
        return None, 0, problems + [("warn", "结构", "无 frontmatter（首行不是 ---）")]
    end = None
    for i in range(1, min(len(lines), 200)):
        if lines[i].strip() == "---":
            end = i
            break
    if end is None:
        return None, 0, problems + [("error", "结构", "frontmatter 未闭合")]
    block = "\n".join(lines[1:end])
    if "\t" in block:
        problems.append(("error", "编码", "frontmatter 中存在 Tab 缩进"))
    keys = re.findall(r"(?m)^([A-Za-z_$][A-Za-z0-9_$]*)\s*:", block)
    dup = {k for k in keys if keys.count(k) > 1}
    for k in sorted(dup):
        problems.append(("error", "结构", "重复键: %s" % k))
    try:
        data = yaml.safe_load(block)
    except Exception as exc:  # noqa: BLE001
        return None, end, problems + [("error", "YAML", "解析失败: %s" % exc)]
    if not isinstance(data, dict):
        return None, end, problems + [("error", "YAML", "frontmatter 不是映射")]
    return data, end, problems


def infer_kind(fields):
    """在缺 kind 时给出建议 kind。"""
    ident = str(fields.get("id", "")).lower()
    for kind, kd in lr.KIND_FIELDS.items():
        pfx = kd["prefix"].lower()
        if pfx and ident.startswith(pfx):
            return kind
    t = str(fields.get("type", ""))
    mapping = {
        "session_archive": "session_archive", "AI会话存档": "session_archive",
        "AI会话记录": "session_archive", "会话存档": "session_archive",
        "Resource": "asset", "输入素材": "input_item",
        "事项": "item", "框架": "framework",
        "沟通记录": "comm_record", "收件记录": "mail_record", "发件记录": "mail_record",
        "邮件草稿": "mail_record", "执行日志": "log", "操作日志": "log",
        "进化日志": "log", "注册表": "registry", "导航": "nav",
        "能力方案": "capability",
    }
    return mapping.get(t, None)


def check_alias_usage(fields, report):
    for f, target in LEGACY_ALIAS_FIELDS.items():
        if f in fields:
            report.append(("warn", "别名字段", "`%s` 为历史别名 -> %s" % (f, target)))
    for scheme in ("status", "importance", "confidence", "constraint", "data_class",
                   "asset_category", "record_type", "input_type"):
        field = {"asset_category": "asset_category", "record_type": "record_type",
                 "input_type": "input_type"}.get(scheme, scheme)
        val = fields.get(field)
        if val is None or not isinstance(val, (str, int, float)):
            continue
        val_s = str(val)
        if field == "confidence" and str(val_s).replace(".", "").isdigit():
            report.append(("migrate", "词表", "`confidence` 数值 %s -> 按阈值映射" % val_s))
            continue
        aliases = lr.VOCAB.get(scheme, {}).get("aliases", {})
        if val_s in aliases:
            report.append(("migrate", "词表", "`%s=%s` -> %s" % (field, val_s, aliases[val_s])))
    c = fields.get("created")
    if isinstance(c, str) and "T" not in c:
        report.append(("migrate", "时间", "`created` 旧格式 -> YYYY-MM-DDTHH:mm:ss"))


def validate_file(path, report_limit, records):
    fields, _, problems = read_frontmatter(path)
    issues = list(problems)
    if fields is None:
        for sev, cat, msg in issues:
            records.append({"file": path, "severity": sev, "category": cat, "message": msg})
        return len([1 for s, _, _ in issues if s == "error"])

    kind = fields.get("kind") or infer_kind(fields)
    if "kind" not in fields:
        issues.append(("error", "必填", "缺少 `kind`（建议: %s）" % (kind or "无法推断")))
    validator = get_validator(kind)
    for err in sorted(validator.iter_errors(fields), key=lambda e: list(e.absolute_path)):
        loc = ".".join(str(x) for x in err.absolute_path) or "(root)"
        issues.append(("error", "schema", "%s: %s" % (loc, err.message)))
    check_alias_usage(fields, issues)
    for sev, cat, msg in issues:
        records.append({"file": path, "severity": sev, "category": cat, "message": msg})
    return len([1 for s, _, _ in issues if s == "error"])


def iter_files(path, all_mode, root):
    if all_mode:
        for base, dirs, files in os.walk(root):
            dirs[:] = [d for d in dirs if d not in (".git", ".obsidian", "__pycache__")]
            for name in files:
                if name.lower().endswith(".md"):
                    p = os.path.join(base, name)
                    if not is_excluded(p):
                        yield p
        return
    if os.path.isfile(path):
        yield path
        return
    for base, dirs, files in os.walk(path):
        dirs[:] = [d for d in dirs if d not in (".git", ".obsidian", "__pycache__")]
        for name in files:
            if name.lower().endswith(".md"):
                yield os.path.join(base, name)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--path", default=None)
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--root", default=str(Path(__file__).resolve().parents[6]))
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--quiet", action="store_true")
    ap.add_argument("--limit", type=int, default=30)
    args = ap.parse_args()
    if not args.all and not args.path:
        ap.error("需要 --path 或 --all")

    records = []
    total = 0
    error_files = []
    for p in iter_files(args.path, args.all, args.root):
        total += 1
        n = validate_file(p, args.limit, records)
        if n:
            error_files.append(p)

    errors = [r for r in records if r["severity"] == "error"]
    warns = [r for r in records if r["severity"] == "warn"]
    migr = [r for r in records if r["severity"] == "migrate"]

    if args.json:
        print(json.dumps({"total": total, "error": len(errors), "warn": len(warns),
                          "migrate": len(migr), "records": records},
                         ensure_ascii=False, indent=2))
        return 0 if not errors else 1

    print("校验范围: %s" % ("全库" if args.all else args.path))
    print("文件总数: %d" % total)
    print("问题分布: error %d / warn %d / migrate %d（涉及 %d 个文件有 error）"
          % (len(errors), len(warns), len(migr), len(error_files)))
    if not args.quiet:
        for label, bucket in (("ERROR", errors), ("WARN", warns), ("MIGRATE", migr)):
            if not bucket:
                continue
            print("\n-- %s 明细（前 %d 条）--" % (label, args.limit))
            for r in bucket[:args.limit]:
                rel = r["file"].replace(args.root, "").lstrip(SEP)
                print("  [%s] %s | %s" % (r["category"], rel, r["message"]))
    return 0 if not errors else 1


if __name__ == "__main__":
    sys.exit(main())
