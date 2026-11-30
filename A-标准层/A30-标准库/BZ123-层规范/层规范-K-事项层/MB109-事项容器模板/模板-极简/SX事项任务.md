---
apiVersion: "logan/v1"
kind: "log"
profile: "logan/log@1.0.0"
id: "SX{n}-tasks"
title: "SX{n}-任务"
status: "active"
version: "0.1.0"
created: "{YYYY-MM-DDTHH:mm:ss}"
updated: "{YYYY-MM-DDTHH:mm:ss}"
creator: "{creator}"
owner: "主人"
layer: "K"
data_class: "business"
log_type: "事项任务台账"
item_id: "SX{n}"
---

# SX{n}-任务

> 本表是事项内任务唯一权威源。任务编号使用 `SX{n}-O{nn}`。

| 任务ID | 任务 | 状态 | 优先级 | 依赖 | 下一步 |
|:--:|---|:--:|:--:|---|---|
| SX{n}-O01 | {任务} | pending | P2 | — | {下一步} |

## 变更记录

- v0.1.0 ({YYYY-MM-DDTHH:mm:ss}): 创建。
