---
skill_id: BZ167-版本管理标准-客户端更新skill-客户端更新-Skill
name: "客户端更新"
name_zh: "客户端更新"
version: "1.36"
contract_version: "1.0"
level: L3
status: stable
owner: "主人"
instance_role: "客户端通用"
description: "任意具备 Logan 文件操作与批准脚本调用能力的 AI 工具，从 Gitee/GitHub 正式 tag 或离线包升级 Logan A 层：三方比对、预案匹配、冲突分类、事务应用、基线硬门禁、跨平台验收、回滚和差异选择回传。"
use_when: "客户端 AI 工具检查更新；用户说“升级 Logan”/“升级 Logan 到最新正式版”/“更新”/“拉取最新”/“同步”时触发；需要记录未采纳升级默认建议时触发"
not_when: "服务端推送部署（应由 BZ167-版本管理标准-服务端同步部署skill 处理）"
depends_on: ["BZ167-版本管理标准", "BZ170-客户端热升级标准", "BZ179-Git标准", "BZ117-目录架构标准", "MB111-注册表模板"]
tags: [基础能力, logan-core, update, git, 客户端, 更新, pull]
created: "2026-07-21 14:33"
updated: "2026-11-24 10:09"
creator: logan-codex-260704
---

# BZ167-版本管理标准-客户端更新skill — Git 拉取与升级验证

> **定位**：[[A-标准层/A30-标准库/BZ167-版本管理标准/BZ167-版本管理标准|BZ167-版本管理标准]] 的客户端运行载体。执行版本比对→增量拉取→升级验证。
> **关系**：BZ167 定义推送协议（MUST-08~MUST-11），本 Skill 是客户端执行工具。与 BZ167-版本管理标准-服务端同步部署skill 配对使用——BZ167-版本管理标准-服务端同步部署skill 在服务端推送，BZ167-版本管理标准-客户端更新skill 在客户端拉取。
> **标签**：基础能力——所有 Logan 客户端的标准更新机制。
> **工具边界**：本 Skill 可由任意能够安全调用 PowerShell/脚本并遵守文件权限边界的 AI 工具执行；Codex 的脚本调用方式只是参考适配，不是使用条件。

---

## 一、触发

| 触发方式 | 行为 |
|---------|------|
| Agent 启动 | 自动检查更新 |
| 用户说“升级 Logan”/“升级 Logan 到最新正式版” | 授权执行安全事务：只读计划 + 无冲突 A 层自动升级 + 验收/回滚 |
| 用户说“更新”/“拉取最新”/“sync” | 执行完整更新流程；写入前仍遵循 BZ170 授权和冲突边界 |
| 定时检查（每日） | 静默检查，有新版本则提醒用户 |

---

## 二、执行流程

+"`"+
触发
    ↓
① 预检——当前工作区是否干净？
    ├── clean → 继续
    └── dirty → 报告用户，暂停（BZ167 MUST-10）
    ↓
② 版本比对
    ├── git fetch origin
    ├── 读取远端 Manifest.logan_version
    ├── 对比本地 Manifest
    └── 无更新 → 结束 / 有更新 → 展示变更摘要
    ↓
③ 生成升级计划
    ├── 正式 tag/Release + SHA-256 校验
    ├── 本机/base/target 三方比对
    ├── added-local / missing-local / diverged / identity-collision 等分类
    └── 输出机器可读 plan；有待决项则停止
    ↓
④ 事务应用
    ├── Invoke-LoganClientUpgrade.ps1 -Action apply
    ├── 建立 A 层快照
    ├── 仅应用 safe actions
    ├── 失败时恢复 A 层与升级账本
    └── A 层最终等于正式 tag
    ↓
⑤ 升级后验证（BZ167 MUST-11）
    ├── 对比 Manifest 版本一致性
    ├── 抽查3+变更文件可正常打开
    ├── 运行 BZ187-监控标准-系统自检skill 系统自检（快速模式）
    └── 编码抽查：UTF-8 BOM + 中文无乱码
    ↓
⑥ 写入升级账本
    └── SHA-256 / MD5 兼容 / release tag / 文件状态
+"`"+

---

## 三、模块

### 模块A：版本检查
- 职责：git fetch → 比对 Manifest → 判断是否需要更新
- 输入：无
- 输出：{has_update: bool, changes: [...]}

