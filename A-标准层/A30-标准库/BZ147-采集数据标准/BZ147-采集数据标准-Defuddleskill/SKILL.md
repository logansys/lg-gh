---
skill_id: BZ147-采集数据标准-Defuddleskill-Defuddle-Skill
name: "Defuddle"
version: "0.02"
contract_version: "1.0"
level: L1
status: active
owner: "主人"
description: "提取网页正文内容，去除广告和导航，降低token消耗"
depends_on: []
tags: [web, extraction, markdown]
created: "2026-07-07 18:09"
updated: "2026-08-10 20:58"
---

# Defuddle Skill

> **L1 | Atomic** | 网页正文提取。基于 Defuddle CLI。

## 触发
用户提供URL需读取网页内容时，Agent自行判断调用。

## 执行
```bash
defuddle parse <url> --md
```

## 输入
| 参数 | 类型 | 必填 | 说明 |
|------|:--:|:--:|------|
| url | string | Y | 目标网页URL |

## 输出
Markdown格式的网页正文（去广告、导航、侧栏）

## 依赖
- Node.js（defuddle基于npm）
- `npm install -g defuddle`（首次使用前安装）