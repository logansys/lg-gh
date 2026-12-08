---
title: "README治理标准"
id: bz232-readme-governance
type: 文档治理标准
constraint: 高
status: current
version: "1.1.0"
created: "2026-12-03 14:37:14 +0800"
creator: "Codex"
owner: "主人"
domain: A30-标准库
std_scope: global
tags: ["标准/通用", "README", "文档治理", "多源维护", "目录架构"]
depends_on: ["BZ101-命名规范", "BZ117-目录架构标准", "BZ123-层规范", "BZ142-索引标准", "BZ187-监控标准", "BZ219-模板管理标准"]
depended_by: ["BZ117-目录架构标准", "BZ123-层规范", "BZ167-版本管理标准", "A10-标准导航", "A20-标准注册"]
lifecycle: 长期有效
implementation:
  policy_checker: "BZ232-README治理标准-README治理能力/资产包-README治理/scripts/Test-ReadmePolicy.ps1"
  exception_registry: "BZ232-README治理标准-README治理能力/资产包-README治理/README例外注册表.json"
  audit_runner: "BZ232-README治理标准-README治理能力/资产包-README治理/scripts/Invoke-ReadmeGovernanceAudit.ps1"
  tests: "BZ232-README治理标准-README治理能力/资产包-README治理/tests/Test-ReadmePolicy.Tests.ps1"
  audit_frequency: "monthly-and-pre-release"
---

# BZ232 — README治理标准

> **定位**：规定 Logan 内部目录何时允许存在 README，以及如何避免 README 与 AGENTS、标准正文、注册表、导航和文件系统形成多源维护。
> **默认规则**：Logan 内部目录默认不创建 README。README 只在具有独立人类入口价值，或外部工具/发布平台硬性要求时作为受控例外存在。
> **阶段说明**：本版立即约束新建 README、README 变体和自动创建源；存量 README 按受影响范围逐步审计和清理，不自动批量删除。

## 一、结论与边界

README 的价值取决于它是否提供其他权威文件没有的信息，而不是因为它叫 README。

| 场景 | 默认判定 | 原因 |
|---|---|---|
| A30 标准包内部 | 禁止 | 标准主文档已经承担完整规范职责 |
| A 层内部导航/注册/管理目录 | 禁止 | A10、A20 和标准正文已经承担入口与索引职责 |
| K 层根目录 | 禁止 | 人类入口由 K10 承担，机器入口由 K20 承担 |
| 事项容器内部 | 禁止 | 事项工作台、话题工作台和文件库注册表承担入口与目录职责 |
| 普通内部模块目录 | 禁止 | 文件系统、注册表、导航或主文档已经表达结构和职责 |
| 外部公开项目仓库根目录 | 可按例外允许 | README 是外部用户的主要人类入口 |
| 客户端发布包根目录 | 可按例外允许 | 安装者需要独立的项目说明、安装入口和包身份 |
| 外部工具强制读取 README 的插件/包 | 可按例外允许 | 属外部接口约束，不能由 Logan 自定义替代 |

### 1.1 README 识别范围

本标准中的 README 候选包括大小写不敏感的下列文件名：

- 精确文件名 `README.md`；
- 以 `README` 开头的变体，如 `README-部署说明.md`；
- 以 `README` 结尾的变体，如 `SX事项文件库-README.md`；
- 名称中包含 `README` 但仅用于治理标准、检查器或报告命名的文件不视为 README 文档本体。

只有字面文件名 `README.md` 可以申请外部工具或外部分发例外。内部有独有信息的 README 变体 MUST 改名为语义化文档名，例如：

- `README-部署说明.md` → `{对象}-部署说明.md`；
- `README-索引.md` → `{对象}-索引.md`；
- `SX事项文件库-README.md` → 事项工作台、文件库注册表或 `{话题}-工作台.md`。

禁止仅把 `README.md` 改成 `README-说明.md` 等变体来规避规则。

## 二、默认禁止规则

**MUST-01：内部目录默认不得创建 README。**

以下位置 MUST NOT 以“方便说明”“补文件清单”“介绍模块用途”为理由新建 README：

- A 层根目录和 A 层内部治理目录；
- A30 标准包及其能力、Skill、脚本和模板子目录；
- K 层根目录；
- BZ229-v2 事项容器、话题工作台和 70 文件库；
- 已有主文档、注册表、导航或索引承担入口职责的业务目录；
- 仅为展示目录树、文件清单、`data_type`、状态、版本或变更记录而存在的目录。

**MUST-02：README 不得承担以下职责。**

