---
title: "SX{n}-{事项名称}-15-会话来源索引"
id: "SX{n}-15-session-source-index"
type: "会话来源索引"
status: "current"
version: "1.11"
created: "{YYYY-MM-DD HH:MM}"
updated: "2026-08-11 16:21"
creator: "logan-codex-260704"
owner: "主人"
template_of: "a6040t-item-session-source-index"
parent_standard: "MB109-事项容器模板"
source_standard_id: "a6040-item-container-template"
source_standard_title: "事项容器模板"
source_standard_ref: "[[MB109-事项容器模板]]"
item_id: "SX{n}"
lifecycle: "随事项生命周期"
---

# SX{n}-{事项名称}-15-会话来源索引

> ⚠️ **执行标准**：本文件只记录 会话原始出处，不复制原始全文。

| 序号 | 日期 | 会话来源引用 | 对应内容 | 说明 |
|:--:|------|---------|----------|------|
| R1 | {YYYY-MM-DD} | `session://{tool}/{instance}/{session_id}/{turn_id}` 或 `external-session-archive://{archive_id}/{relative_path}` | {对应内容} | {说明} |

## 未归档来源

- {如存在暂未归档来源，说明原因和补档计划；无则写“无”}

## 变更记录
- v1.11 (2026-11-17 17:35): 来源列改为原生会话 URI 或库外归档 URI，不再使用 Logan 内 H 路径。
- v1.1 (2026-08-11 16:21): Q10 术语统一迁移——Q10 会话存档表述改为 H-会话层/会话存档（AI 会话已迁 H 层）；事项来源索引更名「会话来源索引」。

- v1.00 ({YYYY-MM-DD HH:MM}): 创建。
