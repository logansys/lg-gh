# Logan v1.2.3-rc.3 安装说明

## 支持环境

- Windows：通过现有自动化与隔离安装验证。
- macOS/Linux：需要 PowerShell 7；本候选保留 Unix 点文件读取和 Windows 专用复制、路径缺陷的修复。
- AI 工具：不要求使用 Codex 或其他特定产品；任何能够安全访问 Logan 文件、调用批准脚本并完成验收的 AI 工具均可使用。

## Windows 安装

1. 安装 Obsidian，并准备任一能够读取/写入 Logan、调用批准脚本并完成验收的 AI 工具。
2. 将公开发布仓中的 `Logan-v1.2.3-rc.3.zip` 解压到 Logan 根目录之外，例如：

```text
D:\知识库\Logan-v1.2.3-rc.3
```

3. 在 PowerShell 7 中执行：

```powershell
pwsh -NoProfile -File "D:\知识库\Logan-v1.2.3-rc.3\bootstrap\Install-LoganClient.ps1" -LoganRoot "D:\知识库\logan"
```

4. 安装器会校验包根结构、Manifest、同步索引、包清单和 artifact hash，再复制 A 层并建立当前版本 SHA-256 基线。
5. 将目标目录作为 Obsidian vault 打开，并用当前 AI 工具自身的官方入口配置模型和 Provider。

## macOS 安装

```bash
brew install --cask powershell
shasum -a 256 Logan-v1.2.3-rc.3.zip
unzip Logan-v1.2.3-rc.3.zip -d "$HOME/知识库/Logan-v1.2.3-rc.3"
cd "$HOME/知识库/Logan-v1.2.3-rc.3"
bash ./bootstrap/Install-LoganClient.sh -LoganRoot "$HOME/知识库/logan" -AITool generic
```

目标目录必须为空；已有客户端走升级事务。

## 发布来源

- GitHub 公开发布仓：https://github.com/logansys/lg-gh
- Gitee 公开发布仓：https://gitee.com/loganos/lg-ge
- Mike 的外部贡献仓为 https://github.com/loganhk/lg-gh-hk；旧私有协作仓退出日常入口。
- 外部贡献仓只用于候选审核，不作为安装或升级来源。

## 验收标准

- Logan 根目录包含 `A-标准层/`、`K-事项层/`、`AGENTS.md`。
- K30 下直接是 SX 事项目录，不存在事项区。
- 当前账本为 `valid_current`，release tag、Manifest、文件集合和 SHA-256 一致。
- 一键验收返回 `FAIL=0`、`WARN=0`。
- A 层历史版本目录为 0。

## 安全边界

- 安装器不删除目标目录中已有内容。
- 目标目录已有数据时停止，需人工确认迁移方式。
- 不复制服务端 K 层业务数据、会话、日志、密钥或本机配置。
- 不修改客户端已有邮箱配置。