- 复制或维护目录文件清单；
- 复制标准规则、事项状态、任务状态或注册表内容；
- 维护导航视图；
- 维护版本号和变更记录；
- 维护 `data_type` 等可由主文档或层注册表推导的信息；
- 作为第二个事实源解释某个标准、事项或模块。

这些信息 MUST 由对应唯一责任文档、注册表、导航、文件系统或生成器承担。

**MUST-03：README 候选必须进入统一检查。**

周期巡检和发布前检查 MUST 同时覆盖精确 README、README 变体、生成 README 的脚本/模板，以及初始化或生成前后的文件树差分。任何一项不得以“只检查最终 README 文件”替代。

**MUST-04：内部文档应使用语义化名称。**

内部目录中如果确有独有且不可由权威对象承载的信息，MUST 先考虑 `{对象}-需求`、`{对象}-决策`、`{对象}-部署说明`、`{对象}-索引`、`{对象}-工作台` 等语义化文件名。MUST NOT 用 README 变体继续承担内部说明职责。

## 三、例外准入

README 例外 MUST 同时满足以下条件：

1. 存在明确的人类外部入口，或外部工具对文件名 `README.md` 有硬性要求；
2. README 提供主文档、标准正文、注册表或导航无法自然承担的独有信息；
3. 不复制其他权威对象的完整内容；
4. 有明确所有者、核验入口和生命周期；
5. 经当前事项或标准负责人批准。

每个已批准例外 MUST 同时登记于 `README例外注册表.json`。注册表至少包含：

| 字段 | 含义 |
|---|---|
| `id` | 稳定例外 ID |
| `path_glob` | 适用路径或外部包路径模式 |
| `kind` | `external-release` / `external-public-repo` / `external-tool-package` / `external-human-deliverable` |
| `owner` | 负责人或负责事项 |
| `purpose` | 为什么必须叫 README |
| `evidence` | 外部平台或工具依据 |
| `review_due` | 下次复核日期 |
| `status` | `approved` / `expired` / `revoked` |

README 自身 YAML 与注册表 MUST 同时有效；只有其中一方有效时不得判定为 `PASS`。

允许的例外类型：

| 类型 | 允许内容 | 典型位置 |
|---|---|---|
| 外部分发入口 | 项目是什么、适用对象、安装/升级/获取帮助入口 | GitHub/Gitee 公开仓根、客户端发布包根 |
| 外部工具适配 | 工具硬编码要求的说明文件 | npm/Python 包、插件目录、第三方平台约定目录 |
| 人类独立交付物 | 面向非 Logan 使用者的快速开始、限制和帮助 | 单独交付的模块、工具包、模板包 |

禁止以以下理由申请例外：

- 想给内部目录补一个“总览”；
- 想重复列出文件；
- 想解释一个已经写得很具体的标准；
- 想给 K 图层级增加第二入口；
- 想避免阅读 AGENTS 或原标准。

## 四、例外 README 的格式

获准 README MUST 在 YAML 中声明：

```yaml
readme_exception: "approved"
readme_owner: "主人"
readme_purpose: "外部用户快速开始"
readme_unique_value: "安装、首次使用和求助入口"
readme_source: "对应标准或事项引用"
readme_last_verified: "YYYY-MM-DD"
```

正文 SHOULD 只包含：

- 项目或交付物的简短定位；
- 面向外部读者的快速开始；
- 必要限制和帮助入口；
- 指向权威标准、注册表或主文档的链接。

README MUST NOT 复制完整文件清单、规则正文、状态表、版本历史和内部治理细节。

## 五、生成式 README

当外部平台或工具强制要求 README，且内容来自目录、包清单或注册表时，README SHOULD 由生成器产生，并标注：

```text
自动生成，请勿手工维护
```

生成源 MUST 是唯一权威源。生成 README 不产生新的维护义务，也不得反向覆盖生成源。

生成式 README 仍 MUST 登记于例外注册表。生成器 MUST 在生成物中写入 `readme_exception: approved`、生成源、生成器版本和复核日期；不得仅因为“自动生成”就绕过例外准入。

## 六、自动创建源治理

### 6.1 静态扫描

README 治理检查 MUST 扫描当前 A/K 范围内会创建、复制、写入或强制要求 README 的脚本、模板和配置，至少识别：

- `New-Item`、`Set-Content`、`Out-File`；
- `WriteAllText`、`WriteAllBytes`、`AppendAllText`；
- `Copy-Item`、模板复制和包清单必需文件数组；
- `Write-Utf8BomFileIfMissing` 等项目内写入封装；
- `New-ReadmeContent`、`SX事项文件库-README` 等专用生成入口。

