---
title: "Tool标准"
id: BZ184-Tool标准
type: 工程标准
constraint: 中
status: current
version: "0.05"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ182-MCP标准"]
depended_by: []
lifecycle: 长期有效
---

# Tool标准

> **定位**：定义Logan中外部工具的接入规则——工具怎么注册、环境怎么配置、安全边界在哪。
> **回答**：什么工具可以接入、工具的路径怎么配置、工具调用有什么限制。
> **推导**：Skill可能需要调用外部工具(Python/Node等) > 需要工具管理规范 > BZ184定义Tool。
> **关键关系**：上游BZ182(MCP)，独立标准。
> **约束力**：中——所有工具调用必须遵守。

---

## 一、概述

Tool标准管理Logan中的所有外部工具。工具是Skill执行的基础设施。

---

## 硬规则（MUST）

### MUST-01：工具注册

每个外部工具MUST在对应事项的 SX-文件库/配置注册，包含：
```yaml
tool:
  name: "{工具名}"
  path: "{安装路径}"
  version: "{版本号}"
  description: "{用途说明}"
```

### MUST-02：环境路径

所有工具的路径MUST使用绝对路径注册，禁止依赖系统PATH变量。

### MUST-03：禁止裸命令

MUST NOT在Skill/Agent中裸调用系统命令。所有命令调用MUST通过已注册的工具。

---


---

## 软规则（SHOULD）

**SHOULD-01**：工具升级后SHOULD在对应事项的 SX-文件库/配置更新版本号，并检查依赖该工具的Skill是否兼容。

**SHOULD-02**：新工具接入时SHOULD先在测试Skill中验证可用性，再用于正式Skill。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT在Skill中调用未在对应事项的 SX-文件库/配置注册的工具。

**MUST-NOT-02**：MUST NOT在生产环境中使用标记为"实验性"的工具版本。

## 变更记录
- v0.05 (2026-11-05): 配置与参数改为事项导向，引用从 U90 本地配置改为对应事项的 SX-文件库/配置。
- v0.04 (2026-11-05): 修复 B/F/Q/S 实体退役后的现行路径引用；历史变更记录不改写。
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ184-Tool标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): 工具注册格式+绝对路径+禁止裸命令。
