---
apiVersion: "logan/v1"
kind: "standard"
profile: "logan/standard@1.3.0"
id: "bz223-yaml-metadata-standard"
title: "BZ223-YAML元数据标准"
status: "active"
version: "1.5.1"
created: "2026-09-27T23:19:00"
updated: "2026-11-22T11:09:00"
creator: "logan-codex-260704"
owner: "主人"
layer: "A"
data_class: "internal"
constraint: "highest"
std_scope: "global"
description: "定义 Logan 全部 Markdown YAML frontmatter 的信封、字段、词表、编码、检索准入与校验规则。"
tags: ["元数据", "YAML", "标准", "标准/通用"]
---

# BZ223-YAML元数据标准

> **定位**：定义 Logan 全部 Markdown 文档 YAML frontmatter 的信封结构、字段词典、受控词表、编码规则与校验链。
> **推导**：Logan 已确立「分类交给 YAML 字段、目录不承载分类」的架构方向（K/Q/T/外置运行面均靠字段导航）→ 字段本身必须有全局标准 → 本候选标准承接并取代 BZ137-Schema标准。
> **关键关系**：上游 BZ110-元模型标准、BZ118-数据管线标准；下游 BZ106-原子结构规范、BZ174-文档开发标准、BZ101/BZ102/BZ138/BZ139/BZ140/BZ141/BZ146/BZ167、BZ134-会话管理标准（会话存档 schema 整体并入）。

### 与旧 A20 注册表的映射

- `logan/v1` 的 `id` 是稳定 ASCII slug，不承载 BZ 分类；
- 正式 BZ 标识以 `title` 和目录名 `BZ223-YAML元数据标准` 为准；
- `status: active` 是 `logan/v1` 的现行语义，在旧 A20 注册表中统一映射为 `current`；
- 不得为了适配旧注册表而把 `id` 改成 BZ 名称。
> **约束力**：最高——所有 .md 文件的 YAML 块 MUST 遵守。

---

## 一、功能性需求（Functional Requirements）

**设计目标**：让每个 YAML 字段可被机器判定「是谁、什么类型、必填与否、允许哪些取值」，从而支撑导航视图、注册表对账、迁移与审计。

| 编号 | 功能性需求 |
|---|---|
| FR-01 | 任意 .md 的 frontmatter MUST 可离线校验，无需联网、无需人工判断 |
| FR-02 | 字段身份 MUST 唯一：一个概念只允许一个字段名，历史写法走别名映射 |
| FR-03 | 受控字段的取值 MUST 来自词表，且历史取值 MUST 有映射去向，不得静默等价 |
| FR-04 | 分类与导航字段 MUST 保持扁平，可直接用于 Bases/Dataview 筛选 |
| FR-05 | 关系与血缘 MUST 可用统一结构表达，反向关系由注册表推导而非手写 |
| FR-06 | 标准自身 MUST 可版本化演进，并声明兼容等级与弃用周期 |
| FR-07 | 新增字段 MUST 先登记后使用，未登记字段 MUST 导致校验失败 |
| FR-08 | 本标准 MUST 兼容 Obsidian 属性模型（扁平、按属性名定型）与既有会话存档 schema |

**范围外**：正文结构与章节规范（BZ106/BZ174 负责）；命名与编号规则（BZ101/BZ100/BZ139 负责）；模板血缘（BZ219 负责）；键值以外的密钥管理（本地配置、系统凭据与 BZ121 负责）。

## 二、领域模型（Domain Model）

**基本实体**：Logan 文档对象（Document Object）。每个文档对象 = 一个 .md 文件 = 一个 frontmatter 块 + 正文。

**字段三段式**：

| 层级 | 名称 | 说明 |
|---|---|---|
| L1 | 保留字段 | 全库固定，键名、类型、取值不可自定义 |
| L2 | 全局登记字段 | 跨 kind 通用受控字段，按 kind 决定必填 |
| L3 | kind 专用字段 | 必须落在该 kind 白名单内，使用登记过的键名 |

不属于三者的键 → 校验失败（`unevaluatedProperties: false`）。

**热字段与冷字段**：热字段（`kind`/`layer`/`status`/`state`/`level`/`domain`/`data_class`）MUST 保持顶层扁平，供导航与筛选；冷字段（`labels`/`annotations`/`relations`/`provenance`）MAY 嵌套，仅供机器读取。

**kind 分类（20 类）**：

