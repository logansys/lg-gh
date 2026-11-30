---
title: "Git部署标准"
id: BZ207-Git部署标准
type: 部署标准
constraint: 中
status: current
version: "0.04"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ205-初始化标准", "BZ179-Git标准"]
depended_by: []
lifecycle: 长期有效
---

# Git部署标准

> **定位**：定义Logan的Git仓库设置——.gitignore配置、版本控制范围、分支策略。
> **回答**：Git仓库怎么初始化、哪些文件该忽略、分支怎么管理。
> **推导**：BZ179定义了Git使用规范 > 需要部署时的具体配置 > BZ207定义Git部署。
> **关键关系**：上游BZ205(初始化)+BZ179(Git规范)，独立标准。
> **约束力**：中——首次设置Git时必须遵守。

---

## 一、概述

Git部署确保Logan的版本控制从一开始就正确配置。

---

## 硬规则（MUST）

### MUST-01：.gitignore内容

```gitignore
# Obsidian工作区
.obsidian/workspace*.json

# Logan内部
_历史版本-*/
.codex/
.trash/
*.tmp

# 系统文件
Thumbs.db
.DS_Store
```

### MUST-02：版本控制范围

以下MUST纳入版本控制：
- A/K 两层所有正式文档
- AGENTS.md
- config.yaml
- WK/模板

---


---

## 软规则（SHOULD）

**SHOULD-01**：Git仓库初始化后SHOULD立即做一次初始提交，记录Logan的起始状态。

**SHOULD-02**：多人协作环境下SHOULD使用分支策略（main分支保护，变更通过PR）。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT将.gitignore中已排除的文件强制加入版本控制。

**MUST-NOT-02**：MUST NOT在未拉取最新版本的情况下强制推送。

## 变更记录
- v0.04 (2026-11-19): Z-临时层退役，Git 部署结构收敛为 A/K 两层。
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ207-Git部署标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): .gitignore规则+版本控制范围。
