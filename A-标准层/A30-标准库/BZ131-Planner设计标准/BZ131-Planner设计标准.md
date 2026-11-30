---
title: "Planner设计标准"
id: BZ131-Planner设计标准
type: 设计标准
constraint: 中
status: current
version: "0.05"
created: "2026-07-07 18:08"
updated: "2026-11-22 01:01"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ125-Skill设计标准", "BZ128-Workflow设计标准"]
depended_by: ["A40"]
lifecycle: 长期有效
relations:
  - target: BZ125-Skill设计标准
    type: derived-from
    note: "Planner是Skill组合编排的决策者，需要独立的设计规则"
---

# Planner设计标准

> **定位**：规定 Planner（规划器）的设计规则。Planner 负责根据用户意图选择合适的 Skill 并编排执行顺序。
> **回答**：Agent 怎么规划和调度 Skill——选哪个 Skill、按什么顺序、计划变了怎么办。
> **推导**：BZ125-Skill设计定义了接口规范 + BZ128-Workflow设计定义了编排模式 → Planner 是执行编排的决策层。
> **约束力**：中。

---

## 硬规则（MUST）

### 一、规划流程

**MUST-01**：Planner MUST 按以下流程工作：

```
用户意图
    │
    ▼
1. 意图解析 → 提取任务类型和参数
    │
    ▼
2. Skill匹配 → 查询 Skill Registry，找到候选 Skill
    │
    ▼
3. 计划生成 → 根据 Workflow 模式生成执行计划
    │
    ▼
4. 执行调度 → 按计划调用 Skill，监控执行状态
    │
    ▼
5. 结果汇总 → 收集各 Skill 输出，整合为最终结果
```

**MUST-02**：Planner MUST 在步骤 2 优先使用 Skill Registry 查找，MUST NOT 依赖目录扫描。

### 二、计划变更

**MUST-03**：执行过程中 Skill 失败时，Planner MUST 执行以下决策：

| 失败类型 | 决策 |
|---------|------|
| Skill 不可用 | 查找替代 Skill → 更新计划 → 继续 |
| Skill 执行失败 | 检查重试策略 → 达到上限则降级或报告失败 |
| 依赖数据缺失 | 暂停等待 → 超时则跳过该步骤 |

**MUST-04**：计划变更的完整生成过程由 AI 工具原生日志保存；`runtime_management/active/记录/计划变更` MUST 写入变更原因、前后版本、`trace_id` 和稳定引用，不得复制完整会话。

### 三、计划呈现

**MUST-05**：Planner 生成计划后 MUST 向主人呈现计划概要（涉及哪些 Skill、预计步骤数、关键依赖），等待主人确认后再执行。

**MUST-06**：L1~L2 Skill 的调用可跳过呈现确认。L3+ Skill 的执行计划 MUST 经主人确认。

---

## 软规则（SHOULD）

**SHOULD-01**：Planner SHOULD 缓存近期使用过的 Skill 列表，减少 Registry 查询。

**SHOULD-02**：执行时间超过 5 分钟的复杂计划，SHOULD 分阶段汇报进度。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT 在没有计划的情况下直接调用 L3+ Skill。

**MUST-NOT-02**：MUST NOT 将失败的计划静默丢弃——必须记录失败原因。

---

## 变更记录
- v0.05 (2026-11-22 01:01): 修复重复嵌套的运行路径，并将计划变更留痕改为 AI 原生日志 + K 摘要引用。
- v0.04 (2026-11-17): U-运行层退役，现行运行证据路径重接到 Logan 外置运行面；历史变更记录不改写。
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ131-Planner设计标准）、domain 统一为 A30-规范层、状态升级为 current。
- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-08 02:20): 第一版。五步规划流程、计划变更决策、计划呈现规则。
