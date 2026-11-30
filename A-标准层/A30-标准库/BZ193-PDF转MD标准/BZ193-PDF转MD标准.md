---
title: "PDF转MD标准"
id: BZ193-PDF转MD标准
type: 工程标准
constraint: 中
status: current
version: "2.03"
created: "2026-07-21 12:59"
updated: "2026-08-10 21:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ116-总体架构标准", "BZ147-采集数据标准"]
depended_by: ["SK-PDF转MD-Skill"]
lifecycle: 长期有效
---

# PDF转MD标准

> **定位**：定义 PDF 转 Markdown 的质量标准和数据完整性要求。工具选型和操作流程归属 A层 Skill 发布区 [[A-标准层/A30-标准库/BZ193-PDF转MD标准/BZ193-PDF转MD标准-PDF转MDskill/SKILL|BZ193-PDF转MD标准-PDF转MDskill]]。本标准为跨工具规范——任何 Agent 执行 PDF→MD 转换均须遵守。
> **回答**：PDF转MD的质量底线在哪、数据完整性怎么保证、编码和结构有什么强制要求。
> **推导**：PDF 是外部知识进入 Logan 的主要入口 → 转换质量直接影响下游 AI 处理 → 无标准会导致数据损耗在知识链中放大。

---

## 一、概述

本标准定义 PDF→MD 转换的质量底线。具体用什么工具、怎么装、怎么调参数，见 [[A-标准层/A30-标准库/BZ193-PDF转MD标准/BZ193-PDF转MD标准-PDF转MDskill/SKILL|BZ193-PDF转MD标准-PDF转MDskill]]。

---

## 二、硬规则（MUST）

### 2.1 编码和结构

**MUST-01**：转换后的 .md 文件 MUST 以 UTF-8 with BOM 编码写入。

**MUST-02**：标题层级、列表、段落分隔 MUST 保留原始结构。

**MUST-03**：表格行/列数 MUST 与原始 PDF 一致，内容不得错位。

### 2.2 数据安全

**MUST-04**：涉及敏感/机密 PDF 时 MUST 使用本地工具转换，禁止上传在线服务。

**MUST-05**：转换结果 MUST 保留来源追溯信息（原始文件名、转换工具、时间）。

### 2.3 质量验收

**MUST-06**：转换结果 MUST 经过质量检查（文本完整性、结构、表格、中文编码），不达标 MUST 换工具重试或标记人工处理。

---

## 三、软规则（SHOULD）

**SHOULD-01**：公式 SHOULD 转为可渲染的 LaTeX 格式。

**SHOULD-02**：同批次多份 PDF 转换 SHOULD 使用同一工具，保持输出一致。

**SHOULD-03**：PDF 原始文件 SHOULD 保留不删。

---

## 四、质量分级

| 级别 | 标准 | 处理 |
|:--:|------|------|
| ✅ A级 | 所有 MUST 项通过 | 直接入库 |
| ⚠️ B级 | 1-2 项轻微缺陷 | 入库+标记 |
| 🔧 C级 | 3+ 项缺陷 | 人工修复或换工具 |
| ❌ D级 | 严重缺陷 | 标记无法自动转换 |

---

## 变更记录
- v2.03 (2026-08-10 21:58): 断链修复——引用路径更新至 A 层新结构与 A50-Skill 新编号。
- v2.02 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ193-PDF转MD标准）、domain 统一为 A30-规范层、状态升级为 current。
- v2.01 (2026-08-04 12:45): 修复断链——SK-PDF转MD-Skill 引用更新为 A层 Skill 发布区 BZ193-PDF转MD标准-PDF转MDskill（Skill 迁移后旧路径失效）。
- v2.0 (2026-07-21 14:11): 重构为纯规范——去除工具选型/操作流程，仅保留质量标准。操作指南迁移至 P层 SK-PDF转MD-Skill。B层阶段结束，回归A层。
- v1.1 (2026-07-21 14:11): 短暂标记 deprecated（B层迁移），现恢复为 current。
- v1.0 (2026-07-21 12:59): 创建标准。