| kind | 层 | 编号前缀 | 必填扩展字段 |
|---|---|---|---|
| `standard` | A、K | BZ（A）/ LS（K） | `constraint`；K 层另须 `std_scope`、项目作用域与项目 ID |
| `layer_spec` | A | — | — |
| `skill` | A、B | SK | `skill_id`、`contract_version` |
| `capability` | A、B | NL | `source_standard_id` |
| `template` | A、B | — | `template_of` |
| `registry` | A、B、F、H、K、U、Y | — | `registry_scope` |
| `nav` | 各层 | — | `nav_scope` |
| `report` | U、S、B、H | — | `report_type` |
| `log` | U、B | — | `log_type` |
| `item` | K | SX | `item_type`、`state` |
| `framework` | K | SX | `framework_goal` |
| `comm_record` | K | — | `item_ref` |
| `asset` | K、Q | — | `resource_kind`、`asset_category`、`asset_file` |
| `input_item` | Q | SR | `input_type`、`input_classification` |
| `session_archive` | H | — | 承接 session-archive/1.0 共 19 项 |
| `memory` | T | JY | `importance`、`confidence` |
| `run_record` | U | YX | `run_id`、`record_type` |
| `mail_record` | Y | YJ | `mail_id`、`mail_direction`、`mail_state` |
| `config` | F | JC | `config_scope` |
| `release` | V | L | `release_version`、`target_client` |

## 三、约束集（Description Set Profile）

完整字段词典见 [[A-标准层/A30-标准库/BZ223-YAML元数据标准/BZ223-YAML元数据标准-YAML元数据治理能力/资产包-YAML元数据/registry/字段登记表|字段登记表]]（`BZ223-YAML元数据标准-YAML元数据治理能力/资产包-YAML元数据/registry/字段登记表.md`，由 `BZ223-YAML元数据标准-YAML元数据治理能力/资产包-YAML元数据/scripts/build-artifacts.py` 生成）；机器可读约束见 `BZ223-YAML元数据标准-YAML元数据治理能力/资产包-YAML元数据/schema/kinds/*.schema.json`。要点：

**L1 保留字段（20）**：`$schema`、`apiVersion`、`kind`、`profile`、`id`、`title`、`status`、`version`、`created`、`updated`、`creator`、`owner`、`layer`、`data_class`、`manager`、`name`、`description`、`aliases`、`cssclasses`、`tags`。

**L2 全局登记字段（27）**：`domain`、`level`、`constraint`、`importance`、`confidence`、`state`、`result`、`stage`、`cycle`、`upgrade_target`、`retrieval`、`publish_scope`、`std_scope`、`owner_item`、`project_scope`、`project_ids`、`cross_project_access`、`summary_only`、`superseded_by`、`superseded_at`、`retrieval_note`、`period`、`occurred_at`、`labels`、`annotations`、`relations`、`provenance`。

**受控词表（20 个）**：`kind`、`layer`、`status`、`state`、`result`、`relation-type`、`data_class`、`importance`、`confidence`、`constraint`、`stage`、`cycle`、`retrieval`、`publish_scope`、`std_scope`、`input_type`、`mail_direction`、`mail_state`、`record_type`、`asset_category`。每个词表带 `x-prefLabels`（中文首选标签）与 `x-aliases`（历史取值 → 去向）；历史别名 MUST NOT 删除。

**发布范围（v1.2.0 新增）**：`publish_scope` ∈ `server_only` / `client` / `both`（默认）。用于区分「服务端独有、不随 A 层发布」与「随 A 层分发」——此前该语义被写进 `data_type`（`server_only`）与 `lifecycle` 长句，属字段错位，已收归本字段。

**标准类型标签（v1.4.0 新增）**：

- `std_scope` ∈ `global` / `local`。`global` 表示跨项目稳定复用的通用标准，MUST 位于 A 层并使用 `BZ` 编号；`local` 表示依赖来源事项事实或业务口径的本地化标准，MUST 位于 K 层并使用 `LS{n}`（`n >= 1000`）。
- A/K 判定不得只凭成熟度：内容已发布或被多个项目引用，不自动使 `local` 变为 `global`；只有提炼出与具体项目事实无关的规则并完成跨项目验证、独立评审和主人批准，才能新建或修改 A 层 BZ 标准。
- `standard` 且 `layer: K` 时，校验器 MUST 要求 `std_scope: local`、`owner_item`、`project_scope: project`、恰好一个 `project_ids` 值及 `cross_project_access: deny`。
- `standard` 且 `layer: A` 时，若声明 `std_scope`，其值 MUST 为 `global`；未声明仅用于兼容存量 A 层标准。
- Obsidian `tags` 是人工筛选面：新建或实质重构的通用标准 MUST 含 `标准/通用`，本地标准 MUST 含 `标准/本地`。`std_scope` 是机器判定字段，标签是浏览分面，两者 MUST 同时存在，MUST NOT 仅靠标签决定权威归属。存量未声明 `std_scope` 的 A 层标准按 `layer: A` 兼容为通用标准。

