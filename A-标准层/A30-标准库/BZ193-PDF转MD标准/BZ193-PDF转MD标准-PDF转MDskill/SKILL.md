---
skill_id: BZ193-PDF转MD标准-PDF转MDskill-PDF转MD-Skill
name: "PDF转MD"
name_zh: "PDF转Markdown"
version: "1.02"
contract_version: "1.0"
level: L3
status: stable
owner: "主人"
description: "按 BZ193-PDF转MD标准 执行 PDF→Markdown 转换——自动选工具（Marker/MinerU/MarkItDown）、执行转换、质量评估、编码校验。"
use_when: "用户要求转换 PDF 文档为 Markdown 时自动触发；K 事项收件或 K02 草稿收件中的 PDF 需入库时触发"
not_when: "PDF 仅需阅读不转换；已有其他工具链处理 PDF 的场景"
depends_on: ["BZ193-PDF转MD标准"]
tags: [基础能力, logan-core, pdf, markdown, conversion, document, 文档转换, 数据管线]
created: "2026-07-21 14:13"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
---

# SK121-PDF转MD — PDF 转 Markdown 自动化

> **定位**：[[A-标准层/A30-标准库/BZ193-PDF转MD标准/BZ193-PDF转MD标准|BZ193-PDF转MD标准]] 的运行载体。自动选择最优工具执行 PDF→MD 转换，确保质量达标。
> **关系**：BZ193 定义质量底线和强制约束（MUST），本 Skill 是标准的执行工具。不同 AI 工具可有各自的 PDF转MD Skill，但均须遵守 BZ193 质量要求。
> **标签**：基础能力——Logan 数据管线核心能力，建议所有客户端启用。

---

## 一、触发

| 触发方式 | 行为 |
|---------|------|
| 用户说"把这个PDF转成MD" | 立即执行转换 |
| K 事项收件或 K02 草稿收件中的 PDF | 自动触发 → 转换后入库 |
| 用户说"PDF转换质量差" | 切换到备选工具重试 |

---

## 二、执行流程

+"`"+
触发
    ↓
① PDF类型评估
    ├── 学术论文/公式密集 → 选 Marker
    ├── 中文报告/复杂排版 → 选 MinerU
    ├── 通用文档/快速转换 → 选 MarkItDown
    └── 企业文档批处理 → 选 Docling
    ↓
② 环境检查——工具是否已安装？
    ├── 已安装 → 直接使用
    └── 未安装 → pip install → 测试验证
    ↓
③ 执行转换
    ├── BZ193 MUST-04：敏感PDF用本地工具
    └── 调用工具 CLI/Python API
    ↓
④ 质量检查——BZ193 MUST-06
    ├── 文本完整性
    ├── 结构保留（标题/列表/段落）
    ├── 表格准确性
    ├── 中文编码（无乱码）
    └── UTF-8 BOM（BZ193 MUST-01）
    ↓
⑤ 分级处理
    ├── A/B级 → 写入目标位置 + 追溯信息（BZ193 MUST-05）
    ├── C级 → 换工具重试 / 标记人工处理
    └── D级 → 标记无法自动转换
    ↓
⑥ 保留原始 PDF（BZ193 SHOULD-03）
+"`"+

---

## 三、模块

### 模块A：工具选择
- 职责：根据 PDF 类型自动选择最优工具
- 输入：PDF 文件路径
- 输出：工具名称 + 调用命令

### 模块B：转换执行
- 职责：调用选定工具执行转换
- 输入：PDF 路径 + 工具配置
- 输出：Markdown 原始文本

### 模块C：质量检查
- 职责：按 BZ193 六维度（文本/结构/表格/公式/编码/BOM）逐项检查
- 输入：转换结果 Markdown
- 输出：质量等级（A/B/C/D）

### 模块D：结果写入
- 职责：达标结果写入目标位置，附追溯信息
- 输入：Markdown + 质量等级 + 元数据
- 输出：文件路径

---

## 四、支持的转换工具

| 工具 | pip安装 | 适用场景 | 质量预期 |
|------|---------|---------|:--:|
| Marker | pip install marker-pdf | 学术论文、书籍、公式 | ⭐⭐⭐⭐⭐ |
| MinerU | pip install magic-pdf | 中文报告、RAG | ⭐⭐⭐⭐⭐ |
| MarkItDown | pip install markitdown[all] | 通用文档、快速 | ⭐⭐⭐⭐ |
| Docling | pip install docling | 企业文档、批处理 | ⭐⭐⭐⭐ |
| Pandoc | 系统包管理器 | 纯文本 PDF | ⭐⭐⭐ |

---

## 变更记录
- v1.02 (2026-11-19): 触发条件改接 K 事项与 K02 收件，不再引用旧输入层。
- v1.01 (2026-08-10 20:58): 元数据迁移——skill_id 对齐 BZ193-PDF转MD标准-PDF转MDskill 目录编号。
- v1.0 (2026-07-21 14:13): 从 B10-PDF转MD能力方案升级为正式 Skill。引用 BZ193 规范。基础能力标签。
