---
title: "GitHub/Gitee 场景参考"
id: "bz179-code-hosting-scenarios"
type: "能力参考"
status: "current"
version: "1.04"
created: "2026-11-22 23:11"
owner: "主人"
layer: "A"
std_scope: "global"
tags: ["GitHub", "Gitee", "场景", "参考"]
---

# GitHub/Gitee 场景参考

## 平台对照

| 操作 | GitHub | Gitee |
|---|---|---|
| 登录 | `gh auth login` / PAT | PAT；Git 使用凭据管理器或临时安全注入 |
| 克隆 | `git clone`、`gh repo clone` | `git clone` |
| fork | `gh repo fork` 或网页 | 网页 fork |
| PR | `gh pr create` 或网页/API | 网页/API |
| Issue | `gh issue create` 或网页/API | 网页/API |
| Release 发布 | `publish-release`（内部调用 `gh release create`） | 网页/API 或独立受控脚本 |
| Release 下载 | `gh release view/download` 或 REST | 网页/API |

不要依赖不存在的统一 CLI。Git 是共同底层，平台 API 只用于 Release 查询和特定自动化。

## 分支命名

- `fix/<scope>-<description>`
- `feat/<scope>-<description>`
- `docs/<scope>-<description>`
- `client/<client-id>/upgrade/<date>-<description>`

分支应短生命周期，合并后删除。

## PR 最小内容

1. 目标与关联问题；
2. 变更摘要；
3. 影响对象；
4. 验证命令和结果；
5. 风险与回滚；
6. 凭据、隐私和发布面检查。

## 冲突处理

- 先 `git status` 和 `git diff`；
- 不自动 `reset --hard`、`clean -fdx` 或覆盖用户改动；
- 冲突内容涉及业务数据时由用户确认；
- 解决后重新运行测试和发布门禁。

## Release 下载

- 指定 tag 或 latest；
- 资产正则必须唯一；
- 优先下载 `.sha256`；
- 计算 SHA-256；
- 只在哈希通过后交给安装/解压流程；
- 记录最终 URL、字节数和哈希。

## Release 发布

- 只对已存在 tag 发布；使用 `--verify-tag`，不自动创建 tag；
- 使用单动作 `publish-release` 一次完成创建、资产上传和回读；
- 资产文件名使用 ASCII 安全字符；避免 `gh` 自动改写中文或特殊字符；
- 默认拒绝已有 Release；幂等模式不覆盖同名资产，只允许核验或补齐缺失资产；
- 执行前先用 `-DryRun` 验证仓库、tag、资产和冲突；
- 模型只接收紧凑 JSON；完整命令输出留在进程内，不写入上下文；
- 发布后必须回读 release URL、draft/prerelease 状态、资产数量和资产大小。

## 网络故障

- 先区分认证失败、限频、403、DNS/TLS 和超时；
- GitHub 外部贡献仓 `loganhk/lg-gh-hk` 承接受控候选，`logansys` 按固定 SHA 审核后发布到 GitHub `logansys/lg-gh`；Gitee `loganos/lg-ge` 作一致性镜像；旧仓仅作迁移期兼容；
- Release 不可用时使用源码 tag 或离线包；
- 不通过重复盲目重试触发封禁。

## 变更记录

- v1.04 (2026-12-04): 增加单动作 Release 发布约束和回读要求。
- v1.03 (2026-11-30): 平台参考改为 Mike 自有贡献仓、`logansys` 审核和官方公开仓发布链路。
- v1.02 (2026-11-30): 平台参考更新为候选与发布仓库分离模型。
- v1.01 (2026-11-24): 明确 GitHub 官方来源与 Gitee 一致性镜像，不再将双平台表述为无主次的互备。

- v1.00 (2026-11-22 23:11): 建立平台差异、分支、PR、冲突、Release 和网络故障参考。
