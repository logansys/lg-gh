---
title: "镜像发布与跨平台验证"
id: bz179-mirror-validation
type: "参考说明"
status: current
version: "1.00"
created: "2026-11-24 10:09"
owner: "主人"
related_standards: ["BZ179-Git标准", "BZ167-版本管理标准"]
---

# 镜像发布与跨平台验证

适用于同一 Logan 版本需要同时发布到 Gitee/GitHub，并由另一操作系统上的辅助节点完成实机验证的场景。

## 角色

| 角色 | 职责 |
|---|---|
| 权威服务端 | 冻结提交、tag、Manifest、同步索引、发布包与 SHA-256；最终判定 |
| 辅助发布节点 | 经授权推送同一冻结提交、创建同一 tag/Release，并在本机完成安装、升级、回滚试验 |
| 交叉验收节点 | 从辅助发布节点的渠道重新下载同一资产，在隔离目录复验哈希、结构、安装和升级 |

辅助节点不是新的权威源。任何差异都必须回到权威服务端形成新的候选版本。

## 发布前清单

1. 记录来源仓库、提交 SHA、tag 名和 tag 对象 SHA；
2. 记录 Release 文件名、字节数和 SHA-256；
3. 记录 Manifest、客户端同步索引和包根门禁结果；
4. 确认辅助节点拥有目标仓库的写权限；不得通过聊天传递明文 Token；
5. 确认辅助节点安装 Git 与 PowerShell 7（macOS 可用 Homebrew）。

## 辅助节点验证

辅助节点必须从正式 tag/Release 获取资产，不得从工作区重新打包。至少执行：

1. 校验 Release 资产 SHA-256；
2. 解压到空目录并检查包根；
3. 在目标目录外执行安装或升级；
4. 运行一键验收和失败回滚；
5. 写入结构化结果，不包含 Token、Cookie、密码或业务内容。

建议结果字段：

```json
{
  "provider": "github",
  "repository": "owner/repo",
  "tag": "vX.Y.Z",
  "commit": "full-sha",
  "asset": {"name": "Logan-vX.Y.Z.zip", "bytes": 0, "sha256": "hex"},
  "host": {"os": "macOS", "arch": "arm64", "pwsh": "7.x", "git": "2.x"},
  "install": {"status": "passed", "root": "outside-logan-root"},
  "upgrade": {"status": "passed", "from_tag": "vA.B.C", "to_tag": "vX.Y.Z"},
  "rollback": {"status": "passed-or-not-tested"},
  "acceptance": {"status": "OK", "fail": 0, "warn": 0},
  "notes": []
}
```

## 发起端交叉验收

辅助节点回传后，发起端 MUST：

1. 从辅助平台重新读取分支、tag、Release ID 和资产哈希；
2. 重新下载资产并比对冻结 SHA-256；
3. 在隔离目录执行安装或升级验收；
4. 对比 Manifest、同步索引、文件集合和账本状态；
5. 双端均通过后才可标记 `verified`。

## 停止条件

- 两端提交树或 tag 不一致；
- Release 资产被重新生成或 SHA-256 不同；
- 辅助节点无法提供写权限，或要求共享明文凭据；
- 本机验收通过但交叉下载失败；
- 任一端出现无法解释的 A 层冲突或安装失败。
