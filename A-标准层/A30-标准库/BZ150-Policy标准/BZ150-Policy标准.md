---
title: "Policy标准"
id: BZ150-Policy标准
type: 治理标准
constraint: 高
status: current
version: "0.04"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ149-RBAC标准", "BZ109-宪法标准"]
depended_by: ["BZ157/BZ152/BZ153"]
lifecycle: 长期有效
relations:
  - target: BZ149-RBAC标准
    type: derived-from
    note: "Policy的权限约束来自RBAC矩阵"
  - target: BZ109-宪法标准
    type: derived-from
    note: "Policy不能违背宪法公理"
---

# Policy标准

> **定位**：定义Logan中的策略(Policy)声明格式和执行机制——什么情况下强制执行什么规则。
> **回答**：Policy怎么声明、生效条件是什么、覆盖范围多大、违反Policy怎么处理。
> **推导**：RBAC定义了权限边界 > 需要策略来约束行为规则 > BZ150定义Policy标准。
> **关键关系**：上游BZ149(RBAC)+BZ109(宪法)，下游被BZ157/BZ152/BZ153引用。
> **约束力**：高——所有Policy声明必须遵守。

---

## 一、概述

Policy是Logan中可以动态启用/禁用的行为约束规则。不同于标准(Standard)是静态规则，Policy可以设置生效条件和覆盖范围。

---

## 硬规则（MUST）

### MUST-01：Policy声明格式

每个Policy MUST包含以下字段：

```yaml
policy:
  id: "{策略ID}"
  name: "{策略名称}"
  scope: "global"|"domain:{域}"|"agent:{Agent名}"
  condition: "{生效条件}"
  action: "allow"|"deny"|"require-approval"
  rule: "{具体规则描述}"
  effective_from: "{生效时间}"
  effective_until: "{失效时间(可选)}"
```

### MUST-02：Policy冲突解决

当多个Policy冲突时，优先级：deny > require-approval > allow。同级别冲突按effective_from时间，最近的优先。

### MUST-03：Policy审计

所有Policy的创建/修改/禁用MUST记录在LOGAN_RUNTIME_ROOT/active/策略审计日志中。

---


---

## 软规则（SHOULD）

**SHOULD-01**：Policy创建时SHOULD在注释中说明创建原因和预期生效期限，方便定期Review。

**SHOULD-02**：超过90天未Review的Policy SHOULD触发提醒，由主人评估是否仍然需要。


## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT创建与BZ109-宪法标准冲突的Policy。宪法优先于所有Policy。

**MUST-NOT-02**：P2 Agent MUST NOT创建scope为global的Policy。

---

## 变更记录
- v0.04 (2026-11-17): U-运行层退役，现行运行证据路径重接到 Logan 外置运行面；历史变更记录不改写。
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ150-Policy标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): Policy声明格式+冲突解决+审计要求。