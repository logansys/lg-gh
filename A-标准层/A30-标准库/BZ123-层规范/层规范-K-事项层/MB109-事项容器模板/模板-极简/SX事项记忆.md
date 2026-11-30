---
apiVersion: "logan/v1"
kind: "log"
profile: "logan/log@1.0.0"
id: "SX{n}-memory"
title: "SX{n}-记忆"
status: "active"
version: "0.1.1"
created: "{YYYY-MM-DDTHH:mm:ss}"
updated: "{YYYY-MM-DDTHH:mm:ss}"
creator: "{creator}"
owner: "主人"
layer: "K"
data_class: "business"
log_type: "事项记忆"
item_id: "SX{n}"
---

# SX{n}-记忆

> 只保存本事项事实、结论和来源指针；多个事项共享的事实由 K20 指向的主责事项或经批准的数据共享机制承载。

| 结论 | 状态 | 来源 | 关联对象 |
|---|:--:|---|---|
| {结论} | pending | {session_id/turn_id 或文档} | {对象ID} |

## 变更记录

- v0.1.1 ({YYYY-MM-DDTHH:mm:ss}): 删除 T 层落点，跨事项共享事实改由 K20 主责事项或数据共享机制承载。
- v0.1.0 ({YYYY-MM-DDTHH:mm:ss}): 创建。
