---
title: "Skill模板"
id: mb102-Skill模板
type: 模板标准
constraint: 低
status: current
version: "1.03"
created: "2026-07-07 18:08"
updated: "2026-08-14 13:05"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["mb100-全局模板设计规范", "BZ119-Skill生命周期标准", "BZ125-Skill设计标准", "BZ175-Skill开发标准"]
depended_by: ["BZ125-Skill设计标准-Skill设计助手skill"]
lifecycle: 长期有效
templates:
  - "模板/Skill模板设计方案.md"
  - "模板/SKILL.md"
---

# Skill模板

> **定位**：为 Logan Skill 提供符合现行 Contract 与全生命周期规则的设计方案和初始化骨架。
> **母标准**：[[BZ125-Skill设计标准]]、[[BZ175-Skill开发标准]]
> **约束力**：低——可调整章节，但不得删去当前 Level 所需的 Contract、失败、回滚和验证信息。

## 一、模板组成

| 文件 | 用途 |
|---|---|
| [[Skill模板设计方案]] | 解释变量、适用范围和裁剪规则 |
| [[SKILL]] | 可直接复制为候选 `SKILL.md` 的初始化骨架 |

`SKILL.md` 是唯一必需文件。`agents/openai.yaml`、`scripts/`、`references/`、`assets/` 仅在真实需求存在时建立；不再生成固定七目录或强制 `skill.yaml`。

## 二、使用流程

1. 先由 SK198 完成复用判定、标准覆盖检查和 Level 判定。
2. 将 `SKILL.md` 复制到 P15 候选程序包并填充变量。
3. 按需要增加程序包资源，不创建空目录。
4. 候选进入 P20，由 SK199 按 BZ203 验证。
5. 通过后按 BZ178/BZ209 原子同步 P25、Registry、Manifest 和日志。

## 三、同步要求

当 BZ119、BZ125、BZ175、BZ178、BZ203 或 BZ209 的 Contract、阶段或发布门禁变化时，必须检查本模板及两个附属文件；未同步时标记 `sync_gap`。

## 变更记录
- v1.03 (2026-08-14 13:05): 发布准备版本同步——与 Manifest 对齐（2026-08-14 批量版本同步，变更记录此前遗漏，本次补记）。
- v1.02 (2026-08-11 21:35): 模板文件去下划线重命名（SX109 Phase 2）——`_SKILL.md` → `SKILL.md`，引用同步修正。
- v1.01 (2026-08-10 20:58): 元数据迁移——id 对齐目录（mb102-Skill模板）、domain 统一、状态升级为 current。

- v1.0 (2026-07-26 14:12): 对齐七状态生命周期、Contract、按需程序包、四态验证和原子发布；拆分设计方案与初始化模板。
- v0.2 (2026-07-07 18:08): 历史版本，采用强制 skill.yaml 与固定骨架。

