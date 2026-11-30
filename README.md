# Logan v1.2.3-rc.2

Logan 是一个以标准、Skill 和本地事项数据为核心的 AI 工作系统。发布面只包含可分发资产和客户端初始化器；K 层用户数据与真实根 `AGENTS.md` 均在客户端本地生成。

## 当前版本

- Release：`v1.2.3-rc.2`
- 来源 Manifest：`8.03`
- 客户端同步索引：`1.153`
- 结构契约：`1.11`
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

Gitee 发布仓库公开可读；GitHub 当前为私有镜像仓库。读取与写入权限均由仓库所有者在平台侧分配，不在发布包或文档中保存 Token。

本版补全 macOS 升级兼容：安装、结构初始化、事务快照和验收脚本不再无保护调用 Windows 专用路径或 `robocopy`；同时建立 GitHub 镜像发布与 Windows/macOS 交叉验收流程。安装器 `1.04` 修复 Unix 点文件读取，包清单中的 `.gitattributes` 等文件使用 `Get-Item -Force` 校验。

客户端不绑定单一 AI 产品。Codex、Claude、ChatGPT、QClaw、OpenClaw 或其他能够安全读写 Logan、调用批准脚本并完成验收的 AI 工具均可使用；Codex 只是已验证适配示例。

## 发布原则

- 只发布 A 层标准、模板、Skill、脚本和结构契约。
- K 层用户数据、真实根 `AGENTS.md`、会话、日志、密钥与本机配置不进入发布仓库。
- 历史版本、草稿、回收站、待归档和包源目录不得进入发布包。
- 每个正式版本使用独立 tag 和不可变发布包。
