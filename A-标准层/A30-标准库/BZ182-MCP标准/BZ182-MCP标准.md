---
title: "MCP标准"
id: BZ182-MCP标准
type: 工程标准
constraint: 中
status: current
version: "0.03"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ122-集成架构标准"]
depended_by: ["BZ183/BZ184/BZ208"]
lifecycle: 长期有效
---

# MCP标准

> **定位**：定义Logan中MCP(Model Context Protocol)端点的注册格式和管理规范。
> **回答**：MCP怎么注册、怎么配置、有哪些可用的MCP、端点命名规则。
> **推导**：Logan需要外部工具集成 > MCP是AI工具的标准协议 > BZ182定义MCP管理。
> **关键关系**：上游BZ122(集成架构)，下游被BZ183/BZ184/BZ208。
> **约束力**：中——所有MCP注册必须遵守。

---

## 一、概述

MCP是Logan与外部AI工具(Codex/Claude Code/OpenClaw等)的桥梁。通过MCP，Agent可以调用外部工具和API。

---

## 硬规则（MUST）

### MUST-01：MCP注册格式

每个MCP端点在配置文件中MUST包含：
```yaml
mcp:
  name: "{MCP名称}"
  endpoint: "{端点URL或本地路径}"
  description: "{功能描述}"
  permissions: ["{权限列表}"]
```

### MUST-02：MCP注册原则

- 只注册Logan明确需要使用的MCP
- 注册前评估安全风险
- 废弃的MCP及时注销

### MUST-03：禁止嵌套注册

MUST NOT通过MCP间接注册其他MCP(链式注册)。每个MCP直接注册到Logan。

---


---

## 软规则（SHOULD）

**SHOULD-01**：新MCP接入前SHOULD评估其安全风险（是否访问外部网络、是否可修改文件）。

**SHOULD-02**：长期未使用的MCP SHOULD标记为inactive而非直接删除，保留配置备查。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT注册来源不明或未经审核的第三方MCP端点。

**MUST-NOT-02**：MUST NOT允许MCP端点绕过Logan的RBAC权限体系。

## 变更记录
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ182-MCP标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): MCP注册格式+原则+禁止嵌套。