### 模块B：升级计划与冲突分类
- 职责：以正式 tag/Release 为 target，以当前同步账本或旧 Release 为 base，对本机、base、target 做文件集合与 SHA-256 比对
- 输入：LoganRoot、TargetSource、BaseSource/同步账本
- 输出：机器可读 plan（safe actions + review items），不得直接 `git pull origin master`

### 模块C：升级验证
- 职责：Manifest对比 + 文件抽查 + BZ187-监控标准-系统自检skill自检 + 编码检查
- 输入：变更文件列表
- 输出：{verified: bool, issues: [...]}

### 模块D：配置更新
- 职责：事务成功后写 `同步账本-Sync-Ledger.json` 和 Markdown 视图，记录 release tag、Manifest、SHA-256、MD5 兼容值和文件状态
- 输入：目标 Release 与目标文件树
- 输出：可被下次三方比对直接使用的 baseline

---

### 模块E：升级后一键验收

- 工具：`A-标准层/A30-标准库/BZ167-版本管理标准/BZ167-版本管理标准-客户端更新skill/scripts/Logan客户端升级后一键验收.ps1`；结构初始化工具：`A-标准层/A30-标准库/BZ167-版本管理标准/BZ167-版本管理标准-客户端更新skill/scripts/Initialize-LoganClientStructure.ps1`
- 职责：把 BZ170 MUST-07/MUST-07a、BZ187-监控标准-系统自检skill 自检扩展和客户端更新结果回传固化为可执行检查。
- 覆盖：版本、Manifest 路径、编码/乱码、目录结构（含客户端现行层一级目录、层内二级目录、层根 README 与关键注册入口；已停用层不列为必需）、安全泄露、Git/同步状态、可选 AI 工具适配、遗留 C16 快捷方式清理和 K 的 `runtime_management` 摘要目标。不得要求 Codex 或其他单一 AI 产品；完整工具过程留在当前 AI 工具原生日志。旧 C16 资产、历史投影修复与快捷方式创建已退役。AgentMail 回传仅在显式使用 `-MailToServer` 时执行。
- 副作用边界：只允许补齐缺失的客户端层架构目录/README/空白入口、创建/更新/清理（旧长名）桌面快捷方式与保存报告；不得覆盖客户端已有业务文档、不得写入/上传 key/token/auth.json。
- 降级：默认不发送邮件；显式 `-MailToServer` 且 AgentMail CLI/SDK 或 `AGENTMAIL_API_KEY` 缺失时，本地报告仍必须生成，邮件发送状态记为 `SKIP/FAIL`。

### 模块F：跨实例版本—内容一致性

- 工具：`A-标准层/A30-标准库/BZ167-版本管理标准/BZ167-版本管理标准-客户端更新skill/scripts/Test-CrossInstanceBaseline.ps1`
- 职责：比较双方基线中的相对路径、版本号和 SHA-256，识别 `same_version_hash_mismatch`、`version_metadata_mismatch`、单侧文件和缺失版本。
- 阻塞：发现同路径、同版本、异哈希时返回退出码 2，禁止自动同步或自动合并，必须进入语义、引用和依赖评审。
- 边界：路径迁移必须依据稳定对象身份或显式映射，不能仅凭文件名相同判定为同一对象。

### 模块G：一句话升级事务

- 工具：`scripts/Invoke-LoganClientUpgrade.ps1`
- 动作：`bootstrap-baseline` / `plan` / `apply` / `verify` / `rollback`
- 职责：把 BZ170 MUST-04a~04g 收敛为一个确定性入口。
- `plan` 只读，必须覆盖本机、base、target 三套文件；对新增本机文件、缺失文件、上游删除、身份冲突和根 AGENTS 模板差异给出待决项。
- `bootstrap-baseline` 只用于已确认 A 层逐文件等于某个正式 Release 的新客户端或已完成收敛的旧客户端，建立**当前版本** SHA-256 账本；必须提供 `-TargetSource` 作为目标 Release 证据。
- `apply` 仅在 plan 为 `ready`、用户明确说“升级 Logan”或等价口令时执行；只替换安全 A 层文件，不触碰 K 层。
- `apply` MUST 在文件应用后、验收前写入当前目标账本；验收失败 MUST 回滚 A 层与账本。
- 验收失败或应用异常时，必须恢复 A 层与同步账本快照。
- 新安装且确认 A 层等于当前正式 Release 时，先执行 `bootstrap-baseline`；老客户端手工收敛后可补建当前基线，但不得逐版回填历史版本，也不得把存在未解释本地修改的 A 层登记为 baseline。