**检索准入（v1.1.0 新增）**：`retrieval` ∈ `preferred` / `allowed`（默认）/ `discouraged` / `excluded`，声明该文档能否进入 AI 的默认检索与事实依据范围；`superseded_by` 指向替代它的对象 id；`superseded_at` 记录取代时间；`retrieval_note` 记录降级或排除理由。**校验规则**：`retrieval: excluded` MUST 同时具备 `superseded_by` 或 `retrieval_note` 之一（由 kind schema 的 `allOf/if-then` 强制，防止无理由排除）。**与路径级排除的分工**：路径可判定的副本与历史版本走 [[BZ117-目录架构标准]] §十三 + [[对应事项的 SX-文件库/配置/JC116-检索排除清单/JC116-检索排除清单|JC116]]；位于正式层但已被取代的文档走本组字段。

**项目作用域（v1.3.3 新增）**：

- `project_scope` ∈ `global` / `project` / `shared`。
- `project_ids` 为适用项目 ID 列表。`project` MUST 恰好 1 项；`shared` MUST 至少 2 项；`global` MUST 为空或省略。
- `cross_project_access` ∈ `allow` / `explicit-only` / `deny`。项目专属内容默认 `deny`；共享内容默认 `explicit-only`。
- `summary_only: true` 表示其他项目只能读取汇总，不得据此展开原件。
- Logan 上层若保存单项目专属记忆、指令、Skill、脚本或运行资料，MUST 使用 `project_scope: project` 与 `project_ids` 标记，防止其他项目默认误用。
- A 层正式标准与根规则默认全局；K30 事项库采用平铺结构，项目作用域仅由 `project_scope` / `project_ids` 逻辑字段表达，`area_id` / `project_id` 与项目目录不再属于现行事项模型。
- 跨项目汇总可使用 `project_scope: global` + `summary_only: true`；共享原件使用 `project_scope: shared` + `cross_project_access: explicit-only`，未经授权的其他项目不得读取。

**关键拆分**：生命周期归 `status`（6 值），域内进展归 `state`，判定结论归 `result`。三者不得混用。

**标识、时间、版本**：

- `id` MUST 稳定不可变、ASCII、匹配 `^[a-z0-9][a-z0-9-]*$`，不承载分类；无编号体系的对象使用 UUIDv7。
- 时间字段 MUST 为 `YYYY-MM-DDTHH:mm:ss` 且加引号，全库时区固定 Asia/Shanghai；外部来源 MAY 用完整 RFC3339 带偏移。
- `version` MUST 为 SemVer 三段；已发布版本的字段集 MUST NOT 修改。

**关系与血缘**：统一 `relations[]`（`type` 取自 `relation-type` 词表，`target` 为对象 id）；`provenance` 使用 `derived_from`/`generated_by`/`attributed_to`。协作关系 MUST 使用 `depends-on` / `blocks` / `supplies` / `reuses` / `conflicts-with` / `duplicates` 等强类型。旧写法 `depends_on`/`depended_by`/`related_*`/`supersedes`/`parent_*` MUST 迁移，反向关系 MUST 由注册表推导，MUST NOT 双侧手工重复。

## 四、使用指南（Usage Guidelines）

1. **新建文档**：先确定 `kind`，再打开对应 `schema/kinds/<kind>.schema.json` 取必填字段集；`profile` 写 `logan/<kind>@<当前版本>`。
2. **kind 选择**：优先按编号前缀（BZ/SK/NL/SX/JY/JC/SR/YJ/YX/L）判定；无编号时按文档职能判定（注册→`registry`，导航→`nav`，报告→`report`，日志→`log`）。
3. **新增字段**：MUST 先修改 `BZ223-YAML元数据标准-YAML元数据治理能力/资产包-YAML元数据/scripts/logan_registry.py` 并重新生成产物；同类概念 MUST 先查登记表复用，不得新造同义字段。
4. **Obsidian 配置**：属性显示建议设为 **Hidden**；`tags` 使用 Obsidian 专用 Tags 类型；禁止使用已废弃的单数形式 `tag`/`alias`/`cssclass`。
5. **校验时机**：写入前由数据守卫调用校验器；每日/每次启动由编码校验通道全库审计。
6. **迁移**：只读预检（`BZ223-YAML元数据标准-YAML元数据治理能力/资产包-YAML元数据/scripts/plan-migration.py`）→ 人工复核未映射取值 → 分批改写（带备份）→ 回读验证。

