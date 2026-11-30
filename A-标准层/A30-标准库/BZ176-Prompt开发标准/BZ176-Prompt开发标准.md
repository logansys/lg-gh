---
title: "Prompt开发标准"
id: BZ176-Prompt开发标准
type: 开发标准
constraint: 中
status: current
version: "0.08"
created: "2026-07-07 18:08"
updated: "2026-08-11 15:42"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ127-Prompt设计标准"]
depended_by: []
lifecycle: 长期有效
---

# Prompt开发标准

> **定位**：定义Logan中Prompt的开发规范——如何编写、维护、版本管理Prompt。
> **回答**：Prompt写在哪、遵循什么风格、怎么版本化、怎么测试Prompt效果。
> **推导**：BZ127定义了Prompt设计原则 > 需要具体的开发规范 > BZ176定义Prompt开发。
> **关键关系**：上游BZ127(Prompt设计)，独立标准。
> **约束力**：中——正式Skill中的Prompt必须遵守。

---

## 一、概述

Prompt开发标准指引Agent如何编写结构化的、可维护的Prompt。核心原则：Prompt是代码，应该像代码一样管理。

---

## 硬规则（MUST）

### MUST-01：Prompt存放位置

| Prompt类型 | 存放位置 |
|------|------|
| Skill内置Prompt | 来源 K 事项 `SX-专属标准/孵化库/{Skill}/agents/`；发布后随 A 层 Skill 包 |
| Agent系统Prompt | 对应事项的 SX-文件库/配置/Agent配置/ |
| 临时Prompt | K02-草稿箱/收件/临时Prompt/ |

### MUST-02：Prompt必须字段

每个结构化Prompt MUST包含：
```
## 角色
{Agent的角色定义}

## 上下文
{当前任务背景}

## 输入
{输入数据格式}

## 输出
{期望输出格式}

## 约束
{硬性限制条件}
```

### MUST-03：Prompt版本管理

Prompt修改MUST记录版本号和历史变更，类似于代码的Changelog。

---


---

## 软规则（SHOULD）

**SHOULD-01**：Prompt修改后SHOULD在测试环境中验证效果后再发布。

**SHOULD-02**：长期使用的Prompt SHOULD定期评估效果（建议每月一次）。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT在Prompt中硬编码敏感信息（密钥/Token/个人L3数据）。

**MUST-NOT-02**：MUST NOT在未通知主人的情况下修改已发布Skill的核心Prompt逻辑。

## 变更记录
- v0.08 (2026-11-19): Z-临时层退役，临时 Prompt 改入 K02-草稿箱/收件。
- v0.07 (2026-11-05): 配置与参数改为事项导向，引用从 U90 本地配置改为对应事项的 SX-文件库/配置。
- v0.06 (2026-11-05): 修复 B/F/Q/S 实体退役后的现行路径引用；历史变更记录不改写。
- v0.05 (2026-11-03 21:42): Skill Prompt 孵化位置由 B 层改为来源 K 事项。
- v0.04 (2026-08-11 15:42): 取消 C-导航层——Agent 系统 Prompt 存放位置由 C-导航层/Agent配置/ 改为 F-基础信息层/F30-基础信息库/Agent配置/（对齐 BZ185）。
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ176-Prompt开发标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): Prompt存放位置+五区块格式+版本管理。
