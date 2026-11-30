---
apiVersion: "logan/v1"
kind: "item"
profile: "logan/item@1.0.0"
id: "SX{n}"
title: "SX{n}-{事项名称}"
status: "{status}"
version: "0.1.1"
created: "{YYYY-MM-DDTHH:mm:ss}"
updated: "{YYYY-MM-DDTHH:mm:ss}"
creator: "{creator}"
owner: "主人"
layer: "K"
data_class: "business"
item_type: "{item_type}"
state: "pending"
importance: "{importance}"
urgency: "{urgency}"
relations: []
tags: ["topic/{主题}"]
---

# SX{n}-{事项名称}

## 定位

{一句话说明本事项是什么。}

## 当前状态

- 状态：{state}
- 当前进展：{摘要}
- 下一步：{下一步}

## Top 3

| 任务 | 状态 | 下一步 |
|---|---|---|
| {任务摘要} | {状态} | {动作} |

## 关键入口

- [SX{n}-需求](SX{n}-需求.md)
- [SX{n}-任务](SX{n}-任务.md)
- [SX{n}-决策](SX{n}-决策.md)
- [SX{n}-进度](SX{n}-进度.md)
- [SX{n}-记忆](SX{n}-记忆.md)
- [SX{n}-导航](SX{n}-导航/SX{n}-导航.md)
- [SX{n}-对象登记](SX{n}-注册/SX{n}-对象登记.md)

## 变更记录

- v0.1.1 ({YYYY-MM-DDTHH:mm:ss}): 创建 K30 直接平铺事项。
