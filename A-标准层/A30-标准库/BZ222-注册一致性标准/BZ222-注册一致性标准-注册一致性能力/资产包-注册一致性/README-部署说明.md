---
title: "注册一致性资产包-部署说明"
id: BZ222-registry-consistency-asset-pack
type: 部署说明
status: current
version: "1.05"
created: "2026-09-23 23:40"
updated: "2026-11-22 01:01"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
parent_standard: "BZ222-注册一致性标准"
lifecycle: 长期有效
---

# 注册一致性资产包 — 部署说明

> 本资产包实现 [[BZ222-注册一致性标准]] 的 M1 派生 / M2 门禁 / M3 对账 / T1 修复。早期 H20 样板已退出 Logan；当前调用 MUST 显式传入 AI 工具原生会话源或 K20 adapter 解析结果，并保持只读。

| 文件 | 用途 |
|---|---|
| `Sync-SessionRegistry.ps1` | 生成 / 校验 / 修复会话注册表（M1+M2+M3+T1） |
| `Remove-DuplicateSessionNotes.ps1` | 重复会话笔记清理（T1 的"重复处理"工具，默认 DryRun，`-Apply` 才移动，只移不删） |

## 一、部署要求

- PowerShell 7（`pwsh`）；无第三方依赖；
- `-LibraryRoot` 与 `-RegistryPath` 均必填，且不得指向 `H-会话层`；脚本不再从 Logan 根自动推断。

## 二、常用命令

```powershell
# 1) 每日对账 / 流程收尾断言（只读，不写盘）
pwsh -File Sync-SessionRegistry.ps1 -Check

# 2) 补登记并写回（写前恢复副本放系统临时目录 LoganSessionRegistryTransactions/）
pwsh -File Sync-SessionRegistry.ps1 -Fix

# 3) 出对账摘要（落 K runtime_management；上下文只注入一行摘要）
pwsh -File Sync-SessionRegistry.ps1 -Check -ReportPath "<runtime_management>/active/记录/注册一致性/注册一致性-YYYYMMDD.json"

# 4) 重复笔记清理：先 DryRun 出清单，确认后 Apply（移入 H98-回收站，可回滚）
pwsh -File Remove-DuplicateSessionNotes.ps1 -DryRun
pwsh -File Remove-DuplicateSessionNotes.ps1 -Apply
```

## 三、输出与判定

```
产物笔记=N 唯一会话=N 重复文件=N 登记行=N 孤儿登记=N 未登记(修复前)=N
断言①产物⊆注册表=… ②注册表⊆产物=… ③无重复键=… → 结论=PASS|FAIL
注册表变更=有|无 写回=已写|未写
```

- 退出码：`0` = 三项断言全过；`1` = 存在差异（对账时可据此触发告警）。
- `-Check` 永不写盘；`-Fix` 仅在表体变化时写盘（并备份）。

## 四、验证记录（2026-09-23）

| 验证项 | 结果 |
|---|---|
| 覆盖率 | 229 = 229（Codex 221 + WorkBuddy 8），未登记 0 |
| 重复键 | 0（清理前 86，按规则 A 移回收站） |
| 幂等 | 复跑 `-Check` → 注册表变更 = 无 |
| 破坏后修复 | 人为删 1 行 → `-Fix` 自动补回并升版本、追加变更记录 |
| 孤儿检测 | 临时库只留 1 个产物 → 报 228 孤儿、断言② FAIL、`-Check` 未写盘 |
| 备份与回滚 | 每次写盘前备份；回收站批次含迁移清单与回滚说明 |

## 变更记录

- v1.05 (2026-11-30 22:08): 将 v1.04 变更记录归位到变更记录首项，修复发布门禁版本识别；部署说明不变。
- v1.03 (2026-11-22 01:01): 对账摘要改落 K `runtime_management`；会话源由 AI 原生目录与 K20 adapter 只读解析。
- v1.02 (2026-11-17): U-运行层退役，现行运行证据路径重接到 Logan 外置运行面；历史变更记录不改写。

- v1.01 (2026-11-06 02:27): 两个会话注册脚本改为显式参数优先、脚本路径自动发现实例根；移除服务端绝对路径默认值。
- v1.00 (2026-09-23 23:40): 随 BZ222 标准 A 层发布；记录部署要求、命令、判定口径与 6 项验证结果。

- v1.04 (2026-11-24): 更新注册表生成器的库外事务副本说明。
