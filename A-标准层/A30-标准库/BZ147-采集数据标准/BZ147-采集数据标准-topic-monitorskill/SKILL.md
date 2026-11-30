---
skill_id: BZ147-采集数据标准-topic-monitorskill-topic-monitor-Skill
name: "topic-monitor"
name_zh: "多源主题采集"
version: "3.08"
contract_version: "3.3"
level: L3
status: active
owner: "主人"
description: "多源多类型内容采集引擎——覆盖GitHub代码仓库、PubMed/ArXiv学术论文、Wikipedia百科词条、Web新闻资讯。统一BZ147模板输出，中文优先，空内容拒绝。支持定时+按需双模式。"
use_when: "用户说'采集'{主题}'/'更新采集'/'运行采集'时触发；每日定时任务触发"
not_when: "仅查询已有采集结果（只读）"
depends_on: ["BZ191-定时任务标准", "BZ147-采集数据标准", "BZ138-分级分类标准", "BZ117-目录架构标准-数据守卫skill"]
tags: [logan, collection, monitor, research, multi-source, template]
created: "2026-07-08 03:00"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
commander: logan-nh
---

# SK107-多源主题采集 v3.0

> **定位**：[[A-标准层/A30-标准库/BZ147-采集数据标准/BZ147-采集数据标准|BZ147-采集数据标准]] 的运行载体。多源多类型内容采集引擎——采集即素材，素材即可用。
> **v3.0 重大升级**：从单一 GitHub 采集 → 四大采集类型（代码/论文/百科/新闻），统一模板输出，空内容自动拒绝。

---

## 一、架构

```
topics.json          →  采集引擎  →  K02-草稿箱/收件/采集数据/{主题}/
  ├── config            ├── GitHub   Collector    按 BZ147 模板输出
  ├── sources           ├── PubMed   Collector    ├── {主题}-{序号}-GitHub-{repo}.md
  └── topics            ├── ArXiv    Collector    ├── {主题}-{序号}-PubMed-{id}.md
                        ├── Wikipedia Collector   ├── {主题}-{序号}-Wiki-{词条}.md
                        └── Web News Collector    └── {主题}-{序号}-News-{日期}-{标题}.md
```

---

## 二、源注册表（sources）

| 源ID | 名称 | 类型 | 搜索 | 内容 | 翻译 | 状态 |
|------|------|:--:|:--:|:--:|:--:|:--:|
| `github` | GitHub | code | ✅ | ✅ README | ✅ | 🟢 |
| `pubmed` | PubMed | academic | ✅ | ✅ Abstract | ✅ | 🟢 |
| `arxiv` | ArXiv | academic | ✅ | ✅ Abstract+PDF | ✅ | 🟢 |
| `wikipedia` | Wikipedia | encyclopedia | ✅ | ✅ 词条 | — | 🟢 |
| `web` | Web | news | ✅ IRW+搜狗 | ✅ HTML | ✅ | 🟢 含微信公众号（搜狗微信搜索） |
| `npm` | npm | code | ✅ | ❌ | — | 🟡 仅元数据 |
| `gitee` | Gitee | code | ❌ | ❌ | — | 🔴 |

### 源配置格式

```json
{
  "sources": {
    "github": {
      "name": "GitHub",
      "source_type": "code",
      "search_api": "https://api.github.com/search/repositories?q={query}&sort=stars&order=desc&per_page={per_page}",
      "content_api": "https://api.github.com/repos/{owner}/{repo}/readme",
      "rate_limit_ms": 1500,
      "enabled": true
    },
    "arxiv": {
      "name": "ArXiv",
      "source_type": "academic",
      "search_api": "http://export.arxiv.org/api/query?search_query=all:{query}&max_results={per_page}",
      "content_api": null,
      "rate_limit_ms": 3000,
      "enabled": true,
      "note": "XML返回，需解析摘要。英文关键词效果好"
    },
    "wikipedia": {
      "name": "Wikipedia",
      "source_type": "encyclopedia",
      "search_api": "https://{lang}.wikipedia.org/w/api.php?action=query&list=search&srsearch={query}&format=json&srlimit={per_page}",
      "content_api": "https://{lang}.wikipedia.org/w/api.php?action=query&prop=extracts&exintro=1&pageids={pageid}&format=json",
      "rate_limit_ms": 1000,
      "enabled": true
    }
  }
}
```

