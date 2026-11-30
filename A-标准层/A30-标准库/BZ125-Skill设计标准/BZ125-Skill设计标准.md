---
title: "Skill设计标准"
id: BZ125-Skill设计标准
type: 设计标准
constraint: 高
status: current
version: "1.07"
created: "2026-07-07 18:08"
updated: "2026-11-17 01:10"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ119-Skill生命周期标准", "BZ116-总体架构标准", "BZ117-目录架构标准"]
depended_by: ["A40/A55"]
lifecycle: 长期有效
relations:
  - target: BZ119-Skill生命周期标准
    type: derived-from
    note: "BZ119定义了Skill生命周期阶段，本文件定义每个阶段的产出格式"
  - target: BZ117-目录架构标准
    type: derived-from
    note: "BZ117 §五定义了Skill文件夹内部结构，本文件定义各子目录中的文档格式"
---

# Skill设计标准

> **定位**：规定 Skill 在 S2 设计阶段必须完成的定位、Contract、元数据、依赖、风险、权限、异常和验收设计。
> **推导**：BZ119 定义七个生命周期状态 + BZ116 定义 Skill 架构身份 + BZ117 定义事项内孵化落点 → 需要统一设计门禁，确保 Skill 能开发、验证、发布和退役。
> **依赖**：上游依赖 BZ119、BZ116、BZ117；下游被 BZ172、BZ175、BZ203、BZ209 及 评审-Skill（BZ125-Skill设计标准）使用。

## 一、概述

Skill 是标准和工作方法的可执行封装，不是绕过标准的独立规则源。适用域已有正式标准时，Skill 必须声明标准依据；尚无覆盖标准时，必须先建立标准或记录 `standards_gap: true` 技术债。

设计阶段的目标不是提前编写完整 SKILL.md，而是冻结可验证的设计基线。设计基线通过后才能进入 S3 开发。

## 二、设计前置门禁

### MUST-16：孵化落点

Skill 候选 MUST 位于来源 K 事项的 `SX-专属标准/孵化库/`；无来源事项时 MUST 先建立 `SX-{名称}-标准孵化`。独立孵化层已停用，MUST NOT 作为候选落点。

### MUST-17：Obsidian 权威源与运行现场

1. Skill 的权威源 MUST 位于来源事项 `SX-专属标准/孵化库/`。经批准发布后，跨项目通用 Skill 以 A30 母标准包内对应 Skill 为正式权威源；项目专用或客户端专用 Skill 继续以来源 K 事项的运行包、事项注册和实例运行权威清单为权威，不因发布而迁入 A30。
2. Codex、WorkBuddy、QClaw、Claude 及其他 AI 工具的 Skill/脚本目录及插件缓存均仅视为运行副本，MUST NOT 作为唯一或最终版本。
3. 运行现场发现缺陷时，MUST 先在来源 K 事项记录问题、复现证据、影响范围和预期行为。
4. 修复 MUST 先更新权威源，再部署到运行现场并执行验证；验证通过后 MUST 将版本、变更记录、测试结果和源/运行哈希写回 Obsidian。
5. 紧急情况下可先修运行现场，但 MUST 在同一会话内回写权威源；在回写完成前，状态只能标记为 `runtime-hotfix-incomplete`。
6. 仅修改运行目录而未更新 Obsidian 的 Skill/脚本变更，MUST 视为未完成，不得关闭事项或宣告升级成功。

**机器可校验要求**：

