---
title: "Git标准"
id: "BZ179-Git标准"
type: "开发标准"
constraint: "中"
status: "current"
version: "1.03"
created: "2026-07-07 18:08"
updated: "2026-11-24 10:09"
creator: "logan-codex-260704"
owner: "主人"
manager: "主人"
domain: "A30-标准库"
layer: "A"
std_scope: "global"
depends_on: []
depended_by: ["BZ207-Git部署标准"]
lifecycle: "长期有效"
tags: ["标准/通用", "Git", "GitHub", "Gitee", "客户端协作", "反馈"]
related_standards: ["BZ167-版本管理标准", "BZ168-客户端回传标准", "BZ178-Release标准", "BZ185-配置标准", "BZ190-邮件集成标准", "BZ207-Git部署标准", "BZ213-客户端冷启动标准", "BZ215-Logan问题自动反馈标准"]
---

# Git标准

> **定位**：定义 Logan 的 Git 基础规范，以及服务端和客户端共享的 GitHub/Gitee 主流操作模型。常用过程收敛为 Skill 和可执行脚本。
> **关系**：BZ167 继续独立管理正式发布、标签和客户端热升级；BZ168/BZ215 继续独立管理反馈协议和问题分级；本标准负责双平台通用操作、下载和反馈准备。
> **执行入口**：`BZ179-Git标准-代码托管协作skill/SKILL.md` 与 `scripts/Invoke-CodeHostingWorkflow.ps1`。

## 一、适用范围

### 包含

- GitHub/Gitee 仓库选择、克隆、拉取、查看状态和安全同步；
- HTTPS/SSH、个人访问令牌、2FA、GitHub CLI、无 Gitee CLI 时的 Git + API 组合；
- issue、fork、branch、commit、PR、review、merge、release 的协作模型；
- Release 资产识别、下载、SHA-256 校验和解压前检查；
- 客户端从 Gitee/GitHub 获取 Logan、生成异常/需求反馈草稿；
- 服务端维护者与客户端使用同一脚本和同一安全边界。

### 不包含

- 不替代发布管理事项的发布对象、版本冻结、Release 发布和回滚决策；
- 不替代 BZ168/BZ215 的反馈证据门禁、严重度、去重和邮件闭环；
- 不在无授权时执行 push、创建 PR/Issue/Release、合并或覆盖工作区；
- 不在标准或脚本中保存令牌、私钥、Cookie、账号密码和 K 层业务数据。

## 二、平台选择

| 场景 | 首选 | 备用 | 规则 |
|---|---|---|---|
| 中国大陆客户端下载/升级 | Gitee | GitHub / 离线包 | 优先减少网络阻断；必须验证正式 tag 和资产哈希 |
| 境外或 GitHub 生态协作 | GitHub | Gitee / 离线补丁 | fork + PR 优先；无法访问时回退邮件补丁 |
| 服务端发布镜像 | Gitee 主发布面 | GitHub 镜像 | 两平台版本、tag、提交和资产必须可对账 |
| 异常/需求反馈 | 邮件 | Issue/PR（已登记仓库且用户授权） | 邮件仍是客户端反馈与自动闭环的权威兜底通道 |

服务端实际仓库地址、反馈邮箱和发布通道 MUST 从 [[服务端接口说明]] 或当前实例受保护配置解析，禁止在 Skill/脚本里直接写死。

## 三、核心硬规则

### MUST-01：仓库身份先于操作

执行前 MUST 明确 provider、`owner/repo`、目标分支/tag、目标路径和期望动作。发现仓库不是已登记 Logan 仓库或用户指定项目时，停止并要求确认。

### MUST-02：凭据与认证

- GitHub/Gitee Token MUST 从环境变量、凭据管理器或事项本地受保护配置读取；
- GitHub/仓库启用 2FA 时 MUST 使用 PAT，不得使用账号密码；
- Token MUST NOT 写入 Markdown、Git remote、命令历史、日志、反馈正文或发布包；
- 临时带 Token 的 remote MUST 在命令结束后恢复为无凭据 URL。

### MUST-03：同步前保护

`pull`、切换分支、rebase、reset、覆盖文件前 MUST 检查 `git status --porcelain`。工作区不干净时只能报告，除非用户明确授权并存在可恢复备份。

### MUST-04：变更走分支

