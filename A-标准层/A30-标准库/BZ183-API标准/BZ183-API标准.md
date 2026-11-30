---
title: "API标准"
id: BZ183-API标准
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
depends_on: ["BZ118-数据管线标准", "BZ182-MCP标准"]
depended_by: []
lifecycle: 长期有效
---

# API标准

> **定位**：定义Logan的数据访问API和数据索引接口的签名、参数、返回格式。
> **回答**：Skill怎么通过API访问数据、数据索引API的接口规范。
> **推导**：BZ118定义了数据管线 > 需要统一的API接口 > BZ183定义API。
> **关键关系**：上游BZ118(数据架构)+BZ182(MCP)，独立标准。
> **约束力**：中——数据密集型Skill必须遵循API规范。

---

## 一、概述

API标准定义Logan内部的数据访问接口。在Obsidian环境下，API体现为文件读写、索引查询、wikilink解析等操作。

---

## 硬规则（MUST）

### MUST-01：数据访问API

所有数据读写MUST通过以下"虚拟API"而非直接文件操作：

| 操作 | API(概念) | 说明 |
|------|------|------|
| 读取 | `logan.read(id)` | 按ID读取实体及其YAML |
| 查询 | `logan.query(filter)` | 按条件搜索实体 |
| 创建 | `logan.create(data)` | 创建新实体 |
| 更新 | `logan.update(id, data)` | 更新实体内容 |
| 删除 | `logan.archive(id)` | 归档(非物理删除) |

### MUST-02：返回格式

API返回MUST包含：
```yaml
result:
  status: "success"|"error"
  data: "{返回数据}"
  error: "{错误信息(如有)}"
```

---


---

## 软规则（SHOULD）

**SHOULD-01**：数据查询API SHOULD支持分页和过滤参数，避免一次性加载全部数据。

**SHOULD-02**：API返回的错误信息SHOULD包含可操作的修复建议（而非仅错误码）。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT在API中直接暴露L3级别数据内容——必须经过脱敏。

**MUST-NOT-02**：MUST NOT允许未注册的Agent调用数据写入API。

## 变更记录
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ183-API标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): 五操作API+统一返回格式。