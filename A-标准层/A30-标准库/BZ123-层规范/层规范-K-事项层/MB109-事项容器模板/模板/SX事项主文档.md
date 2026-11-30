---
title: "SX{n}-{事项名称}"
id: "SX{n}"
type: "事项"
status: "待处理"
version: "1.31"
created: "{YYYY-MM-DD HH:MM}"
updated: "2026-08-15 19:00"
creator: "logan-codex-260704"
owner: "主人"
template_of: "a6040t-item-main"
parent_standard: "MB109-事项容器模板"
source_standard_id: "a6040-item-container-template"
source_standard_title: "事项容器模板"
source_standard_ref: "[[MB109-事项容器模板]]"
item_id: "SX{n}"
item_type: "事项"
importance: "中"
urgency: "中"
project_level: null
is_recurring: false
recurrence_rule: null
review_cycle: null
parent_ref: null
framework_refs: []                   # 所属框架 ID 列表（逻辑组合，可多值；框架类事项为空）
child_refs: []                       # 仅框架类事项使用：逻辑子事项 ID 列表
framework_goal: null                 # 仅框架类事项使用：框架目标（为什么做）
related_refs: []
q10_refs: []
related_standards: []
related_memories: []
lifecycle: "随事项生命周期"
---

# SX{n}-{事项名称}

> ⚠️ **执行标准**：创建本文档前 MUST 阅读 [[MB109-事项容器模板]]、[[层规范-K-事项层]]。

## 事项定位

{一句话说明本事项是什么}

## 背景与目标

{说明为什么要做、希望达成什么}

## 范围

### 包含

- {包含内容}

### 排除

- {排除内容}

## 当前状态

- 状态：{待处理/进行中/已暂停/已终止/已完成}
- 当前进展：{当前进展}
- 下一步：{下一步}

## 待解决问题

> 待办（待办事件/待办事项，同义）MUST 基于本事项存在，登记于本表；禁止独立「XX待办事件/任务/事项」实体（[[层规范-K-事项层]] §7.1）。

| 待办编号 | 待办摘要 | 状态 | 优先级 | 备注 |
|:--:|------|:--:|:--:|------|
| O1 | {待办摘要} | {待处理/进行中/已完成} | P0~P3 | {关联说明或截止} |

## 关键链接

- 文件清单：[[SX{n}-{事项名称}-05-文件清单]]
- 沟通记录：[[SX{n}-{事项名称}-10-沟通记录]]
- 会话来源索引：[[SX{n}-{事项名称}-15-会话来源索引]]
- 决策记录：[[SX{n}-{事项名称}-20-决策记录]]
- 推进记录：[[SX{n}-{事项名称}-25-推进记录]]
- 审计记录：[[SX{n}-{事项名称}-50-审计记录]]
- 专属标准索引：[[SX{n}-专属标准索引]]

## 变更记录
- v1.31 (2026-11-03 22:06): 新增可选事项专属标准索引入口，承接事项内标准与能力孵化。
- v1.3 (2026-08-15 19:00): 新增「待解决问题」表（主人指令）——待办登记于事项主文档，作为事项内子模块；禁止独立待办实体。
- v1.2 (2026-08-12 15:54): 新增逻辑组合（框架）字段——`framework_refs`（所属框架，可多值）、`child_refs`/`framework_goal`（框架类事项用）。
- v1.1 (2026-08-11 16:21): Q10 术语统一迁移——Q10 会话存档表述改为 H-会话层/会话存档（AI 会话已迁 H 层）；事项来源索引更名「会话来源索引」。

- v1.00 ({YYYY-MM-DD HH:MM}): 创建。
