---
title: "Checklist模板"
id: mb108-Checklist模板
type: 模板标准
constraint: 低
status: current
version: "1.02"
created: "2026-07-07 18:08"
updated: "2026-08-11 21:35"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["mb100-全局模板设计规范", "BZ202-Checklist标准", "a5045-skill-validation", "BZ178-Release标准", "BZ209-Skill注册标准"]
depended_by: ["BZ125-Skill设计标准-评审skill"]
lifecycle: 长期有效
templates:
  - "模板/Skill生命周期Checklist设计方案.md"
  - "模板/Skill生命周期Checklist.md"
---

# Checklist模板

> **定位**：提供可直接实例化的 Skill 生命周期验证清单，不替代 BZ203 或 SK199 的证据化判断。
> **母标准**：[[BZ202-Checklist标准]]、[[BZ203-Skill验证标准]]

## 模板组成

| 文件 | 用途 |
|---|---|
| [[Skill生命周期Checklist设计方案]] | 定义检查维度、结论和裁剪规则 |
| [[Skill生命周期Checklist]] | 新建、升级、发布和退役均可复制使用 |

## 使用约束

- 检查结果只允许 `passed`、`conditional`、`failed`、`blocked`。
- 每一项必须有证据；“文件存在”不能替代功能验证。
- Registry、Manifest、P25 与日志必须在同一发布事务内完成，不存在“24小时内补登记”。
- P0/P1 阻断发布；P2 条件放行必须记录 owner、期限、风险和复验条件。

## 变更记录
- v1.02 (2026-08-11 21:35): 模板文件去下划线重命名（SX109 Phase 2）——`_Skill生命周期Checklist.md` → `Skill生命周期Checklist.md`，引用同步修正。
- v1.01 (2026-08-10 20:58): 元数据迁移——id 对齐目录（mb108-Checklist模板）、domain 统一、状态升级为 current。

- v1.0 (2026-07-26 14:12): 对齐 BZ203 四态验证和 BZ178/BZ209 原子发布，新增 Skill 生命周期初始化 Checklist。
- v0.2 (2026-07-07 18:08): 历史合规、评审、发布三类简表。


