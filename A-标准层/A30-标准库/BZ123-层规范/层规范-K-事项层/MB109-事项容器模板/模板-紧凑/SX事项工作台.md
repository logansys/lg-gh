---
title: "{{模板名称}}"
id: "{{模板ID}}"
type: "模板文档"
template_of: "bz229-item-container-architecture"
parent_standard: "BZ229-事项容器架构标准"
source_standard_id: "BZ229"
source_standard_title: "BZ229-事项容器架构标准"
source_standard_ref: "[[BZ229-事项容器架构标准]]"
doc_scope: "{{item|topic}}"
item_id: "{{SX{n}}}"
parent_item: "{{SX{n}}}"
topic_id: "{{topic-id-or-null}}"
container_profile: "BZ229-v2"
status: "{{draft/review/active/deprecated/archived/terminated}}"
state: "{{pending/in_progress/paused/blocked/done/terminated}}"
item_type: "{{项目/事项/里程碑/工作包/领域}}"
importance: "{{high/medium/low}}"
urgency: "{{high/medium/low}}"
project_scope: "{{global/project/shared}}"
project_ids: []
relations: []
tags: []
version: "1.0.1"
created: "2026-12-02 21:53:17 +0800"
creator: "{{creator}}"
owner: "主人"
depends_on: ["bz229-item-container-architecture"]
lifecycle: "随母标准"
---

# {{工作台标题}}

> 模板实例化时，将 `type` 改为“工作台”，填写真实标题、ID、作用域、父事项和话题 ID，并把 `version` 重置为实例文档版本。

> **作用域说明**：`doc_scope: item` 时为事项工作台；`doc_scope: topic` 时为话题工作台。
> **执行标准**：创建或修改前 MUST 阅读 [[BZ229-事项容器架构标准]]。
> **话题实例**：`doc_scope: topic` 时，`item_id` 仍指向父事项；`item_type`、`importance`、`urgency`、`project_scope` 等事项分类字段可删除，避免与父事项重复。

## 1. 概览

| 字段 | 内容 |
|---|---|
| 工作台类型 | {{事项工作台 / 话题工作台}} |
| 事项 ID | {{SX{n}}} |
| 所属事项 | {{事项名称}} |
| 话题 ID | {{话题ID或—}} |
| 当前目标 | {{目标}} |

## 2. 当前状态

| 字段 | 内容 |
|---|---|
| 状态 | {{state}} |
| 当前进展 | {{摘要}} |
| 下一步 | {{下一步}} |
| 当前负责人 | {{负责人}} |
| 最近核验 | {{YYYY-MM-DD}} |

> 事项工作台维护跨话题正式状态；话题工作台维护本话题局部状态。发生冲突时，以对应作用域的正式条目为准。

## 3. 关键归纳

| 归纳ID | 主题 | 核心结论 | 价值或影响 | 依据 | 状态 |
|---|---|---|---|---|---|
| {{G01}} | {{主题}} | {{综合结论}} | {{为什么重要}} | {{话题工作台ID/明细ID/70文件链接}} | {{current/stale/superseded}} |

> `doc_scope: item` 时为跨话题归纳，依据 MUST 回指话题工作台、明细表 ID 或 70 文件；`doc_scope: topic` 时为本话题归纳，依据 MUST 回指本工作台明细或同话题原始文件。
> 归纳解释事实组合后的结论和价值，不重复需求、任务或标准的逐行原文。

## 4. 记忆入口

| 记忆主题 | 一句话摘要 | 唯一来源 | 状态 | 最近核验 |
|---|---|---|---|---|
| {{主题}} | {{摘要}} | {{来源链接}} | current | {{YYYY-MM-DD}} |

## 5. 范围与边界

| 类型 | 内容 | 来源 |
|---|---|---|
| 包含 | {{范围}} | {{来源}} |
| 排除 | {{排除项}} | {{来源}} |

## 6. 需求

| 需求ID | 类别 | 需求/目标 | 状态 | 优先级 | 关联任务 | 来源 |
|---|---|---|---|---|---|---|
| {{RQ01}} | {{目标/规划/需求}} | {{内容}} | {{candidate/active/deferred/rejected/promoted}} | {{P0-P3}} | {{任务ID或—}} | {{来源链接}} |

> `doc_scope: topic` 时默认记录本话题候选；提炼到事项工作台后，在“状态”标记 `promoted` 并填写正式需求 ID。

## 7. 任务

| 任务ID | 任务 | 来源需求/决策 | 状态 | 进度 | 下一步 | 完成证据 |
|---|---|---|---|---|---|---|
| {{T01}} | {{任务}} | {{RQ/决策ID}} | {{pending/active/blocked/review/done/cancelled}} | {{未开始/进行中/阻塞/待验收/完成/取消}} | {{下一步}} | {{证据链接}} |

> 工作台是当前作用域任务状态的唯一入口。完成证据优先链接到 `70-文件库` 中的原始文件。

## 8. 标准

| 标准ID | 名称 | 形态 | 作用域 | 状态 | 当前载体 | 用途摘要 | 来源 |
|---|---|---|---|---|---|---|---|
| {{BZ/LS/STD}} | {{名称}} | {{规范文档/Skill/脚本/模板/Schema/配置/检查清单/其他}} | {{global/local}} | {{candidate/project-current/archived}} | {{路径或资料登记键}} | {{摘要}} | {{来源链接}} |

> 一个逻辑标准占一行；标准包内的多个文件由文件库注册表登记，不在本表重复展开。

## 9. 决策

| 决策ID | 日期 | 决策 | 理由 | 影响 | 来源 |
|---|---|---|---|---|---|
| {{D-YYYYMMDD-01}} | {{YYYY-MM-DD}} | {{决策}} | {{理由}} | {{影响}} | {{来源链接}} |

## 10. 推进记录

| 日期时间 | 事件 | 产出 | 关联对象 | 证据 |
|---|---|---|---|---|
| {{YYYY-MM-DD HH:MM}} | {{事件}} | {{产出}} | {{需求/任务/标准ID}} | {{证据链接}} |

## 11. 来源会话

| 会话日期 | 工具/实例 | 稳定引用 | 回合范围 | 摘要 | 关联章节 | 状态 |
|---|---|---|---|---|---|---|
| {{YYYY-MM-DD}} | {{tool/instance}} | `session://{{tool}}/{{instance}}/{{session_id}}/{{turn_range}}` | {{turn_ids}} | {{摘要}} | {{章节锚点}} | {{live/exported/unavailable}} |

> 会话正文不复制到事项；需要长期保存时，可在 70 中保存经过登记的话题工作台或摘要文档。

## 12. 关键入口

| 名称 | 链接 | 说明 |
|---|---|---|
| 事项工作台 | {{链接}} | 事项正式状态入口 |
| 文件库注册表 | {{链接}} | 70 文件目录 |
| 文件库 | {{链接}} | 原始资料与话题文件夹 |
| 话题工作台 | {{链接或—}} | 当前话题局部入口 |

## 变更记录

- v1.0.1（2026-12-02）：新增统一“关键归纳”章节；事项级回指话题工作台或 70 文件，话题级回指本话题明细或原始文件。
- v0.1.0（{{创建时间}}）：按 BZ229-v2 初始化工作台。