有写权限时使用 `{type}/{scope}-{short-description}` 形式分支；无写权限时使用 fork + PR，或生成 patch/邮件补丁。不得直接向 `main`/`publish/a-layer` 提交未评审变更。

### MUST-05：PR/Issue 证据完整

PR MUST 说明目标、变更、验证和回滚；Issue MUST 说明环境、预期、实际、复现、影响和最小证据。不得把日志全文、密钥、K 层业务材料或完整会话直接贴入 Issue/PR。

### MUST-06：Release 下载必须验证

Release 下载 MUST 指定 tag/资产；存在 SHA-256 资产时必须校验。ZIP 解压前 MUST 检查路径穿越和禁止目录；不得自动运行下载物。

### MUST-07：反馈路由

客户端 Bug、异常、标准冲突、能力需求和 Skill 反馈 MUST 符合 [[BZ168-客户端回传标准]] 与 [[BZ215-Logan问题自动反馈标准]]。

允许的反馈路由：

1. 先生成本地结构化草稿；
2. 已获得仓库访问且用户授权时，可在已登记仓库创建 Issue 或 PR；
3. 其余情况通过 Logan 邮件反馈通道；
4. P0 问题不得因等待 Git/Issue 通道而延迟本地保护或邮件告警。

### MUST-08：服务端/客户端同源

同一能力 MUST 使用同一 A 层 Skill、脚本和场景规则。客户端不得复制后私自改名形成第二权威源；本地适配只能改入口、凭据和运行路径。

### MUST-09：输出可复核

脚本 MUST 输出机器可读结果，至少包含 `status`、`action`、`provider`、仓库/资产、版本/tag、路径和错误原因。外部写入完成后 MUST 重新读取远端或下载资产进行验证。

### MUST-10：Git 忽略范围

Logan 项目的 `.gitignore` 至少排除：

- `.obsidian/workspace*.json`
- `_历史版本-*/`
- `.codex/`
- `.trash/`
- `*.tmp`
- 密钥、Token、Cookie、本地数据库和运行时缓存

发布仓库另按 BZ178/BZ167 排除 K 层业务数据、真实根 `AGENTS.md`、历史版本、草稿箱、回收站和本机配置。

### MUST-11：提交信息

提交信息使用：

```text
{type}: {short description}

{optional details}
```

`type` 取 `feat / fix / refactor / docs / chore / release`。一次提交 SHOULD 聚焦单一变更类型，提交前 MUST 检查 `git status` 和实际 diff。

### MUST-12：提交与远端写入授权

Agent MUST NOT 在未告知主人的情况下执行 `git commit`、`push`、创建 PR/Issue/Release、合并或强制更新远端。读取、诊断、生成草稿和本地分支准备不等于外部写入授权。

### MUST-13：镜像发布与跨平台交叉验收

同一 Logan 版本声明在 GitHub/Gitee 双平台发布时，MUST 同时满足：

1. 两端发布分支指向同一提交树，正式 tag 指向同一提交；分支更新但没有 tag 和 Release 不得称为“已发布”；
2. 同一 tag 的 Release 资产 MUST 使用同一不可变文件，不得由各平台分别重新打包；文件名、字节数和 SHA-256 MUST 一致；
3. 服务端实例冻结候选提交、tag、Manifest、同步索引和资产哈希；辅助平台执行者只可在明确授权范围内推送该冻结版本并创建 Release；
4. 辅助平台可为 macOS 等本机未覆盖的平台执行实机安装、升级和回滚验证，但 MUST 回传操作系统、CPU 架构、PowerShell/Git 版本、测试路径、验收结果和资产哈希；
5. 外部写入完成后 MUST 从辅助平台回读分支、tag、Release ID 和资产哈希；另一端 MUST 重新下载同一资产，并在隔离目录安装/升级后完成交叉验收；
6. 只有单端成功的版本状态为 `published_unverified`，不得标记 `verified`；私有仓库访问 MUST 通过协作者权限或受保护凭据授予，不得在聊天、Markdown 或命令输出中传递明文 Token。

## 四、禁止规则

- MUST NOT 把 `.gitignore` 排除项强制加入版本控制；
- MUST NOT 在提交信息、Issue、PR 或邮件中包含 L3 数据、凭据或完整业务会话；
- MUST NOT 在未拉取和比较远端的情况下 force push；
- MUST NOT 用“文件存在”替代 Release 哈希、下载和安装验证；
- MUST NOT 将 GitHub/Gitee Token 写入 remote URL 后保留。

