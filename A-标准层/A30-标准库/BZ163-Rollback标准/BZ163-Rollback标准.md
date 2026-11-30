---
title: "Rollback标准"
id: BZ163-Rollback标准
type: 演进标准
constraint: 高
status: current
version: "0.04"
created: "2026-07-07 18:08"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ161-Upgrade标准", "BZ162-Migration标准"]
depended_by: []
lifecycle: 长期有效
---

# Rollback标准

> **定位**：定义Logan的回滚(Rollback)机制——当升级/迁移出现问题时如何安全回退。
> **回答**：什么情况触发回滚、回滚步骤是什么、回滚后怎么验证、怎么防止二次事故。
> **推导**：升级/迁移可能失败 > 需要安全网 > BZ163定义回滚标准。
> **关键关系**：上游BZ161(升级)+BZ162(迁移)，独立标准。
> **约束力**：高——所有升级/迁移必须有回滚方案。

---

## 一、概述

Rollback是Logan的"安全网"。每一次改动都应该有退路。

---

## 硬规则（MUST）

### MUST-01：回滚触发条件

以下任一情况触发回滚：
- 升级/迁移后验证未通过
- 发现导致数据不一致的bug
- 主人主动要求回退
- 关键功能(导航/标准/Skill)异常超过1小时

### MUST-02：回滚步骤

```
1. 确认回滚 → 记录回滚原因
2. 从备份恢复文件
3. 校验恢复后的完整性
4. 更新Registry/索引
5. 记录回滚日志
6. 事后复盘 → 生成复盘报告
```

### MUST-03：回滚日志

每次回滚MUST记录在LOGAN_RUNTIME_ROOT/active/回滚日志：
```yaml
rollback:
  id: "rb-{序号}"
  trigger_event: "{触发回滚的操作id}"
  reason: "{回滚原因}"
  restore_from: "{备份来源}"
  result: "success"|"partial"|"failed"
```

---


---

## 软规则（SHOULD）

**SHOULD-01**：回滚后SHOULD在24小时内完成复盘，分析根因并更新预防措施。

**SHOULD-02**：如果同一操作触发2次以上回滚，SHOULD暂停该操作方向，重新评估方案。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：MUST NOT在回滚失败后继续操作——先确保当前状态稳定，再尝试其他恢复方案。

**MUST-NOT-02**：MUST NOT删除回滚前的备份直到回滚验证通过满72小时。

## 变更记录
- v0.04 (2026-11-17): U-运行层退役，现行运行证据路径重接到 Logan 外置运行面；历史变更记录不改写。
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ163-Rollback标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:08): 创建标准骨架。
- v0.2 (2026-07-07 18:08): 4触发条件+6步回滚+日志格式。