---
title: "BZ179-Git标准-代码托管协作-Skill"
skill_id: "BZ179-Git标准-代码托管协作skill"
name: code-hosting-workflow
version: "1.02"
level: "L2"
lifecycle_stage: "operation"
status: "active"
description: "Guide GitHub/Gitee repository workflows for Logan clients and maintainers, including safe clone/sync, branch/PR preparation, Release download with checksum verification, and structured bug or feature feedback drafts."
use_when: "需要处理 GitHub/Gitee 仓库、分支、PR、Release 下载，或生成 Logan 异常/需求反馈草稿时"
not_when: "仅发送邮件、只读取本地文件、正式发布决策、无授权的外部写入时"
owner: "主人"
updated: "2026-11-24 10:09"
depends_on: ["BZ179-Git标准", "BZ185-配置标准", "BZ190-邮件集成标准"]
standards_basis: ["BZ167", "BZ168", "BZ178", "BZ179", "BZ185", "BZ190", "BZ207", "BZ213", "BZ215"]
tags: [github, gitee, git, release, feedback, client]
---

# GitHub/Gitee 代码托管协作

## 定位

为 Logan 服务端和客户端执行 GitHub/Gitee 主流代码托管场景。脚本负责确定性操作，本 Skill 负责平台选择、风险判断、权限边界和故障分流。

## 使用条件

以下情况使用：

- 需要克隆、同步、检查 GitHub/Gitee 仓库；
- 需要创建变更分支、准备 PR 或说明 fork/PR 流程；
- 需要从 Release 下载 Logan 或项目资产并校验哈希；
- 客户端需要反馈 Logan 异常、需求、标准冲突或 Skill 运行问题；
- 服务端需要检查双平台发布面、标签、提交或下载资产。

以下情况不使用：

- 只需阅读已下载的本地文件；
- 纯邮件发送，应路由到邮件 Skill；
- 正式发布和回滚，应同时遵循 BZ167/BZ178 与发布事项；
- 需要自动合并、强制推送或修改生产仓库但没有主人明确授权。

## 前置读取

在 Logan 内执行时，先读取：

1. `A-标准层/A30-标准库/BZ185-配置标准/BZ185-配置标准-服务端接口能力/服务端接口说明.md`：仓库和反馈地址。
2. `A-标准层/A30-标准库/BZ179-Git标准/BZ179-Git标准.md`：Git、分支、提交和安全规则。
3. 涉及客户端反馈时读取 BZ168/BZ215；涉及正式发布时读取 BZ167/BZ178。

## 平台选择

| 条件 | 选择 |
|---|---|
| 中国大陆、Gitee 可达 | Gitee 优先 |
| 境外、GitHub 生态或需要 PR 协作 | GitHub 优先 |
| 首选平台不可达 | 使用已登记镜像或离线包 |
| 客户端无仓库写权限 | fork + PR、patch 或邮件反馈 |

不得根据用户所在国家仅凭猜测选择平台；应实际检查远端可达性或使用已登记配置。

## 操作流程

### 1. 诊断

先运行：

```powershell
pwsh -NoProfile -File scripts/Invoke-CodeHostingWorkflow.ps1 -Action doctor -Repository <URL或owner/repo> -Provider auto
```

确认 Git、`gh`、provider、remote 可达性和目标路径。`gh` 仅用于 GitHub；Gitee 使用 Git + Web/API。

### 2. 获取仓库

```powershell
pwsh -NoProfile -File scripts/Invoke-CodeHostingWorkflow.ps1 -Action clone -Provider gitee -Repository <owner/repo> -Branch publish/a-layer -TargetPath <空目录>
```

目标目录非空时停止。不得用 clone 覆盖现有 Logan。

### 3. 同步

先只读检查：

```powershell
pwsh -NoProfile -File scripts/Invoke-CodeHostingWorkflow.ps1 -Action sync -RepositoryPath <repo> -Remote origin
```

只有工作区干净且用户需要更新时，才加 `-Update` 执行 fast-forward。冲突、脏工作区或分叉时停止并报告。

### 4. 分支与 PR

