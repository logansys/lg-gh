---
title: "Backup标准"
id: BZ211-Backup标准
type: 部署标准
constraint: 高
status: current
version: "0.04"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ163-Rollback标准"]
depended_by: ["BZ212"]
lifecycle: 长期有效
---

# Backup标准

> **定位**：定义Logan的备份策略——备份什么、备份频率、备份存储位置。
> **回答**：什么时候做全量备份、增量备份怎么做、备份验证怎么确保可用。
> **推导**：数据安全需要备份机制 > BZ211定义备份策略。
> **关键关系**：上游BZ163(回滚)，下游被BZ212(恢复)。
> **约束力**：高——重大操作前必须备份。

---

## 一、概述

Backup是Logan的数据安全底线。备份要完整、可恢复、定期执行。

---

## 硬规则（MUST）

### MUST-01：备份触发时机

以下情况MUST在执行前触发全量备份：
- 一级目录变更
- 批量文件迁移(≥10个文件)
- 标准/Skill的退役操作
- 版本大升级(+1.0)

### MUST-02：备份内容

全量备份MUST包含：
- A/K 两层所有.md文件
- AGENTS.md
- config.yaml
- .gitignore(如果使用Git)

### MUST-03：备份验证

每次备份完成后 MUST 至少抽查3-5个文件确认内容完整、编码正确。

---


---

## 软规则（SHOULD）

**SHOULD-01**：备份文件SHOULD存储在Logan外部（如云盘/USB），防止单点故障。

**SHOULD-02**：每月SHOULD至少执行一次全面的备份验证——确认备份可恢复。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT在重大操作前跳过备份——备份是回滚的唯一保障。

**MUST-NOT-02**：MUST NOT覆盖上一次成功的备份（保留最近3次备份）。

## 变更记录
- v0.04 (2026-11-19): 全量备份范围收敛为 A/K 两层。
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ211-Backup标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): 四触发条件+备份内容+验证要求。
