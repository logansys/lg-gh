#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""BZ223 存量迁移器（保守模式：补全 + 归一，不删字段）。

原则：
  1. 不丢字段——除显式映射（type→kind、depends_on→relations 等）外，原键一律保留；
  2. 不改正文——正文按原文逐字节回写；
  3. 改前备份——默认写入系统临时目录 `LoganYamlMigrationTransactions/`；
  4. 可干跑——`--dry-run` 只出报告，不写盘。

用法：
  py -3 apply-migration.py --scope <目录或文件> --dry-run
  py -3 apply-migration.py --scope <目录或文件> --apply [--no-backup]
"""

import argparse
import json
import os
import re
import shutil
import sys
from datetime import datetime
from pathlib import Path

import yaml

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import logan_registry as lr  # noqa: E402

ROOT = str(Path(__file__).resolve().parents[6])
TS = datetime.now().strftime("%Y-%m-%dT%H:%M:%S")
STAMP = datetime.now().strftime("%Y%m%d-%H%M")
EXCLUDE_PARTS = ()
L2_ORDER = ["domain", "level", "constraint", "importance", "confidence", "state", "result",
            "stage", "cycle", "upgrade_target", "retrieval", "publish_scope", "superseded_by",
            "superseded_at", "retrieval_note", "period", "occurred_at", "labels", "annotations",
            "relations", "provenance"]
TYPE2KIND = {
    "Resource": "asset", "输入素材": "input_item", "事项": "item", "沟通记录": "comm_record",
    "收件记录": "mail_record", "发件记录": "mail_record", "邮件草稿": "mail_record",
    "执行日志": "log", "操作日志": "log", "进化日志": "log", "注册表": "registry",
    "导航": "nav", "能力方案": "capability", "session_archive": "session_archive",
    "AI会话存档": "session_archive", "AI会话记录": "session_archive", "会话存档": "session_archive",
}
# 按 type 文本关键词判定（优先于按层兜底）
KEYWORD_KIND = [
    (("注册表", "登记表", "总索引", "索引表", "编号占用", "占用表"), "registry"),
    (("目录说明", "层说明", "导航", "层索引", "README", "层管理区"), "nav"),
    (("覆盖报告", "预检报告", "体检报告", "评估报告", "评审报告", "评审记录", "审计记录",
      "复盘", "报告", "模拟测试"), "report"),
    (("日志", "进化"), "log"),
    (("沟通记录", "推进记录", "决策记录", "会话来源索引", "事项关系索引", "关系索引"), "comm_record"),
    (("事项主文档", "框架", "长期领域"), "item"),
    (("资料附件", "成果交付", "文件清单", "元数据"), "report"),
    (("模板", "设计方案"), "template"),
    (("Skill", "Skill"), "skill"),
    (("能力",), "capability"),
    (("会话存档", "AI会话", "网页GPT", "jsonl"), "session_archive"),
    (("记忆", "memory"), "memory"),
    (("条款", "标准", "规范"), "standard"),
]


def is_excluded(path):
    parts = path.split(os.sep)
    for p in parts:
        if p in EXCLUDE_PARTS or p.startswith("历史版本"):
            return True
    return False


def infer_kind(fields, path):
    ident = str(fields.get("id", "")).lower()
    for kind, kd in lr.KIND_FIELDS.items():
        pfx = kd["prefix"].lower()
        if pfx and ident.startswith(pfx):
            return kind
    t = str(fields.get("type", ""))
    if t in TYPE2KIND:
        return TYPE2KIND[t]
    ident_s = str(fields.get("id", ""))
    for keys, kind in KEYWORD_KIND:
        for key in keys:
            if key in t or key in ident_s or key in os.path.basename(path):
                return kind
    seg = path.split(os.sep)
    layer = next((s.split("-")[0] for s in seg if re.match(r"^[A-Z]-", s)), None)
    return {"A": "standard", "B": "standard", "F": "config", "H": "session_archive",
            "K": "item", "Q": "input_item", "S": "report", "T": "memory",
            "U": "run_record", "V": "release", "Y": "mail_record", "Z": "report"}.get(layer)


def map_value(scheme, value):
    if value is None:
        return None
    s = str(value)
    if scheme == "confidence" and re.fullmatch(r"\d+(\.\d+)?", s):
        v = float(s)
        return {"confidence": "verified" if v >= 90 else ("likely" if v >= 70 else "unverified")}
    return lr.VOCAB.get(scheme, {}).get("aliases", {}).get(s)


def to_datetime(value):
    if not isinstance(value, str):
        return value
    m = re.match(r"^(\d{4}-\d{2}-\d{2})[ T](\d{2}:\d{2})(?::(\d{2}))?$", value.strip())
    if m:
        return "%sT%s:%s" % (m.group(1), m.group(2), m.group(3) or "00")
    return value


def to_semver(value):
    if not isinstance(value, str):
        return value
    m = re.match(r"^(\d+)\.(\d+)$", value.strip())
    if m:
        return "%s.%02d.0" % (m.group(1), int(m.group(2)))
    return value


def split_frontmatter(text):
    lines = text.split("\n")
    if not lines or lines[0].strip() != "---":
        return None, text
    for i in range(1, min(len(lines), 300)):
        if lines[i].strip() == "---":
            return "\n".join(lines[1:i]), "\n".join(lines[i + 1:])
    return None, text


def migrate_fields(fields, path, changes):
    out = {}
    kind = fields.get("kind") or infer_kind(fields, path)
    layer = next((s.split("-")[0] for s in path.split(os.sep) if re.match(r"^[A-Z]-", s)), "K")
    # 1) 逐键搬运 + 别名映射
    for k, v in fields.items():
        if k == "type":
            if "kind" not in fields:
                out["kind"] = kind
                changes.append("type→kind: %s" % v)
            continue
        if k in ("data_type",):
            m = map_value("data_class", v)
            out["data_class"] = m["data_class"] if m else "internal"
            if m and "publish_scope" in m:
                out["publish_scope"] = m["publish_scope"]
            changes.append("data_type→data_class: %s" % v)
            continue
        if k in ("status", "importance", "confidence", "constraint", "asset_category",
                 "record_type", "input_type", "mail_status", "classification"):
            scheme = {"mail_status": "mail_state", "classification": "input_type"}.get(k, k)
            target_field = {"mail_status": "mail_state", "classification": "input_classification"}.get(k, k)
            m = map_value(scheme, v)
            if m and len(m) == 1 and target_field == k:
                out[k] = list(m.values())[0]
                changes.append("%s: %s→%s" % (k, v, out[k]))
            elif m:
                for f2, v2 in m.items():
                    if v2:
                        out[f2] = v2
                changes.append("%s→%s: %s" % (k, list(m.keys()), v))
            else:
                out[k] = v
            continue
        if k in ("created", "updated", "superseded_at", "occurred_at"):
            out[k] = to_datetime(v)
            if out[k] != v:
                changes.append("%s 时间格式" % k)
            continue
        if k == "version":
            out[k] = to_semver(v)
            if out[k] != v:
                changes.append("version→SemVer: %s→%s" % (v, out[k]))
            continue
        if k in ("depends_on", "depended_by", "related_standards", "related_skill",
                 "related_topic", "related_matter", "supersedes", "parent_ref", "parent_standard"):
            out.setdefault("_pending_relations", []).append((k, v))
            continue
        out[k] = v
    # 2) 关系收归
    pend = out.pop("_pending_relations", [])
    if pend:
        rels = list(out.get("relations") or [])
        rtype = lr.VOCAB["relation-type"]["aliases"]
        for k, v in pend:
            spec = rtype.get(k, {}).get("relation-type", "relates-to")
            targets = v if isinstance(v, list) else [v]
            for t in targets:
                if t:
                    rels.append({"type": spec, "target": str(t)})
        if rels:
            out["relations"] = rels
            changes.append("关系收归 relations: %d 条" % len(rels))
    # 3) 补 L1
    out.setdefault("apiVersion", lr.API_VERSION)
    out.setdefault("kind", kind)
    out.setdefault("profile", "logan/%s@1.2.0" % (kind or "standard"))
    out.setdefault("layer", layer)
    out.setdefault("data_class", "internal")
    out.setdefault("status", "active")
    out["updated"] = TS
    return out


def dump_frontmatter(d):
    def fmt(v):
        if isinstance(v, bool):
            return "true" if v else "false"
        if isinstance(v, (int, float)):
            return str(v)
        if isinstance(v, (list, dict)):
            return None
        return '"%s"' % str(v).replace('"', '\\"')
    lines = []
    for k, v in d.items():
        simple = fmt(v)
        if simple is None:
            block = yaml.safe_dump({k: v}, allow_unicode=True, sort_keys=False, default_flow_style=False)
            lines.extend(block.rstrip("\n").split("\n"))
        else:
            lines.append("%s: %s" % (k, simple))
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--scope", required=True)
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--no-backup", action="store_true")
    ap.add_argument("--limit", type=int, default=0)
    args = ap.parse_args()
    dry = not args.apply
    scope = args.scope if os.path.isabs(args.scope) else os.path.join(ROOT, args.scope)
    files = []
    if os.path.isfile(scope):
        files = [scope]
    else:
        for base, dirs, names in os.walk(scope):
            dirs[:] = [d for d in dirs if d not in (".git", ".obsidian", "__pycache__")]
            for n in names:
                if n.endswith(".md"):
                    p = os.path.join(base, n)
                    if not is_excluded(p):
                        files.append(p)
    if args.limit:
        files = files[:args.limit]
    stats = {"total": 0, "changed": 0, "skipped": 0, "no_fm": 0}
    report = []
    for p in files:
        stats["total"] += 1
        with open(p, "rb") as fh:
            raw = fh.read()
        text = raw.decode("utf-8-sig", errors="replace")
        fm, body = split_frontmatter(text)
        if fm is None:
            stats["no_fm"] += 1
            continue
        try:
            fields = yaml.safe_load(fm) or {}
        except Exception as e:  # noqa: BLE001
            stats["skipped"] += 1
            report.append({"file": p, "error": str(e)})
            continue
        if not isinstance(fields, dict):
            stats["skipped"] += 1
            continue
        changes = []
        new_fields = migrate_fields(fields, p, changes)
        new_text = "---\n%s\n---\n%s" % (dump_frontmatter(new_fields), body)
        rel = p.replace(ROOT + os.sep, "")
        if not changes:
            stats["skipped"] += 1
            continue
        stats["changed"] += 1
        report.append({"file": rel, "kind": new_fields.get("kind"), "changes": changes[:12]})
        if dry:
            continue
        if not args.no_backup:
            stem = os.path.splitext(os.path.basename(p))[0]
            bdir = os.path.join(os.path.dirname(os.path.realpath(ROOT)), "LoganYamlMigrationTransactions", os.path.relpath(os.path.dirname(p), ROOT), stem)
            os.makedirs(bdir, exist_ok=True)
            shutil.copy2(p, os.path.join(bdir, "%s-%s" % (STAMP, os.path.basename(p))))
        with open(p, "w", encoding="utf-8-sig", newline="\n") as fh:
            fh.write(new_text)
    print(json.dumps(stats, ensure_ascii=False))
    print("变更样例（前 8 条）:")
    for r in report[:8]:
        print("  %s | kind=%s | %s" % (r.get("file"), r.get("kind"), "; ".join(r.get("changes", [])[:3])))
    return 0


if __name__ == "__main__":
    sys.exit(main())
