---
title: "GitHub/Gitee 主流场景矩阵"
id: "github-gitee-scenario-matrix"
type: "能力方案"
status: "current"
version: "1.00"
created: "2026-11-22 23:01"
owner: "主人"
layer: "A"
std_scope: "global"
tags: ["场景矩阵", "GitHub", "Gitee"]
---

# GitHub/Gitee 主流场景矩阵

| 场景 | GitHub | Gitee | Logan 选择 |
|---|---|---|---|
| 认证 | `gh auth login` 或 PAT | PAT；无官方必需 CLI，Git + API | 2FA MUST 用 PAT |
| 克隆 | `git clone` / `gh repo clone` | `git clone` | 先看网络与仓库可达性 |
| fork | `gh repo fork` / 页面 | 页面 fork + Git | 无写权限时 |
| 分支 | `git switch -c` / `gh` | `git switch -c` | 统一使用 Git |
| PR | `gh pr create` / Web | Web/API | 内容走 PR，邮件做通知 |
| Issue | `gh issue create` / Web | Web/API | 只使用已登记仓库并取得授权 |
| Release | `gh release` / REST | Release 页面/API | 下载后强制验证 SHA-256 |
| 镜像对账 | remote URL + commit SHA | remote URL + commit SHA | 版本/tag/哈希三对齐 |

## 1. 首次获取

1. 确定平台、仓库、目标分支/tag 和目标目录。
2. 检查目录是否为空；不覆盖已有内容。
3. Clone 或下载 Release。
4. 检查远端、分支、tag、提交和文件清单。

## 2. 日常同步

1. `git status --porcelain`；
2. `git fetch`；
3. 比较 ahead/behind；
4. 工作区干净且用户要求更新时，才允许 `pull --ff-only`；
5. 冲突或本地改动时只报告，不自动清理。

## 3. 贡献变更

1. 创建短生命周期分支；
2. 小步提交，提交信息遵循 BZ179；
3. 运行与变更风险相称的测试；
4. 创建 PR，写目标、变更、验证、回滚；
5. 评审通过后合并；合并后删除临时分支。

## 4. 无写权限

- GitHub：fork + PR；
- Gitee：fork + PR；
- 无令牌/无仓库成员权限：生成 patch 或结构化邮件；
- 不得索要或收集他人账号密码。

## 5. Release 下载

- 使用 `doctor` 确认 Git 和网络；
- 使用 `download-release` 选择资产；
- 同目录有 `.sha256` 时必须核对；
- 解压前扫描禁止路径；
- 不自动执行下载脚本。

## 6. 平台故障

| 故障 | 处理 |
|---|---|
| Gitee 不可达 | 尝试 GitHub 镜像或离线包 |
| GitHub 不可达 | 尝试 Gitee 或离线包 |
| API 403 | 判定出口/认证/限频，避免盲重试 |
| 2FA 密码被拒 | 改用 PAT |
| Release 资产缺失 | 回退源码 tag 或其他已登记通道 |

## 变更记录

- v1.00 (2026-11-22 23:11): 建立 GitHub/Gitee 主流场景矩阵和故障回退规则。
