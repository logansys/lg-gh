---
title: "{目标Skill}-{验证类型}Checklist"
id: "{checklist-id}"
type: "Checklist"
status: "in_progress"
version: "1.00"
created: "{YYYY-MM-DD HH:MM}"
updated: "{YYYY-MM-DD HH:MM}"
owner: "主人"
template_of: "a6035-checklist-template"
parent_standard: "MB108-Checklist模板"
source_standard_id: "MB108"
source_standard_title: "MB108-Checklist模板"
source_standard_ref: "[[MB108-Checklist模板]]"
depends_on: ["a6035-checklist-template", "a5045-skill-validation"]
target: "{目标Skill及版本}"
validation_level: "{L1或L2或L3}"
lifecycle: "随母标准初始化，实例化后随评审对象"
---

# {目标Skill} — {验证类型} Checklist

> ⚠️ **执行标准**：执行前 MUST 阅读 [[MB108-Checklist模板]]、[[BZ203-Skill验证标准]]。

| # | 维度 | 检查项 | 适用 | 证据 | 结果 | 严重度/备注 |
|:--:|---|---|:--:|---|:--:|---|
| 1 | 身份 | skill_id、版本、Level、路径唯一 | {是或否} | {证据} | {结果} | {备注} |
| 2 | 标准 | 标准覆盖与 standards_basis 完整 | {是或否} | {证据} | {结果} | {备注} |
| 3 | Contract | use_when/not_when、输入输出、副作用完整 | {是或否} | {证据} | {结果} | {备注} |
| 4 | 程序包 | 文件按需、无空目录和占位资源 | {是或否} | {证据} | {结果} | {备注} |
| 5 | 运行 | 正常、异常、超时、取消和幂等路径 | {是或否} | {证据} | {结果} | {备注} |
| 6 | 安全 | 权限、数据分级和外部副作用 | {是或否} | {证据} | {结果} | {备注} |
| 7 | 恢复 | 失败检测、降级、回滚和恢复验证 | {是或否} | {证据} | {结果} | {备注} |
| 8 | 发布 | P25、Registry、Manifest、日志原子一致 | {是或否} | {证据} | {结果} | {备注} |
| 9 | 写后 | BOM、乱码、截断、路径和引用验证 | {是或否} | {证据} | {结果} | {备注} |
| 10 | 观察 | 观察期、升级信号或退役迁移已定义 | {是或否} | {证据} | {结果} | {备注} |

## 结论

- 评审结论：{passed或conditional或failed或blocked}
- 阻断缺陷：{无或缺陷列表}
- 条件与期限：{无或owner、期限、风险、复验条件}
- 下一步：{发布、修复、复验、回滚或退役}
