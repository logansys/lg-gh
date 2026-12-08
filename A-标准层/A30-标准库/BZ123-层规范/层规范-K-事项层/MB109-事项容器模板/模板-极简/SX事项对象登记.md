---
apiVersion: "logan/v1"
kind: "registry"
profile: "logan/registry@1.0.0"
id: "SX{n}-objects"
title: "SX{n}-对象登记"
status: "retired"
version: "0.2.1"
created: "{YYYY-MM-DDTHH:mm:ss}"
updated: "{YYYY-MM-DDTHH:mm:ss}"
creator: "{creator}"
owner: "主人"
layer: "K"
data_class: "business"
registry_scope: "SX{n} 单元、会话来源与关系视图"
---

# SX{n}-对象登记

> **已退役（2026-12-02）**：本模板不再用于新事项。BZ229-v2 新事项请使用“事项工作台 + 根级文件库注册表 + 70 话题文件夹/话题工作台”模板。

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

- v0.2.1（2026-12-02）：标记为历史兼容模板，新事项不再引用。
- v0.2.0 ({YYYY-MM-DDTHH:mm:ss}): 增加来源会话门禁、稳定身份和路径失效状态。
- v0.1.0 ({YYYY-MM-DDTHH:mm:ss}): 创建。
