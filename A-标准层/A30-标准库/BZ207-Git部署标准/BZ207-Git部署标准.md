---
title: "Git部署标准"
id: BZ207-Git部署标准
type: 部署标准
constraint: 中
status: current
version: "0.07"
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

以下 MUST 纳入官方发布仓库的版本控制：
- A 层发布面和根级发布包装文件
- A 层 `AGENTS-模板`
- Manifest、同步索引、发布日志与发布清单

K 层业务数据、根 `AGENTS.md`、真实配置、凭据、附件、会话和运行缓存 MUST 留在当前实例本地或独立加密备份，不进入客户端发布仓库。

---


---

## 软规则（SHOULD）

**SHOULD-01**：Git仓库初始化后SHOULD立即做一次初始提交，记录Logan的起始状态。

**MUST-03：外部贡献与发布分支保护**：Mike 的外部贡献仓为 GitHub `loganhk/lg-gh-hk`，正式公开发布仓库为 GitHub `logansys/lg-gh`，Gitee 一致性发布仓为 `loganos/lg-ge`。外部候选必须回传固定 commit SHA，由 `logansys` 审核并整合；外部仓不得直接发布，也不得成为客户端升级源。公开发布仓的 `publish/a-layer` MUST 启用分支保护或经主人批准的等效外部门禁，只接收整合后的同一提交、tag、ZIP 与 SHA-256。平台或套餐不支持分支保护时，审批和每次发布证据 MUST 记录到发布管理事项。

**SHOULD-02**：只读诊断、草稿生成和本地分支准备可以先执行；commit、push、PR、tag、Release、合并和远端改写仍需当前回合主人授权。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT将.gitignore中已排除的文件强制加入版本控制。

**MUST-NOT-02**：MUST NOT在未拉取最新版本的情况下强制推送。

## 变更记录

- v0.07 (2026-11-30): 外部贡献入口改为 Mike 自有仓，正式发布由 `logansys` 审核整合后进入官方公开仓；补齐固定 SHA 与双平台制品同源要求。
- v0.06 (2026-11-30): 对齐候选与公开发布分离结构，明确正式基线分支和制品同源要求。
- v0.05 (2026-11-24): 官方发布仓库收敛为 A 层，补充 `publish/a-layer` 保护规则、双平台同级发布节点和制品同源要求。
- v0.04 (2026-11-19): Z-临时层退役，Git 部署结构收敛为 A/K 两层。
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ207-Git部署标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): .gitignore规则+版本控制范围。
