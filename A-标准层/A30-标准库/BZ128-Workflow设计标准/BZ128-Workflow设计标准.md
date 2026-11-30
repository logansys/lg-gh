---
title: "Workflow设计标准"
id: BZ128-Workflow设计标准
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
depends_on: ["BZ125-Skill设计标准", "BZ119-Skill生命周期标准"]
depended_by: ["A40"]
lifecycle: 长期有效
relations:
  - target: BZ125-Skill设计标准
    type: derived-from
    note: "BZ125定义了Skill接口和组合规则，Workflow是实现组合的具体方式"
---

# Workflow设计标准

> **定位**：规定 Skill 内部和 Skill 之间的工作流编排规则。Workflow 内置于 Skill，不是独立实体。
> **回答**：Workflow 怎么设计——串行/并行/条件编排、失败传播、版本规则。
> **推导**：BZ125-Skill设计定义了组合编排原则 → Workflow 是实现编排的具体模式。
> **约束力**：高——L3+ Skill 的 Workflow 必须遵守。

---

## 硬规则（MUST）

### 一、编排模式

**MUST-01**：Workflow MUST 支持三种编排模式：

| 模式 | 符号 | 说明 |
|------|:--:|------|
| 串行 | A→B→C | 按顺序执行，前一步成功才进入下一步 |
| 并行 | A‖B‖C | 同时执行，全部完成才汇总 |
| 条件 | A?B:C | A 的结果决定执行 B 还是 C |

**MUST-02**：L2+ Skill 使用组合编排时，必须在 SKILL.md 执行流程章节中画出 Workflow 图。

### 二、失败传播

**MUST-03**：串行 Workflow 中任一步失败 MUST 停止后续步骤，返回失败信息。

**MUST-04**：并行 Workflow 中部分失败 MUST 明确报告：哪些成功、哪些失败、失败原因。

**MUST-05**：条件 Workflow 中分支执行失败 MUST 有默认降级策略。

### 三、版本规则

**MUST-06**：Workflow 变更（增加/删除/重排步骤）MUST 导致 Skill 版本号递增。

**MUST-07**：Workflow 依赖的下游 Skill 版本变更时，上游 Skill 的 Workflow MUST 声明兼容性（兼容/需更新/不兼容）。

---

## 软规则（SHOULD）

**SHOULD-01**：串行步骤数 SHOULD 控制在 10 步以内。超过 10 步考虑拆分 Skill。

**SHOULD-02**：并行分支数 SHOULD 控制在 5 个以内，避免资源竞争。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT 创建循环 Workflow（A→B→A）。

**MUST-NOT-02**：MUST NOT 在 Workflow 中硬编码 Skill 的实现细节（调接口，不调实现）。

---

## 变更记录
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ128-Workflow设计标准）、domain 统一为 A30-规范层、状态升级为 current。
- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-08 02:15): 第一版。三种编排模式、失败传播、版本规则。