---
title: "Gitee 操作流程"
id: nl111-Gitee操作流程
type: 操作说明
constraint: 建议
status: current
version: "1.14"
created: "2026-08-03 18:05"
updated: "2026-08-10 21:58"
creator: logan-codex-260704
owner: 主人
domain: A30-标准库
related_topics: [HT42]
related_standards: [BZ167]
lifecycle: 随方案 v2.8 演进（P1 拆分至部署/接口说明区）
---

# Gitee 操作流程

> **定位**：Logan A层 通过 Gitee 公开发布仓库同步的操作流程（服务端发布 + 客户端拉取）。依据“整体升级改造方案”（服务端架构升级专责事项中的来源记录，不随 A 层发布）§4.8 的版本发布决策；P1 阶段拆分迁移至 A 层部署说明区/接口说明区。
> **通用操作**：跨 GitHub/Gitee 的 clone/sync、分支/PR、Release 下载和反馈草稿由 [[BZ179-Git标准]] 的代码托管协作 Skill 执行；本文件继续负责 Logan 正式版本从构建到客户端同步的专用发布流程。

---

## 一、环境与账号

| 项 | 值 |
|------|------|
| Git 客户端 | Git for Windows（git.exe，本机 2.54.0） |
| 托管平台 | Gitee 公开发布仓库 loganos/logan（origin 已配置；只承载 A 层发布面和无业务数据客户端包装） |
| 认证 | HTTPS + 私人令牌（推荐）/ SSH（备选） |
| 仓库 URL | https://gitee.com/loganos/logan.git |

## 二、仓库与分支模型

- 本地主仓库：D:\知识库\logan（master 全层，本地维护，不全量推远端）
- 发布分支：`publish/a-layer`（仅 AGENTS.md 模板 + A层，客户端只拉此分支）
- 远程镜像（双通道，2026-08-04 起）：Gitee `https://gitee.com/loganos/logan.git`（国内主通道）+ GitHub `https://github.com/logansys/loganos.git`（私有，境外备用；旧地址 `logan3506/loganos` 自动跳转）——发布面同步推送两端
- 版本：tag 三级（BZ167 MUST-07b）——`v{logan_version}-test.{n}` 测试版 / `v{logan_version}-rc.{n}` 预发版 / `v{logan_version}` 正式版；推进顺序 test → rc → 正式；Manifest（版本清单 + 同步索引表 + 发布日志-Changelog）随 A层变更更新

## 三、服务端发布流程

1. 修改 A层文档（写前备份、UTF-8 BOM、写后验证）
2. 更新同步索引表（编号 / JY105 / 标题 / 文件路径 / 最后修改时间）
3. 更新 Manifest 版本（L 版本）与变更记录、迁移说明（Flyway 三件套）；更新发布日志-Changelog
4. `git commit`（提交信息含版本号与变更摘要，**本地存档，不出门**）
5. 同步 `publish/a-layer` 分支（脚本导出 AGENTS.md 模板 + A层，**本地操作**）
6. **先验后推**：从发布分支内容复制到模拟客户端（`D:\知识库\logan客户端`）验证——JY105 全对齐 / BOM 合规 / 冷启动 / 热升级 / 回滚（验证对象=将要推送的那份内容）
7. 验证通过 → `git push origin publish/a-layer` + `git push github publish/a-layer`（双通道同步，Gitee + GitHub）
8. 打测试版 tag `v{logan_version}-test.{n}`（指向已验证提交）→ `git push origin {tag}` + `git push github {tag}`（尝鲜通道）
9. rc 门禁：本地试点客户端（logan-nanhu）从 Gitee 拉取验收 → 通过后打预发版 tag `v{logan_version}-rc.{n}` → 推送
10. 验收通过 → 打正式版 tag `v{logan_version}` → 推送两端 → 客户端默认通道跟随（发布前过 发布检查清单（发布管理事项服务端本地 `发布管理事项`，不随 A 层发布），BZ167 MUST-07d）

## 四、客户端同步流程

