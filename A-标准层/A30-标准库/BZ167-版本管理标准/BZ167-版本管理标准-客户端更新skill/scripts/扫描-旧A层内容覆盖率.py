# -*- coding: utf-8 -*-
"""扫描-旧A层内容覆盖率.py —— 旧 A 层的「内容级有用性」筛查（跨平台，Python 3）。

背景：代际迁移的路径级判定（结构映射表）与字节级判定（MD5 五态）都抓不到这一类——
      「路径有映射、字节不一致、新旧各有独立内容」的件。若按「无现行对应」整批退役，
      可能误丢有价值资产（KEDB EX-048/EX-049 即由此暴露）。
做法：对每个「有 mapped_dir」的旧文件，与现行对应文件逐行比对，计算
      客户端独有行占比 = 旧文件独有行 / 旧文件有效行；超阈值（默认 0.15）列入需人工裁定。
用法：
  python3 扫描-旧A层内容覆盖率.py --check selfcheck-20261006.json \
      --old "<旧A层根>" --new "<现行A层根>" --out 内容覆盖率报告.md --tsv 内容覆盖率明细.tsv
注意：占比只是**筛查信号**，不是判决——旧编号/旧路径的行也会计为「独有」，
      最终以人工看独有行样例为准。
"""
import argparse
import json
import os
import re
import sys

# 结构性噪声：只含旧编号（A0505 之类）或旧 A 层路径的行，不计入「实质独有」
LEGACY_ID = re.compile(r"\bA\d{3,4}[a-z]?\b")
LEGACY_PATH = re.compile(r"A-标准层\s*/\s*A\d", re.IGNORECASE)


def is_structural(s):
    return bool(LEGACY_ID.search(s)) or bool(LEGACY_PATH.search(s))


SKIP_KEYS = (
    "version", "updated", "created", "id", "domain", "depends_on", "depended_by",
    "creator", "owner", "manager", "status", "title", "type", "lifecycle",
    "related_matters", "related_standards", "constraint",
)


def load_lines(path):
    """读文件并归一为可比较行集合（跳过 frontmatter 键、分隔线、空行）。"""
    try:
        with open(path, "r", encoding="utf-8-sig", errors="replace") as fh:
            raw = fh.read()
    except OSError:
        return None, None
    kept = []
    for ln in raw.replace("\r\n", "\n").split("\n"):
        s = ln.strip()
        if not s or s in ("---", "***"):
            continue
        if ":" in s and s.lstrip("-*# ").split(":", 1)[0].strip().lower() in SKIP_KEYS:
            continue
        kept.append(s)
    return kept, set(kept)


