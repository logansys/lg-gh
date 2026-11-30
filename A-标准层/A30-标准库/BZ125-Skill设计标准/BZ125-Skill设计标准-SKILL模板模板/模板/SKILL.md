---
title: "{Skill标题}"
skill_id: "{skill-id}"
name: "{Skill名称}"
version: "{版本号}"
contract_version: "2.0"
level: "{L1或L2或L3}"
lifecycle_stage: "design"
status: "draft"
description: "{功能描述}"
use_when: "{使用场景}"
not_when: "{禁用场景}"
owner: "主人"
template_of: "a6005-skill-template"
parent_standard: "MB102-Skill模板"
source_standard_id: "MB102"
source_standard_title: "MB102-Skill模板"
source_standard_ref: "[[MB102-Skill模板]]"
created: "{YYYY-MM-DD HH:MM}"
updated: "{YYYY-MM-DD HH:MM}"
depends_on: {依赖列表}
standards_basis: {标准列表}
tags: {标签列表}
lifecycle: "随母标准初始化，实例化后按Skill生命周期"
---

# {Skill名称}

> ⚠️ **执行标准**：创建本文档前 MUST 阅读 [[MB102-Skill模板]]、[[BZ125-Skill设计标准]]、[[BZ175-Skill开发标准]]。

## 定位

{一句话说明能力边界和不负责的事项}

## 输入

| 输入 | 类型 | 必填 | 约束 |
|---|---|:--:|---|
| {输入名称} | {类型} | {是或否} | {格式、权限或范围} |

## 输出

| 输出 | 类型 | 验收条件 |
|---|---|---|
| {输出名称} | {类型} | {可验证结果} |

## 副作用与运行语义

- 副作用：{无或具体写入、发送、调用}
- 幂等：{重复执行的结果}
- 超时：{超时条件与处理}
- 取消：{取消点与清理}

## 执行流程

1. {门禁与输入验证}
2. {核心执行}
3. {结果验证与记录}

## 权限、数据与安全

- 权限：{最小权限}
- 数据分级：{等级或无}
- 安全边界：{禁止行为}

## 失败、降级与回滚

| 场景 | 检测 | 处理 | 回滚或恢复 |
|---|---|---|---|
| {失败场景} | {证据} | {动作} | {恢复路径} |

## 验证

- 正常路径：{测试}
- 异常路径：{测试}
- 幂等/取消/回滚：{测试}
- 放行条件：{passed 或批准的 conditional}

## 变更记录

- v{版本号} ({YYYY-MM-DD HH:MM}): {变更说明}
