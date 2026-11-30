---
title: "MCP部署标准"
id: BZ208-MCP部署标准
type: 部署标准
constraint: 中
status: current
version: "0.03"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ182-MCP标准", "BZ206-环境部署标准"]
depended_by: []
lifecycle: 长期有效
---

# MCP部署标准

> **定位**：定义MCP端点的部署操作——如何在实际环境中注册和配置MCP服务。
> **回答**：MCP的配置文件放哪里、怎么激活、怎么验证MCP可用。
> **推导**：BZ182定义了MCP注册规范 > 需要部署操作指导 > BZ208定义MCP部署。
> **关键关系**：上游BZ182(MCP)+BZ206(环境)，独立标准。
> **约束力**：中——新增MCP端点时必须遵守。

---

## 一、概述

MCP部署将BZ182中的MCP注册规范落地为实际配置操作。

---

## 硬规则（MUST）

### MUST-01：MCP配置位置

| AI工具 | 配置文件位置 |
|------|------|
| Codex | `.codex/mcp.json` 或 Codex UI |
| Claude Code | `.claude/mcp.json` |
| OpenClaw | `.qclaw/mcp.json` |

### MUST-02：部署验证

MCP部署后MUST执行验证：调用MCP的list工具确认端点可访问。

---


---

## 软规则（SHOULD）

**SHOULD-01**：MCP部署后SHOULD运行一次端到端测试，确保MCP功能正常。

**SHOULD-02**：废弃的MCP配置SHOULD在配置文件中注释保留而非直接删除，方便回退。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT在未验证MCP端点可访问的情况下标记部署完成。

**MUST-NOT-02**：MUST NOT在生产配置中使用localhost临时地址（除非在本地开发环境）。

## 变更记录
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ208-MCP部署标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): MCP配置位置+部署验证。