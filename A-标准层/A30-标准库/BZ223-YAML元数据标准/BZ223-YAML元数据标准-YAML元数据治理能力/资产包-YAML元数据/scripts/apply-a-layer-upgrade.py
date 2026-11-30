#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""O1：BZ223 升 A 层 —— 一次性升级脚本（带备份、可干跑、可回滚）。

动作：
  1) 新建 A30-标准库/BZ223-YAML元数据标准/（正文 + schema + registry + scripts）
  2) 引用重接：16 个 A 层文件的 BZ137 引用改为 BZ223（改前逐个备份、版本递增、追加变更记录）
  3) BZ137-Schema标准 目录整体移入 A98-回收站，frontmatter 状态置 archived

用法：
  py -3 apply-a-layer-upgrade.py --candidate <候选目录> --dry-run
  py -3 apply-a-layer-upgrade.py --candidate <候选目录> --apply

候选目录由调用方按当前实例 K20 事项注册表解析；脚本不在 A 层硬编码任何
服务端本机事项编号或容器路径。

版本：1.1（2026-11-09）
"""

import argparse
import os
import re
import shutil
import sys
from datetime import datetime
from pathlib import Path

ROOT = str(Path(__file__).resolve().parents[6])
CAND = ""
A30 = os.path.join(ROOT, "A-标准层", "A30-标准库")
A98 = os.path.join(ROOT, "A-标准层", "A98-回收站")
DEST = os.path.join(A30, "BZ223-YAML元数据标准")
ASSET_DEST = os.path.join(DEST, "BZ223-YAML元数据标准-YAML元数据治理能力", "资产包-YAML元数据")
SRC137 = os.path.join(A30, "BZ137-Schema标准")
DST137 = os.path.join(A98, "BZ137-Schema标准-20260928")
COPY_SUBSETS = ["schema", "registry", "scripts"]
MAIN_SRC = "FH-BZ223-YAML元数据标准-candidate.md"
MAIN_DST = "BZ223-YAML元数据标准.md"
TS = datetime.now().strftime("%Y-%m-%d %H:%M")
STAMP = datetime.now().strftime("%Y%m%d-%H%M")

REF_FILES = [
    r"A-标准层/A10-标准导航/README.md",
    r"A-标准层/A30-标准库/BZ114-术语标准/术语对照表.md",
    r"A-标准层/A30-标准库/BZ114-术语标准/BZ114-术语标准.md",
    r"A-标准层/A30-标准库/BZ125-Skill设计标准/BZ125-Skill设计标准-评审skill/SK101-评审-定稿方案.md",
    r"A-标准层/A30-标准库/BZ138-分级分类标准/BZ138-分级分类标准.md",
    r"A-标准层/A30-标准库/BZ139-ID体系标准/BZ139-ID体系标准.md",
    r"A-标准层/A30-标准库/BZ140-关系标准/BZ140-关系标准.md",
    r"A-标准层/A30-标准库/BZ141-追溯标准/BZ141-追溯标准.md",
    r"A-标准层/A30-标准库/BZ145-质量元标准/BZ145-质量元标准.md",
    r"A-标准层/A30-标准库/BZ146-生命周期标准/BZ146-生命周期标准.md",
    r"A-标准层/A30-标准库/BZ147-采集数据标准/BZ147-采集数据标准.md",
    r"A-标准层/A30-标准库/BZ152-合规标准/BZ152-合规标准.md",
    r"A-标准层/A30-标准库/BZ154-所有权标准/BZ154-所有权标准.md",
    r"A-标准层/A30-标准库/BZ173-编码标准/BZ173-编码标准.md",
    r"A-标准层/A30-标准库/BZ174-文档开发标准/BZ174-文档开发标准.md",
]
OLD_NAME = "BZ137-Schema标准"
NEW_NAME = "BZ223-YAML元数据标准"
REPLACE_RULES = [
    (OLD_NAME, NEW_NAME),
    ("BZ137-Schema", NEW_NAME),
    ("BZ137(Schema)", "BZ223(YAML元数据)"),
    ("BZ137", "BZ223"),
]


def repoint(text):
    for old, new in REPLACE_RULES:
        text = text.replace(old, new)
    return text


def log(msg):
    print(msg)


def read(path):
    with open(path, "rb") as fh:
        raw = fh.read()
    return raw.decode("utf-8-sig"), raw.startswith(b"\xef\xbb\xbf")


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8-sig", newline="\n") as fh:
        fh.write(text)


def backup(path):
    name = os.path.basename(path)
    stem = os.path.splitext(name)[0]
    bdir = os.path.join(os.path.dirname(os.path.realpath(ROOT)), "LoganYamlMigrationTransactions", os.path.relpath(os.path.dirname(path), ROOT), stem)
    os.makedirs(bdir, exist_ok=True)
    dst = os.path.join(bdir, "%s-%s" % (STAMP, name))
    shutil.copy2(path, dst)
    return dst


def bump_and_log(text, note):
    m = re.search(r'(?m)^version:\s*"(\d+)\.(\d+)"\s*$', text)
    if m:
        newv = "%s.%02d" % (m.group(1), int(m.group(2)) + 1)
        text = text[:m.start()] + 'version: "%s"' % newv + text[m.end():]
    else:
        newv = ""
    text = re.sub(r'(?m)^updated:\s*".*?"\s*$', 'updated: "%s"' % TS, text, count=1)
    entry = "- v%s (%s): %s" % (newv or "?", TS, note)
    if "## 变更记录" in text:
        text = text.replace("## 变更记录", "## 变更记录\n" + entry, 1)
    else:
        text = text.rstrip() + "\n\n## 变更记录\n" + entry + "\n"
    return text


def step1_create_a_layer(dry):
    if os.path.exists(DEST):
        log("[1] 跳过：%s 已存在" % DEST)
        return
    log("[1] 新建 A 层标准包 -> %s" % DEST)
    if dry:
        return
    os.makedirs(DEST, exist_ok=True)
    src_main = os.path.join(CAND, MAIN_SRC)
    text, _ = read(src_main)
    text = text.replace('layer: "B"', 'layer: "A"', 1)
    text = text.replace('status: "review"', 'status: "active"', 1)
    text = text.replace('id: "fh-bz223-yaml-metadata-standard"', 'id: "bz223-yaml-metadata-standard"', 1)
    text = text.replace('title: "FH-BZ223-YAML元数据标准（候选）"', 'title: "BZ223-YAML元数据标准"', 1)
    text = re.sub(r'(?m)^upgrade_target:.*\n', "", text)
    text = re.sub(r'(?m)^updated:.*$', 'updated: "%s"' % TS, text, count=1)
    text = text.replace("# BZ223-YAML元数据标准（候选）", "# BZ223-YAML元数据标准", 1)
    text = re.sub(r'(?m)^## 变更记录\n', '## 变更记录\n- v1.0.1 (%s): 自 B 层候选 FH-BZ223-YAML元数据标准-candidate 升格 A 层；layer B→A、status review→active、id 去 fh- 前缀；承接 BZ137-Schema标准。\n' % TS, text, count=1)
    write(os.path.join(DEST, MAIN_DST), text)
    for sub in COPY_SUBSETS:
        s = os.path.join(CAND, sub)
        if os.path.isdir(s):
            shutil.copytree(s, os.path.join(ASSET_DEST, sub), dirs_exist_ok=True)
            shutil.rmtree(os.path.join(ASSET_DEST, sub, "__pycache__"), ignore_errors=True)
    log("    正文 + %s 已复制" % "、".join(COPY_SUBSETS))


def step2_repoint(dry):
    log("[2] 引用重接 %d 个文件" % len(REF_FILES))
    for rel in REF_FILES:
        path = os.path.join(ROOT, rel)
        if not os.path.exists(path):
            log("    ✗ 缺失: %s" % rel)
            continue
        text, _ = read(path)
        if "BZ137" not in text:
            log("    - 无引用，跳过: %s" % os.path.basename(rel))
            continue
        n = text.count("BZ137")
        text = repoint(text)
        if dry:
            log("    将改写 %-2d 处: %s" % (n, rel))
            continue
        backup(path)
        text = bump_and_log(text, "引用重接——BZ137-Schema标准 废止，字段标准权威源改为 BZ223-YAML元数据标准。")
        write(path, text)
        log("    ✓ 改写 %-2d 处: %s" % (n, rel))


def step3_archive(dry):
    if not os.path.isdir(SRC137):
        log("[3] 跳过：BZ137 源目录不存在")
        return
    log("[3] BZ137 废止归档 -> %s" % DST137)
    if dry:
        return
    if not os.path.exists(DST137):
        shutil.move(SRC137, DST137)
    main = os.path.join(DST137, "BZ137-Schema标准.md")
    if os.path.exists(main):
        text, _ = read(main)
        text = text.replace("status: current", "status: archived", 1)
        text = bump_and_log(text, "废止归档——由 BZ223-YAML元数据标准 承接（2026-09-28）。")
        write(main, text)


def main():
    global CAND
    ap = argparse.ArgumentParser()
    ap.add_argument("--candidate", required=True, help="由当前实例 K20 解析出的 BZ223 候选目录")
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()
    CAND = str(Path(args.candidate).resolve())
    if not os.path.isdir(CAND):
        log("候选目录不存在: %s" % CAND)
        return 2
    dry = not args.apply
    log("模式: %s" % ("干跑（不写盘）" if dry else "执行（写盘）"))
    step1_create_a_layer(dry)
    step2_repoint(dry)
    step3_archive(dry)
    log("完成。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
