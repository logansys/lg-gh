---
skill_id: BZ167-版本管理标准-服务端同步部署skill-服务端同步部署-Skill
name: "服务端同步部署"
name_zh: "服务端同步部署"
version: "1.06"
contract_version: "1.0"
level: L3
status: stable
owner: "主人"
instance_role: "服务端专用"
description: "执行 Logan 服务端→客户端的完整同步部署流程——更新 Manifest、同步文件到客户端、Git 推送、模拟新客户端 Git 克隆验证、生成部署报告。服务端（logan）专用，客户端不可调用。"
use_when: "服务端 A层标准或其标准包内 Skill 变更后需要同步到客户端；用户说'同步到客户端'/'部署更新'/'推送版本'时触发"
not_when: "客户端自行拉取更新（应由 BZ167-版本管理标准-客户端更新skill 处理）；仅查询版本差异不部署"
depends_on: ["BZ167-版本管理标准", "BZ117-目录架构标准", "BZ192-浏览器操作标准"]
tags: [基础能力, logan-core, deploy, sync, git, 服务端, 部署, 同步]
created: "2026-07-21 14:33"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
---

# SK122-服务端同步部署 — 全流程版本同步与验证

> **定位**：[[A-标准层/A30-标准库/BZ167-版本管理标准/BZ167-版本管理标准|BZ167-版本管理标准]] 的服务端运行载体。执行从服务端变更到客户端生效的完整闭环。
> **关系**：BZ167 定义推送协议和版本规则，本 Skill 是服务端的全流程执行工具。仅服务端可用。
> **标签**：基础能力——Logan 多客户端架构的核心部署能力。

---

## 一、触发

| 触发方式 | 行为 |
|---------|------|
| 用户说"同步到客户端"/"部署"/"推送版本" | 执行完整五阶段流程 |
| A层标准或其标准包内 Skill 变更后 | Agent 主动提醒用户是否同步 |
| Manifest 更新后 | 自动触发同步检查 |

---

## 二、五阶段全流程

+"`"+
阶段1: 变更扫描
    ↓
阶段2: 同步到客户端
    ↓
阶段3: Git 推送
    ↓
阶段4: 模拟克隆验证
    ↓
阶段5: 生成部署报告
+"`"+

---

## 三、阶段详解

### 阶段1：变更扫描

**输入**：无（自动对比 Manifest）

**步骤**：
1. 读取服务端 版本清单-Manifest.md
2. 读取客户端 版本清单-Manifest.md（logan-nanhu）
3. 对比差异——列出所有版本号不一致的组件
4. 按 BZ167 MUST-09 过滤（排除 A02-草稿箱、A98-回收站、历史版本、.obsidian 和库外运行/归档）
5. 按依赖顺序排列（标准 → Skill → 配置）
6. 生成变更清单，呈现给用户确认

**输出**：变更清单 + 用户确认

### 阶段2：同步到客户端

**输入**：变更清单

**步骤**：
1. 遍历变更清单中的每个文件
2. 复制服务端文件 → 客户端对应路径
3. 同步 Manifest 到客户端
4. BZ167 MUST-07a：仅同步 data_type: program 的文件
5. 仅同步 A 层发布资产；跳过所有 K 层事项数据与库外运行材料

**输出**：客户端文件已更新

### 阶段3：Git 推送

**输入**：已同步的客户端

**步骤**：
1. git -C {客户端路径} add -A
2. git -C {客户端路径} status —— 展示变更
3. 用户确认后：git commit -m "sync: {变更摘要}"
4. git -C {客户端路径} push origin master
5. 验证 push 成功

**输出**：Git 远程仓库已更新

### 阶段4：模拟克隆验证

**输入**：Git 远程仓库 URL

**步骤**：
1. 创建临时目录 {tmp}/logan-test-{timestamp}
2. git clone {remote_url} {tmp}/logan-test-{timestamp}
3. 对比克隆实例 Manifest 与服务端 Manifest —— 确认版本一致
4. 抽查 3+ 变更文件可正常打开，编码合规（UTF-8 BOM）
5. 抽查中文内容无乱码
6. 验证通过 → 清理临时目录
7. 验证失败 → 保留临时目录供排查，标记部署失败

**输出**：验证通过/失败

### 阶段5：生成部署报告

**输入**：全部阶段的执行结果

**输出**：
`yaml
deploy_id: {timestamp}
service_version: {服务端版本}
client_version: {客户端版本}
files_synced: {数量}
git_commit: {commit hash}
clone_verified: true/false
duration: {耗时}
errors: []
`

报告写入 LOGAN_RUNTIME_ROOT/active/LOGAN_RUNTIME_ROOT/active/记录/。

---

## 四、配置

| 配置项 | 默认值 | 说明 |
|--------|------|------|
| 客户端路径 | D:\知识库\logan-nanhu | 客户端本地仓库路径 |
| GitHub 外部贡献仓 | https://github.com/loganhk/lg-gh-hk.git | Mike 提交候选分支与固定 commit SHA；不直接发布 |
| GitHub 公开发布仓 | https://github.com/logansys/lg-gh.git | `logansys` 审核整合后的正式来源 `publish/a-layer` |
| 旧私有协作仓 | logansys/lg-gh-p / loganos/lg-ge-p | 退出 Mike 日常入口；权限保留待主人另行处置 |
| Gitee 公开发布仓 | https://gitee.com/loganos/lg-ge.git | 与 GitHub 同提交、tag、ZIP、SHA-256 |
| 临时目录 | $env:TEMP\logan-deploy | 模拟克隆的临时目录 |
| 自动推送 | false | 是否跳过用户确认直接推送 |

---

## 变更记录

- v1.06 (2026-11-30): 外部贡献来源改为 `loganhk/lg-gh-hk`，只有 `logansys` 审核整合后的内容进入官方公开仓；旧私有仓退出日常入口。
- v1.05 (2026-11-30): 同步部署来源更新为仓库分离模式。
- v1.04 (2026-11-24): 服务端同步部署改为 GitHub 官方仓库，Gitee 仅作一致性镜像；双发布节点按同一提交和制品协作。
- v1.03 (2026-11-19): 同步范围收敛为 A 层发布资产；触发条件、过滤规则与 Skill 位置不再引用退役层。
- v1.02 (2026-11-17): U-运行层退役，现行运行证据路径重接到 Logan 外置运行面；历史变更记录不改写。
- v1.01 (2026-08-10 20:58): 元数据迁移——skill_id 对齐 BZ167-版本管理标准-服务端同步部署skill 目录编号。
- v1.0 (2026-07-21 14:33): 创建。五阶段全流程——变更扫描→同步→推送→模拟验证→报告。服务端专用。
