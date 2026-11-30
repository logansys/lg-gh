---
title: "Bug标准"
id: BZ196-Bug标准
type: 质量标准
constraint: 高
status: current
version: "0.04"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ195-自评审标准"]
depended_by: ["BZ215-Logan问题自动反馈标准"]
lifecycle: 长期有效
---

# Bug标准

> **定位**：定义Logan的Bug管理规范——Bug怎么记录、怎么分类、怎么追踪、怎么零复发。
> **回答**：Bug记录格式、Bug严重度分级、Bug零复发机制。
> **推导**：任何系统都有Bug > 需要规范化管理 > BZ196定义Bug标准。
> **关键关系**：上游BZ195(自评审)，独立标准。
> **约束力**：高——所有发现的Bug必须按此标准记录。

---

> **自动反馈联动（2026-08-10）**：Bug 发现后，除按本标准记录与零复发追踪外，默认按 [[BZ215-Logan问题自动反馈标准|BZ215-Logan问题自动反馈标准]] 自动邮件反馈服务端（证据门禁、脱敏、去重、优先级）。

## 一、概述

Bug标准实现"零复发"理念：每个Bug不仅修复，还要分析根因并建立防护机制。

---

## 硬规则（MUST）

### MUST-01：Bug记录模板

```yaml
bug:
  id: "bug-{序号}"
  severity: "P0"|"P1"|"P2"
  discovered_by: "{Agent名}"
  discovered_at: "YYYY-MM-DD HH:MM"
  description: "{Bug描述}"
  root_cause: "{根因分析}"
  fix: "{修复方案}"
  prevention: "{零复发措施}"
  status: "open"|"fixing"|"fixed"|"verified"
```

### MUST-02：严重度分级

| 级别 | 定义 | 示例 |
|:--:|------|------|
| P0 | 数据丢失/系统不可用 | 编码错误导致乱码 |
| P1 | 功能错误/标准冲突 | 文档引用断裂 |
| P2 | 格式/体验问题 | 术语不一致 |

### MUST-03：零复发机制

每个Bug修复后 MUST：
1. 分析根因(不是现象)
2. 添加防护规则(到对应标准/Agent配置)
3. 如果同类问题可能再出现 → 提升为ADR

---


---

## 软规则（SHOULD）

**SHOULD-01**：Bug修复后SHOULD在对应的标准/文档中添加防护规则，防止同类Bug复发。

**SHOULD-02**：P0级Bug SHOULD在修复后写为ADR，记录根因和系统改进措施。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT在未分析根因的情况下关闭Bug（只修复现象不算修复）。

**MUST-NOT-02**：MUST NOT将P0级Bug降级处理——数据丢失/系统不可用永远是P0。

## 变更记录
- v0.04 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ196-Bug标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.03 (2026-08-10 20:11): 标准联动——Bug 发现后默认按 BZ215-Logan问题自动反馈标准 自动邮件反馈服务端；depended_by 登记 BZ215。
- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): Bug模板+三级严重度+零复发机制。