## 五、编码规范（Encoding Syntax Guidelines）

1. 文件编码 UTF-8 with BOM；换行 LF。
2. frontmatter MUST 位于首行，有且仅有一个 `---` 块。
3. 缩进 2 空格；MUST NOT 使用 Tab。
4. 可能被隐式类型化的标量 MUST 加引号：日期时间、版本号、前导零数字、`NO/ON/OFF/YES`、含冒号字符串。
5. MUST NOT 使用锚点、别名、合并键、多文档分隔。
6. MUST NOT 出现重复键。
7. 空数组写 `[]`，空值写 `null`。
8. frontmatter 体积 MUST ≤ 8 KB。
9. `description` MUST ≤ 200 字，超出内容写正文。
10. MUST NOT 出现 PUA 私用区字符与替换字符。

## 六、校验与治理

| 闸门 | 机制 | 脚本 |
|---|---|---|
| 写入前 | 数据守卫预检调用校验器，error 阻塞 | `BZ223-YAML元数据标准-YAML元数据治理能力/资产包-YAML元数据/scripts/validate-frontmatter.py --path <file>` |
| 编辑器 | `$schema` 关联 + glob 映射，实时报错与补全 | `BZ223-YAML元数据标准-YAML元数据治理能力/资产包-YAML元数据/schema/kinds/*.schema.json` |
| 定时 | 全库审计并入编码校验通道 | `BZ223-YAML元数据标准-YAML元数据治理能力/资产包-YAML元数据/scripts/validate-frontmatter.py --all` |
| 漂移 | 产物与注册源一致性检测 | `BZ223-YAML元数据标准-YAML元数据治理能力/资产包-YAML元数据/scripts/build-artifacts.py --check` |

**演进规则**：信封核心字段兼容等级 `FULL_TRANSITIVE`；kind 必填字段 `BACKWARD_TRANSITIVE`；字段生命周期 `experimental → active → deprecated → removed`，弃用期 ≥1 个次版本；主版本变更 MUST 附迁移脚本与回滚预案；新增 kind MUST 出影响面报告。

## 七、现状体检与迁移

只读体检（排除 发布记录、临时副本、`历史版本-*`）：**3,969 份文件在范围内，705 份无 frontmatter**。关键缺口：`owner` 61.2%、`creator` 73.4%、`id` 79.4%、`version` 83.7%；新增字段 `apiVersion`/`kind`/`profile`/`layer`/`data_class` 覆盖率为 0%。未映射取值仅剩 `status` 23 个（29 次）、`data_class` 1 个（6 次）、`constraint` 1 个。

详见 [[全库只读体检报告]] 与 [[BZ223-迁移方案与回滚预案]]。