```powershell
pwsh -NoProfile -File scripts/Invoke-CodeHostingWorkflow.ps1 -Action prepare-branch -RepositoryPath <repo> -Branch fix/client-feedback -BaseBranch main
```

GitHub 可用 `gh pr create`；Gitee 使用网页/API。PR 描述必须包含目标、变更、验证和回滚。push、PR、review、merge 都需要主人明确授权。

### 5. Release 下载

```powershell
pwsh -NoProfile -File scripts/Invoke-CodeHostingWorkflow.ps1 -Action download-release -Provider gitee -Repository loganos/logan -Tag latest -AssetPattern 'Logan-*.zip' -OutputDirectory <目录>
```

脚本选择唯一资产、下载同名 `.sha256` 并核对哈希。资产不唯一、哈希缺失或校验失败时停止。不要自动执行下载的脚本。

### 6. 交给 Logan 客户端升级事务

当用户口令是“升级 Logan”而不是单纯“下载”时：

1. 本 Skill 只负责选择 Gitee/GitHub、下载正式 Release 并验证 SHA-256；
2. 解压到 Logan 根目录外；
3. 交给 [[BZ167-版本管理标准-客户端更新skill|客户端更新 Skill]] 的 `Invoke-LoganClientUpgrade.ps1` 执行 `plan → apply → verify`；
4. 不得把下载完成或解压完成等同于 Logan 升级完成。

### 7. 反馈草稿

```powershell
pwsh -NoProfile -File scripts/Invoke-CodeHostingWorkflow.ps1 -Action feedback-draft -ReportType bug -Title "<标题>" -Expected "<预期>" -Actual "<实际>" -Steps "<复现步骤>" -Evidence "<最小证据>" -OutputDirectory <目录>
```

脚本只生成 Markdown + JSON 草稿，不提交外部系统。提交路由：

- 已配置仓库 Issue 且用户授权：创建 Issue；
- 有代码修复且用户授权：fork/branch + PR；
- 无 Git 权限、网络受阻或需要自动闭环：按 BZ168/BZ215 发邮件。

详细字段见 [references/feedback.md](references/feedback.md)。

### 8. 镜像发布与跨平台验证

当用户要求把同一 Logan 版本同时发布到 Gitee/GitHub，或让另一台机器作为辅助发布/验证节点时，读取 [references/mirror-validation.md](references/mirror-validation.md)。执行原则：

1. 服务端先冻结提交、tag、Manifest、同步索引和 Release 资产 SHA-256；
2. 辅助平台只发布同一冻结对象，不得重新打包；
3. 辅助平台完成本机安装/升级验收并回传结构化证据；
4. 发起端从辅助平台重新下载同一资产，在隔离目录完成交叉验收；
5. 单端通过不标记 `verified`，只能标记 `published_unverified`。

## 主流场景

平台差异、同步、fork/PR、Release 和故障回退见 [references/scenarios.md](references/scenarios.md)。

## 停止条件

- 目标仓库不是用户指定或已登记仓库；
- 工作区有未解释改动；
- 目标目录非空；
- Token 将进入命令行、URL、日志或文档；
- Release 校验失败；
- PR/Issue 会包含 K 层业务数据、完整会话、密钥或未脱敏个人信息；
- 外部写操作未获得当前回合授权。

## 输出

每次执行至少报告：

- `status`：`ok / degraded / failed / blocked`；
- provider、仓库、分支/tag、提交/资产；
- 本地路径、哈希和验证结论；
- 外部副作用是否执行；
- 失败原因和安全的下一步。

## 变更记录

- v1.02 (2026-11-24 10:09): 增加双平台镜像发布、辅助平台实机验证与发起端回下载交叉验收流程。
- v1.01 (2026-11-22 23:30): 将“升级 Logan”拆分为 Release 下载/验证与 BZ167 升级事务两个阶段，禁止把下载或解压当成升级完成。
- v1.00 (2026-11-22 23:11): 从验证通过的来源事项候选晋级为 A 层正式 Skill，覆盖双平台诊断、clone/sync、分支准备、Release 下载和反馈草稿。
