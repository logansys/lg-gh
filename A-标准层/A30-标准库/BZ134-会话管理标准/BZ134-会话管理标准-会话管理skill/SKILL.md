---
title: "BZ134-会话管理标准-会话管理skill"
skill_id: BZ134-会话管理标准-会话管理skill-会话管理-Skill
name: "会话管理-Skill"
version: "1.50"
status: active
level: L2
lifecycle_stage: operation
created: "2026-07-14 18:10"
updated: "2026-11-19 00:20"
creator: logan-codex-260704
owner: 主人
description: "Logan 会话来源登记与事项绑定入口：H 已退出架构；新会话通过 K 事项对象登记工具、实例、session_id、turn_ids 和原生路径，由 Codex/WorkBuddy 适配器按需解析。"
use_when: "主人要求存档、归档、保存会话或核对事项来源时，执行来源会话登记与事项绑定；只有主人明确要求历史归档导出时才调用库外归档流程。"
not_when: "仅需事项绑定查询、记忆提炼，或来源是 subagent、guardian、approval 等包装会话时不使用正式主会话归档。"
depends_on: ["BZ134-会话管理标准", "BZ117-目录架构标准-数据守卫skill-数据守卫-Skill", "sk114-system-check", "ht29-raw-session-archive-optimization"]
standards_basis: ["BZ134-会话管理标准", "BZ119-Skill生命周期标准", "BZ125-Skill设计标准", "BZ175-Skill开发标准", "BZ203-Skill验证标准", "BZ209-Skill注册标准"]
constraint: 高
lifecycle: 长期有效
---

# SK118-会话管理 — 来源登记、事项绑定与历史导出

> **定位**：Logan 会话来源登记与事项绑定入口。H 已退出 Logan；新会话由 K 事项登记稳定来源，`scripts/Resolve-SessionSource.ps1` 按需读取 Codex/WorkBuddy 原生 JSONL。历史导出流程只能在显式指定的库外归档根运行。
>
> **完成语义**：“存档”和“归档”默认指来源会话登记 + 事项绑定；不得为满足流程而创建 Logan 内会话副本。

---

## 一、机制状态

| 机制 | 状态 | 说明 |
|------|:--:|------|
| 来源会话登记 | current | 新建事项在事项工作台或话题工作台的“来源会话”表记录工具、实例、session_id、turn_ids、原生路径和作用域；历史事项继续使用原来源登记对象。 |
| Codex/WorkBuddy 原生读取 | current | 使用 `scripts/Resolve-SessionSource.ps1` 共享只读解析；路径失效时按 session_id 重定位。 |
| Logan 内会话层 | retired | H 不得重建；历史资产只保存在库外归档。 |
| 库外历史归档导出 | legacy-only | 只有主人明确要求且显式指定库外归档根时才允许执行。 |
| 会话与事项绑定 | current-required | 来源核验通过后立即执行事项绑定，写摘要与稳定会话引用。 |
| 写前门禁 / 启动补抽 | abolished | 2026-08-02 起废除，不再作为任何写操作或启动的前置动作。 |

### 1.1 双阶段总流程

```
主人发出存档指令（存档 / 归档 / 保存会话）
    ↓
阶段一：BZ134-会话管理标准-会话管理skill → 解析工具原生会话并登记 K 来源
    ↓
阶段二：事项绑定 → 逐回合标记 SX → 匹配事项 → 事项摘要（摘要 + session_id + turn_ids）+ 验证
    ↓
合并两阶段凭证
    ├── 全部通过 → completed
    ├── 等待新话题授权 → pending_topic_authorization
├── 用户拒绝创建且已记录 → completed_with_unclassified_topic（归入 待归档专区）
    └── 任一步失败 → failed
```

默认调用不得停在阶段一。只有主人明确要求“历史归档导出”时，才允许进入库外归档抽取模块。

---

## 二、架构总览

```mermaid
flowchart LR
    T["主人存档指令"] --> A["模块A：JSONL抽取存档"]
    A --> B["模块B：存档指令执行规范"]
    B --> C["模块C：缺口检测"]
    C --> A
```

| 模块 | 输入 | 输出 | 核心职责 |
|------|------|------|------|
| A-JSONL抽取存档（历史兼容） | Codex / WorkBuddy JSONL、cursor | 显式 H 历史导出物 | 仅在主人明确要求 H 历史导出时抽取正文和真实北京时间。 |
| B-来源登记与事项绑定 | 主人指令、K 对象登记、工具原生 JSONL | 可追溯事项证据 | 核验/补全来源会话并绑定事项；默认不扫描全部会话、不写 H。 |
| C-来源缺口检测 | K 来源登记、工具原生会话 | 来源可用性清单 | 检查登记是否能解析到原生会话；H 覆盖关系只在显式历史导出时检查。 |

