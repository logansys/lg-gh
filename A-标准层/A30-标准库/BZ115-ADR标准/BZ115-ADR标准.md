---
title: "ADR标准"
id: BZ115-ADR标准
type: 标准规范
constraint: 最高
status: current
version: "0.03"
created: "2026-07-07 19:00"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ109-宪法标准"]
depended_by: [""]
lifecycle: 长期有效
---

# ADR标准

> **定位**：架构决策记录（Architecture Decision Record）的格式和流程。记录每一个重要的架构决策——为什么做、做了什么、还有什么选项没选。
> **由什么推导出**：BZ109-宪法标准 §10 规定演进必须有实验和对比 -> 需要记录决策过程，否则后人不知道为什么这样设计。

## 一、ADR 编号规则

格式：`ADR-{序号}-{简短标题}`

| 示例 | 说明 |
|------|------|
| ADR-0001-Skill-First | 第一个 ADR：为什么选 Skill First |
| ADR-0002-Remove-Application | 第二个 ADR：为什么取消 Application |
| ADR-0003-Resource-Model | 第三个 ADR：为什么 Resource 语义与物理分离 |

## 二、ADR 模板

```markdown
# ADR-{序号}: {标题}

- **状态**：proposed | accepted | deprecated | superseded
- **日期**：YYYY-MM-DD
- **决策者**：主人 / Agent 名
- **替代**：被哪个新 ADR 替代（superseded 时填写）

## 背景
[为什么需要做这个决策]

## 决策
[做了什么决策]

## 考虑的选项
| 选项 | 优点 | 缺点 | 结论 |
|------|------|------|------|
| A | ... | ... | 选中/放弃 |
| B | ... | ... | 放弃 |

## 后果
[这个决策带来的正面和负面影响]
```

## 三、ADR 存放位置

- 存放在对应域的标准文件夹中（如 A10-根本法/BZ115-ADR标准/）
- 或在 `A-标准层/ADR/` 统一管理（待建）

## 四、何时需要 ADR

| 场景 | 是否需要 ADR |
|------|:--:|
| 新增一级目录 | MUST |
| 取消或合并已有概念 | MUST |
| 修改元模型（新增 Entity） | MUST |
| 标准间的拆分或合并 | SHOULD |
| Skill 接口不兼容变更 | SHOULD |
| 命名规则调整 | MAY |

---

## 变更记录
- v0.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ115-ADR标准）、domain 统一为 A30-规范层、状态升级为 current。

- v0.1 (2026-07-07 18:00): 创建标准骨架。
- v0.2 (2026-07-07 10:24): 第一版。从旧标准提取并重构。
