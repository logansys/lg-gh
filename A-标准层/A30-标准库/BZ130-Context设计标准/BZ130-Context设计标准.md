---
title: "Context设计标准"
id: BZ130-Context设计标准
type: 设计标准
constraint: 中
status: current
version: "0.06"
created: "2026-07-07 18:08"
updated: "2026-11-22 11:09"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ116-总体架构标准", "BZ124-Agent设计标准", "BZ125-Skill设计标准"]
depended_by: ["A40"]
lifecycle: 长期有效
relations:
  - target: BZ116-总体架构标准
    type: depends-on
    note: "A 层与事项 LS 的冲突裁决和确认门禁由 BZ116 统一规定"
  - target: BZ124-Agent设计标准
    type: derived-from
    note: "Context是Agent和Skill执行时的信息环境，需要设计规则"
---

# Context设计标准

> **定位**：规定 Agent 和 Skill 执行时的 Context（上下文）管理规则。包括构建策略、压缩触发条件、信息分层。
> **回答**：Agent 的上下文怎么管——装什么、什么时候压缩、怎么分层。
> **推导**：BZ124 和 BZ125 定义了 Agent/Skill 的执行规则 → Context 是执行时的信息容器，需要管理规则。
> **约束力**：中。

---

## 硬规则（MUST）

### 一、Context 构建

**MUST-01**：Agent 进入 Logan 时 MUST 按三层加载 Context：

| 层 | 内容 | 加载时机 |
|------|------|------|
| 核心层 | AGENTS.md + 当前 Skill 的 SKILL.md | 始终加载 |
| 标准层 | 被引用的 A 层标准（按需） | Skill 执行时加载 |
| 参考层 | references/ 文档 + 相关数据 | Skill 按需加载 |

**MUST-01a：标准“存在”不等于“本次适用”**

Agent MUST 只把满足下列任一条件的标准装入当前执行 Context：

1. Logan 根 `AGENTS.md` 明确列出的强制基线；
2. 当前任务的动作、产物、数据域、工具、文件类型或风险类型与标准标题、`description`、`tags`、正文触发条件直接匹配；
3. 当前 A 标准或 `LS` 标准通过 `depends_on` / `relations` 明确要求读取的上游标准；
4. 当前事项主文档、`SX{n}-专属标准索引.md` 或 `SX-决策.md` 明确引用；
5. 当前 Skill 的 `use_when` 命中且其 Contract 指定了该标准。

仅因目录相邻、标题含相同泛词、搜索偶然命中或“可能以后有用”而加载标准均不合规。A20 标准注册表与 A10 导航用于路由检索；不得用它们证明某项标准已经适用。

**MUST-01b：标准筛选与加载顺序**

Agent 进入项目或事项时 MUST 按以下顺序完成路由，再开始执行任务：

1. Logan 根 `AGENTS.md`；
2. 根协议明确列出的 A 层强制基线；
3. K20 实例启动绑定、当前事项注册行、事项主文档与记忆；
4. 按任务域从 A10/A20 选出任务触发标准，并补齐其 `depends_on` 闭包；
5. 当前事项 `SX{n}-专属标准索引.md` 中状态为 `project-current` 的 `LS` 标准；
6. Skill references 与任务数据。

加载顺序 MUST NOT 被解释为冲突优先级。A 层与事项 `LS` 的冲突裁决遵循 [[A-标准层/A30-标准库/BZ116-总体架构标准/BZ116-总体架构标准|BZ116-总体架构标准]] MUST-05h / MUST-05i：先识别冲突并请主人确认，确认后在所属事项内执行局部规则。

**MUST-01c：不适用的标准状态**

以下标准默认 MUST NOT 进入执行 Context：`archived`、`retired`、`deprecated`、已替代版本、历史版本副本、A02 未成型草稿，以及未获主人授权试点的 `candidate`。状态冲突或指针悬空时 MUST 停止相关写入并报告，不得凭文件名猜测。

**MUST-02**：同一 Context 中 MUST NOT 重复加载相同内容。Skill A 和 Skill B 都用到的标准只加载一次。

### 二、压缩触发

