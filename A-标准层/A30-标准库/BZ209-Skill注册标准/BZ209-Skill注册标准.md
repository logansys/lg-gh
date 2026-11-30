---
title: "Skill注册标准"
id: BZ209-Skill注册标准
type: 部署标准
constraint: 高
status: current
version: "1.04"
created: "2026-07-07 18:08"
updated: "2026-11-17 01:10"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ109-宪法标准", "BZ116-总体架构标准", "BZ117-目录架构标准", "BZ119-Skill生命周期标准", "BZ125-Skill设计标准", "BZ142-索引标准", "BZ167-版本管理标准", "BZ178-Release标准", "BZ203-Skill验证标准"]
depended_by: ["A20-标准注册表", "事项Skill运行包", "Skill路由", "BZ125-Skill设计标准-Skill设计助手skill", "BZ125-Skill设计标准-评审skill"]
lifecycle: 长期有效
---

# Skill注册标准

> **定位**：规定 Skill Registry 的身份字段、注册事务、状态同步、发现激活、更新、暂停和一致性恢复规则。
> **推导**：BZ109 将 Registry 定义为能力发现 SSOT + BZ116/BZ117 定义其权威位置 + BZ119 定义状态机 + BZ178 定义发布事务 → BZ209 负责把 Skill 身份安全写入控制平面。
> **依赖**：上游依赖 BZ109、BZ116、BZ117、BZ119、BZ125、BZ142、BZ167、BZ178、BZ203；下游约束 A20 标准注册表、来源事项 Skill 注册、Skill 路由、Skill 设计助手和评审。

## 一、概述

注册不是把一行文字追加到表格，也不是发布后的补录。正式 A 层通用 Skill 以母标准包和 A20 标准注册为真相源；项目专用 Skill 以来源事项注册、运行包和实例运行权威清单为真相源。只有来源、入口、登记、Manifest 和版本日志一致后，Skill 才能激活。

导航和展示索引是 Registry 的派生视图，不得反向成为身份源。

## 二、Registry 权威位置与可用性

### MUST-01

采用双层登记：

- 正式 A 层 Skill 作为母标准的附属能力包，由 `A-标准层/A20-标准注册/标准注册表-Standard-Registry.md` 登记其母标准，Skill 合同以包内 `SKILL.md` 为准；
- 项目专用候选与运行身份登记在来源事项 `SX-注册/`；
- 客户端实际部署由实例 `Skill运行权威清单.json` 记录来源、运行路径与树哈希。

不得恢复退役的旧独立 Skill 注册表，也不得另建全局私有注册表。登记视图必须：

- UTF-8 BOM 且中文可读；
- 结构可以由 Agent 或脚本稳定解析；
- 每个 `skill_id` 唯一；
- 支持按 ID、状态、Level、场景和依赖查询；
- 保留更新时间、来源和审计线索。

登记表乱码、结构损坏、重复主键或无法解析时，整体状态视为 `degraded`；新增激活和状态流转必须阻断，先恢复登记表。

## 三、注册记录契约

### MUST-02：必填字段

每个 Logan 原生 Skill 注册记录至少包含以下身份与状态字段。完整 Contract 字段可以放在来源 `SKILL.md`，登记记录用 `contract_ref` 和来源树哈希引用，禁止在多个位置复制后静默分叉：

```yaml
skill_id: "稳定唯一ID"
title: "SK{n}-{中文名称}-Skill"
name: "Skill名称"
version: "1.03"
level: "L1|L2|L3|L4|L5"
lifecycle_stage: "requirement | design | development | validation | operation | retirement | recycle"
status: "pending | in_progress | blocked | active | paused | deprecated | retired | archived"
release_state: "none | preparing | activated | rolled_back"
path: "正式绝对或Vault相对路径"
description: "能力说明"
use_when: "适用场景"
not_when: "排除场景"
depends_on: []
standards_basis: []
owner: "主人"
source: "logan-native | third-party"
updated: "2026-11-17 01:10"
contract_ref: "来源 SKILL.md"
authority_manifest: "客户端部署时的 Skill运行权威清单.json，可选"
```

Registry 实现可以使用结构化 YAML、Base 或可稳定解析的表格，但语义字段不得丢失。

### MUST-03：第三方兼容记录

第三方 Skill 不要求改写来源文件，但注册记录必须补齐：

- 来源、原始标识和原始版本；
- 本地兼容 `skill_id`；
- 原始元数据到 Logan 字段的映射；
- 安装或缓存位置；
- 已验证平台、状态和限制；
- 更新来源和许可证信息（适用时）。

## 四、首次注册流程

### MUST-04：预检