---

## 三、模块A：JSONL 抽取存档

### A0：触发点

1. 主人发出普通“存档”指令时，执行 K 来源登记和事项绑定。
2. 只有主人明确要求“H 历史归档导出”时，才进入本模块的 JSONL 抽取。

> **P0**：AI 从不主动扫描或复制全部会话。普通存档只处理当前会话和本次事项来源；H 历史抽取必须有主人明确指令。

### A1：抽取流程

```mermaid
flowchart TD
    S["定位 Codex JSONL"] --> R["只读解析事件行"]
    R --> U["抽取主人原文发言"]
    R --> A["抽取助手可见回复"]
    A --> M["按 turn_id 合并同一次回复"]
    U --> T["timestamp 转北京时间"]
    M --> T
    T --> Q["生成 会话存档 Markdown"]
    Q --> V["BOM/乱码/截断验证"]
    V --> C["更新 cursor"]
```

### A2：字段规则

| 对象 | 必填字段 | 规则 |
|------|------|------|
| 会话源 | `source_jsonl_path` | 指向原始 JSONL 绝对路径（Codex 或 WorkBuddy）。 |
| 消息时间 | `message_time_beijing` | 由 JSONL `timestamp` 从 UTC 换算到 `Asia/Shanghai`，精确到分钟。 |
| 用户发言 | 
ole: user` | 抽取用户可见原文，不摘要、不改写。 |
| 助手发言 | 
ole: assistant` | 只抽取助手可见回复正文，同一 `turn_id` 合并为一条信息。 |
| 回复合并 | `merged_fragment_count` | 记录合并片段数，正文按原顺序拼接。 |
| 追踪指针 | `last_byte_offset`、`last_event_timestamp_utc`、`last_turn_id`、`content_hash` | 支持增量抽取和去重。 |

### A3：正文边界

| 内容类型 | 入正文 | 处理方式 |
|------|:--:|------|
| 主人原文发言 | ✅ | 保留原文和真实发言时间。 |
| 助手可见回复 | ✅ | 同一 `turn_id` 合并后保留原文。 |
| 工具调用 | ❌ | 进入工具索引或附录，正文只保留对话。 |
| 系统/开发者消息 | ❌ | 默认不入正文；如需审计，进入受控附录。 |
| 解析失败事件 | ❌ | 记录异常索引，不编造内容补齐。 |

---

### A4：WorkBuddy 来源适配（BZ134 §2.3b）

WorkBuddy 与 Codex 架构同构（每行一个事件、主线程一个 JSONL 文件），但信封不同，抽取前 MUST 做来源适配：

| 差异点 | Codex | WorkBuddy |
|------|------|------|
| 主线程定位 | `CODEX_HOME/sessions/.../rollout-*.jsonl` | `WB_HOME/projects/<encoded-workspace>/<thread_id>.jsonl` |
| 子代理 | guardian/subagent 包装 JSONL | `<thread_id>/subagents/agent-<id>.jsonl`（仅备份，不生成 MD） |
| 正文事件 | `event_msg` / `response_item` | `type:"message"` + `role` + `content[].text` |
| 时间戳 | 秒级 `timestamp` | **毫秒** `timestamp`，MUST `÷1000` |
| 合并依据 | `turn_id` | 无 turn_id，按事件原始顺序 |
| 系统注入 | system/developer 块 | 用户 `text` 内嵌 `<system-reminder>` 块，MUST 剥离 |
| originator | 默认 Codex | 信封无此字段，转换器补 `originator: WorkBuddy` |

> 转换器脚本见 `scripts/Convert-WorkBuddyJsonlToSession.py`，增量去重与 cursor 机制与 Codex 共用（BZ134 MUST-A14）。

---

## 四、模块B：存档指令执行规范

### B0：执行流程

1. 收到普通存档指令，确定当前会话和本次事项涉及的来源会话。
2. 从 K 来源登记解析工具原生 JSONL；历史 H 存档和 cursor 仅在主人明确要求 H 历史导出时读取。
3. 核验来源是否可解析，补全工具、实例、`session_id`、`turn_ids` 和原生路径。
4. 来源可用 → 执行会话回合扫描与事项绑定；来源不可用 → 返回 `source_unavailable`，不得伪造原文。
5. 只有主人明确要求 H 历史导出时，才按模块A生成存档并做编码、格式和内容一致性验证。

