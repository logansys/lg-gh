#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""BZ223 YAML 元数据标准 —— 资产生成器 / 漂移检测器。

用法：
  py -3 build-artifacts.py --out <候选目录>            生成 schema/ 与 registry/
  py -3 build-artifacts.py --out <候选目录> --check     只做漂移检测，不写盘
退出码：0 一致 / 1 存在漂移或写入失败。
"""

import argparse
import json
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import logan_registry as lr  # noqa: E402


def dumps(obj):
    return json.dumps(obj, ensure_ascii=False, indent=2) + "\n"


def strip_ts(text):
    """.md 生成物中的 created/updated 为运行时时间戳，比较时剔除。"""
    out = []
    for line in text.split("\n"):
        if line.startswith("created: ") or line.startswith("updated: "):
            continue
        out.append(line)
    return "\n".join(out)


def artifacts(root):
    """返回 {相对路径: 文本内容}。"""
    out = {}
    out["schema/envelope.schema.json"] = dumps(lr.build_envelope_schema())
    for kind in lr.KIND_FIELDS:
        out["schema/kinds/%s.schema.json" % kind] = dumps(lr.build_kind_schema(kind))
    for scheme in lr.VOCAB:
        out["schema/vocab/%s.json" % scheme] = dumps(lr.build_vocab_schema(scheme))
    out["schema/registry.json"] = dumps(lr.build_registry_snapshot())
    out["registry/字段登记表.md"] = lr.render_registry_md()
    return out


def write_text(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    # .md 统一 UTF-8 with BOM；.json 无 BOM
    enc = "utf-8-sig" if path.lower().endswith(".md") else "utf-8"
    with open(path, "w", encoding=enc, newline="\n") as fh:
        fh.write(text)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    root = os.path.abspath(args.out)

    arts = artifacts(root)
    drift = []
    for rel, text in sorted(arts.items()):
        path = os.path.join(root, rel.replace("/", os.sep))
        if args.check:
            if not os.path.exists(path):
                drift.append("缺失: %s" % rel)
                continue
            with open(path, "r", encoding="utf-8-sig") as fh:
                cur = fh.read()
            a = strip_ts(cur.replace("\r\n", "\n"))
            b = strip_ts(text)
            if a != b:
                drift.append("不一致: %s" % rel)
        else:
            write_text(path, text)

    if args.check:
        if drift:
            print("漂移检测：失败（%d 项）" % len(drift))
            for d in drift:
                print("  - " + d)
            return 1
        print("漂移检测：通过（%d 个产物与注册源一致）" % len(arts))
        return 0

    print("已生成 %d 个产物 -> %s" % (len(arts), root))
    print("  schema/envelope.schema.json")
    print("  schema/kinds/*.schema.json  (%d)" % len(lr.KIND_FIELDS))
    print("  schema/vocab/*.json          (%d)" % len(lr.VOCAB))
    print("  schema/registry.json")
    print("  registry/字段登记表.md")
    return 0


if __name__ == "__main__":
    sys.exit(main())
