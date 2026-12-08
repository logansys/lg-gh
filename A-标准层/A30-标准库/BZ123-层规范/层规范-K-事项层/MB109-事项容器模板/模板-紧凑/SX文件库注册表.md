---
title: "{{模板名称}}"
id: "{{模板ID}}"
type: "模板文档"
template_of: "bz229-item-container-architecture"
parent_standard: "BZ229-事项容器架构标准"
source_standard_id: "BZ229"
source_standard_title: "BZ229-事项容器架构标准"
source_standard_ref: "[[BZ229-事项容器架构标准]]"
doc_role: "事项文件库注册表"
container_profile: "BZ229-v2"
item_id: "{{SX{n}}}"
status: "current"
version: "1.0.0"
created: "2026-12-02 21:53:17 +0800"
creator: "{{creator}}"
owner: "主人"
depends_on: ["bz229-item-container-architecture"]
lifecycle: "随母标准"
---

# {{事项名称}}-文件库注册表

> 模板实例化时，将 `type` 改为“事项文件库注册表”，填写真实标题、ID、事项 ID，并把 `version` 重置为实例文档版本。

> 本表登记 `{{事项名称}}-70-文件库/` 各话题文件夹内的直接文件和直接子文件夹。
> `70` 的直接下级必须是话题文件夹；话题文件夹本身是资料组，不作为独立资料对象登记。

| 话题文件夹 | 资料对象 | 来源 | 内容日期 | 登记时间 | 标签 | 摘要 | 关联章节 | 状态 |
|---|---|---|---|---|---|---|---|---|
| {{YYMMDD-话题}} | {{文件名或子文件夹}} | {{来源}} | {{YYMMDD}} | {{YYYYMMDD-HHMMSS}} | {{#资料/类型}} | {{一至三句摘要}} | {{工作台#章节/ID}} | {{pending/active/missing/superseded/archived}} |

## 入库规则

- 新资料先登记 `pending`，落盘校验后改为 `active`。
- 同一话题跨日继续讨论时，更新已有话题文件夹，不新建同日日期目录。
- 新话题使用首次建档日期创建新话题文件夹。
- 每个文件只能有一个主归属话题文件夹；跨话题关系通过链接表达，不复制文件。
- 话题工作台是该话题文件夹的固定入口，并作为普通资料对象登记。

## 变更记录

- v0.1.0（{{创建时间}}）：按 BZ229-v2 初始化文件库注册表。
