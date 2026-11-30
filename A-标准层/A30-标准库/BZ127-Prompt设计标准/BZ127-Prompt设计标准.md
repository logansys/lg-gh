---
title: "Prompt设计标准"
id: BZ127-Prompt设计标准
type: 设计标准
constraint: 中
status: current
version: "0.03"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ124-Agent设计标准"]
depended_by: ["A40"]
lifecycle: 长期有效
relations:
  - target: BZ124-Agent设计标准
    type: derived-from
    note: "BZ124定义了Agent设计规则，Prompt是Agent配置的载体"
---

# Prompt设计标准

> **定位**：规定 Agent Prompt 的设计规则。Prompt 不是独立资产，是 Agent 配置的载体。
> **回答**：Prompt 怎么写——必须包含什么、禁止写什么、风格要求。
> **推导**：BZ124 定义了 Agent 的会话协议和三态身份 → Prompt 是实现这些规则的具体载体。
> **约束力**：中——Agent 的 Prompt 设计应遵守，但可根据具体场景调整。

---

## 硬规则（MUST）

### 一、必须包含

**MUST-01**：Agent Prompt MUST 包含以下要素：
- 身份声明（我是谁、我的名称）
- 能力范围（我能做什么、不能做什么）
- 行为规则（关键约束、禁止事项）
- 输出格式（回复格式、文件引用规则）

**MUST-02**：Prompt MUST 引用 Logan 标准体系：AGENTS.md 路径、A 层标准索引、Skill Registry 位置。

### 二、风格规范

**MUST-03**：Prompt MUST 使用中文。专业术语用 English（中文）格式。

**MUST-04**：Prompt MUST 使用指令式语气（"MUST/MUST NOT/SHOULD"），不用模糊表述（"尽量/最好/可能"）。

**MUST-05**：Prompt MUST 保持 500 行以内。超过 500 行时，将详细规则迁移到 references/ 文件，Prompt 中只留引用路径。

---

## 软规则（SHOULD）

**SHOULD-01**：Prompt 应分层组织：核心约束（500 字内优先加载）→ 详细规则（按需引用）。

**SHOULD-02**：评审态 Prompt 应包含强制质疑提示："先找问题，再找优点"。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT 在 Prompt 中硬编码绝对路径（用相对路径或变量）。

**MUST-NOT-02**：MUST NOT 在 Prompt 中包含 API Key、Token 等敏感信息。

**MUST-NOT-03**：MUST NOT 在 Prompt 中复制整套标准文档内容——引用文件路径即可。

---

## 变更记录
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ127-Prompt设计标准）、domain 统一为 A30-规范层、状态升级为 current。
- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-08 02:15): 第一版。必须包含、风格规范、禁止事项。