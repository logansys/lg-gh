# Logan v1.2.3-rc.3

Logan 是一个以标准、Skill 和本地事项数据为核心的 AI 工作系统。发布面只包含可分发资产和客户端初始化器；K 层用户数据与真实根 `AGENTS.md` 均在客户端本地生成。

## 当前版本

- Release：`v1.2.3-rc.3`
- 来源 Manifest：`8.18`
- 客户端同步索引：`1.165`
- 结构契约：`1.13`
- 事项架构：K30 直接平铺，无事项区

## 安装

推荐阅读 [INSTALL.md](INSTALL.md)。

最小步骤：

1. 将发布包解压到 Logan 根目录之外。
2. 在包根运行：

```powershell
pwsh -NoProfile -File .\bootstrap\Install-LoganClient.ps1
```

macOS/Linux 先安装 PowerShell 7，再运行：

```bash
bash ./bootstrap/Install-LoganClient.sh -LoganRoot "$HOME/知识库/logan" -AITool generic
```

3. 安装器会验证包、复制 A 层，并用包内 A 层证明当前文件集合后建立 SHA-256 基线；随后生成客户端根 `AGENTS.md`、创建 K 层空骨架并以正式 tag 执行一键验收。

## 发布架构

- GitHub 外部贡献仓：`loganhk/lg-gh-hk`，Mike 提交候选分支和固定 commit SHA。
- GitHub 公开发布仓：`logansys/lg-gh`，只接收 `logansys` 审核整合后的正式版本、tag 和 Release。
- Gitee 公开发布仓：`loganos/lg-ge`，使用与 GitHub 相同的提交、tag、ZIP 和 SHA-256。
- 旧私有协作仓 `logansys/lg-gh-p` / `loganos/lg-ge-p` 退出 Mike 日常入口，权限保留待主人另行处置。
- 旧仓 `logansys/loganos` 与 `loganos/logan` 仅作为迁移期兼容通道。

客户端应只读取公开发布仓的正式 tag/Release。外部贡献仓和旧私有协作仓不得配置为客户端升级来源。

## 本版变化

- Mike 的候选入口改为 `loganhk/lg-gh-hk`，审核固定 commit SHA，`logansys` 整合后再发布到 `logansys/lg-gh`。
- GitHub/Gitee 外部贡献、审核、正式发布和客户端下载边界统一写入 A 层标准、Skill 和客户端说明。
- BZ223 YAML 元数据资产按治理能力包重排，schema、词表、脚本和字段登记统一收口。
- BZ124 补入短口令触发规则和评审证据，BZ179 补入远端名称运行时解析。
- 客户端安装、升级与验收脚本保留 macOS 点文件兼容修复。
- 修复 BZ135 版本记录格式、BZ101/BZ117 跨实例示例、BZ229 测试夹具和 A 层引用门禁问题。
- Manifest `8.18`、客户端同步索引 `1.165` 和结构契约重新计算。

## 发布原则

- 只发布 A 层标准、模板、Skill、脚本和结构契约。
- K 层用户数据、真实根 `AGENTS.md`、会话、日志、密钥与本机配置不进入发布仓库。
- 历史版本、草稿、回收站、待归档和包源目录不得进入发布包。
- 每个正式版本使用独立 tag 和不可变发布包。
