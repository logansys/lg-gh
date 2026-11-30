---
title: "Skill生命周期Checklist设计方案"
id: mb108-Skill生命周期Checklist设计方案
type: 模板设计方案
constraint: 低
status: current
version: "1.01"
created: "2026-07-26 14:12"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
template_of: "mb108-Checklist模板"
parent_standard: "MB108-Checklist模板"
depends_on: ["mb108-Checklist模板", "a5045-skill-validation"]
lifecycle: "随母标准"
---

# Skill生命周期Checklist设计方案

> ⚠️ **执行标准**：使用本清单前 MUST 阅读 [[BZ203-Skill验证标准]]。

## 设计目标

用一份清单覆盖新建、升级、重新发布和退役验证，通过“适用/不适用”裁剪，避免维护多份相互漂移的固定检查表。

## 核心维度

身份与标准、Contract、程序包、正常与异常运行、权限与数据、失败与回滚、Registry/Manifest 原子一致性、写后验证和观察期。

## 结论规则

| 结论 | 条件 |
|---|---|
| passed | 所有适用强制项有证据且通过 |
| conditional | 仅剩被 owner 接受的 P2/P3 条件 |
| failed | 存在 P0/P1 或强制项失败 |
| blocked | 缺少环境、权限、证据或依赖 |
