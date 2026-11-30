---
title: "Resource设计标准"
id: BZ126-Resource设计标准
type: 设计标准
constraint: 高
status: current
version: "0.03"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ118-数据管线标准", "BZ110-元模型标准"]
depended_by: ["A25/A40"]
lifecycle: 长期有效
relations:
  - target: BZ118-数据管线标准
    type: derived-from
    note: "BZ118定义了数据管线和数据分类，本文件定义如何设计每个Resource的结构"
  - target: BZ110-元模型标准
    type: type-basis
    note: "Resource是三种基元实体之一，语义身份与物理表示分离"
---

# Resource设计标准

> **定位**：规定 Resource（数据资产）的设计规则。如何定义 Schema、如何处理多种物理格式、如何管理并发访问。
> **回答**：Resource 怎么设计——数据长什么样、多种格式怎么同步、多 Skill 同时读写怎么办。
> **推导**：BZ118 定义了数据管线和分类 + BZ110 定义了 Resource 的语义身份原则 → 需要具体的 Resource 设计规则。
> **关键关系**：上游 BZ118（数据管线）+ BZ110（元模型），下游被 A25（数据标准）、A40（开发标准）依赖。
> **约束力**：高——创建或修改 Resource 时必须遵守。

---

## 硬规则（MUST）

### 一、语义身份优先

**MUST-01**：Resource 的语义身份 MUST 与物理表示分离。Paper 永远是 Paper，PDF/Markdown/Embedding 只是它的不同表示。

**MUST-02**：每个 Resource MUST 有唯一的语义 ID。同一 Resource 的多种物理表示 MUST 共享同一 ID。

### 二、Schema 定义

**MUST-03**：每个 Resource 类型 MUST 定义 Schema：必填字段、可选字段、关系字段、校验规则。

**MUST-04**：Schema MUST 在 Resource 首次创建时定义，后续修改需版本号递增。

### 三、多表示管理

**MUST-05**：Resource 有多种物理表示时 MUST 指定优先级：主表示（Markdown）→ 导出表示（PDF/HTML）→ 检索表示（Embedding）。

**MUST-06**：修改主表示后，导出表示 MUST 在下次读取前重新生成。不一致时以主表示为准。

### 四、并发访问

**MUST-07**：Resource 被多个 Skill 同时读写时，MUST 遵守"后者合并"原则——后写入者负责读取当前版本 → 合并 → 写入。MUST NOT 覆盖写入。

**MUST-08**：频繁并发读写的 Resource MUST 拆分粒度，减少锁冲突。

### 五、生命周期

**MUST-09**：每个 Resource MUST 标注生命周期状态：draft → active → archived → deleted。

**MUST-10**：Resource 删除前 MUST 检查依赖——有 Skill 仍引用则 MUST NOT 删除。

---

## 软规则（SHOULD）

**SHOULD-01**：Resource YAML 应包含 source（来源）和 creator（创建 Skill）字段。

**SHOULD-02**：导出表示应由专门的导出 Skill 统一管理，不由各 Skill 自行生成。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT 在未定义 Schema 的情况下创建 Resource。

**MUST-NOT-02**：MUST NOT 用物理格式作为 Resource 的唯一标识。

---

## 变更记录
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ126-Resource设计标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-08 02:10): 第一版。语义身份优先、Schema定义、多表示管理、并发访问、生命周期。