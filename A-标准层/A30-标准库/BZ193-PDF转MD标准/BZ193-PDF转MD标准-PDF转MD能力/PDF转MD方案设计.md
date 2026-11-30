---
title: "PDF转MD方案设计"
id: nl102-PDF转MD方案设计
type: 能力方案
constraint: 低
status: current
version: "1.07"
created: "2026-07-21 16:05"
updated: "2026-08-10 21:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ193-PDF转MD标准"]
depended_by: ["BZ193-PDF转MD标准-PDF转MDskill"]
lifecycle: 长期有效
---

# PDF转MD方案设计

> **定位**：将 PDF 文档转换为结构化 Markdown。
> **关联 Skill**：[[A-标准层/A30-标准库/BZ193-PDF转MD标准/BZ193-PDF转MD标准-PDF转MDskill/SKILL|BZ193-PDF转MD标准-PDF转MDskill]]
> **参考标准**：[[A-标准层/A30-标准库/BZ193-PDF转MD标准/BZ193-PDF转MD标准|BZ193-PDF转MD标准]]

---

## 〇、调研来源

**调研方式**：Codex 内置浏览器搜索
**调研时间**：2026-07-21
**搜索关键词**：`pdf to markdown conversion tools 2025 best open source`
**参考文章**：
- [Best Open Source PDF to Markdown Tools (2026): Marker vs …](https://jimmysong.io/blog/pdf-to-markdown-open-source-deep-dive/)
- [PDF to Markdown: 5 Proven Conversion Methods (2026)](https://macmdviewer.com/blog/pdf-to-markdown-converter)

---

## 一、问题定义

**输入**：PDF 文件（学术论文、技术报告、扫描件）
**输出**：结构化 Markdown（含标题层级、表格、公式、图片引用）
**核心约束**：
- 保留原文结构（标题层级、段落边界）
- 表格正确转换
- 图片提取 + 本地引用
- 中文 PDF 支持
- 扫描件 OCR 处理

---

## 二、候选方案

| 方案 | 原理 | 安装 | 特点 |
|------|------|------|------|
| Marker | 深度学习模型（Surya系列） | pip install marker-pdf | 专为学术PDF设计，输出Markdown |
| MinerU | 多模型融合高保真解析 | pip install magic-pdf | 公式/表格/图片全保留，中文优 |
| MarkItDown | 多格式转换+插件扩展 | pip install markitdown | 支持PDF/Word/PPT/Excel/图片 |
| Pandoc | 文档转换瑞士军刀 | 系统安装 pandoc | 需先转中间格式再转MD |
| GROBID | 学术PDF结构化提取 | Docker/Java | 提取标题/作者/引用元数据 |
| pdf2md | Node.js 轻量CLI | npm install pdf2md | 适合批量处理和Web集成 |
| PyMuPDF + 自建管道 | 逐页解析+规则重组 | pip install pymupdf | 灵活度高，开发成本高 |

---

## 三、方案对比

| 维度 | Marker | MinerU | MarkItDown | Pandoc | pdf2md |
|------|:--:|:--:|:--:|:--:|:--:|
| 输出质量 | ⭐⭐⭐⭐⭐ | ⭐⭐⭐⭐⭐ | ⭐⭐⭐⭐ | ⭐⭐⭐ | ⭐⭐ |
| 表格支持 | ✅ 优秀 | ✅ 优秀 | ✅ 多格式 | ⚠️ 简单表格 | ❌ |
| 公式支持 | ✅ LaTeX | ✅ LaTeX+MathML | ⚠️ 基础 | ❌ | ❌ |
| 图片提取 | ✅ 自动 | ✅ 自动 | ✅ | ⚠️ 需参数 | ❌ |
| 中文支持 | ✅ | ✅ 优秀 | ✅ | ✅ | ❌ |
| 扫描件OCR | ✅ 内置 | ✅ 多模型 | ❌ | ❌ | ❌ |
| 安装复杂度 | 中（GPU推荐） | 中（GPU推荐） | 低 | 低 | 低 |
| 输出格式 | Markdown 原生 | Markdown 高保真 | Markdown | HTML→MD | Markdown |

---

## 四、推荐方案：Marker + MinerU 双主力 + Pandoc 兜底

**Marker 适用**：学术论文、英文PDF、快速批量处理

**MinerU 适用**：中文PDF、高保真排版要求、公式密集场景

**选型理由**：
1. Marker 是当前学术 PDF→MD 领域质量最高的开源方案，Surya OCR 对扫描件效果远超 Tesseract
2. MinerU 多模型融合架构，中文场景表现最优，公式/表格/图片全保留
3. 双主力覆盖中英文主流场景，Pandoc + MarkItDown 作为补充兜底
4. GROBID 偏元数据提取（作者/引用），正文转换能力弱，互补使用

---

## 五、方案设计

### 5.1 双引擎流程

```mermaid
flowchart TD
    A[PDF 输入] --> B{场景判断}
    B -->|中文/高保真| C[MinerU 引擎]
    B -->|学术/英文| D[Marker 引擎]
    C --> E[Markdown 输出]
    D --> E
    E --> F{质量检查}
    F -->|通过| G[最终输出]
    F -->|不达标| H[Pandoc/MarkItDown 降级]
    H --> G
```

### 5.2 Marker 流程

```
PDF → 预处理（语言检测、页面分析）
    → Surya OCR（扫描件）/ 直接提取（数字PDF）
    → 结构重组（标题层级、段落、表格、公式）
    → Markdown 输出 + 图片保存到 assets/
```

### 5.3 降级流程（Pandoc / MarkItDown）

```
主引擎输出质量不达标
    ↓
Pandoc: PDF → HTML → Markdown
MarkItDown: PDF → Markdown（多格式支持）
    ↓
后处理：表格格式化、图片路径修正
```

### 5.4 关键决策

- **GPU vs CPU**：Marker/MinerU 优先使用 GPU（NVIDIA CUDA），CPU 模式耗时 5-10 倍
- **公式处理**：保留 LaTeX 源码，Obsidian 通过 MathJax 渲染
- **图片引用**：统一保存到 `{文档名}_assets/`，Markdown 中相对路径引用

---

## 六、接入指南

### 6.1 方案一：Marker（学术/英文优先）

```bash
pip install marker-pdf
marker_single /path/to/input.pdf /path/to/output --output_format markdown
# 批量转换
marker /path/to/pdfs/ /path/to/output/ --workers 4
```

### 6.2 方案二：MinerU（中文/高保真优先）

```bash
pip install magic-pdf
magic-pdf -p /path/to/input.pdf -o /path/to/output
```

### 6.3 方案三：MarkItDown（多格式、轻量级）

```bash
pip install markitdown
markitdown /path/to/input.pdf -o /path/to/output.md
```

### 6.4 方案四：Pandoc 兜底

```bash
pandoc /path/to/input.pdf -o /path/to/output.md --extract-media=./assets
```

### 6.5 方案五：pdf2md（Node.js 环境）

```bash
npm install -g pdf2md
pdf2md /path/to/input.pdf /path/to/output.md
```

关键配置：
- Marker: `--output_format markdown`、`--languages zh`、`--force_ocr`
- MinerU: 自动检测中文，无需额外语言配置

---

## 变更记录
- v1.07 (2026-08-10 21:58): 断链修复——引用路径更新至 A 层新结构与 A50-Skill 新编号。
- v1.06 (2026-08-10 20:58): 元数据迁移——id 对齐目录（nl102-PDF转MD方案设计）、domain 统一、状态升级为 current。
- v1.5 (2026-07-21 17:00): 中改。浏览器调研更新：新增 MinerU/MarkItDown/pdf2md 三大候选方案。推荐方案升级为 Marker+MinerU 双主力 + Pandoc 兜底。
- v1.0 (2026-07-21 16:05): 创建。推荐 Marker 主力 + Pandoc 兜底方案。