## 变更记录
- v1.5.1 (2026-11-24 22:44): 实现资产迁入 `BZ223-YAML元数据标准-YAML元数据治理能力/资产包-YAML元数据/`，正文的登记表、Schema、生成、校验和迁移路径同步更新。
- v1.5.0 (2026-11-22 11:09): 取消事项区；item schema 移除 `area_id` / `project_id` 必填与定义，项目作用域仅保留逻辑标签。
- v1.4.0 (2026-11-21 09:48): 新增 `std_scope` 受控字段与 `标准/通用`、`标准/本地` 标签约定；`standard` 支持 A/K 两层，A 层使用 BZ，K 层使用 `LS1000` 起编号；K 层标准 schema 强制本地项目作用域与禁止跨项目访问。
- v1.3.11 (2026-11-19): Z-临时层退役；YAML 扫描与迁移脚本移除 Z 特殊保留路径，现行扫描面收敛为 A/K。
- v1.3.10 (2026-11-17): V-发布层退役，发布流程改归发布管理事项；历史变更记录不改写。
- v1.3.9 (2026-11-17): U-运行层退役后的现行文字与落点收口；历史变更记录不改写。
- v1.3.8 (2026-11-09 15:44): `apply-a-layer-upgrade.py` v1.1 移除硬编码服务端候选目录——`--candidate` 必填，由当前实例 K20 解析；消除 A 层脚本对服务端本机事项路径的依赖。
- v1.3.7 (2026-11-06 02:27): 四个 YAML 元数据脚本的服务端绝对根路径改为按脚本位置发现 Logan 实例根，支持客户端、验证库和跨平台运行。
- v1.3.6 (2026-11-06 02:27): 字段登记表改用完整 A 层路径，消除事项候选副本造成的同名歧义。
- v1.3.5 (2026-11-05 20:38): 修正项目作用域语义——Logan 上层默认可读，项目专属标记用于阻止跨项目自动采用和链接跳转。
- v1.3.4 (2026-11-05 20:16): 明确未标注项目作用域内容 fail-closed；区分全局汇总、共享原件与项目专属内容。
- v1.3.3 (2026-11-05 19:42): 新增通用项目作用域字段 `project_scope`、`project_ids`、`cross_project_access`、`summary_only`，用于区分全局、单项目专属和多项目共享内容。
- v1.3.2 (2026-11-05): 配置与参数改为事项导向，引用从 U90 本地配置改为对应事项的 SX-文件库/配置。
- v1.3.1 (2026-11-05): 修复 B/F/Q/S 实体退役后的现行路径引用；历史变更记录不改写。
- v1.3.0 (2026-11-05 14:06): relation-type 增加 blocks/blocked-by、supplies/supplied-by、reuses/reused-by、conflicts-with、duplicates 八个协作值及机器可读反关系/对称关系；事项 kind 强制 area_id/project_id；旧 related_* 字段加入校验告警。
- v1.2.4 (2026-11-04 16:05): 修复升级脚本仍引用已归档 BZ107-标准总索引的问题；引用重接清单只保留现有 A 层文档，避免后续重跑时把归档路径当成活动依赖。
- v1.2.3 (2026-11-04 15:53): 增加新旧 Schema 身份与状态映射说明；保留 ASCII `id` 和 `active` 语义，A20 映射为 `current`。
- v1.2.2 (2026-11-03 22:06): `upgrade_target` 字段说明去除 B 层依赖，统一为“事项内孵化候选的目标 A 层编号”；同步重新生成 schema 与字段登记表。
- v1.2.1 (2026-10-05 01:35): 断链修复——§三 字段词典链接原指向不存在的 `BZ223-字段登记表`，改为实际存在的「字段登记表」（`BZ223-YAML元数据标准-YAML元数据治理能力/资产包-YAML元数据/registry/字段登记表.md`）并补路径说明。依据：发布门禁 C6 检出断链（FB112 模拟发布问题清单）。
- v1.2.0 (2026-09-28 01:02): O3 未映射取值复核完成——`status` 22 种历史取值（30 次）全部落映射（已终止/retired→terminated、待处理/待执行/待分析/待办→state pending、已暂停→state paused、待审核/待评估/设计定稿（待主人批准）/共识已达成/孵化中（各版本）→review、upgraded→active、complete/已执行/fixed→state done、read→mail_state、success→active+result passed、open（Windows 侧未复现）→state open）；新增 `publish_scope` 字段与词表（`server_only` 从 `data_type` 收归）；`constraint` 长句归 highest。复跑体检：未映射取值 **0**。
- v1.1.0 (2026-09-28 00:16): 新增检索准入字段组（主人指令）——L2 增 `retrieval`/`superseded_by`/`superseded_at`/`retrieval_note`；新增 `retrieval` 词表（4 值）；`relation-type` 补 `superseded-by`；kind schema 增 `allOf/if-then` 配对校验（`excluded` 必须带替代指向或理由），已用 4 组样例实测（无指向被拦截、带指向/理由通过、allowed 通过）；profile 升 1.0.0→1.1.0（旧文档声明 1.0.0 仍向后兼容）。配套 [[BZ117-目录架构标准]] §十三 检索域与 [[JC116-检索排除清单]]。
- v1.0.1 (2026-09-27 23:18): 自 B 层候选 FH-BZ223-YAML元数据标准-candidate 升格 A 层；layer B→A、status review→active、id 去 fh- 前缀；承接 BZ137-Schema标准。

- v1.0.0 (2026-09-27 23:58): 候选稿创建。承接并取代 BZ137-Schema标准；确立三层字段制、20 类 kind、17 个受控词表、三字段拆分（status/state/result）、编码 10 条与四道校验闸门。外部对标：Kubernetes/Backstage/CloudEvents/Dublin Core/JSON Schema 2020-12/DataCite/SKOS/PROV-O/Confluent/ODCS/UUIDv7/SemVer/StrictYAML。
