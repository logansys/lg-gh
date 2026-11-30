---
title: "Checklist标准"
id: BZ202-Checklist标准
type: 质量标准
constraint: 中
status: current
version: "0.03"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ195-自评审标准", "BZ198-验收标准"]
depended_by: []
lifecycle: 长期有效
---

# Checklist标准

> **定位**：定义Logan中各类Checklist的通用格式和管理规范。
> **回答**：Checklist什么格式、怎么打分、怎么追踪完成情况。
> **推导**：多个标准中用到Checklist > 需要统一的格式规范 > BZ202定义Checklist。
> **关键关系**：上游BZ195(自评审)+BZ198(验收)，独立标准。
> **约束力**：中——所有Checklist遵循统一格式。

---

## 一、概述

Checklist是Logan质量体系的核心工具。每个标准的Checklist都遵循此通用格式。

---

## 硬规则（MUST）

### MUST-01：Checklist通用格式

```markdown
## {Checklist名称}

| # | 检查项 | 标准 | 结果 | 备注 |
|:--:|------|------|:--:|------|
| 1 | {项1} | {通过标准} | ✅/❌ | |
```

### MUST-02：通过标准

- 所有MUST项必须通过(✅)
- SHOULD项建议通过(≥80%)
- 有❌ → 必须记录原因和修复计划

---


---

## 软规则（SHOULD）

**SHOULD-01**：Checklist SHOULD按场景分类管理（合规类/评审类/发布类），避免混用。

**SHOULD-02**：每个Checklist SHOULD注明最后更新时间和负责人。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT在Checklist中有未通过的MUST项时标记为"通过"。

**MUST-NOT-02**：MUST NOT重复创建功能相同的Checklist——先查A60模板是否已存在。

## 变更记录
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ202-Checklist标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): 通用Checklist格式+通过标准。