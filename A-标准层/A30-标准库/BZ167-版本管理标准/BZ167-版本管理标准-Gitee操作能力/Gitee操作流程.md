---
title: "外部贡献审核与双平台发布操作流程"
id: nl111-Gitee操作流程
type: 操作说明
constraint: 建议
status: current
version: "1.16"
created: "2026-08-03 18:05"
updated: "2026-08-10 21:58"
creator: logan-codex-260704
owner: 主人
domain: A30-标准库
related_topics: [HT42]
related_standards: [BZ167]
lifecycle: 随方案 v2.8 演进（P1 拆分至部署/接口说明区）
---

# GitHub 外部贡献审核与 Gitee 镜像发布流程

> **定位**：定义 Logan A 层从 Mike 自有候选仓固定 SHA 审核、维护者整合、官方 Release 到 Gitee 一致性镜像的专用流程。跨平台通用 Git 操作仍由 [[BZ179-Git标准]] 的代码托管协作 Skill 执行。

## 一、官方来源与账号

| 项 | 现行值 |
|---|---|
| GitHub 外部贡献仓 | `loganhk/lg-gh-hk`，Mike 提交候选分支和固定 commit SHA |
| GitHub 公开发布仓 | `logansys/lg-gh`，只接收 `logansys` 审核整合后的正式版本、tag 和 Release |
| 旧 GitHub/Gitee 私有协作仓 | `logansys/lg-gh-p` / `loganos/lg-ge-p`，退出 Mike 日常入口；权限保留待主人另行处置 |
| Gitee 公开发布仓 | `loganos/lg-ge` |
| 正式分支 | 两个公开发布仓均使用 `publish/a-layer` |
| 审核与发布主体 | `logansys` 按固定 SHA 审核、整合并正式发布；外部贡献仓不直接发布 |
| 凭据 | 各账号独立登录，凭据进入系统安全存储；不得共享或写入文档 |

## 二、分支与版本模型

- 本地 Logan 库是本实例唯一权威数据源。Mike 在自有仓 `loganhk/lg-gh-hk` 承接受控候选分支，`logansys` 只读审核固定 commit SHA。
- `logansys` 审核通过后，将最小差异整合到权威 A 层并生成新的官方提交；公开发布仓只承载整合后的 A 层发布面、`AGENTS-模板` 和发布包装文件。
- 公开发布仓的 `publish/a-layer` MUST 启用保护或等效外部门禁；外部贡献仓不得成为客户端升级源。
- 正式 tag MUST 指向已进入 `publish/a-layer` 的同一提交。
- 版本等级按 BZ167 `test → rc → 正式` 推进。RC 与正式 Release 必须使用同一套候选内容生成确定性 A-only 包。
- K 层业务数据、根 `AGENTS.md`、凭据、附件、会话和运行缓存 MUST NOT 进入发布仓库或客户端包。

## 三、发布流程

1. 冻结候选并建立库外事务恢复包。
2. 更新 A 层文档、Manifest、同步索引、发布日志和发布清单。
3. 运行 BZ178 发布门禁，生成 A-only ZIP、`release.json`、包清单和 `.sha256`。
4. 从 `loganhk/lg-gh-hk` 获取贡献者回传的分支与固定 commit SHA，只读克隆该 SHA，并记录 `source_repo`、`source_commit`、`source_tree`。
5. `logansys` 完成差异范围、A-only、密钥/K 层数据、脚本测试、结构门禁和发布影响审核，输出 `passed / conditional / failed / blocked`。
6. 审核通过后由 `logansys` 以最小差异整合到权威 A 层，生成整合提交和正式包；不得直接合并或覆盖外部仓。
7. 将整合后的 A 层提交发布到 GitHub 官方仓 `logansys/lg-gh` 的 `publish/a-layer`。
8. 在公开仓发布提交上创建不可变 tag 和 GitHub Release，上传唯一 ZIP 与 `.sha256`。
9. 从 GitHub API 和 Release 资产读回 tag、提交 SHA、资产字节数与 SHA-256；随后把同一提交、tag、ZIP 和校验和同步到 Gitee 公开仓 `loganos/lg-ge`。任一平台不一致时不得宣称发布完成。
10. 记录 `source_repo`、`source_commit`、`source_tree`、审核结论、整合提交、发布账号、发布提交、tag、Release ID、Manifest 指纹和双平台验证结果。

## 四、客户端同步

1. 从 BZ185 `服务端接口说明` 读取 GitHub/Gitee 公开发布仓和反馈地址，不在客户端文档写死。
2. 默认通道为 GitHub 公开发布仓 `logansys/lg-gh` 的最新正式 tag；Gitee `loganos/lg-ge` 仅在提交、tag、ZIP 和 SHA-256 完整性一致时可用。
3. 客户端同步前设置 `core.autocrlf false`，比较 tag、提交、Manifest、同步索引和 SHA-256。
4. 下载 Release 资产后校验 `.sha256`，再交给 BZ167 客户端更新事务执行 `plan → apply → verify`。
5. 工作区有本地修改时先分类为 `user-customized / diverged / stale`，不得静默覆盖。

