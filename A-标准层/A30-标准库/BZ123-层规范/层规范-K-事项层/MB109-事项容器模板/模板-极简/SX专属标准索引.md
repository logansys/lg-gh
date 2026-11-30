---
apiVersion: "logan/v1"
kind: "registry"
profile: "logan/registry@1.0.0"
id: "SX{n}-local-standards"
title: "SX{n}-专属标准索引"
status: "active"
version: "0.3.0"
created: "{YYYY-MM-DDTHH:mm:ss}"
updated: "2026-11-17 01:10"
creator: "{creator}"
owner: "主人"
layer: "K"
data_class: "business"
registry_scope: "SX{n} 事项专属标准与候选"
item_id: "SX{n}"
---

# SX{n}-专属标准索引

| 标识 | 名称 | `std_scope` | 类型 | 管理状态 | 所属事项 | 适用项目 | 当前路径 | 升级目标 | 测试/评审证据 | 审批结论 |
|---|---|---|:--:|---|---|---|---|---|---|---|

## 规则

- `candidate` 位于 `孵化库/`，必须在事项内完成测试和评审，并标注为事项内试行；
- `project-current` 是在本事项所属项目范围内获准执行的现行标准、Skill、模板、能力或脚本，可长期留在事项内，不等同于 A 层全局标准；
- `archived` 位于 `归档/`，用于已废止、被替代或已升级的材料，并保留来源、审批、测试和版本血缘；
- 本地化标准 MUST 使用 `LS1000` 起编号并声明 `std_scope: local`；转正时从 `孵化库/` 移入同事项 `正式库/`，编号不变；
- 每个 LS 标准 MUST 同步登记到 K20 本地标准注册表，并由 K10 本地标准导航呈现；A10/A20 MUST NOT 收录；
- 项目专用内容不得因成熟、发布或被引用而默认进入 A 层。只有跨项目稳定复用、与具体项目事实无关的规则，经独立评审和主人批准后，才可提炼为 A 层通用标准；
- 项目专属资产的工具运行副本不是权威源；修复必须回写来源事项。

## 变更记录

- v0.3.0 (2026-11-21 09:48): 索引增加 `std_scope`、所属事项、当前路径等列；本地标准使用 LS 编号并同步 K20/K10 独立登记。
- v0.2.0 (2026-11-17 01:10): 事项专属标准索引采用 candidate/project-current/archived 三态，记录适用项目、升级目标、测试评审证据与审批结论。