---

## 三、采集流程

```
触发（用户指令 / 定时任务）
    ↓
① 加载 topics.json → 读取主题配置
    ↓
② 遍历每个主题的 sources 列表
    ↓
③ 对每个 source → 调用对应 Collector:
    ├── Collector-GitHub:   搜索仓库 → 取 README → BZ147 code模板
    ├── Collector-PubMed:   搜索论文 → 取 Abstract → BZ147 academic模板
    ├── Collector-ArXiv:    搜索论文 → 解析XML摘要 → BZ147 academic模板
    ├── Collector-Wikipedia: 搜索词条 → 取摘要 → BZ147 encyclopedia模板
    ├── Collector-Web:      搜索关键词 → 抓取页面 → BZ147 news模板
    │   └── Sub: Collector-WeChat → 搜狗微信搜索 → 提取标题+摘要 → 可选抓取全文
    ↓
④ 匹配度评估（BZ147 MUST-01）:
    ├── high（≥3关键词命中 OR 语义高度相关）→ ✅ 保留
    ├── medium（1-2关键词命中）→ ⚠️ 保留但标注
    └── low（0命中）→ ❌ 丢弃，不凑数
    ↓
⑤ 品质检查（BZ147 MUST-02~04）:
    ├── 内容非空？ → 否则 ❌ 丢弃
    ├── 摘要≥50字符？ → 否则标记 content_quality: skeleton
    └── 英文内容 → 触发翻译模块补充中文
    ↓
⑥ 翻译模块（BZ147 MUST-02）:
    ├── language=en → 标题+摘要+简介 逐字段翻译
    ├── 原文保留 + 译文追加（不替换）
    └── 翻译失败 → 标记 translated:none，汇总通知主人
    ↓
⑦ 时效过滤（per-topic freshness）:
    ├── evergreen模式（心理疗愈）→ 不区分时间，经典永不过时
    └── timed模式（进化监测）→ 超过 max_age_months 自动降级或丢弃
    ↓
⑧ 排序：匹配度 > 语言(中文优先) > 时效
    ↓
⑨ 写入对应 K 事项资料附件；无法归属事项时写入 K02-草稿箱/收件 → 经 BZ117-目录架构标准-数据守卫skill 校验
    ↓
⑥ 生成采集汇总
```

---

## 四、品质检查规则（BZ147 强制）

| 检查项 | 规则 | 不通过处理 |
|--------|------|------|
| 空内容 | 正文/摘要 MUST 非空 | ❌ 丢弃，不写入文件 |
| 摘要长度 | ≥ 50 字符 | ⚠️ 标记 skeleton，仍写入 |
| 语言标注 | 非中文 MUST 标注 language | 自动追加翻译建议 |
| 链接有效 | source_url 非空 | ❌ 丢弃 |
| 去重 | 同 source_url 不重复采集 | 跳过 |

---

## 五、输出文件格式

严格遵循 [[A-标准层/A30-标准库/BZ147-采集数据标准/BZ147-采集数据标准|BZ147-采集数据标准]] 四类模板：

| 类型 | 模板 | 文件命名 |
|------|------|------|
| code | §3.1 代码仓库模板 | `{主题}-{序号}-GitHub-{repo}.md` |
| academic | §3.2 学术论文模板 | `{主题}-{序号}-{source}-{id}.md` |
| encyclopedia | §3.3 百科词条模板 | `{主题}-{序号}-Wiki-{词条}.md` |
| news | §3.4 新闻资讯模板 | `{主题}-{序号}-News-{日期}-{简称}.md` |

---

## 六、使用方式

```powershell
# 全部主题采集
.\run-monitor.ps1

# 单主题采集
.\run-monitor.ps1 -Topic "心理疗愈"

# 单源采集
.\run-monitor.ps1 -Topic "心理疗愈" -Source "arxiv"

# 预览模式（不保存）
.\run-monitor.ps1 -DryRun

# 生成汇总
.\run-monitor.ps1 -Summary
```