**MUST-03**：当 Context 接近工具限制时，MUST 触发压缩。压缩优先级从低到高：

| 优先级 | 内容 | 策略 |
|:--:|------|------|
| 1（先压缩） | 历史对话的冗余部分 | 摘要替代原文 |
| 2 | 未引用的 references/ | 卸载 |
| 3 | 非关键标准的详细规则 | 保留关键 MUST 规则 |
| 4（最后压缩） | SKILL.md 的参考部分 | 保留触发命令和执行流程 |

**MUST-04**：压缩后 MUST 保留：Skill 的触发命令、当前任务的上下文、主人的最新指令。

### 三、信息分层

**MUST-05**：进入 Context 的信息 MUST 标注两个维度：

| 维度 | 取值 | 含义 |
|------|------|------|
| data_level | S0~S4 | 安全级别（来自 BZ121） |
| role | system/standard/skill/data/user | 信息来源角色 |

**MUST-06**：role=standard 的内容优先级高于 role=skill，标准规则覆盖 Skill 的实现细节。

### 四、量化预算（v0.04 新增）

**MUST-07**：Context 三层加载 MUST 遵守量化预算：

| 层 | 预算 | 加载时机 |
|------|:--:|------|
| 核心层 | ≤10K token（AGENTS.md 二次瘦身后可回调 8K） | 始终加载 |
| 标准层 | ≤16K token | Skill 执行时按需加载 |
| 参考层 | ≤8K token | references/ 按需加载 |

Context 使用量 >70% 时 MUST 触发压缩（取代原 SHOULD-01 的 80% 阈值）。

### 五、缓存友好前缀（v0.04 新增）

**MUST-08**：同一任务多轮调用 MUST 保持稳定前缀顺序：系统指令 → AGENTS.md → Skill 核心 → 标准引用；动态内容（任务输入/工具结果）一律后置，MUST NOT 插入前缀中。目的：最大化模型平台前缀缓存收益（OpenAI 自动缓存 50% off；Anthropic 缓存读约 90% off）。

### 六、运行状态单（v0.04 新增）

**MUST-09**：长任务（>20 轮 或 Context>60%）MUST 维护运行状态单：目标 / 当前状态 / 未解决项 / 下一步 / 关键决策，**≤500 token**。压缩、会话切换、子代理回报时以状态单为恢复源，替代长聊天历史。

### 七、压缩保真门禁（v0.04 新增）

**MUST-10**：压缩 MUST NOT 删除：MUST 规则原文、主人最新指令、关键决策与未解决项；压缩后关键事实点 MUST 可回溯（保留原文路径引用）；压缩前后对关键事实点做问答校验，召回下降 → 回滚该压缩。存储层原文不改，压缩只发生在加载/展示层。

---

## 软规则（SHOULD）

**SHOULD-02**：脚本/命令输出 SHOULD 截断（head/tail 式）；MCP 输出设 cap；只回传决策所需最小集。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT 在 Context 加载整个 A 层标准目录——按需加载具体标准。

**MUST-NOT-02**：MUST NOT 压缩掉主人的最新指令。

---

## 变更记录
- v0.06 (2026-11-22 11:09): 取消事项区启动协议加载层，Context 路由直接按根 AGENTS、K20 与当前事项加载。
- v0.05 (2026-11-21 12:13): 新增标准适用性解析——标准存在不等于本次执行；按强制基线、任务触发、依赖闭包、事项引用和 Skill 触发筛选，明确启动加载顺序及 A/LS 冲突确认入口；排除归档、草稿和未授权候选。
- v0.04 (2026-08-11 15:18): 增量并入 SX152 O3 候选——MUST-07 量化预算（核心 10K/标准 16K/参考 8K，70% 触发）、MUST-08 缓存友好前缀、MUST-09 运行状态单、MUST-10 压缩保真门禁、SHOULD-02 输出上限；原 SHOULD-01（80%）并入 MUST-07 删除，避免双标准。
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ130-Context设计标准）、domain 统一为 A30-规范层、状态升级为 current。
- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-08 02:20): 第一版。三层加载、压缩触发、信息分层（data_level+role双维度）。