生产脚本出现内部 README 创建逻辑时 MUST 修复。测试夹具确需创建 README 时 MUST 使用 `-TempRoot`/隔离目录，并在源码用 `README-POLICY-TEST` 标记；不得对真实 A/K 目录产生写入。

### 6.2 运行后差分

客户端初始化、升级器、素材生成器及其他会批量创建文件的任务 SHOULD 在运行前保存 README 文件树基线，运行后比较新增项。出现基线外 README 时：

1. 记录新增路径；
2. 定位创建源；
3. 判定是外部例外还是内部违规；
4. 内部违规 MUST 失败关闭并修复生成源。

### 6.3 周期审计

README 全生命周期审计 MUST 至少每月执行一次，并在正式发布或客户端离线包构建前执行。审计内容包括：

- README 与变体文件清单；
- 例外注册表、YAML 声明和到期状态；
- 自动创建源；
- 运行后新增 README；
- 应从内部 README 迁出的独有有效信息。

周期报告 SHOULD 写入当前实例 `runtime_management` 记录面，只追加摘要、发现问题与报告引用。

## 七、存量 README 处理

本版发布日期 `2026-12-03 14:37:14 +0800` 前存在的 README 标记为 `legacy-readme`，不因本版发布自动删除；检查工具 SHALL 以该生效时间为存量判定边界。

清理顺序：

1. 先扫描引用；
2. 判断是否存在独有有效信息；
3. 把有效信息迁入唯一责任文档；
4. 更新校验器、客户端初始化脚本和契约；
5. 建立事务快照；
6. 移除文件或移入库外历史归档。

清理时 MUST NOT 因“标准已禁止 README”直接批量删除。

## 八、典型判定

| 对象 | 判定 |
|---|---|
| `A-标准层/A30-标准库/BZxxx-某标准/README.md` | 禁止；标准正文就是唯一入口 |
| `K-事项层/README.md` | 禁止；人类入口用 K10，机器入口用 K20 |
| `K-事项层/K30-事项库/SXxxx-某事项/README.md` | 禁止；事项工作台承担入口 |
| 某个 GitHub/Gitee 发布仓根 README | 允许例外；面向外部用户 |
| npm/Python 包根 README | 允许例外；作为包元数据和人类说明 |
| 外部工具硬编码要求 README 的插件目录 | 允许例外；记录工具依据 |
| `README-部署说明.md` 位于内部资产包 | 不得作为 README 例外；有独有内容时改名为 `{资产包}-部署说明.md` |
| 客户端发布包根 `README.md` | 允许例外；由 BZ167 发布门禁要求并登记复核期限 |

## 九、迁移与校验

新标准包、新事项和其他新建内部目录 MUST 通过 README 检查：

- 无 README：通过；
- 精确 `README.md` 且 YAML 与例外注册表同时有效：通过；
- 有 README 且无例外声明：告警或失败，按工具阶段逐步收紧；
- README 变体：按存量迁移或新建违规分类，不得判为 `PASS`；
- 出现生产级自动创建源：失败；
- README 与注册表/文件清单重复：必须删除重复内容或改为生成式 README。

既有 README 不参与新建门禁，但被触及时 SHOULD 优先评估删除或迁移。

## 十、外部依据

本标准的判断不是“README 行业上没价值”，而是区分“人类入口价值”和“内部多源维护风险”：

- [GitHub Open Source Guides — Starting an Open Source Project](https://opensource.guide/starting-a-project/)：README 用于说明项目是什么、为什么有用、如何开始和在哪里获得帮助，是公开项目的核心人类文档。
- [AGENTS.md](https://agents.md/)：README 面向人类，AGENTS.md 面向 AI Agent；两者应分离，README 保持对人类贡献者简洁有用。
- [Python Packaging User Guide — Writing your pyproject.toml](https://packaging.python.org/en/latest/guides/writing-pyproject-toml/)：包元数据通过 `readme` 指向项目的人类可读说明。
- [npm Docs — package.json](https://docs.npmjs.com/cli/v11/configuring-npm/package-json#readme)：README 属于包分发默认包含的人类文档。

## 十一、变更记录

- v1.1.0（2026-12-07 17:52 +0800）：升级为 README 全生命周期治理；新增 README 变体识别、语义化改名、例外注册表、自动创建源静态扫描、运行后差分、月度与发布前审计，并明确客户端发布包根 README 为有效外部例外。
- v1.0.0（2026-12-03 14:37:14 +0800）：创建 README 治理标准；内部目录默认禁止 README，仅保留外部分发、外部工具适配和独立人类交付物例外；禁止 README 承担文件清单、导航、规则和注册表等第二事实源职责。
