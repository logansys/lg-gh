---
title: "Logan 反馈草稿参考"
id: "bz179-code-hosting-feedback"
type: "能力参考"
status: "current"
version: "1.00"
created: "2026-11-22 23:11"
owner: "主人"
layer: "A"
std_scope: "global"
tags: ["反馈", "Bug", "需求", "参考"]
---

# Logan 反馈草稿参考

## 类型

| 类型 | 使用场景 |
|---|---|
| `bug` | 可复现异常、错误输出、配置或升级失败 |
| `feature` | 新能力、体验改进、标准缺口 |
| `skill-feedback` | Skill 部署、使用、运行问题 |
| `upgrade` | 标准、Skill 或架构升级建议 |

## 必填字段

- Logan 版本与 Manifest；
- A 层包版本/tag；
- 操作系统、PowerShell、AI 工具；
- 受影响的稳定对象和路径；
- 预期行为；
- 实际行为；
- 复现步骤；
- 最小证据；
- 影响与阻塞程度；
- 已尝试的安全绕行。

## 安全

不提交：

- Token、Cookie、密码、私钥；
- 完整 K 层业务材料；
- 完整会话或无关日志；
- 未脱敏个人信息；
- 可直接利用的攻击细节（P0 先走私密反馈通道）。

## 邮件映射

邮件主题前缀使用 `[bug]`、`[feature]`、`[skill-feedback]` 或 `[upgrade]`。收件地址从 BZ185 和当前实例受保护配置解析，不在草稿中写死。

## 变更记录

- v1.00 (2026-11-22 23:11): 建立反馈类型、必填字段、安全边界和邮件映射。
