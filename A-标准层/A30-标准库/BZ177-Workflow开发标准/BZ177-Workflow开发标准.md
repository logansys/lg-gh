---
title: "Workflow开发标准"
id: BZ177-Workflow开发标准
type: 开发标准
constraint: 中
status: current
version: "0.03"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ128-Workflow设计标准"]
depended_by: []
lifecycle: 长期有效
---

# Workflow开发标准

> **定位**：定义Logan中Workflow的开发规范——工作流怎么编写、怎么编排、怎么测试。
> **回答**：Workflow的三种编排模式怎么写、失败怎么传播、版本怎么管理。
> **推导**：BZ128定义了Workflow设计原则 > 需要具体的开发规范 > BZ177定义Workflow开发。
> **关键关系**：上游BZ128(Workflow设计)，独立标准。
> **约束力**：中——Skill中的Workflow必须遵守。

---

## 一、概述

Workflow是Skill内部的执行编排。Logan支持三种编排模式：串行(Sequence)、并行(Parallel)、条件(Condition)。

---

## 硬规则（MUST）

### MUST-01：三种编排模式

**串行(Sequence)**：
```yaml
workflow:
  type: sequence
  steps:
    - id: step1
      action: "{操作1}"
    - id: step2
      action: "{操作2}"
```

**并行(Parallel)**：
```yaml
workflow:
  type: parallel
  branches:
    - id: branch1
      action: "{操作1}"
    - id: branch2
      action: "{操作2}"
```

**条件(Condition)**：
```yaml
workflow:
  type: condition
  if:
    condition: "{条件表达式}"
    then: "{满足时的操作}"
    else: "{不满足时的操作}"
```

### MUST-02：失败传播

步骤失败时MUST指定：
- `on_failure: abort` → 终止整个Workflow
- `on_failure: skip` → 跳过该步骤继续
- `on_failure: retry` → 重试N次(最多3次)

---


---

## 软规则（SHOULD）

**SHOULD-01**：复杂Workflow（≥5步骤）SHOULD在开发前绘制流程图，写入设计文档。

**SHOULD-02**：并行分支的join策略SHOULD优先使用`all`（全部完成再继续），仅在无关分支使用`any`。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT在Workflow中使用循环引用——步骤A依赖步骤B，步骤B又依赖步骤A。

**MUST-NOT-02**：MUST NOT在retry策略中设置无上限重试（最多3次）。

## 变更记录
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ177-Workflow开发标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): 三种编排模式+失败传播策略。