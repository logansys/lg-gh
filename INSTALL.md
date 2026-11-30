# Logan v1.2.3-rc.2 安装说明

## 支持环境

- Windows：已通过现有自动化与隔离安装验证。
- macOS/Linux：需要 PowerShell 7；本候选已修复 Unix 点文件读取和 Windows 专用复制、路径缺陷，必须由 Mac 实机完成安装、升级、回滚和资产哈希验收。
- AI 工具：不要求使用 Codex 或其他特定产品；任何能够安全访问 Logan 文件、调用批准脚本并完成验收的 AI 工具均可。

## Windows 安装

1. 安装 Obsidian，并准备任一能够读取/写入 Logan、调用批准脚本并完成验收的 AI 工具；Codex、Claude、ChatGPT 等均可作为执行器，Codex 不是前置条件。
2. 将发布包解压到 Logan 根目录之外，例如：

```text
D:\知识库\Logan-v1.2.3-rc.2
```

3. 在 PowerShell 7 中执行：

```powershell
pwsh -NoProfile -File "D:\知识库\Logan-v1.2.3-rc.2\bootstrap\Install-LoganClient.ps1" -LoganRoot "D:\知识库\logan"
```

4. 安装器会：

   - 校验包根结构、Manifest、同步索引、包清单和 artifact hash。
   - 检查目标目录是否为空。
   - 复制 A 层。
   - 以包内 `A-标准层` 作为 `BootstrapSource`，确认客户端 A 层逐文件一致后建立当前版本 SHA-256 基线。
   - 生成客户端根 `AGENTS.md`。
   - 创建 K 层空骨架、`runtime_management` 事项和绑定。
   - 以正式 tag 检查账本、Manifest、文件集合和逐文件 SHA-256，并执行一键验收。

5. 将 `D:\知识库\logan` 作为 Obsidian vault 打开。
6. 用当前 AI 工具自身的官方入口配置模型和 Provider；Codex 仅是示例。

## macOS 安装

```bash
brew install --cask powershell
shasum -a 256 Logan-v1.2.3-rc.2.zip
unzip Logan-v1.2.3-rc.2.zip -d "$HOME/知识库/Logan-v1.2.3-rc.2"
cd "$HOME/知识库/Logan-v1.2.3-rc.2"
bash ./bootstrap/Install-LoganClient.sh -LoganRoot "$HOME/知识库/logan" -AITool generic
```

目标目录必须为空；已有客户端走升级事务。私有 GitHub 仓库需要平台侧协作者权限，不得在聊天或文档中传递明文 Token。

## 验收标准

- Logan 根目录包含 `A-标准层/`、`K-事项层/`、`AGENTS.md`。
- K30 下直接是 SX 事项目录，不存在事项区。
- 根 `AGENTS.md` 不再包含“待适配”提示。
- 当前账本为 `valid_current`，release tag、Manifest、文件集合和 SHA-256 一致。
- 一键验收返回 `FAIL=0`、`WARN=0`。
- A 层历史版本目录为 0。

## 安全边界

- 安装器不删除目标目录中已有内容。
- 目标目录已有数据时停止，需人工确认迁移方式。
- 不复制服务端 K 层业务数据、会话、日志、密钥或本机配置。
- 不修改客户端已有邮箱配置。