def resolve_new(new_root, mapped_dir, old_rel):
    """按 mapped_dir（目录或文件）解析现行对应文件。"""
    if not mapped_dir:
        return None
    target = os.path.join(new_root, mapped_dir.replace("/", os.sep))
    if os.path.isdir(target):
        cand = os.path.join(target, os.path.basename(old_rel))
        return cand if os.path.isfile(cand) else None
    return target if os.path.isfile(target) else None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", required=True, help="自检 JSON 路径")
    ap.add_argument("--old", required=True, help="旧 A 层根目录")
    ap.add_argument("--new", required=True, help="现行 A 层根目录")
    ap.add_argument("--out", default="内容覆盖率报告.md")
    ap.add_argument("--tsv", default="内容覆盖率明细.tsv")
    ap.add_argument("--threshold", type=float, default=0.15)
    ap.add_argument("--sample", type=int, default=8, help="每件列出的独有行样例数")
    args = ap.parse_args()
    with open(args.check, "r", encoding="utf-8-sig") as fh:
        data = json.load(fh)
    files = data if isinstance(data, list) else data.get("files", [])
    rows, flagged, skipped = [], [], 0
    for item in files:
        rel, mapped = item.get("path"), item.get("mapped_dir")
        if not mapped:
            continue
        if rel.startswith("A-标准层/"):
            rel_old = rel[len("A-标准层/"):]
            mapped_new = mapped[len("A-标准层/"):] if mapped.startswith("A-标准层/") else mapped
        else:
            rel_old, mapped_new = rel, mapped
        old_path = os.path.join(args.old, rel_old.replace("/", os.sep))
        new_path = resolve_new(args.new, mapped_new, rel_old)
        if not os.path.isfile(old_path) or not new_path:
            skipped += 1
            continue
        old_lines, old_set = load_lines(old_path)
        _, new_set = load_lines(new_path)
        if not old_lines:
            skipped += 1
            continue
        uniq = [x for x in old_lines if x not in new_set]
        ratio = len(uniq) / float(len(old_lines))
        subst = [x for x in uniq if not is_structural(x)]
        subst_ratio = len(subst) / float(len(old_lines))
        rec = {"path": rel, "mapped": mapped, "old_lines": len(old_lines),
               "unique_old": len(uniq), "ratio": round(ratio, 3),
               "subst": len(subst), "subst_ratio": round(subst_ratio, 3),
               "samples": subst[: args.sample] or uniq[: args.sample],
               "structural_only": len(uniq) - len(subst)}
        rows.append(rec)
        if subst_ratio > args.threshold:
            flagged.append(rec)
    rows.sort(key=lambda r: r["subst_ratio"], reverse=True)
    flagged.sort(key=lambda r: r["subst_ratio"], reverse=True)
    with open(args.tsv, "w", encoding="utf-8", newline="") as fh:
        fh.write("path\tmapped_dir\told_lines\tunique_old\tunique_ratio\t"
                 "substantive_unique\tsubstantive_ratio\tstructural_only\tflagged\n")
        for r in rows:
            fh.write("{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\t{}\n".format(
                r["path"], r["mapped"], r["old_lines"], r["unique_old"], r["ratio"],
                r["subst"], r["subst_ratio"], r["structural_only"],
                "Y" if r["subst_ratio"] > args.threshold else "N"))
    out = ["# 旧 A 层内容覆盖率报告", "",
           "- 自检 JSON：`{}`".format(args.check),
           "- 旧根：`{}`".format(args.old),
           "- 现行根：`{}`".format(args.new),
           "- 阈值：{}".format(args.threshold), "",
           "| 项 | 值 |", "|---|---:|",
           "| 参与比对 | {} |".format(len(rows)),
           "| **超阈值（需人工裁定）** | **{}** |".format(len(flagged)),
           "| 未比对上（缺旧件或现行无对应） | {} |".format(skipped), "",
           "> **口径**：`独有行占比` = 旧文件独有行 / 旧文件有效行（含旧编号、旧路径等结构性噪声）；"
           "`实质独有行占比` = 剔除这些噪声后的占比，**按它判超阈值**。"
           "两者都只是**筛查信号**，最终以人工看下方独有行样例为准。", "",
           "## 一、超阈值件（需人工裁定）", ""]
    for r in flagged:
        out += ["### {}".format(r["path"]), "",
                "- 现行对应：`{}`".format(r["mapped"]),
                "- 旧有效行 {} / 独有行 {}（其中结构性 {}）/ 独有占比 {} / **实质独有占比 {}**".format(
                    r["old_lines"], r["unique_old"], r["structural_only"], r["ratio"], r["subst_ratio"]),
                "", "实质独有行样例：", "", "```text"]
        for s in r["samples"]:
            out.append(s[:200])
        out += ["```", ""]
    out += ["## 二、其余参与比对件（按实质独有占比排序）", "",
            "| 旧路径 | 现行对应 | 旧行 | 独有 | 独有占比 | 实质独有 | 实质占比 |",
            "|---|---|---:|---:|---:|---:|---:|"]
    for r in rows:
        if r["subst_ratio"] > args.threshold:
            continue
        out.append("| `{}` | `{}` | {} | {} | {} | {} | {} |".format(
            r["path"], r["mapped"], r["old_lines"], r["unique_old"], r["ratio"],
            r["subst"], r["subst_ratio"]))
    out.append("")
    with open(args.out, "w", encoding="utf-8", newline="") as fh:
        fh.write("\n".join(out))
    print("参与比对 {} 件；超阈值 {} 件；未比对上 {}".format(len(rows), len(flagged), skipped))
    print("报告：{}".format(os.path.abspath(args.out)))
    print("明细：{}".format(os.path.abspath(args.tsv)))
    return 0


if __name__ == "__main__":
    sys.exit(main())

import argparse
import json
import os
import re
import sys

# 结构性噪声：只含旧编号（A0505 之类）或旧 A 层路径的行，不计入「实质独有」
LEGACY_ID = re.compile(r"\bA\d{3,4}[a-z]?\b")
LEGACY_PATH = re.compile(r"A-标准层\s*/\s*A\d", re.IGNORECASE)


def is_structural(s):
    return bool(LEGACY_ID.search(s)) or bool(LEGACY_PATH.search(s))