## 五、主流场景

详细决策矩阵和命令见 `BZ179-Git标准-代码托管能力/场景矩阵-GitHub-Gitee.md`。

| 场景 | 标准动作 |
|---|---|
| 首次获取 | 选择 Gitee/GitHub → clone 指定分支或下载 Release → 校验 |
| 日常同步 | 检查状态 → fetch → 比较 ahead/behind → 干净时 fast-forward |
| 参与开发 | 创建分支 → 小步提交 → PR → review → merge |
| 无写权限 | fork → 分支 → PR；或生成 patch/邮件反馈 |
| 获取发布物 | Release API → 选择资产 → 下载 → SHA-256 → 路径安全检查 |
| 报告异常 | 生成结构化草稿 → 脱敏 → 邮件或 Issue/PR（授权后） |
| 紧急回滚 | 停止写操作 → 使用 Release/提交恢复点 → 验证 |

## 六、客户端下载与反馈

客户端专用流程见 `BZ179-Git标准-代码托管能力/客户端下载与反馈.md`。

1. 读取 BZ185 获取平台仓库与反馈地址；
2. 优先使用正式 tag/Release，不使用未验证分支作为默认升级源；
3. 下载后报告文件名、字节数、SHA-256 和验证结果；
4. 异常/需求先生成草稿，标记 `bug / feature / skill-feedback / upgrade`；
5. 只有用户明确授权才提交外部 Issue/PR 或发送邮件；
6. 外部动作后回读并记录稳定 URL/ID。

**下载不等于升级**：本能力完成 Release 资产下载、哈希校验和解压验证后，客户端 A 层事务 MUST 交给 BZ167 客户端更新能力执行 `plan → apply → verify`；只有 A 层等于正式 tag、客户端定制已处置且验收通过，才可声称升级完成。

## 七、脚本与 Skill

`Invoke-CodeHostingWorkflow.ps1` 提供：

- `doctor`：检查 Git、GitHub CLI、provider、remote；
- `clone`：按 provider 和 branch 克隆；
- `sync`：只读状态和可选 fast-forward；
- `prepare-branch`：在干净工作区创建变更分支；
- `download-release`：下载 Release 资产并校验 SHA-256；
- `feedback-draft`：生成 JSON + Markdown 反馈草稿。

脚本不直接发送邮件，不自动创建平台 Issue/PR；提交动作由 Skill 在用户授权后调用 `gh`、Gitee Web/API 或 BZ168 邮件通道完成。

## 八、验证与上线条件

- `doctor` 能在 PowerShell 5.1/7 下执行并输出结构化结果；
- `download-release` 能对公开 Gitee Release 完成资产选择、下载和哈希校验；
- `feedback-draft` 输出无明文凭据且字段完整；
- 在无 gh、无网络、无 Release 资产、哈希不匹配、脏工作区时给出可理解失败；
- 通过 BZ125 评审；更新 BZ179、BZ185、Manifest、同步索引与客户端包；
- 客户端 A-only 环境不依赖服务端 K 层文件即可使用文档和脚本。

## 变更记录

- v1.03 (2026-11-24 10:09): 新增镜像发布与跨平台交叉验收规则，要求双平台提交、tag、Release 资产与 SHA-256 对账，并支持辅助平台实机验证后由服务端回下载复验。
- v1.02 (2026-11-22 23:30): 明确“下载/解压”与“A 层升级完成”边界，正式升级路由到 BZ167 事务编排。
- v1.01 (2026-11-22 23:13): 修复 BZ185 接口引用目标，并为 Skill 参考文档补齐 A 层元数据。
- v1.00 (2026-11-22 23:11): 在保留 Git 忽略、提交格式和授权规则的基础上，新增 GitHub/Gitee 双平台仓库协作、PR/Issue、Release 下载、客户端反馈能力、统一 Skill 与脚本。
- v0.05 (2026-11-19): Z-临时层退役，删除旧顶层 Git 排除项。
- v0.04 (2026-11-04): A 标准依赖图治理——Git 使用规范作为上游，部署标准依赖 Git 规范。
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录、domain 统一、状态升级为 current。
- v0.2 (2026-07-07 18:08): 建立 .gitignore 规则、提交格式和禁止自动提交规则。
- v0.1 (2026-07-07 18:08): 创建标准骨架。