---

## 七、英文翻译模块

### 翻译范围

| 字段 | 采集后处理 |
|------|------|
| 标题 | 原文保留 → 追加 `> {中文译名}` |
| 摘要/Abstract | 原文保留在 `## 摘要 (原文)` → 追加 `## 摘要 (中文翻译)` |
| 简介/Description | 原文保留 → 追加中文翻译行 |
| 正文 | 暂不翻译，标记 `⚠️ 待翻译` |

### 翻译方式

1. 优先：Agent 内置翻译能力直接翻译（零外部依赖）
2. 降级：如不可用，标记 `translated: none`，汇总中列出待翻译清单

### 输出示例

```markdown
# Multidisciplinary research priorities for AI in mental health
> 人工智能在心理健康中的多学科研究优先级

## 摘要 (原文)
The use of artificial intelligence (AI) is anticipated to transform...

## 摘要 (中文翻译)
人工智能(AI)的使用预计将改变心理健康护理。然而，该领域的快速研究增长...

## 采集备注
- translated: partial（标题+摘要已翻译，正文待翻译）
```

---

## 八、与其他组件关系

| 组件 | 关系 |
|------|------|
| [[A-标准层/A30-标准库/BZ147-采集数据标准/BZ147-采集数据标准|BZ147-采集数据标准]] | 权威规则源——定义输出 Schema 和模板 |
| [[A-标准层/A30-标准库/BZ117-目录架构标准/BZ117-目录架构标准-数据守卫skill/SKILL|BZ117-目录架构标准-数据守卫skill]] | 文件写入守门 |
| BZ165-持续改进标准-持续进化skill | 采集失败自动归档障碍 |
| [[K-事项层/K02-草稿箱/README|K02-草稿箱/收件]] | 未绑定事项时的采集中转目标；已绑定事项写入对应 K 事项附件 |

---

## 九、不做什么

| 排除 | 原因 |
|------|------|
| 不自动翻译非中文内容 | 翻译由独立 Skill 处理 |
| 不审核内容是否符合主题 | 品质检查仅查格式，语义审核由独立 Skill 处理 |
| 不修改已采集文件 | 只追加新采集，不覆盖已有 |

---

## 变更记录
- v3.08 (2026-11-19): Z-临时层退役；采集根识别和无归属输出统一改接 K02-草稿箱/收件。
- v3.07 (2026-11-06 02:27): 采集脚本改为显式 `-Root` 或脚本路径向上发现实例根，移除 `$env:USERPROFILE\logan` 硬编码，支持客户端/验证库/跨平台实例隔离。
- v3.06 (2026-11-05): Q 层实体退役；采集 Skill 的剩余写入目标和参考链接改指 K 事项附件或 Z10。
- v3.05 (2026-11-05): 修复 B/F/Q/S 实体退役后的现行路径引用；历史变更记录不改写。
- v3.04 (2026-08-10 20:58): 元数据迁移——skill_id 对齐 BZ147-采集数据标准-topic-monitorskill 目录编号。

- v3.3 (2026-07-11 20:00): 输出路径从 Q16/Q17 改为 Q05-采集数据/{主题}/，一主题一文件夹。暂停主动采集（schedule: paused）。新增目录自动创建。`n- v3.2 (2026-07-10 14:50): 新增微信公众号采集（搜狗微信搜索）。per-topic时效策略（心理疗愈evergreen/进化监测timed 6个月）。`n- v3.1 (2026-07-10 13:25): 新增§七英文翻译模块（原文+译文并存）。匹配度优先排序（相关性>语言）。Web源全主题启用（案例/行业方案/新闻）。`n- v3.0 (2026-07-10 13:10): 重大升级——从单一GitHub采集→四类采集（code/academic/encyclopedia/news）。新增ArXiv/Wikipedia/Web源。统一BZ147模板输出。品质检查+空内容拒绝。中文优先排序。
- v2.2 (2026-07-10 01:00): 新增 sources 源注册表。
- v2.1 (2026-07-10 00:40): 从链接收集器变为内容采集器。
- v1.0 (2026-07-08 03:00): 创建。YAML驱动多主题监测。
