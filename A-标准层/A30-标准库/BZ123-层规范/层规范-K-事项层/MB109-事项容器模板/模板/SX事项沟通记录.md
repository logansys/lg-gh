---
title: "SX{n}-{事项名称}-10-沟通记录"
id: "SX{n}-10-communication-record"
type: "事项沟通记录"
status: "current"
version: "1.21"
created: "{YYYY-MM-DD HH:MM}"
updated: "{YYYY-MM-DD HH:MM}"
creator: "logan-codex-260704"
owner: "主人"
template_of: "a6040t-item-communication-record"
parent_standard: "MB109-事项容器模板"
source_standard_id: "a6040-item-container-template"
source_standard_title: "事项容器模板"
source_standard_ref: "[[MB109-事项容器模板]]"
source_standard_BZ135: "[[BZ135-会话与事项绑定标准]]"
item_id: "SX{n}"
q10_refs: []
lifecycle: "随事项生命周期"
---

# SX{n}-{事项名称}-10-沟通记录

> ⚠️ **执行标准**：沟通记录保存对事项有意义的完整摘要、结论和稳定来源引用，不复制全会话，也不能只留断链。原文在工具原生会话或库外归档；每条记录必须能追溯到 `session_id + turn_ids` 或库外归档 URI。

## {YYYY-MM-DD HH:MM} — {简短主题描述}

- 摘要：{完整保留事项所需信息的摘要}
- 结论：{本次形成的结论或待办}

### 会话原始出处

| 序号 | 会话来源 | 对应内容 | 说明 |
|:--:|------|------|------|
| R1 | `session://{tool}/{instance}/{session_id}/{turn_id}` | 本条对话原始出处 | 用于工具适配器核验 |

## 变更记录
- v1.21 (2026-11-17 17:35): 改为摘要+结论+稳定来源引用；移除 H 全文复制要求，强调信息完整性。
- v1.2 ({YYYY-MM-DD HH:MM}): 沟通记录模板恢复全文复制格式，对齐 BZ135 MUST-C02/C05；废止“归类提炼”摘要式正文（与历史话题层理念一致）。
- v1.1 (2026-08-11 16:21): Q10 术语统一迁移——Q10 会话存档表述改为 H-会话层/会话存档（AI 会话已迁 H 层）；事项来源索引更名「会话来源索引」。

- v1.00 ({YYYY-MM-DD HH:MM}): 创建。
