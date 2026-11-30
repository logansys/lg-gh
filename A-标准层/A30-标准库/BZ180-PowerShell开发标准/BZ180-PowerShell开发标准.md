---
title: "PowerShell开发标准"
id: BZ180-PowerShell开发标准
type: 开发标准
constraint: 中
status: current
version: "1.03"
created: "2026-07-10 01:10"
updated: "2026-08-10 20:58"
creator: logan-codex-260704
owner: 主人
manager: 主人
domain: A30-标准库
depends_on: ["BZ173-编码标准"]
lifecycle: 长期有效
---

# PowerShell开发标准

> **定位**：Logan 中所有 PowerShell 脚本的开发规范——写什么语法、怎么验证、怎么处理错误。
> **回答**：脚本应该兼容哪个版本、哪些语法不能用、写完怎么测。
> **推导**：Logan 自动化依赖 PowerShell 脚本（采集/部署/迁移）→ 需要统一的脚本规范 → BZ180 定义 PowerShell 开发标准。
> **约束力**：中——所有 .ps1 脚本开发必须遵守。

---

## 一、概述

Logan 的自动化能力依赖 PowerShell 脚本。Windows 系统自带 Windows PowerShell 5.1，PowerShell 7 需额外安装。脚本必须向下兼容 5.1，且遵循统一的开发和验证流程。

---

## 硬规则（MUST）

### MUST-01：环境确认先于编写

写脚本前 MUST 先确认目标执行环境的 PowerShell 版本：`$PSVersionTable.PSVersion`

| 环境 | 版本 | 说明 |
|------|------|------|
| Windows 10/11 自带 | 5.1 | **最低兼容目标** |
| 手动安装 | 7.x | 仅当确认环境已安装时才可用 |

### MUST-02：兼容 Windows PowerShell 5.1

所有脚本 MUST 兼容 Windows PowerShell 5.1。如确需使用 PS7 特性，MUST 在脚本顶部显式声明 `#Requires -Version 7.0`。

**禁止在未声明 `#Requires` 的情况下使用 PS7 专有语法**。常见 PS7 专有语法：

| 语法 | 说明 | 替代写法（5.1 兼容） |
|------|------|------|
| `$x ?? "default"` | Null 合并 | `if ($x) { $x } else { "default" }` |
| `$a ? $b : $c` | 三元运算符 | `if ($a) { $b } else { $c }` |
| `cmd1 && cmd2` | 管道链 | `cmd1; if ($?) { cmd2 }` |
| `cmd1 || cmd2` | 或管道 | `cmd1; if (-not $?) { cmd2 }` |
| `ConvertTo-Json -Depth` | PS7 无深度限制 | 显式设置 `-Depth 5` |

### MUST-03：先测后写

不确定某个语法是否兼容 5.1 时，MUST 先开一行测试，通过后再铺开。禁止"凭记忆写 → 运行时炸 → 补丁式修复"的开发模式。

### MUST-04：Dry-run 机制

任何有副作用的脚本（创建文件、修改配置、调用外部 API）MUST 支持 `-DryRun` 参数。写完 MUST 先 `-DryRun` 验证逻辑，再正式执行。

### MUST-05：错误处理显式声明

每个脚本 MUST 在顶部显式声明错误处理策略。禁止依赖 `$ErrorActionPreference` 的默认值。

### MUST-06：编码规范

.ps1 文件 MUST 使用 UTF-8 with BOM（引用 BZ173 MUST-01）。禁止使用 `Set-Content` 写 .md 文件（无 BOM）。

```powershell
# ✅ 正确：一次性完整写入
$content = @"
完整内容
"@
$content | Out-File -FilePath $path -Encoding UTF8

# ❌ 禁止：链式增量修改（见 MUST-NOT-05）
```

### MUST-07：路径使用单引号

含中文或空格的路径 MUST 使用单引号包裹，禁止双引号（避免 `$` 被解析为变量）。

---

## 软规则（SHOULD）

**SHOULD-01**：函数命名使用 `Verb-Noun` 格式。

**SHOULD-02**：注释使用中文（Logan 的维护者是中文用户）。

---

## 禁止规则（MUST NOT）

**MUST-NOT-01**：禁止使用 `Set-Content` 写 .md 文件（无 BOM）。

**MUST-NOT-02**：禁止在未声明 `#Requires` 的情况下使用 PS7 专有语法。

**MUST-NOT-03**：禁止"先写全量再调试"——大脚本必须先写核心逻辑 + dry-run，通过后再扩展。

**MUST-NOT-04**：禁止手动输入时间戳字符串。所有 `created`/`updated` 字段 MUST 通过 `Get-Date -Format "yyyy-MM-dd HH:mm"` 获取，不得估算、不得凭记忆、不得照抄上文。来源：OBS-20260710-001（时间戳估算事故，复发3次）。

### MUST-NOT-05：禁止链式 Out-File 修改 .md 文件（⭐ v1.2 新增）

禁止对 .md 文件做链式 `Get-Content -Raw → -replace → Out-File` 增量修改。

**根因**：Windows PowerShell 5.1 在多次 `Out-File -Encoding UTF8` 链式操作后会破坏 UTF-8 BOM，导致中文乱码或文件截断。

**来源**：OBS-20260710-004（本次会话复发 2 次：AGENTS.md 截断至 499 字节 + BZ147 中文乱码）。

```powershell
# ❌ 禁止（链式增量——已知导致编码损坏）
$c = Get-Content $f -Raw
$c = $c -replace "A", "B"
$c | Out-File $f -Encoding UTF8
$c = Get-Content $f -Raw
$c = $c -replace "C", "D"
$c | Out-File $f -Encoding UTF8   # ← BOM 已损坏

# ✅ 正确（一次性完整重写）
$content = @"
完整内容（含所有修改，一次写入）
"@
$content | Out-File -FilePath $f -Encoding UTF8
```

**替代方案**：
- 收集所有修改 → 一次性 here-string 完整重写
- 或使用 `[System.IO.File]::WriteAllText($path, $content, [System.Text.UTF8Encoding]::new($True))`
- 如需增量修改，累积所有 replace 操作后统一写入一次

---

## 变更记录
- v1.03 (2026-08-10 20:58): 元数据迁移——id 对齐目录（BZ180-PowerShell开发标准）、domain 统一为 A30-规范层、状态升级为 current。

- v1.2 (2026-07-10 16:35): 新增 MUST-NOT-05 禁止链式 Out-File。来源: OBS-20260710-004（AGENTS.md截断+BZ147乱码，复发2次）。draft→current。
- v1.1 (2026-07-10 01:36): 新增 MUST-NOT-04 禁止手动输入时间戳。来源: OBS-20260710-001。
- v1.0 (2026-07-10 01:10): 创建。7 条 MUST + 2 条 SHOULD + 4 条 MUST-NOT。触发：2026-07-10 PS `??` 语法事故。
