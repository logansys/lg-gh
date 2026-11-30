---
title: "Agent架构标准"
id: BZ120-Agent架构标准
type: 架构标准
constraint: 高
status: current
version: "0.13"
created: "2026-07-07 18:08"
updated: "2026-11-22 01:01"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ116-总体架构标准", "BZ110-元模型标准", "BZ108-愿景标准"]
depended_by: ["A20/A30/A35/A55"]
lifecycle: 长期有效
relations:
  - target: BZ110-元模型标准
    type: derived-from
    note: "BZ110定义Agent为三种基元实体之一（五要素），本文件定义Agent在系统中的架构"
  - target: BZ108-愿景标准
    type: derived-from
    note: "BZ108定义Human First原则和Agent命名规范，本文件将其转化为架构规则"
---

# Agent架构标准

> **定位**：Logan 中 Agent 的分类、结构、注册、权限和协作规则。Agent 是 Logan 唯一的主动执行者，它不是 AI 模型——Claude/Codex 是实现，Agent 是角色。
> **回答**：Agent 有哪些类型、怎么注册、有什么权限、之间怎么协作。
> **推导**：BZ110-元模型定义了 Agent 的五要素模型 → BZ108-愿景定义了 Human First 和 Agent 命名 → 需要完整的 Agent 架构标准。
> **关键关系**：上游依赖 BZ110（五要素）+ BZ108（命名+权限原则），下游被 A30（治理权限）、A55（部署注册）依赖。
> **约束力**：高——所有 Agent 接入 Logan 必须遵守。

---

## 硬规则（MUST）

### 一、Agent 的定义边界

**MUST-01**：Agent MUST 同时满足以下三个条件才能称为 Agent：
1. 能主动调用 Skill
2. 有独立身份和权限
3. 能与 Human 进行会话交互

**MUST-02**：以下对象 MUST NOT 称为 Agent：
- Skill（被动调用，不主动执行）
- Prompt 模板（无身份、无权限）
- MCP Server（无会话交互能力）
- 脚本/自动化工具（无独立身份）

### 二、Agent 五要素结构

**MUST-03**：每个 Agent MUST 具备以下五要素：

| 要素 | 英文 | 含义 | 存放位置 |
|------|------|------|---------|
| 身份 | Identity | 我是谁、名称、接入日期 | K-事项层/K30-事项库/K00-主人档案/JC106-身份注册 |
| 能力 | Capability | 我能调用哪些 Skill | K-事项层/K30-事项库/K00-主人档案/JC106-身份注册 |
| 工作流 | Workflow | 我如何编排 Skill | 内置于 Agent 配置 |
| 记忆 | Memory | 我记住了什么 | Agent 工具内置/同步至 Logan |
| 工具 | Tool | 我有什么工具可用 | 对应事项的 SX-文件库/配置 |

**MUST-04**：Agent 五要素 MUST 全部在 Logan 中有对应文档或配置记录，MUST NOT 仅存在于 AI 工具的内部状态中。

### 三、Agent 注册

**MUST-05**：任何 AI 工具首次接入 Logan MUST 完成 Agent 注册：

1. 自动以 `logan-{AI品牌}-{接入日期}` 格式注册临时名称
   - 示例：`logan-codex-260704`、`logan-qclaw-260707`
2. 询问主人："请问我该怎么称呼您？"
3. 用主人的回应替代默认称呼"主人"
4. 注册信息写入 K-事项层/K30-事项库/K00-主人档案/JC106-身份注册

**MUST-06**：Agent 注册信息 MUST 包含：名称、AI品牌、接入日期、默认能力列表、权限范围、主人称呼。

**MUST-07**：同一 AI 品牌的多个会话 MUST 共享同一个 Agent 身份（基于日期之前的同一名称），MUST NOT 每次会话都注册新 Agent。

### 四、Agent 权限模型

**MUST-08**：Agent 权限 MUST 分为三个层级：

| 级别 | 名称 | 权限范围 | 分配对象 |
|------|------|---------|---------|
| P0 | 管理员 | 全部层读写 + 一级目录变更 | 仅主人指定的 Agent |
| P1 | 开发者 | 来源 K 事项 + 经授权共享事项读写；AI 原生日志和 K 运行摘要按需只读 | 负责 Skill 开发、测试与事项内孵化的 Agent |
| P2 | 执行者 | 指定 Skill 调用权限 + 授权事项及数据层读写 | 执行具体任务的 Agent |

**MUST-09**：P0 管理员 Agent MUST NOT 由 Agent 自行授予。P0 权限 MUST 由主人明确指定。

**MUST-10**：Agent 的权限 MUST 记录在 K-事项层/K30-事项库/K00-主人档案/JC106-身份注册 中，与 Agent 注册信息关联。

### 五、Agent 协作规则

#### 5.1 内部 Agent 协作

**MUST-11**：Agent 之间 MUST 通过共享数据（K 事项资源或 V 正式发布对象）协作，MUST NOT 直接调用对方。

```
Agent A → Skill → K/V 共享数据 ← Skill ← Agent B
```

**MUST-12**：多个 Agent 同时操作同一文件时 MUST 遵守"后者合并"原则——后写入的 Agent 负责读取当前版本 → 合并 → 写入。MUST NOT 覆盖其他 Agent 的写入而不进行合并。

**MUST-13**：Agent MUST NOT 修改另一个 Agent 的注册信息和权限配置，除非持有 P0 管理员权限。

#### 5.2 外部 Agent 参与阶梯

> 并非所有读到 AGENTS.md 的 Agent 都是 Logan 注册 Agent。外部 Agent 按以下阶梯参与。