```powershell
# 计划（只读）
pwsh -NoProfile -File scripts/Invoke-LoganClientUpgrade.ps1 `
  -Action plan -LoganRoot <LoganRoot> -TargetSource <Release包> `
  -TargetTag <tag> [-BaseSource <旧版A层>] -PlanPath <plan.json>

# 仅在 plan=ready 且用户明确“升级 Logan”后执行
pwsh -NoProfile -File scripts/Invoke-LoganClientUpgrade.ps1 `
  -Action apply -LoganRoot <LoganRoot> -TargetSource <Release包> `
  -TargetTag <tag> [-BaseSource <旧版A层>] -ConfirmApply
```

### 模块H：升级处置预案与差异回传

- 预案 SSOT：`A-标准层/A30-标准库/BZ170-客户端热升级标准/BZ170-客户端热升级标准-升级处置预案能力/升级处置预案.json`
- 客户端 MUST 按 `issue_code` 匹配预案，不得把 WARN 当作可自行忽略的提示。
- 采纳默认项时按预案执行；拒绝非默认项时 MUST 使用 `scripts/Invoke-LoganUpgradeResolution.ps1 -Action record` 记录。
- 升级结束或任务边界 MUST 使用 `-Action digest` 生成脱敏摘要；联网后按 BZ168 `policy` 类型和 BZ215 安全规则批量回传，成功后用 `-Action mark-sent -DigestId <id> -Receipt <stable-ref>` 更新本地状态。
- 无匹配预案时 MUST 标记 `POLICY_UNMATCHED`，冻结自动处置并请求评审。

```powershell
pwsh -NoProfile -File scripts/Invoke-LoganUpgradeResolution.ps1 `
  -Action record -LoganRoot <LoganRoot> -IssueCode <code> `
  -Choice <non-default-option> -ReasonCode <reason-code> -ReasonText "<reason>"

pwsh -NoProfile -File scripts/Invoke-LoganUpgradeResolution.ps1 `
  -Action digest -LoganRoot <LoganRoot>

pwsh -NoProfile -File scripts/Invoke-LoganUpgradeResolution.ps1 `
  -Action mark-sent -LoganRoot <LoganRoot> -DigestId <digest-id> -Receipt <mail-or-issue-ref>
```

### 模块I：当前基线硬门禁

- 一键验收脚本 `Logan客户端升级后一键验收.ps1` v1.39 起检查账本存在、release tag、Manifest、路径集合和逐文件 SHA-256。
- 任一不一致均返回 FAIL，问题代码使用 `BASELINE_LEDGER_MISSING / BASELINE_LEDGER_UNREADABLE / BASELINE_TAG_MISMATCH / BASELINE_MANIFEST_MISMATCH / BASELINE_FILE_SET_MISMATCH / BASELINE_FILE_HASH_MISMATCH`。
- 账本有效时报告 `valid_current`；不得以“A 层文件看起来没报错”替代当前基线检查。

### 模块J：Windows/macOS 跨平台兼容

- 初始化、升级、快照、验收和发布构建 MUST 使用跨平台路径，不得把反斜杠当作唯一分隔符，也不得把 `$env:USERPROFILE` 当作唯一 Home。
- `robocopy` 只允许在 Windows 分支调用；macOS/Linux 使用 PowerShell 文件 API或 `Copy-Item` 完成同一复制语义。
- Windows 的 `-ExecutionPolicy Bypass` MUST 通过平台判断后再传；非 Windows 不依赖执行策略。
- macOS 首次验证 MUST 使用 PowerShell 7（`pwsh`），从正式 Release 或 GitHub tag 获取同一资产，并在 `~/知识库/logan` 之外的隔离目录执行安装、升级和回滚。
- 辅助平台验证和发起端回下载交叉验收按 [BZ179 镜像验证参考](../../BZ179-Git标准/BZ179-Git标准-代码托管协作skill/references/mirror-validation.md) 执行，不在本 Skill 复制第二份字段定义。
- 单端通过只记为 `published_unverified`；Windows 服务端重新下载同一资产并完成隔离验收后，版本才可记为 `verified`。

## 四、配置

| 配置项 | 默认值 | 说明 |
|--------|------|------|
| 远程仓库 | origin | Git remote名称 |
| 自动检查 | true | Agent启动时自动检查 |
| 自动拉取 | false | 不得后台静默 pull；`升级 Logan` 只授权执行安全计划与事务 |
| 检查频率 | 每日 | 定时检查间隔 |

---

## 五、与 BZ167-版本管理标准-服务端同步部署skill 的关系

