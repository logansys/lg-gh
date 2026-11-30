---
title: "Benchmark标准"
id: BZ159-Benchmark标准
type: 演进标准
constraint: 中
status: current
version: "0.03"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ158-Experiment标准"]
depended_by: ["BZ160"]
lifecycle: 长期有效
---

# Benchmark标准

> **定位**：定义Logan中Benchmark(基准测试)的格式和方法——如何客观比较两个方案/两个Skill的优劣。
> **回答**：Benchmark测什么、怎么测、结果怎么解释、对比维度有哪些。
> **推导**：实验需要量化评估 > 需要统一的Benchmark方法 > BZ159定义Benchmark。
> **关键关系**：上游BZ158(实验)，下游被BZ160(对比)引用。
> **约束力**：中——正式A/B对比实验必须遵循。

---

## 一、概述

Benchmark是Logan的"度量衡"。当需要比较两个方案(如新旧Skill)时，通过统一Benchmark来量化差异。

---

## 硬规则（MUST）

### MUST-01：Benchmark必测维度

| 维度 | 度量指标 | 说明 |
|------|------|------|
| 正确性 | 准确率/通过率 | 输出结果是否正确 |
| 效率 | 执行时间/token消耗 | 资源使用效率 |
| 鲁棒性 | 异常处理率 | 对异常输入的容错 |
| 一致性 | 重复执行方差 | 相同输入多次执行的结果差异 |

### MUST-02：Benchmark记录格式

```yaml
benchmark:
  id: "bm-{序号}"
  target_a: "{方案A标识}"
  target_b: "{方案B标识}"
  dimensions: ["correctness","efficiency","robustness","consistency"]
  result: "{A优于B/B优于A/无显著差异}"
  data: "{详细数据表或引用}"
```

### MUST-03：对比基线

每个Benchmark MUST有明确的baseline(基线方案)，不接受无基线的孤立的测试。

---


---

## 软规则（SHOULD）

**SHOULD-01**：Benchmark SHOULD在相同条件下至少执行3次，取中位数而非平均值。

**SHOULD-02**：如果A/B对比中某维度差异<5%，SHOULD标注为"无显著差异"而非强行判定优劣。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT在缺少baseline的情况下宣称某方案"优于"或"劣于"——对比必须有参照。

**MUST-NOT-02**：MUST NOT仅凭单一维度（如仅效率）判定方案整体优劣。

## 变更记录
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ159-Benchmark标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): 四维度Benchmark+记录格式+基线要求。