- 每个实例 MUST 在对应 K 事项维护一份 `Skill运行权威清单.json`，模板见 [[A-标准层/A30-标准库/BZ125-Skill设计标准/BZ125-Skill设计标准-Skill设计助手skill/references/Skill运行权威清单模板.json|Skill运行权威清单模板.json]]。
- 清单 MUST 记录 `skill_id`、`authority_type`、`authority_source`、源版本和源目录树 SHA256；每个 AI 工具 MUST 单独记录 `tool_id`、`runtime_path`、`adapter_id`、`adapter_source`、`adapter_version`、`contract_version`、运行目录树 SHA256、部署状态、验证时间和证据路径。
- 不同 AI 工具的 Skill 格式可以不同。除 `identity` adapter 外，MUST NOT 要求运行副本与 Obsidian 源逐字节相同；但 MUST 验证 adapter、contract、源哈希、记录的目标运行哈希和实际运行哈希一致。
- MUST 运行 [[A-标准层/A30-标准库/BZ125-Skill设计标准/BZ125-Skill设计标准-Skill设计助手skill/scripts/Test-SkillRuntimeAuthority.ps1|Test-SkillRuntimeAuthority.ps1]] 进行校验。
- 仅 `deployed_from_source` 可放行；`runtime-only`、`diverged`、源缺失或运行副本缺失均为阻断项。
- 第三方或市场 Skill 未修改时可登记为 `vendor_snapshot`，但仍须在 Obsidian 保留可部署快照、来源信息与哈希；本地修改后必须先转为 Logan 权威源。

### MUST-01：需求来源

设计必须关联来源事项中已批准的需求记录或任务记录，至少包含来源、问题、目标、不覆盖范围、优先级、Level 候选和验收目标。

### MUST-02：创建前检查

进入设计前必须完成：

1. A层标准覆盖检查；
2. Skill Registry 重复与近似能力检查；
3. 复用、组合、升级现有 Skill 与新建 Skill 的比较；
4. 数据、副作用、权限和外部依赖初筛；
5. L3+ 主人确认。

## 三、设计基线

### MUST-03：定位与边界

设计文档必须说明：

- 一句话定位；
- 触发场景 `use_when`；
- 排除场景 `not_when`；
- 输入、输出和副作用；
- 明确不覆盖内容；
- 目标用户或调用 Agent；
- 与近似 Skill 的边界。

### MUST-04：Contract

每个 Skill 必须定义可测试的 Contract：

| 要素 | 要求 |
|------|------|
| 输入 | 参数、类型、必填、默认值、约束、示例 |
| 成功输出 | 格式、字段、存放位置或返回方式 |
| 失败输出 | 错误类型、错误信息和恢复建议 |
| 副作用 | 文件、数据、消息、网络或外部系统变化 |
| 幂等性 | 重复执行是否安全，如何去重 |
| 超时 | 默认时限和超时后的处理 |
| 取消 | 如何安全停止，留下什么状态 |

### MUST-05：错误与降级

必须设计输入非法、依赖不可用、权限不足、超时、部分成功、写入失败和验证失败的处理。不得静默失败。

L3+ 还必须定义重试次数、间隔、退避、熔断或人工接管条件。

## 四、元数据设计

### MUST-06：Logan 原生 Skill 必填字段

正式 Skill 的 SKILL.md frontmatter 至少包含：

```yaml
title: "SK{n}-{中文名称}-Skill"
skill_id: "稳定唯一ID"
name: "Skill名称"
version: "1.06"
level: "L1|L2|L3|L4|L5"
lifecycle_stage: "operation"
status: "active"
description: "能力和触发说明"
use_when: "适用场景"
not_when: "排除场景"
owner: "主人"
updated: "2026-11-17 01:10"
depends_on: []
standards_basis: []
```

说明：

- `title` 是 Logan 文档身份，`name` 是跨工具 Skill 名称，两者不得互相替代；
- 发布前 `lifecycle_stage` 随阶段变化；通用 Skill 的 A30 正式入口或项目专用 Skill 的事项运行入口必须为 `operation`；
- 第三方原始 Skill 可以保留其原生字段，但进入 Logan Registry 时必须建立兼容映射，不得直接批量改写来源文件。

### MUST-07：近似 Skill

同领域存在多个近似 Skill 时，`use_when`、`not_when` 和路由优先级均为必填。Meta-Skill 必须提供用户意图到子 Skill 的路由表。

## 五、依赖与编排

### MUST-08

设计必须列出直接依赖、运行工具、外部服务、版本约束和不可用时的降级路径。依赖图不得有环。