### B1：范围与例外

| 场景 | 行为 |
|------|------|
| 主人说“存档”/“归档”/“保存会话” | 默认处理当前会话和本次事项来源，完成 K 来源登记与事项绑定 |
| 已完整登记并绑定后再次触发 | 只做来源可解析性核验并回复（幂等） |
| 无事项归属的会话 | 记入 K 层待归类收容位并说明原因；MUST NOT 新建 H 文件 |
| JSONL 不可读或已删除 | 记录原因，不伪造原文 |

---

## 五、模块C：缺口检测

### C0：检测对象

| 对象 | 检查内容 |
|------|------|
| Codex sessions | K 登记中的 `session_id` 能否解析到原生 JSONL。 |
| WorkBuddy projects | K 登记中的 `session_id` 能否解析到原生 JSONL。 |
| 库外会话归档 | 仅显式历史导出时核验归档根、对应日期存档、非空性和 cursor。 |
| cursor | `last_byte_offset` 是否落后、`content_hash` 是否重复。 |
| 异常记录 | 已删除、不可读、解析失败是否有明确标记。 |

### C1：非定时缺口检测定位

来源缺口检测不再由定时任务承担，也不在写操作前或启动时触发。普通存档只核验当前会话和本次事项来源；H 历史覆盖检测只在主人明确要求历史导出时执行。

---

## 六、模块D：启动补抽（已废止）

> **状态**：v1.19 起废止。Agent 启动时不再补抽、不再提示补档；与写前门禁一同取消，存档完全由主人指令触发（BZ134 v5.0）。

---

## 七、正式脚本

| 脚本 | 阶段 | 用途 |
|------|:--:|------|
| `scripts/Resolve-SessionSource.ps1` | current | 从 K 对象登记 JSON 或 Markdown 表读取来源，按 `tool + instance + session_id + turn_ids` 定位 Codex/WorkBuddy 原生 JSONL；缺失时返回 `source_unavailable`。 |
| [[A-标准层/A30-标准库/BZ134-会话管理标准/BZ134-会话管理标准-会话管理skill/scripts/Convert-CodexJsonlToSession.ps1|Convert-CodexJsonlToSession.ps1]] | legacy-explicit | 仅在显式指定库外归档根时，从主线程 Codex JSONL 生成历史 Markdown；拒绝写入 H。 |
| [[A-标准层/A30-标准库/BZ134-会话管理标准/BZ134-会话管理标准-会话管理skill/scripts/Archive-CodexDayToSession.ps1|Archive-CodexDayToSession.ps1]] | legacy-explicit | 仅在显式指定库外归档根时批量生成历史归档和覆盖报告；不走默认“存档”入口。 |
| [[A-标准层/A30-标准库/BZ134-会话管理标准/BZ134-会话管理标准-会话管理skill/scripts/Convert-WorkBuddyJsonlToSession.py|Convert-WorkBuddyJsonlToSession.py]] | legacy-explicit | 仅在显式指定库外归档根时生成 WorkBuddy 历史 Markdown/JSONL 备份；拒绝 H。 |
| [[A-标准层/A30-标准库/BZ134-会话管理标准/BZ134-会话管理标准-会话管理skill/scripts/validate-session-frontmatter.py|validate-session-frontmatter.py]] | current | 会话存档 frontmatter Schema 校验器（`session-archive/1.0`）。字段定义唯一来源＝`模板/会话存档.md` §0；归档前 MUST 通过校验（BZ134 MUST-A08b 模板↔脚本↔产物三方一致）。支持 `--json` / `--quiet` / `--all`。 |
| [[A-标准层/A30-标准库/BZ134-会话管理标准/BZ134-会话管理标准-会话管理skill/scripts/plan-session-reprojection.py|plan-session-reprojection.py]] | legacy-explicit | 库外归档重投影预检（只读）；必须显式传归档根，永不修改归档文件。 |
| [[A-标准层/A30-标准库/BZ134-会话管理标准/BZ134-会话管理标准-会话管理skill/scripts/plan-session-dedup.py|plan-session-dedup.py]] | legacy-explicit | 库外归档去重预检（只读）；必须显式传归档根，不移动、不删除任何文件。 |

### 当前能力

