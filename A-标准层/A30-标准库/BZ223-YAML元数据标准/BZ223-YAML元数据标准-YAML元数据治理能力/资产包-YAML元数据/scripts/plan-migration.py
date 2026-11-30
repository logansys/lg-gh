#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""BZ223 YAML 元数据标准 —— 全库只读体检 + 迁移预检（只读，不修改任何文件）。

用法：
  py -3 plan-migration.py --root D:\\知识库\\logan --out <候选目录>\\报告
产出：
  报告/全库只读体检报告.md      人读报告
  报告/migration-plan.json      机器可读明细
"""

import argparse
import json
import os
import re
import sys
from collections import Counter, defaultdict
from datetime import datetime
from pathlib import Path

import yaml

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import logan_registry as lr  # noqa: E402

SEP = os.sep
EXCLUDE_PARTS = ()


def is_excluded(path):
    parts = path.split(SEP)
    for p in parts:
        if p in EXCLUDE_PARTS or p.startswith("历史版本"):
            return True
    return False


def read_fields(path):
    with open(path, "rb") as fh:
        raw = fh.read(65536)
    text = raw.decode("utf-8-sig", errors="replace")
    lines = text.split("\n")
    if not lines or lines[0].strip() != "---":
        return None
    end = None
    for i in range(1, min(len(lines), 200)):
        if lines[i].strip() == "---":
            end = i
            break
    if end is None:
        return None
    try:
        data = yaml.safe_load("\n".join(lines[1:end]))
    except Exception:  # noqa: BLE001
        return None
    return data if isinstance(data, dict) else None


def infer_kind(fields):
    ident = str(fields.get("id", "")).lower()
    if ident:
        for kind, kd in lr.KIND_FIELDS.items():
            pfx = kd["prefix"].lower()
            if pfx and ident.startswith(pfx):
                return kind
    t = str(fields.get("type", ""))
    m = {"session_archive": "session_archive", "AI会话存档": "session_archive",
         "AI会话记录": "session_archive", "会话存档": "session_archive",
         "Resource": "asset", "输入素材": "input_item", "事项": "item",
         "沟通记录": "comm_record", "收件记录": "mail_record", "发件记录": "mail_record",
         "邮件草稿": "mail_record", "执行日志": "log", "操作日志": "log",
         "进化日志": "log", "注册表": "registry", "导航": "nav", "能力方案": "capability"}
    return m.get(t)


def map_value(scheme, value):
    if value is None:
        return None
    if scheme == "confidence" and re.fullmatch(r"\d+(\.\d+)?", str(value)):
        v = float(value)
        return {"confidence": "verified" if v >= 90 else ("likely" if v >= 70 else "unverified")}
    aliases = lr.VOCAB.get(scheme, {}).get("aliases", {})
    return aliases.get(str(value))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=str(Path(__file__).resolve().parents[6]))
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    root, out = os.path.abspath(args.root), os.path.abspath(args.out)
    os.makedirs(out, exist_ok=True)

    layer_files = Counter()
    layer_nofm = Counter()
    kind_files = Counter()
    field_hits = Counter()
    value_hits = defaultdict(Counter)
    unmapped = defaultdict(Counter)
    missing_required = Counter()
    records = []
    required_l1 = [f["name"] for f in lr.FIELDS if f.get("required")]

    for base, dirs, files in os.walk(root):
        dirs[:] = [d for d in dirs if d not in (".git", ".obsidian", "__pycache__")]
        for name in files:
            if not name.lower().endswith(".md"):
                continue
            path = os.path.join(base, name)
            if is_excluded(path):
                continue
            rel = path[len(root):].lstrip(SEP)
            layer = rel.split(SEP)[0].split("-")[0]
            fields = read_fields(path)
            if fields is None:
                layer_nofm[layer] += 1
                records.append({"file": rel, "kind": None, "issue": "no_frontmatter"})
                continue
            layer_files[layer] += 1
            kind = fields.get("kind") or infer_kind(fields)
            kind_files[kind or "(未判定)"] += 1
            for f in lr.FIELDS:
                if f["name"] in fields:
                    field_hits[f["name"]] += 1
            for f in required_l1:
                if f not in fields:
                    missing_required[f] += 1
            for scheme, field in (("status", "status"), ("importance", "importance"),
                                  ("confidence", "confidence"), ("constraint", "constraint"),
                                  ("data_class", "data_type"), ("asset_category", "asset_category"),
                                  ("record_type", "record_type"), ("input_type", "input_type"),
                                  ("mail_direction", "mail_direction"), ("mail_state", "mail_status"),
                                  ("kind", "type")):
                val = fields.get(field)
                if val is None:
                    continue
                key = "%s:%s" % (scheme, val)
                value_hits[scheme][key] += 1
                if scheme not in ("kind",) and map_value(scheme, val) is None:
                    canon = lr.VOCAB[scheme]["values"]
                    if str(val) not in canon:
                        unmapped[scheme][key] += 1
            records.append({"file": rel, "kind": kind, "status": fields.get("status"),
                            "type": fields.get("type")})

    total = sum(layer_files.values())
    L = []
    ts = datetime.now().strftime("%Y-%m-%dT%H:%M:%S")
    L.append("---")
    L.append('apiVersion: "logan/v1"')
    L.append('kind: "report"')
    L.append('profile: "logan/report@1.0.0"')
    L.append('title: "BZ223-全库只读体检报告"')
    L.append('id: "fh-bz223-corpus-audit"')
    L.append('status: "active"')
    L.append('version: "1.0.0"')
    L.append('created: "%s"' % ts)
    L.append('updated: "%s"' % ts)
    L.append('creator: "logan-codex-260704"')
    L.append('owner: "主人"')
    L.append('layer: "B"')
    L.append('data_class: "internal"')
    L.append('report_type: "体检"')
    L.append('description: "BZ223 迁移前的全库只读体检，由 plan-migration.py 生成。"')
    L.append("---")
    L.append("")
    L.append("# BZ223-全库只读体检报告")
    L.append("")
    L.append("> 只读产出，未修改任何被扫描文件。排除范围：`历史版本-*` 目录。现行知识层仅为 A/K。")
    L.append("")
    L.append("## 一、范围")
    L.append("")
    L.append("| 层 | 有 frontmatter | 无 frontmatter |")
    L.append("|---|---|---|")
    for layer in sorted(set(list(layer_files) + list(layer_nofm))):
        L.append("| %s | %d | %d |" % (layer, layer_files[layer], layer_nofm[layer]))
    L.append("| **合计** | **%d** | **%d** |" % (total, sum(layer_nofm.values())))
    L.append("")
    L.append("## 二、kind 判定分布")
    L.append("")
    L.append("| kind | 文件数 |")
    L.append("|---|---|")
    for k, c in kind_files.most_common():
        L.append("| `%s` | %d |" % (k, c))
    L.append("")
    L.append("## 三、L1 必填字段覆盖率（缺失数）")
    L.append("")
    L.append("| 字段 | 已有 | 缺失 | 覆盖率 |")
    L.append("|---|---|---|---|")
    for f in required_l1:
        have = field_hits[f]
        miss = missing_required[f]
        cov = (have / total * 100) if total else 0
        L.append("| `%s` | %d | %d | %.1f%% |" % (f, have, miss, cov))
    L.append("")
    L.append("## 四、待映射取值（未命中词表，需人工复核）")
    L.append("")
    for scheme, counter in sorted(unmapped.items(), key=lambda x: -sum(x[1].values())):
        L.append("### %s（%d 个未映射取值，共 %d 次）"
                 % (scheme, len(counter), sum(counter.values())))
        L.append("")
        for k, c in counter.most_common(15):
            L.append("- `%s` × %d" % (k, c))
        L.append("")
    L.append("## 五、主要取值分布（原始）")
    L.append("")
    for scheme in ("status", "kind", "data_class", "confidence", "importance", "constraint"):
        if scheme not in value_hits:
            continue
        L.append("### %s" % scheme)
        L.append("")
        for k, c in value_hits[scheme].most_common(15):
            L.append("- `%s` × %d" % (k, c))
        L.append("")

    md = "\n".join(L) + "\n"
    with open(os.path.join(out, "全库只读体检报告.md"), "w", encoding="utf-8-sig", newline="\n") as fh:
        fh.write(md)
    with open(os.path.join(out, "migration-plan.json"), "w", encoding="utf-8", newline="\n") as fh:
        json.dump({"total": total, "kindDistribution": dict(kind_files),
                   "missingRequired": dict(missing_required),
                   "unmapped": {k: dict(v) for k, v in unmapped.items()},
                   "records": records}, fh, ensure_ascii=False, indent=2)
    print("体检完成：%d 份文件（%d 份无 frontmatter）" % (total, sum(layer_nofm.values())))
    print("报告 -> %s" % os.path.join(out, "全库只读体检报告.md"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