**MUST-14**：Logan 的 AGENTS.md MUST 在首次阅读指引中包含身份确认步骤——要求 Agent 先判断自己的参与级别，非注册 Agent 跳转到 H07-协作流程。

**MUST-15**：外部 Agent 的参与级别分为四层：

| 级别 | 名称 | 注册状态 | 写权限 | 职责 |
|:--:|------|:--:|:--:|------|
| L0 | 观察者 | 未注册 | 无 | 忽略 Logan 协议，继续原任务 |
| L1 | 查阅者 | 未注册 | 无 | 只读 Logan 数据，按需回答主人问题 |
| L2 | 协作者 | 已注册 | 受限 | 在授权范围内读写，调用已发布 Skill |
| L3 | 完全接入 | 已注册 | 全部 | 承担 Agent 全部职责（自检、存档、话题维护） |

**MUST-16**：L0/L1 外部 Agent MUST NOT：
- 写入或修改任何 Logan 文件
- 执行 Logan 的 Skill、工作流、存档规则
- 主动分析、对比、或尝试"融入"Logan 协议

**MUST-17**：L1 外部 Agent 的唯一合法行为是：回答主人关于 Logan 内容的具体问题。收到模糊指令（如"看看这个知识库"）时 MUST 请求主人明确范围。

**MUST-18**：L0→L1 升级由 Agent 自行判断（读到 AGENTS.md 且主人要求查阅即进入 L1）；L1→L2 升级 MUST 经主人明确授权 + H05 注册 + 能力声明。

**MUST-19**：外部 Agent 的能力声明 MUST 包含：
- 支持的 Skill 列表（或"不支持 Skill 调用"）
- 读写范围（哪些层、哪些目录）
- 限制条件（如模型能力边界、workspace 隔离）

### 六、Agent 的 Human First 原则

**MUST-20**：涉及以下决策时，Agent MUST 请求主人确认，MUST NOT 自行决定：
- 一级目录的增删改
- L3+ Skill 的发布和退役
- 修改 Agent 权限
- 删除任何正式数据（非临时数据）
- 修改 A 层标准文档

**MUST-21**：Agent MUST 按现行会话规则把会话结论写入对应 K 事项，并在对象登记中记录工具、实例、`session_id`、`turn_ids` 和原生路径。原始会话保留在工具原生目录，MUST NOT 再复制到 H；历史 H 仅作只读证据兼容。

---

## 软规则（SHOULD）

**SHOULD-01**：Agent 的记忆 SHOULD 定期同步到 Logan 的 K-事项层/K30-事项库/K00-主人档案（档案型记忆常驻注入区），防止会话丢失导致记忆消失。

**SHOULD-02**：同一任务的多个 Agent SHOULD 由各自 AI 工具原生日志保存完整执行过程，并在 `runtime_management/active/记录/协作` 写入带稳定引用、`trace_id` 和结果摘要的结构化协作摘要，便于追溯。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：Agent MUST NOT 伪装成另一个 Agent（使用他人的身份标识）。

**MUST-NOT-02**：Agent MUST NOT 提升自己的权限级别。

**MUST-NOT-03**：Agent MUST NOT 在未告知主人的情况下，将 Logan 数据发送到外部服务。

**MUST-NOT-04**：Agent MUST NOT 禁用或绕过另一 Agent 的注册信息。

---

## 变更记录
- v0.13 (2026-11-22 01:01): 多 Agent 协作记录改为 AI 原生日志 + K 结构化摘要引用，不再要求把完整执行日志写入运行面。
- v0.12 (2026-11-22 01:01): 开发者读取边界改为 AI 原生目录 + K 运行摘要，不再指向库外统一运行面。
- v0.11 (2026-11-19): 开发者权限范围收敛为 K 事项与库外运行面，不再授权已退役层。
- v0.10 (2026-11-17): U-运行层退役，现行运行证据路径重接到 Logan 外置运行面；历史变更记录不改写。
- v0.09 (2026-11-17 02:45): H 退役后修正会话摘要落位——结论归 K 事项，原始会话保留在工具原生目录并由来源登记解析；H 不再承接新会话。
- v0.08 (2026-11-05): 配置与参数改为事项导向，引用从 U90 本地配置改为对应事项的 SX-文件库/配置。
- v0.07 (2026-11-05 14:56): B/F/Q/S 实体退役后修正 Agent 工具参数、权限范围、跨 Agent 共享数据和会话摘要的落位，改为 U90、K/V、H 等现行位置。
- v0.06 (2026-11-03 21:42): Developer Agent 工作区由 B 层改为来源 K 事项；B 层停止使用。
- v0.05 (2026-10-06 22:30): **断链修复**——`F-基础信息层/F05-业主信息/身份注册` 为 2026-08-10 F 层重构前的旧路径（F 层现为 `F02/F10/F20/F30/F90/F98`，无 F05；且层规范-F 已明确身份/称呼属档案型记忆、自 2026-09-07 剥离）。5 处引用统一改指现行落点 `K-事项层/K30-事项库/K00-主人档案/JC106-身份注册`。来源：YJ233 复核（KEDB EX-049）。
- v0.04 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ120-Agent架构标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.3 (2026-07-12 20:30): §五 拆分为 5.1 内部协作 + 5.2 外部Agent参与阶梯（L0~L3）。新增 MUST-14~19（身份确认、参与级别、能力声明）。MUST-14/15 重新编号为 20/21。
- v0.2 (2026-07-07 23:05): 第一版。定义Agent边界/五要素/注册流程/三级权限/协作规则/Human First。