+"`"+
BZ167-版本管理标准-服务端同步部署skill（服务端）
    ├── 变更扫描
    ├── 同步到客户端
    ├── Git推送
    └── 模拟验证
        ↓ Git Remote 更新
BZ167-版本管理标准-客户端更新skill（客户端）
    ├── 版本检查
    ├── plan / apply
    ├── 三方状态分类
    ├── 升级验证
    └── 账本与回滚
+"`"+

---

## 变更记录
- v1.36 (2026-11-24 10:09): 初始化、升级、验收、快照和发布构建改为跨平台路径与复制逻辑；新增 macOS/PowerShell 7 验证和双端交叉验收路由。
- v1.35 (2026-11-23 13:04): 客户端更新改为 AI 工具中立；任意能操作 Logan 并调用批准脚本的 AI 工具均可执行，移除 Codex 作为默认前置的表述。
- v1.34 (2026-11-23 11:38): 接入 A 层升级处置预案、当前基线硬门禁、旧客户端补建当前基线和非默认选择记录/聚合；升级事务改为验收前写账本并支持 policy 类型差异回传。
- v1.33 (2026-11-22 23:30): 接入“升级 Logan”口令、正式 tag 三方比对、扩展冲突状态、SHA-256 事务账本和 plan/apply/verify/rollback 编排；移除旧 master 拉取口径。
- v1.32 (2026-11-22 11:42): 一键验收升至 1.34，客户端 A 层发现历史版本目录直接 FAIL。
- v1.31 (2026-11-22 11:09): 客户端初始化脚本 1.20 同步取消事项区，直接创建 K30 平铺事项并移除项目映射。
- v1.30 (2026-11-22 10:44): 客户端初始化脚本升至 1.19，首次冷启动自动创建本地运行治理事项、K20 `runtime_management` 绑定和日志源注册；一键验收升至 1.33，可先自举初始化再解析运行根。
- v1.29 (2026-11-22 01:01): 客户端验收报告改由 K20 `runtime_management` 解析到 K 事项，不再默认写入 Logan 库外。
- v1.28 (2026-11-21 22:31): C16 退役——一键验收不再检查资产包、不物化 Profile/models.json、不调用旧投影修复、不创建模型切换快捷方式；仅保留旧快捷方式清理。按主人指令不执行模型切换验证。
- v1.27 (2026-11-19): 一键验收说明改用“已停用层”通用表述，不再引用旧孵化层代号。
- v1.26 (2026-11-19): Z-临时层退役；客户端初始化、一键验收和迁移审计收敛为 `A/K` 两层，Z 纳入退役层残留门禁。
- v1.25 (2026-11-19): T 顶层退役；客户端初始化、一键验收和迁移审计收敛为 `A/K/Z` 三层。
- v1.24 (2026-11-18): Y 顶层退役；客户端初始化、一键验收和迁移审计收敛为 `A/K/T/Z` 四层，邮件资产管理改由 K20 语义角色按需解析；迁移审计按既有特殊语义跳过 `SX99` 正式事项字段检查。
- v1.23 (2026-11-17): V 顶层退役；客户端初始化、一键验收和迁移审计收敛为 `A/K/T/Y/Z` 五层，不再规划 V 目录。
- v1.22 (2026-11-17): U-运行层退役，现行运行证据路径重接到 Logan 外置运行面；历史变更记录不改写。
- v1.21 (2026-11-17 17:35): 客户端结构初始化升至七层且不再创建 H；一键验收移除 H 顶层/H20 注册表硬要求，旧 H 只报迁移告警；迁移审计把 H 归入退役层。
- v1.20 (2026-11-17 01:10): 新增模块F——跨实例基线同时校验路径、版本和 SHA-256；同版本异哈希阻断自动同步，支撑现场 4 个异哈希样本回归。
- v1.19 (2026-11-06 10:14): 一键验收脚本 v1.25 改为按“表头 + 分隔行相邻”识别注册表，不再硬编码 `## 注册表` 标题，并兼容存量 `:--:` 分隔符；同时让 OK/WARN 显式返回 0、仅 FAIL 返回 2，并把自身乱码检测示例改为 `\uFFFD` 转义文本，修复合法注册表误判、WARN 被上游继承为退出码 1和脚本自含字面替换符的跨实例门禁缺陷。
- v1.18 (2026-11-06 09:31): 一键验收脚本 v1.23 把根 AGENTS 的模板版本缺失或落后从 WARN 升为 FAIL；防止架构与 A 层已安装但旧启动协议仍被误判为“升级完成”。
- v1.17 (2026-11-06 02:27): 一键验收脚本 v1.22 改为默认纯本地，AgentMail 回传必须显式 `-MailToServer`，防止客户端误用服务端邮箱身份自动外发。
- v1.16 (2026-11-05): 一键验收脚本 v1.21 新增退役层残留 FAIL 检查；初始化脚本 v1.10 的适配提示改为事项内配置/凭据；Windows 专用调用改为当前 PowerShell 与 macOS 安全降级。
- v1.15 (2026-11-04 13:20): 修复客户端结构初始化与一键验收脚本——目标非 A 层改为 H/K/T/U/V/Y/Z，移除 F/Q/S 层；初始化脚本升至 1.09，一键验收升至 1.20。
- v1.14 (2026-11-03 21:42): B 层停用；客户端初始化不再创建 B 层，一键验收不再把 B 层列为必需。
- v1.13 (2026-09-10 21:35): 模块E同步会话历史投影体检——一键验收脚本 v1.13→v1.14 新增 C16 `history.projection` 只读检查（调用 `switch-codex-model.ps1 -Doctor`），检出失效线程记 WARN 并提示 `-RepairProjection`；对应 C16 切换脚本 v1.10 新增 `-Doctor` / `-RepairProjection`。
- v1.12 (2026-09-10 21:00): 模块E同步 DeepSeek 单档位收敛——一键验收脚本 v1.12→v1.13：C16 必检清单移除 `deepseek.config.example.toml` / `deepseek-vision.config.example.toml`，桌面快捷方式短名 `dspro.lnk` → `ds.lnk`，清理名单补 `dspro.lnk`。
- v1.11 (2026-08-18 16:10): 模块E同步——一键验收脚本 v1.11 随 C16 入口合并移除 `use-deepseek-flash.cmd` 必检与 `dsflash.lnk` 快捷方式创建，新增 `dsflash.lnk` 清理；桌面快捷方式短名改为 GPT/GPT-Key/dspro。
- v1.10 (2026-08-14 15:21): 模块E升级——H20 会话注册统一：初始化脚本升至 v1.04，客户端只创建 会话注册表-Session-Registry.md（含网页 AI 会话统一登记字段），不再创建 网页会话归档索引.md。
- v1.09 (2026-08-14 14:24): 模块E同步——一键验收脚本 v1.10 与初始化脚本 v1.03 版本对齐，注册表表头可解析检查覆盖关键注册入口。
- v1.08 (2026-08-14 14:16): 模块E升级——客户端结构初始化按 MB111 生成注册表空表表头；一键验收新增注册表表头可解析检查，关键注册入口覆盖 F/H/K/Q/S/T/U/V/Y。
- v1.07 (2026-08-14 13:57): 模块E修正——客户端层架构自动初始化前置到基础信息检查之前，避免首次冷启动时 F 层先报 WARN 后补齐的验收顺序误报。
- v1.06 (2026-08-14 13:49): 模块E升级——新增客户端层架构自动初始化脚本；一键验收补查 12 层一级目录、层内二级目录、层根 README 与关键注册入口，避免骨架不全仍验收 OK。
- v1.05 (2026-08-13 11:23): 模块E同步——一键验收脚本 v1.05 将 C16 资产包 `models.json` 纳入必检清单，避免客户端漏带模型目录。
- v1.04 (2026-08-11 13:02): 模块E同步——一键验收脚本 v1.04 桌面快捷方式改短名（GPT/GPT-Key/dspro/dsflash）并清理旧长名；修正模块E工具入口为 BZ167-版本管理标准-客户端更新skill 实际路径；修复脚本 Manifest 路径为 A-标准层根（BZ167 D3）。
- v1.03 (2026-08-10 20:58): 元数据迁移——skill_id 对齐 BZ167-版本管理标准-客户端更新skill 目录编号。
- v1.02 (2026-08-09 23:03): BZ167-版本管理标准-客户端更新skill 模块E工具入口改为中文脚本名 `Logan客户端升级后一键验收.ps1`。
- v1.01 (2026-08-09 22:33): 增加模块E“升级后一键验收”，把 A层根级检测脚本纳入 BZ167-版本管理标准-客户端更新skill 执行工具，明确报告回传与低风险副作用边界。
- v1.0 (2026-07-21 14:33): 创建。四模块——版本检查/安全拉取/升级验证/配置更新。客户端通用。
