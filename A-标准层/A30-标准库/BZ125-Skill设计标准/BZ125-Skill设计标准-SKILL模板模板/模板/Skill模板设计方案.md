---
title: "Skill模板设计方案"
id: mb102-Skill模板设计方案
type: 模板设计方案
constraint: 低
status: current
version: "1.01"
created: "2026-07-26 14:12"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
template_of: "mb102-Skill模板"
parent_standard: "MB102-Skill模板"
depends_on: ["mb102-Skill模板", "BZ125-Skill设计标准", "BZ175-Skill开发标准"]
lifecycle: "随母标准"
---

# Skill模板设计方案

> ⚠️ **执行标准**：创建 Skill 前 MUST 阅读 [[BZ125-Skill设计标准]] 与 [[BZ175-Skill开发标准]]。
> 本模板的字段、裁剪和程序包结构以现行标准为准。

## 用途

为 Logan 原生 Skill 提供最小但完整的 `SKILL.md` Contract 骨架。第三方 Skill 保留其原生结构，通过 Registry 兼容字段接入，不强制改写。

## 变量

| 变量 | 类型 | 必填 | 说明 |
|---|---|:--:|---|
| `{Skill标题}` | string | ✅ | 人类可读标题 |
| `{skill-id}` | string | ✅ | Registry 唯一 ID |
| `{Skill名称}` | string | ✅ | 简短显示名 |
| `{版本号}` | string | ✅ | 符合版本标准 |
| `{L1或L2或L3}` | enum | ✅ | 风险与验证深度 |
| `{功能描述}` | string | ✅ | 能力、对象和结果 |
| `{使用场景}` | string | ✅ | 正向触发边界 |
| `{禁用场景}` | string | ✅ | 禁止或不适用边界 |
| `{依赖列表}` | array | ✅ | 无依赖时填 `[]` |
| `{标准列表}` | array | ✅ | 直接约束本 Skill 的标准 |

## 裁剪规则

- 必须保留定位、输入、输出、执行、失败处理、回滚、验证和变更记录。
- 无副作用时明确写“无”，不能删除副作用说明。
- `agents/openai.yaml` 只在需要 Codex UI 元数据时建立。
- scripts、references、assets 只在内容能降低重复、提高确定性或承载真实资源时建立。