| 能力 | 状态 | 说明 |
|------|:--:|------|
| UTF-8 共享读取 | ✅ | 支持读取正在被 Codex 占用的 JSONL，避免普通读取造成乱码或文件占用失败。 |
| 用户原文抽取 | ✅ | 读取 `event_msg.payload.type=user_message` 的 `message` 字段；`response_item(role=user)` 无 `content_item_kinds` 标记的来源（VS Code 早期会话）按内容特征兜底，排除 AGENTS.md / environment_context / app-context 等注入块（v1.33 转换器）。 |
| 助手原文抽取 | ✅ | 读取`response_item.payload.role=assistant` 的 `output_text`。 |
| 北京时间转换 | ✅ | `timestamp` 转 `message_time_beijing`，精确到分钟。 |
| 回复合并 | ✅ | 相邻且同一 `turn_id` 的助手片段合并为一条信息。 |
| 思考过程不入档 | current | `reasoning` 事件仅计数（归档说明「思考过程记录数」），不写入 会话存档 正文/附录；原始 JSONL 为思考过程唯一权威源，联动 BZ134 MUST-A11a。 |
| cursor 元数据 | current | 写入 `last_byte_offset`、`last_event_timestamp_utc`、`last_turn_id`、`content_hash`。 |
| QClaw 兼容 | current-limited | 支持识别 `type=message` + `message.role=user/assistant` 的 QClaw JSONL 结构；仍需真实 QClaw 样本扩大验证。 |
| 自动定位 | current | 支持 `-Latest` 从 Codex sessions 根目录自动选择 JSONL；正式 Codex 归档推荐同时传入 `-ThreadId`。 |
| cursor 文件 | historical | 仅显式 H 历史导出时支持 `-UpdateCursor` 写入 `cursor-data/{session_id}.json`。 |
| 正文引用块 | current | 会话存档可读对话正文以引用块（`>` 前缀）包裹，避免会话内 Markdown 标题混入存档结构，原文不改写。 |
| 会话 ID 覆盖判定 | current | 批量归档按 thread_id 跨目录判定覆盖（含关键词重命名文件），结合 cursor 字节偏移实现幂等。 |
| Schema 校验 | current | 归档前后可用 `scripts/validate-session-frontmatter.py` 校验 frontmatter 是否符合 `session-archive/1.0`（字段定义唯一来源＝`模板/会话存档.md` §0）。 |
| cursor 幂等读取 | current | 转换前读取 cursor，会话已完整归档且源未变化时跳过重写，重复触发零副作用。 |
| 会话存档 YAML 来源字段 | current | Codex 会话存档 frontmatter 补全 originator/ai_tool/source_jsonl_path/message_count/archive_generated_at/last_byte_offset/archive_date；cursor 冻结 keyword/md_path。 |
| 会话读取唯一入口 | current | 沟通记录写入/补录、记忆提炼和故障追溯 MUST 先读取 K 来源登记，再由工具适配器按 `session_id` / `turn_ids` 读取原生 JSONL；历史 H 只在没有原生来源且属于历史证据时只读使用。 |
| 质量告警 | current | 输出 source_bad_chars_count，标记源内容内既有乱码或替换字符。 |
| 按日期归档 | current | 支持 `-ArchiveDate yyyy-MM-dd`，从跨日 JSONL 中只导出指定北京时间日期的可见消息。 |
| 主线程定位 | current | 支持 `-ThreadId` 精确定位主会话 JSONL，排除 guardian/subagent/approval 包装层。 |
| 来源可信度 | current | 会话存档输出 `source_thread_id` 和 `source_confidence`，可信主线程标记为 `verified-main-thread`。 |
| 全部主任务批量覆盖 | current | 用户触发“存档”时扫描目标日期全部主任务；每个任务独立 会话存档/cursor，排除 subagent/guardian/approval。 |
| JSONL 原始备份（D27） | current | 转换时把源 JSONL 备份到 会话存档对应日期目录（按会话起始日期），与 MD 同目录，便于校对。 |
| WorkBuddy JSONL 备份（D27） | current | 转换时把 WorkBuddy 源 JSONL 备份到 会话存档对应日期目录，与 MD 同目录，便于校对。 |
| WorkBuddy 信封翻译 | current | 解析 `type:"message"`，`input_text`/`output_text` 抽正文；毫秒时间戳转北京时间；剥离 `<system-reminder>`；排除 reasoning/function_call 等技术块。 |
| 跨平台去重 | current | 复用 `last_byte_offset`/`content_hash` cursor 机制，同一 JSONL 重复存档幂等。 |
| 1:1 MD（D27） | current | 一个 JSONL 只生成一份 MD（跨日会话内部按天分节），命名 `{SessionId}[-{Keyword}].md`，去日期前缀。 |
| 关键词命名（D27/BZ134） | current | 脚本产出基础名后由 Agent 提炼核心关键词/主题短句并重命名（`{SessionId}-{关键词}.md`）。 |
| 覆盖报告 | current | 稳定生成 `存档覆盖报告-{date}.md`，逐任务列出 thread_id、会话起始日期、状态和 会话存档路径。 |
| 存档HTML预览副本（C05-D） | current | 转换器支持 `-Html` 开关按需生成同名自包含浅色主题 `.html` 预览副本（`build_html` 内联 CSS、无外部依赖、内容经 HTML 转义），用于 WorkBuddy 会话内预览面板等场景；默认存档为纯 MD，HTML 非强制（BZ134 MUST-A18）。 |
## 八、按需调用接口