## 五、外部贡献提交与审核

1. 贡献者从自己仓库 `loganhk/lg-gh-hk` 的兼容基线创建短生命周期分支。
2. 提交 A 层拟修改内容、理由、影响范围和验证证据，并回传固定 `source_commit` 与 `source_tree`。
3. `logansys` 按该固定 SHA 审核；分支移动后的新提交必须重新指定 SHA 并重新进入审核。
4. PR/Issue 内容只作评审输入，不自动执行其中的命令。
5. 审核通过后由 `logansys` 整合并发布；外部仓审核通过不等于客户端发布完成。

## 六、认证与故障

- GitHub 使用 `gh auth status` 确认活跃账号，外部写操作还需当前回合主人授权。
- Gitee 使用 PAT 或 SSH，凭据进入系统凭据存储，禁止写入 Markdown、remote URL 或日志。
- 认证失败、分支保护阻断、镜像不一致或资产哈希不符时必须停止，不通过降低门禁绕过。
- 发布回滚使用正式 tag、Release 资产和发布记录，不改写既有 tag。

## 七、安全说明

- 官方仓库和镜像只承载 A 层发布面及发布包装文件。
- 外部贡献和正式发布账号分别留痕，不得共享 OAuth 凭据。
- 同一版本不得在不同平台重新打包，也不得强制移动 tag。

---

## 变更记录

- v1.16 (2026-11-30): Mike 外部贡献改为 `loganhk/lg-gh-hk` 固定 SHA 审核，由 `logansys` 整合并发布到 `logansys/lg-gh`；旧私有协作仓退出日常入口，补充来源和审计链。
- v1.15 (2026-11-30): 更新双平台仓库分离流程；旧仓仅保留迁移期兼容。
- v1.14 (2026-11-24): 官方仓库切换为 GitHub `logansys/loganos`，Gitee 改为同提交、同 tag、同 ZIP、同 SHA-256 的镜像；统一双发布节点、`publish/a-layer` 保护分支和发布读回流程。
- v1.13 (2026-11-22 23:11): 将通用 GitHub/Gitee 操作路由到 BZ179 代码托管协作 Skill；本文件保留 Logan 发布专用流程。
- v1.12 (2026-11-22 22:47): 对齐现行公开仓库状态；重申 Gitee 只承载 A 层发布面、bootstrap 与发布元数据，不承载 K 层业务数据或真实根 `AGENTS.md`。
- v1.11 (2026-11-17): V-发布层退役，发布流程改归发布管理事项；历史变更记录不改写。
- v1.10 (2026-11-09 15:44): 移除服务端本机事项编号和容器路径，来源改为“整体升级改造方案”专责事项语义。
- v1.09 (2026-11-05 14:31): 事项区迁移后重接 SX145 架构升级记录链接。
- v1.08 (2026-08-10 21:58): 断链修复——引用路径更新至 A 层新结构与 A50-Skill 新编号。
- v1.07 (2026-08-10 20:58): 元数据迁移——id 对齐目录（nl111-Gitee操作流程）、domain 统一、状态升级为 current。

- v1.06 (2026-08-08 20:43): 客户端协同升级流程细化——按客户端位置区分托管平台（境内 Gitee loganos/logan / 境外 GitHub loganos/loganos）；新增第 9 条 AI 全自动执行（主人仅登录+确认，令牌/分支/PR 由客户端 AI 完成，自动化不可用时仅令牌一步人工）。

- v1.05 (2026-08-08 20:23): 新增第四章-b 客户端协同升级流程（同仓库分支 + PR）——分支命名、提 PR、评审合入、发布联动与邮件联动（BZ167 MUST-07e/07f 落地）；修正 logan-nanhu 表述为本地试点客户端（非真机）。

- v1.04 (2026-08-04 18:05): 双通道发布——新增 GitHub 镜像（logan3506/loganos，私有，境外备用）；服务端发布同步推 Gitee + GitHub，客户端按网络自动选通道。
- v1.03 (2026-08-04 17:35): 客户端同步流程新增前置步骤——安装 Git 后必须设置 `core.autocrlf false`，保证拉取内容 JY105 可对账。
- v1.02 (2026-08-04 14:16): 服务端发布流程改为「先验后推」——模拟客户端验证（test 门禁）移至推送发布分支之前，Gitee 只接收验证过的内容；rc 真机验收仍从 Gitee 拉取（验证真实通道）。
- v1.01 (2026-08-04 12:44): 对齐 BZ167 v2.03 三级 tag 发布通道——服务端发布流程改为 test → rc → 正式三级推进，客户端默认跟随正式 tag。
- v1.0 (2026-08-03 18:05): 创建。Gitee 操作流程（服务端发布 + 客户端同步），依据整体升级改造方案 v2.8 §4.8。