### MUST-09

高层 Skill 调用低层 Skill 时只能依赖公开 Contract，不得绑定内部文件和实现细节。

### MUST-10

依赖的 Skill、标准、工具或数据发生变化时，设计必须定义兼容范围和重新验证条件。

## 六、权限、安全与数据

### MUST-11

设计必须声明：

- 读取和写入范围；
- 是否涉及敏感数据；
- 是否产生不可逆副作用；
- 是否需要主人审批；
- 日志中禁止出现的内容；
- 数据保留、恢复和删除规则。

高风险写操作必须有预检、备份、验证和回滚设计。

## 七、可观测、验证与回滚设计

### MUST-12

设计必须提前定义：

1. 最小正常路径；
2. 关键异常路径；
3. 依赖失败路径；
4. 权限和安全检查；
5. 成功判据和失败判据；
6. 评估指标；
7. 回滚触发条件和恢复点。

### MUST-13

所有验收标准必须可观察、可复现、可判定。禁止使用“效果良好”“基本完成”等无法验证的表述作为唯一标准。

## 八、设计变更

### MUST-14

设计基线通过后发生变化时：

- 边界、Contract、依赖或副作用变化：回退 S2 重新评审；
- 仅实现细节变化且 Contract 不变：可留在 S3，但必须记录决定；
- 验收标准变化：必须重新确认，不得在测试失败后降低标准。

## 九、设计产物和放行

### MUST-15

S2 至少产出：

- 需求引用；
- 设计说明；
- Contract；
- 依赖和权限清单；
- 风险与失败模式；
- 测试和回滚设计；
- 元数据候选；
- 设计评审记录。

设计评审存在 P0/P1 问题时不得进入 S3。

## 十、禁止规则

- **MUST-NOT-01**：不得在设计未完成前用 SKILL.md 代替设计方案。
- **MUST-NOT-02**：不得创建没有明确输入、输出和副作用的 Skill。
- **MUST-NOT-03**：不得形成循环依赖。
- **MUST-NOT-04**：不得重复定义现行标准内容；应引用并说明执行方式。
- **MUST-NOT-05**：不得在测试失败后通过降低验收标准放行。

## 变更记录
- v1.07 (2026-11-19): 候选落点说明移除旧孵化层代号，统一使用来源 K 事项。

- v1.06 (2026-11-17 01:10): 补齐 A/K Skill 权威边界，并清理已退役 P 层需求与发布位置引用；通用 Skill 发布后进入 A30，项目或客户端专用 Skill 继续留来源事项。
- v1.05 (2026-11-05 16:28): MUST-17 改为跨 AI 工具通用标准——同一 Obsidian 权威源可经不同工具 adapter 生成不同运行副本，按工具分别记录和校验。
- v1.04 (2026-11-05 16:06): 将 MUST-17 升级为机器可校验规则——增加运行权威清单、目录树哈希、runtime-only/diverged 阻断和审计脚本。
- v1.03 (2026-11-05 15:52): 新增 MUST-17——Obsidian 是 Skill/脚本唯一权威源，Codex 内置目录仅为运行现场；运行修复必须回写来源事项、重新部署并记录验证与哈希。
- v1.02 (2026-11-03 21:42): 新增 MUST-16——Skill 候选统一进入来源事项的 `SX-专属标准/孵化库/`，B 层不再承接孵化。
- v1.01 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ125-Skill设计标准）、domain 统一为 A30-规范层、状态升级为 current。

- v1.0 (2026-07-26 12:53): 对齐七状态模型，建立设计前置门禁、Contract、Logan原生元数据、依赖权限、安全、验证回滚和设计变更规则。
- v0.5 (2026-07-09 19:00): 补充标准先行与 Skill 执行优化层定位。
- v0.3 (2026-07-08 05:30): 增加 use_when/not_when 和 Meta-Skill 路由。
- v0.2 (2026-07-08 02:05): 第一版接口、错误处理和组合编排。
- v0.1 (2026-07-07 18:08): 创建标准骨架。
