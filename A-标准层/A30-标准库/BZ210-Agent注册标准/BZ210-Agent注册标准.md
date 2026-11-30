---
title: "Agent注册标准"
id: BZ210-Agent注册标准
type: 部署标准
constraint: 中
status: current
version: "0.04"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ124-Agent设计标准", "BZ149-RBAC标准"]
depended_by: []
lifecycle: 长期有效
---

# Agent注册标准

> **定位**：定义AI Agent接入Logan时的注册流程——从首次对话到完整注册。
> **回答**：Agent怎么自命名、怎么请求主人称呼、注册信息写哪。
> **推导**：BZ124定义了Agent设计规则 > BZ149定义了权限 > 需要注册操作流程 > BZ210定义注册。
> **关键关系**：上游BZ124(Agent设计)+BZ149(RBAC)，独立标准。
> **约束力**：中——首次接入的Agent必须完成注册。

---

## 一、概述

Agent注册确保每个接入Logan的AI都有清晰的身份和权限。

---

## 硬规则（MUST）

### MUST-01：注册协议

Agent首次接入时 MUST：
```
1. 自命名：logan-{AI品牌}-{接入日期}
2. 询问："请问我该怎么称呼您？"
3. 用主人回应替代默认"主人"
4. 注册信息写入 K-事项层/K30-事项库/K00-主人档案/JC106-身份注册/
5. 读取 A-标准层/ 核心标准(A05/A10/A15)
```

### MUST-02：注册信息内容

```yaml
agent:
  name: "{Agent名称}"
  brand: "{AI品牌}" 
  registered: "YYYY-MM-DD"
  permissions: "P2"
  responsibilities: ["{职责列表}"]
  owner: "主人"
```

---


---

## 软规则（SHOULD）

**SHOULD-01**：Agent注册后SHOULD立即执行一次权限验证——确认Agent只能操作授权范围内的内容。

**SHOULD-02**：长期未活动的Agent SHOULD标记为inactive，保留注册信息但暂停权限。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT在不询问主人称呼的情况下使用默认"主人"开始工作。

**MUST-NOT-02**：MUST NOT使用已被注册的Agent名称。

## 变更记录
- v0.04 (2026-10-06 22:30): **断链修复**——注册信息落点由重构前旧路径 `F-基础信息层/F05-业主信息/身份注册` 改指现行 `K-事项层/K30-事项库/K00-主人档案/JC106-身份注册`。来源：YJ233 复核（KEDB EX-049）。
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ210-Agent注册标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): 5步注册协议+注册信息格式。
