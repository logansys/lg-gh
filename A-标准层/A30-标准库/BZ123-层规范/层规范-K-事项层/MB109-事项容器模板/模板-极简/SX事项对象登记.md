---
apiVersion: "logan/v1"
kind: "registry"
profile: "logan/registry@1.0.0"
id: "SX{n}-objects"
title: "SX{n}-对象登记"
status: "retired"
version: "0.2.0"
created: "{YYYY-MM-DDTHH:mm:ss}"
updated: "{YYYY-MM-DDTHH:mm:ss}"
creator: "{creator}"
owner: "主人"
layer: "K"
data_class: "business"
registry_scope: "SX{n} 单元、会话来源与关系视图"
---

# SX{n}-对象登记

> **已退役（2026-11-24）**：本模板不再用于新事项。请使用 BZ229 的 `10-主文档`、`30-待办任务`、`50-文件库注册表` 和 `60-文件库导航表`模板。

## 单元

| unit_id | 名称 | 形态 | 边界 | 状态 | 路径 |
|---|---|---|---|:--:|---|

## 会话来源

| 工具 | 实例 | session_id | turn_ids | 关联对象 | 原生路径 | 路径作用域 | 采集时间 | 状态 |
|---|---|---|---|---|---|---|---|:--:|

## 关系视图

> 生成物，勿手改。权威关系位于对象自身的 `relations[]`。

| 主动对象 | 关系 | 目标对象 | 来源 |
|---|---|---|---|

## 变更记录

- v0.2.0 ({YYYY-MM-DDTHH:mm:ss}): 增加来源会话门禁、稳定身份和路径失效状态。
- v0.1.0 ({YYYY-MM-DDTHH:mm:ss}): 创建。