注册前必须确认：

1. `skill_id`、编号和名称无冲突；
2. BZ203 验证结论允许发布；
3. BZ178 发布版本、恢复点和审批有效；
4. 正式入口及依赖真实存在；
5. Registry 当前可解析且有写前备份；
6. Manifest、版本日志和派生导航已准备同步。

### MUST-05：事务

注册必须作为 BZ178 发布事务的一部分：

```text
保持 validation/in_progress，并写入 release_state: preparing
  → 部署并验证正式入口（A30 母标准包或客户端运行目录）
  → 同步完整注册字段、Manifest、版本日志和导航视图
  → 校验 ID/版本/状态/路径/依赖一致
  → 标记 operation + active
  → 验证路由发现
```

任何步骤失败，不得保留 `active`；应回滚至原记录，或保留 `blocked` 记录说明失败，并将 `release_state` 记为 `rolled_back`。

### MUST-06：注册后验证

激活前必须验证：

- 按 `skill_id` 仅返回一个记录；
- `use_when/not_when` 能区分近似 Skill；
- 正式路径、版本、Level、依赖和状态与文件一致；
- Manifest 和版本日志已同步；
- 路由只发现 `active` 且适用于当前环境的版本；
- 派生导航可重建，不存在时不影响 Registry 身份。

## 五、状态更新

### MUST-07

Skill 跨池流转时必须同步 Registry：

| 事件 | lifecycle_stage | status |
|------|------|------|
| 正式需求登记 | requirement | pending / in_progress |
| 设计 | design | in_progress / blocked |
| 开发 | development | in_progress / blocked |
| 验证 | validation | in_progress / blocked |
| 发布事务中 | validation | in_progress（release_state: preparing） |
| 已发布运行 | operation | active / paused |
| 退役 | retirement | deprecated / retired |
| 回收 | recycle | archived |

物理位置、阶段、登记和运行权威清单不一致时，路由必须停用该记录并发起恢复，不得静默猜测。

### MUST-08：升级、暂停与退役

- 升级沿用同一 `skill_id`，版本递增，保留血统和上一稳定版本；
- 同一环境不得存在两个未声明优先级的 `active` 版本；
- 事故或依赖失效时先置 `paused` 再处理；
- 退役记录必须保留替代方案和迁移状态，不得直接删除身份。

## 六、并发与冲突

### MUST-09

写入 Registry 前必须记录基线版本或更新时间；写入时发现文件已变化，应停止并重新读取合并。不得以最后写入覆盖并发更新。

编号冲突、重复 ID、版本倒退、活跃路径不存在或依赖成环均为阻断问题。

## 七、审计与恢复

### MUST-10

每次注册或状态变化必须记录操作者、时间、旧值、新值、原因、关联发布/验证证据和回滚点。

Registry 损坏时按以下优先级恢复：

1. 最近合规备份；
2. Manifest、正式 SKILL.md 和版本日志交叉重建；
3. 历史版本与审计记录；
4. 无法证实时保留 `blocked/unverified`，不得猜测为 `active`。

## 八、禁止规则

- **MUST-NOT-01**：不得在 Registry 损坏、乱码或不可解析时新增激活记录。
- **MUST-NOT-02**：不得以 `skill.yaml` 是否存在作为注册完成判据。
- **MUST-NOT-03**：不得发布后再延迟补登记。
- **MUST-NOT-04**：不得让导航索引替代 Registry SSOT。
- **MUST-NOT-05**：不得删除退役身份以隐藏历史。
- **MUST-NOT-06**：不得通过扫描运行目录发现能力并绕过 A20/事项注册与运行权威清单。

## 变更记录
- v1.04 (2026-11-19): 注册约束移除旧 Skill 层代号，保留 A20 与来源事项双登记。

- v1.03 (2026-11-17 01:10): 采用双层 Skill 登记：通用正式 Skill 由 A20 与母标准包承载，项目专用 Skill 由来源事项注册、运行包和实例运行权威清单承载；禁止恢复旧 P 层注册。
- v1.02 (2026-11-03 21:42): Skill Registry 权威位置迁回 A20；B 层停用，事项内候选由来源 SX 注册。
- v1.01 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ209-Skill注册标准）、domain 统一为 A30-规范层、状态升级为 current。

- v1.0 (2026-07-26 13:23): 重构为 Skill Registry 身份与状态控制标准；定义字段契约、第三方兼容、发布注册事务、路由激活、并发冲突、审计恢复和损坏阻断。
- v0.2 (2026-07-07 18:08): 旧版6步注册流程与发布后验证。
- v0.1 (2026-07-07 18:08): 创建标准骨架。