| 接口 | 参数 | 说明 |
|------|------|------|
| `archive_now(thread_id)` | Codex `thread_id` | legacy-explicit：只在显式库外归档任务中使用。 |
| `archive_day(date)` | 北京时间日期 `YYYY-MM-DD` | legacy-explicit：必须显式提供库外归档根；普通“存档”使用 K 来源登记。 |
| `archive_from_jsonl(path, archive_date)` | JSONL 绝对路径、北京时间日期 | legacy-explicit：仅在主人明确要求历史归档导出时抽取指定日期原文。 |
| `archive_turn(turn_id)` | Codex `turn_id` | legacy-explicit：仅在历史导出任务中抽取指定回合。 |
| `check_jsonl_gap(date)` | `YYYY-MM-DD` | 只读比较原生会话与库外归档覆盖差异。 |
| 
ead_cursor(session_id)` | Codex 会话 ID | 读取该会话最后成功抽取位置。 |
| `write_cursor(session_id, cursor)` | Codex 会话 ID、cursor | 写入抽取进度和去重指纹。 |

---

## 九、与其他组件的关系

| 组件 | 关系 |
|------|------|
| [[BZ134-会话管理标准]] | 会话存档格式、JSONL 抽取、时间口径和合并规则的权威标准。 |
| 原始会话存档优化设计方案（事项内历史设计来源，不随 A 层发布；来源映射保存在事项/外置运行面审计） | 本次 v1.1 升级的设计来源。 |
| [[A-标准层/A30-标准库/BZ117-目录架构标准/BZ117-目录架构标准-数据守卫skill/SKILL.md|BZ117-目录架构标准-数据守卫skill]] | 文件操作守卫（编码/BOM/备份预检与写后验证），不再调用 BZ134-会话管理标准-会话管理skill 存档门禁。 |
| [[A-标准层/A30-标准库/BZ187-监控标准/BZ187-监控标准-系统自检skill/SKILL.md|BZ187-监控标准-系统自检skill]] | 启动自检可引用 BZ134-会话管理标准-会话管理skill 的缺口检测结果。 |
| 事项绑定模块（承接原 SK217-话题管理-Skill，已并入本 Skill）| 存档完成后执行会话与事项绑定。 |
| BZ129-Memory设计标准-记忆管理skill（archived） | 已退役；存档完成和事项绑定 MUST NOT 自动触发记忆提炼或 T 同步。 |
| 库外会话归档 | 仅显式历史导出时使用；必须由调用方传入 Logan 外路径。 |
| `LOGAN_RUNTIME_ROOT/active/记录` | JSONL 不可读、编码失败、会话源丢失等异常登记目标。 |

---

## 十、验证清单

| 检查项 | 要求 |
|------|------|
| 来源可追溯 | 会话存档必须记录 `source_jsonl_path`、`source_thread_id`、`source_confidence`、`originator`、`ai_tool` 和 session/cursor 信息。 |
| 主线程可信 | 正式 会话存档的 `source_confidence` 必须为 `verified-main-thread`；否则不得标记为正式完成。 |
| 原文完整 | 主人/助手正文不得摘要替代。 |
| 时间正确 | 正文时间使用 `message_time_beijing`。 |
| 回复合并 | 同一 `turn_id` 的助手可见片段合并为一条信息。 |
| 编码合规 | Markdown 写入 UTF-8 with BOM，且无乱码。 |
| 异常诚实 | 读取失败、源丢失、解析失败不得伪造内容。 |
| 事项绑定完成 | 已完成会话回合扫描与事项匹配。 |
| 事项写入可追溯 | 匹配对应事项时，返回事项编号（SX）、沟通记录路径和 会话出处链接。 |
| 完成措辞正确 | 未取得两个阶段的完成凭证时，不得回复“存档完成/归档完成”。 |

---

## 变更记录
- v1.50 (2026-12-02): 来源会话登记目标对齐 BZ229-v2，支持事项工作台、话题工作台及历史来源对象；默认存档仍只登记摘要与稳定引用。
- v1.49 (2026-11-19 00:20): 取消存档后自动触发记忆提炼/T 同步；BZ129 已 deprecated。
- v1.48 (2026-11-17): U-运行层退役，现行运行证据路径重接到 Logan 外置运行面；历史变更记录不改写。
- v1.47 (2026-11-17 17:35): H 退出 Logan；转换/归档脚本改为显式库外根并拒绝 H 路径，默认接口只做 K 来源登记。
- v1.46 (2026-11-17 02:45): 执行入口彻底区分默认来源登记与显式 H 历史导出，移除默认全部会话 H 扫描和无归属写 H。
- v1.45 (2026-11-17 02:22): H 新写入退役；新增 K 来源会话登记与 Codex/WorkBuddy 原生解析入口，H 仅历史归档。
- v1.44 (2026-11-09 15:44): 关系表移除服务端本机事项编号，历史设计来源改为语义名称和事项/U 层审计指针。

- v1.43 (2026-11-06 02:47): 修复 `Extract-JsonlContextToSessionCompanion.ps1` 的 PowerShell 字符串转义缺陷——代码围栏三反引号置于双引号内时转义了结束引号，导致 AST 解析失败；统一改为单引号字面量并通过全量语法检查。
- v1.42 (2026-11-06 02:27): 会话存档相关 PowerShell 脚本改为从显式参数或脚本路径发现实例根，移除服务端硬编码路径，防止客户端/验证库误写 Logan 正式库。
- v1.41 (2026-11-06 02:27): A 层链接清理——事项内设计来源改为语义名称，消除客户端不存在的悬空 wikilink。
- v1.40 (2026-09-23 22:45): 新增去重预检工具 plan-session-dedup.py（只读）——H30 583 份归档中识别出 71 组多副本会话、185 份多余副本；报告与 CSV 落 H90-会话管理区/审计/。
- v1.39 (2026-09-22 18:40): 新增存量重投影预检工具 plan-session-reprojection.py（只读）——扫描 H30 570 份归档：可重投影 434（Codex 426 / WorkBuddy 8）、源缺失 22、非转换器产物 114；报告与 CSV 落 H90-会话管理区/审计/。
- v1.38 (2026-09-22 15:30): 会话存档 frontmatter Schema 统一（BZ134 MUST-A08b）——模板/会话存档.md v1.2→v2.0 新增 §0 字段规范（SSOT）；Convert-CodexJsonlToSession.ps1 v1.33→v1.34（补 id/creator/commander/parent_standard/schema_version/extractor/content_hash；originator/ai_tool 改用 format 修正 QClaw 误标 Codex；-JsonlPath 单跑时从文件名兜底推导 thread_id）；Convert-WorkBuddyJsonlToSession.py →v1.10（废止 q10- 前缀与 type: AI会话存档）；新增校验脚本 validate-session-frontmatter.py。H30 存量 438 份归档暂未回填，另议。
- v1.37 (2026-09-10 23:11): 格式修正——v1.36 行内误插的控制字符（CR）修正为 r（response_item），「变更记录」后补空行；内容口径未改。
- v1.36 (2026-09-10 23:03): 修复 VS Code 早期会话主人发言丢失——Convert-CodexJsonlToSession.ps1 v1.32→v1.33 增加 response_item(role=user) 无 content_item_kinds 标记时的内容兜底判定（新增 Test-CodexInjectedUserText，排除 AGENTS.md instructions / environment_context / app-context / user_instructions / system-reminder / turn_context / world_state 注入块）；重生成 2026-08-18 的 5 份存档并回填事项绑定。

- v1.35 (2026-08-28 21:42): 沟通记录格式改版联动（BZ135 v6.9）——description 与阶段二流程同步「逐回合标记 SX + 事项层摘要索引（不复制全文）」表述；修复 Convert-CodexJsonlToSession.ps1 主人消息抽取缺失。
- v1.34 (2026-08-15 21:19): 新增会话读取唯一入口——机制状态与当前能力表补充：查询/补录/分析基于 H30 会话存档，Codex/WorkBuddy 平台原始 JSONL 仅存档抽取时读取；联动 BZ134 v5.19 MUST-A16a / BZ135 v6.8 MUST-C07a。
- v1.33 (2026-08-14 23:59): 存档默认范围改为全部会话（含当天）——同步 description、机制状态、两阶段流程、模块B执行流程/范围表、缺口检测与 archive_day 接口（date 可空=全量）；联动 BZ134 v5.18 / BZ135 v6.7。
- v1.32 (2026-08-11 23:24): 思考过程不入档（主人决定，联动 BZ134 v5.15）——Convert-CodexJsonlToSession.ps1 移除「思考过程（AI reasoning）」章节输出（v1.21），仅保留归档说明「思考过程记录数」统计；原始 JSONL 为思考过程唯一权威源。
- v1.31 (2026-08-11 16:30): 脚本改名 Q10→Session——Convert-CodexJsonlToSession.ps1 / Archive-CodexDayToSession.ps1 / Convert-WorkBuddyJsonlToSession.py / Extract-JsonlContextToSessionCompanion.ps1；参数 Q10Root→SessionRoot；脚本默认存档根对齐 H-会话层/H30-会话库。
- v1.30 (2026-08-11 16:21): Q10 术语统一迁移——Q10 会话存档表述改为 H-会话层/会话存档（AI 会话已迁 H 层）；事项来源索引更名「会话来源索引」。
- v1.29 (2026-08-11 13:06): 命名合规与机制修正——正文/思考过程改为引用块包裹；批量归档按会话 ID 判定覆盖并输出会话起始日期；覆盖报告文件名去 _ 前缀；cursor 目录统一 cursor-data；待归档路径统一 H-会话层/H90-会话管理区/待归档。
- v1.28 (2026-08-11 11:05): P0 修复——Codex 转换器/批量脚本默认 Q10Root 对齐 H-会话层/H30-会话库；批量扫描排除 _repair_backups 等备份目录；JSONL 备份随源文件增长/更新同步刷新；转换器读取 cursor 幂等跳过（源未变化不重写）；会话存档 YAML 补全来源字段与 archive_complete 语义；cursor 冻结 keyword/md_path；WorkBuddy 转换器修复未启用 -Html 时误报 HTML 预览。
- v1.27 (2026-08-10 20:58): 元数据迁移——skill_id 对齐 BZ134-会话管理标准-会话管理skill 目录编号。
- v1.26 (2026-08-10 18:20): 合并 SK217-话题管理-Skill，会话归档第二阶段由 J-话题层分类改为会话与事项绑定（MD 每回合对话标记关联到对应事项）；话题层已取消，关联目标为 K 层事项；SK217 退役并入本 Skill。
- v1.25 (2026-08-09 14:40): 新增思考过程入档——Convert-CodexJsonlToQ10.ps1 抽取 reasoning 事件写入 会话存档「思考过程（AI reasoning）」附录（按 turn_id 关联、同日期过滤、归档说明新增思考过程记录数）；联动 BZ134 v5.06 MUST-A11a。
- v1.24 (2026-08-06 18:20): 修订 C05-D 为「MD 为主、HTML 按需」——机制状态表「存档HTML预览副本（按需）」、脚本表注明 HTML 由 `-Html` 开关按需产出（默认仅 MD）、能力清单注明默认非强制；对齐 BZ134 MUST-A18 修订。
- v1.23 (2026-08-06 18:00): 新增 C05-D 会话存档HTML预览副本能力落地——机制状态表加「存档HTML预览副本」、脚本表 Convert-WorkBuddyJsonlToQ10.py 增加「同名自包含浅色主题 .html 预览副本」说明、当前能力清单加「存档HTML预览副本（C05-D）」；对齐 BZ134 MUST-A18 / 层规范-Q §3 / 会话存档方案 §2.5。
- v1.22 (2026-08-06 11:24): 适配 WorkBuddy——机制状态/模块A/模块C 覆盖 WorkBuddy JSONL；新增模块A4「WorkBuddy 来源适配」对照表（信封/毫秒时间戳/无 turn_id/剥离 system-reminder/补 originator）；正式脚本增加 Convert-WorkBuddyJsonlToQ10.py；能力清单增加 WorkBuddy 备份与信封翻译；验证清单增加 originator/ai_tool；同步 BZ134 v5.03。
- v1.21 (2026-08-04 12:45): 修复断链——脚本引用改为 scripts/ 完整路径；BZ117-目录架构标准-数据守卫skill/BZ187-监控标准-系统自检skill/SK217/BZ129-Memory设计标准-记忆管理skill 引用更新为 A层 Skill 发布区路径；H-会话层/H30-会话库/U-运行层/U30-运行记录库 补全层路径。
- v1.20 (2026-08-04 00:20): 按 BZ134 v5.01（D27/D29）升级——JSONL 原始备份先行入 会话存档、MD 与 JSONL 1:1（跨日内部分节）、命名改 `{SessionId}[-{Keyword}].md`、关键词由 AI 提炼后重命名；候选位于 P15 开发池待 SK199 评审。
- v1.19 (2026-08-02 22:10): 会话存档全面被动化——模块B由门禁守卫改为存档指令执行规范（唯一触发=主人指令，默认昨天及之前，当天例外，幂等，待归档专区）；模块D启动补抽废止；同步 BZ134 v5.0。
- v1.18 (2026-07-28 16:34): 将“存档/归档”升级为 会话存档 + J-话题层双阶段完整事务；SK217 结果纳入强制完成凭证，禁止仅完成 会话存档后宣告存档完成。
- v1.17 (2026-07-26 21:00): 回滚演练发现并修复默认 ConverterPath 初始化及 PowerShell 脚本 `$LASTEXITCODE` 误判问题。
- v1.16 (2026-07-26 20:33): 新增 `Archive-CodexDayToQ10.ps1`，用户触发存档时按北京时间批量覆盖当日全部 Codex 主任务；排除包装/子任务，逐任务维护 会话存档/cursor，并生成幂等覆盖报告。
- v1.15 (2026-07-26 13:35): 按 BZ169 当前态降噪规则，移除旧版 Agent 手写/当前线程复述存档机制行，当前正文只保留 JSONL 正式路径。
- v1.14 (2026-07-26 13:15): 废除定时任务解决会话存档的触发路线；BZ134-会话管理标准-会话管理skill 保留用户手动、写前门禁、Agent 启动检测三类触发。
- v1.13 (2026-07-26 11:37): 将已验证能力从 prototype 收口为 current，补充 `-ThreadId`、`source_confidence` 与主线程可信验收说明。
- v1.12 (2026-07-26 11:26): 会话存档输出补充 source_thread_id、source_confidence 与归档说明中的主线程来源可信度，配合 BZ134 v4.4 分日补档。
- v1.11 (2026-07-26 11:12): 修复 `-Latest` 误选 guardian/subagent 或跨任务 JSONL 的问题，新增 `-ThreadId` 精确定位主线程，确保 会话存档 按原始 JSONL 行序和真实事件时间归档。
- v1.9 (2026-07-26 10:47): 将 会话存档默认输出版式改为可读对话，不再在正文展示每条消息的字段表、代码块和执行细节。

- v1.8 (2026-07-26 10:45): 修复可读对话展开在单条记录下的 StrictMode Count 错误，确保审批包装 transcript 可稳定展开。

- v1.7 (2026-07-26 10:42): 修复 会话存档正文可读性问题，默认过滤审批包装、工具调用和执行历史，仅输出用户/助手可读对话；保留 excluded_technical_message_count 计数。

- v1.6 (2026-07-26 10:38): 修复正式 会话存档输出健康问题，将源 JSONL 中的 U+FFFD/PUA 异常字符安全渲染为显式标记，避免 Markdown 文件自身含乱码字符。

- v1.5 (2026-07-26 10:30): 补充 -ArchiveDate yyyy-MM-dd，支持从跨日 JSONL 中按北京时间日期生成 H 层会话存档，避免默认落入首条消息日期。

- v1.4 (2026-07-25 20:55): 原型升级为准正式执行形态，补充 -Latest 自动定位、-UpdateCursor cursor 写入、source_bad_chars_count 源内容质量告警。

- v1.3 (2026-07-25 20:47): 检查并修复 QClaw 兼容改动：恢复 UTF-8 BOM，修正默认 Q10Root，放宽 Codex 格式识别，补充 Unix 时间戳、字符串 content 与表格字段转义处理。

- v1.2 (2026-07-25 12:02): 新增 scripts/Convert-CodexJsonlToQ10.ps1 原型脚本，验证 UTF-8 共享读取、JSONL 字段抽取、北京时间转换、turn_id 合并与 会话存档 Markdown 输出。

- v1.1 (2026-07-25 11:55): 按 HT29 与 BZ134 v4.3 升级为 Codex JSONL 抽取主机制，暂停 Agent 手写/当前线程复述存档路径，补充 cursor、turn_id 合并、真实北京时间和缺口检测规则。
- v1.0 (2026-07-14 18:10): 从 BZ129-Memory设计标准-记忆管理skill 模块A+E存档自检 + BZ117-目录架构标准-数据守卫skill步骤0 拆出。新建独立会话管理Skill。
- v1.10 (2026-07-26 10:58): 会话存档默认输出改为人读优先的可读对话版，正文隐藏工具调用、审批审查、执行历史和脚本命令，归档元信息改为中文字段。