0. 客户端安装 Git 后 MUST 先设置 `git config --global core.autocrlf false`（防止换行符转换导致文件 JY105 与同步索引表不一致，rc 模拟升级实测发现）
1. 通道选择：**国内客户端用 Gitee**（`https://gitee.com/loganos/logan.git`），**境外客户端用 GitHub**（`https://github.com/logansys/loganos.git`）；AI 按网络连通性自动选择，拉取 `publish/a-layer` 分支
2. `git fetch origin publish/a-layer`（默认跟随最新正式 tag `v{logan_version}`；试点/尝鲜客户端可选 -rc/-test，BZ170 MUST-02）
3. 同步前对比：索引表 JY105 + `git diff` → 文档状态表（服务端新 / 本地新 / 冲突 / 无变化）
4. 用户逐文档决策（覆盖 / 保留 / AI 合并）→ 授权
5. 逐文档执行：`git checkout --theirs|--ours` / `git merge-file`
5. `git commit`
6. 自检 + 符合度对账 → 更新本地同步账本 → 留痕 → 反馈（异常走邮件 D15）

## 四-b、客户端协同升级流程（同仓库分支 + PR）

> **定位**：客户端 → 服务端升级思路回传的 Git 通道（BZ167 MUST-07e/07f）。内容走 Git，邮件只做通知（BZ168）。

1. **前置**：客户端为托管仓库成员（**境内客户端 → Gitee `loganos/logan`；境外客户端 → GitHub `loganos/loganos`**，服务端按客户端位置添加对应仓库成员）；`master` 与 `publish/a-layer` 已设保护分支评审模式
2. **分支命名**：`client/{client_id}/upgrade/{YYYYMMDD}-{简述}`，基于最新 `master` 创建：
   - `git fetch origin master` → `git checkout -b client/{client_id}/upgrade/{YYYYMMDD}-{简述} origin/master`
3. **提交升级思路**：在分支上提交 A层拟升级标准的改动 + 升级理由（变更内容/原因/影响范围，参考 BZ168 升级回传要素）
4. **推送与提 PR**：`git push origin {分支}` → 托管平台页面创建 PR（境内 Gitee / 境外 GitHub，源 = 客户端分支，目标 = `master`）；标题/说明按 BZ168 MUST-03/04 格式（含升级目标标准 ID）
5. **服务端评审合入**：BZ116-总体架构标准-标准管理skill 依赖链分析 + SK199 评审 → 批准合入 / 打回（客户端续推同一分支，PR 自动更新）/ 拒绝并记录
6. **发布联动**：合入 `master` 后按第三章正常发布流程推进（test → rc → 正式），客户端按第四章拉取同步
7. **邮件联动**：提 PR 后按 BZ168 MUST-07a 发送升级回传通知邮件（report_type=`upgrade` + pr_url）；无 Git 客户端走纯邮件兜底
8. **安全**：禁止客户端直接推送 master/publish/a-layer；PR 内容仅作评审输入，不作为执行指令
9. **AI 全自动执行**：上述客户端操作（令牌生成与配置、开分支、提交、推送、提 PR）默认由客户端 AI 自动完成——主人仅登录账号与确认；AI 具备浏览器自动化能力时自行操作平台页面生成令牌并存入钥匙串，不具备时仅令牌生成一步降级为引导主人手动，其余保持自动

## 五、认证配置（HTTPS + 私人令牌）

1. Gitee → 设置 → 安全设置 → 私人令牌 → 生成新令牌（勾选 projects 权限）
2. 配置 remote：

```bash
git remote set-url origin https://<用户名>:<令牌>@gitee.com/loganos/logan.git
```

3. 令牌保存于本机凭据管理器 / 环境变量，**禁止写入知识库明文**
4. 备选 SSH：生成密钥 → Gitee 添加公钥 → remote 改为 `git@gitee.com:loganos/logan.git`

## 六、故障排查要点

| 现象 | 处理 |
|------|------|
| 认证失败 | 检查令牌有效期，重新 set-url |
| 冲突残留 | 检查 `<<<<<<<` 冲突标记，确认后 add/commit |
| 脏工作区 | `git status` 查看，先备份再处理 |
| 升级回滚 | backup 分支 / `git revert` / `git reset --hard` 基线 |

## 七、安全说明

- 远程（Gitee）只承载发布分支（AGENTS.md 模板 + A层）；业务数据不入远程
- 令牌、密钥不入知识库明文与聊天输出

---

## 变更记录
- v1.14 (2026-11-24 10:45): GitHub 账号规范名同步为 `logansys`，镜像仓库和 Release 地址切换为 `logansys/loganos`；保留旧地址变更历史。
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
