<#
Initialize-LoganClientStructure.ps1

定位：Logan 客户端首次激活/升级后本地层架构初始化脚本。
行为：按 A 层 BZ117/BZ123/BZ232 层规范创建非 A 层目录与关键导航/注册入口。
      K 层根目录和二级目录默认不创建 README；README 仅按 BZ232 受控例外存在。
      另：根 AGENTS.md 缺失时，从 A 层 `AGENTS-模板` 派生「待适配」客户端实例骨架（BZ213 MUST-02），
          由客户端 AI 后续完成适配；已存在则绝不覆盖。
安全边界：只创建缺失项；不覆盖、不删除、不移动客户端已有业务数据；不写入密钥/token/auth.json。
#>

[CmdletBinding()]
param(
    [string]$LoganRoot,
    [switch]$SkipSecondLevelReadme,
    [string]$ReleaseTag,
    [string]$BootstrapSource,
    [switch]$BootstrapBaseline
)

$ErrorActionPreference = 'Stop'
$ScriptVersion = '1.24'
$Now = Get-Date
if (-not $LoganRoot) { $LoganRoot = (Get-Location).Path }
$LoganRoot = [IO.Path]::GetFullPath($LoganRoot)
$runtimeRel = $null
$bindingPath = Join-Path $LoganRoot 'K-事项层\K20-事项注册\实例启动绑定.json'
if (Test-Path -LiteralPath $bindingPath -PathType Leaf) {
    try {
        $binding = Get-Content -LiteralPath $bindingPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $runtimeRel = [string]$binding.roles.runtime_management.content_root
    } catch { }
}
$RuntimeRoot = if (-not [string]::IsNullOrWhiteSpace($runtimeRel)) {
    [IO.Path]::GetFullPath((Join-Path $LoganRoot ($runtimeRel -replace '/','\')))
} else {
    $null
}

function Write-Utf8BomFileIfMissing {
    param([string]$Path,[string]$Content)
    if (Test-Path -LiteralPath $Path -PathType Leaf) { return $false }
    New-Item -ItemType Directory -Force -Path (Split-Path $Path) | Out-Null
    $normalized = $Content -replace "`r`n", "`n" -replace "`r", "`n" -replace "`n", "`r`n"
    [IO.File]::WriteAllText($Path, $normalized, [Text.UTF8Encoding]::new($true))
    return $true
}

function New-MarkdownTable {
    param([string[]]$Columns)
    $separators = $Columns | ForEach-Object { if ($_ -in @('状态','优先级','级别')) { ':---:' } else { '------' } }
    return ('| ' + ($Columns -join ' | ') + ' |' + "`n" + '| ' + ($separators -join ' | ') + ' |')
}

function Get-RegistryColumns {
    param([string]$Title,[string]$Layer)
    switch -Regex ($Title) {
        '配置信息注册表|Config-Registry' { return @('编号','名称','类型','状态','权限级别','位置','负责人','更新时间','说明') }
        '会话注册表|Session-Registry' { return @('会话ID','平台','标题','创建日期','归档日期依据','源文件','笔记MD','关联事项','存档状态','审计状态') }
        '事项注册表|Item-Registry' { return @('SX编号','事项名称','状态','事项类型','创建日期','事项路径','说明') }
        '输入注册表|Input-Registry' { return @('编号','名称','来源','类型','状态','关联事项','位置','创建时间','更新时间','说明') }
        '输出注册表|Output-Registry' { return @('编号','名称','类型','状态','关联事项','位置','创建时间','更新时间','说明') }
        '记忆注册表|Memory-Registry' { return @('编号','标题','类型','状态','优先级','标签','位置','更新时间','说明') }
        '异常故障登记表|Anomaly-Registry' { return @('编号','名称','级别','状态','影响对象','处置事项','位置','发现时间','更新时间','说明') }
        '运行注册表|Run-Registry' { return @('编号','名称','类型','状态','关联事项','位置','开始时间','更新时间','说明') }
        '发布注册表|Release-Registry' { return @('编号','名称','类型','状态','位置','发布时间','负责人','说明') }
        '邮件注册表|Mail-Registry' { return @('编号','主题','方向','状态','联系人','关联事项','位置','时间','说明') }
        default { return @('编号','名称','类型','状态','位置','创建时间','更新时间','说明') }
    }
}

function New-IndexDocContent {
    param([string]$Title,[string]$Id,[string]$Kind,[string]$Layer)
    if ($Kind -eq '注册表') {
        $table = New-MarkdownTable -Columns (Get-RegistryColumns -Title $Title -Layer $Layer)
        $body = @"
## 注册表

$table

## 使用说明

- 本表可为空，但表头不得删除。
- 新增对象时追加一行；编号必须唯一，状态、位置、更新时间必须与实体文件一致。
- 本文件由客户端结构初始化脚本按 MB111-注册表模板创建，后续由对应 Skill 或 Agent 按 A 层标准维护。
"@
    } else {
        $body = @"
## 当前状态

暂无登记对象。
"@
    }
@"
---
title: "$Title"
id: "$Id"
type: $Kind
status: current
version: "1.00"
created: "$($Now.ToString('yyyy-MM-dd HH:mm'))"
updated: "$($Now.ToString('yyyy-MM-dd HH:mm'))"
layer: "$Layer"
template_id: $(if($Kind -eq '注册表'){'mb111-registry-template'}else{'none'})
generated_by: SK221-Initialize-LoganClientStructure
---

# $Title

> 本文件由客户端结构初始化脚本创建，作为本地空白入口。后续由对应 Skill 或 Agent 按 A 层标准维护。

$body

## 变更记录

- v1.00 ($($Now.ToString('yyyy-MM-dd HH:mm'))): 客户端首次激活创建空白入口。
"@
}

function New-ClientAgentsFromTemplate {
    param([string]$TemplatePath,[string]$TargetPath,[string]$Now)
    $text = ([IO.File]::ReadAllText($TemplatePath, [Text.Encoding]::UTF8)) -replace "`r`n", "`n"
    $lines = $text -split "`n"
    if ($lines.Count -lt 3 -or $lines[0].Trim() -ne '---') { return $false }
    $fmEnd = -1
    for ($i = 1; $i -lt $lines.Count; $i++) { if ($lines[$i].Trim() -eq '---') { $fmEnd = $i; break } }
    if ($fmEnd -lt 0) { return $false }
    $map = @{
        'title'         = 'title: "Logan V2.0 — AI 启动协议（客户端实例·待适配）"'
        'id'            = 'id: agents-md'
        'type'          = 'type: 启动协议'
        'created'       = ('created: "{0}"' -f $Now)
        'updated'       = ('updated: "{0}"' -f $Now)
        'instance_role' = 'instance_role: 待适配（客户端本地实例）'
        'doc_role'      = 'doc_role: 客户端本地配置文档（实例·待适配）'
    }
    for ($i = 1; $i -lt $fmEnd; $i++) {
        if ($lines[$i] -match '^([A-Za-z_]+):' -and $map.ContainsKey($matches[1])) { $lines[$i] = $map[$matches[1]] }
    }
    # 记录「按哪一版模板适配」——供一键验收比对是否需重新适配（BZ219 MUST-13a）
    $tplVer = ''
    for ($i = 1; $i -lt $fmEnd; $i++) { if ($lines[$i] -match '^version:\s*["'']?([^"''\r\n]+)') { $tplVer = $matches[1].Trim(); break } }
    if ($tplVer) {
        $buf = New-Object System.Collections.Generic.List[string]
        $buf.AddRange([string[]]$lines)
        for ($i = 1; $i -lt $fmEnd; $i++) { if ($buf[$i] -match '^version:') { $buf.Insert($i + 1, ('template_version: "{0}"' -f $tplVer)); break } }
        $lines = $buf.ToArray()
        $fmEnd = $fmEnd + 1
    }
    $notice = @(
        ''
        '> **⚠️ 待适配（自动落盘）**：本文档由 `Initialize-LoganClientStructure.ps1` 于 ' + $Now + ' 从 A 层 `AGENTS-模板` 派生，**尚未按本机环境适配**。'
        '> 客户端 AI MUST 按 BZ213-客户端冷启动标准 MUST-02 完成适配（instance_role / server_path / 客户端回传提醒 / 事项内孵化流程 / 本机事项配置与凭据位置 / 官方 Model Providers 入口等），完成后删除本提示块。'
        '> 未完成适配前，依赖实例身份的条款（客户端升级回传、版本回传等）按「不触发」处理。'
    )
    $out = @()
    $out += $lines[0..$fmEnd]
    $out += $notice
    if ($fmEnd + 1 -lt $lines.Count) { $out += $lines[($fmEnd + 1)..($lines.Count - 1)] }
    [IO.File]::WriteAllText($TargetPath, ($out -join "`n"), [Text.UTF8Encoding]::new($true))
    return $true
}

function New-Spec {
    param([string]$Name,[string]$Id,[string]$DataType,[string]$Mission,[string[]]$Dirs,[hashtable]$DirNotes,[string[]]$KeyFiles)
    [pscustomobject]@{ Name=$Name; Id=$Id; DataType=$DataType; Mission=$Mission; Dirs=$Dirs; DirNotes=$DirNotes; KeyFiles=$KeyFiles }
}

function New-BZ229WorkbenchContent {
    param(
        [ValidateSet('item','topic')][string]$Scope,
        [string]$ItemId,
        [string]$ItemName,
        [string]$TopicName,
        [string]$TopicFolderName
    )

    $templatePath = Join-Path $LoganRoot 'A-标准层\A30-标准库\BZ123-层规范\层规范-K-事项层\MB109-事项容器模板\模板-紧凑\SX事项工作台.md'
    if (-not (Test-Path -LiteralPath $templatePath -PathType Leaf)) {
        throw "BZ229-v2 工作台模板不存在: $templatePath"
    }
    $text = [IO.File]::ReadAllText($templatePath, [Text.Encoding]::UTF8).TrimStart([char]0xFEFF)
    $title = if ($Scope -eq 'item') { "$ItemId-$ItemName-事项工作台" } else { "$TopicFolderName-话题工作台" }
    $text = $text.Replace('{{模板名称}}', $title)
    $text = $text.Replace('{{模板ID}}', $title)
    $text = $text.Replace('type: "模板文档"', 'type: "工作台"')
    $text = $text.Replace('{{item|topic}}', $Scope)
    $text = $text.Replace('{{SX{n}}}', $ItemId)
    $text = $text.Replace('{{topic-id-or-null}}', $(if ($Scope -eq 'topic') { $TopicName } else { 'null' }))
    $text = $text.Replace('"\{{draft/review/active/deprecated/archived/terminated}}"', '"active"')
    $text = $text.Replace('{{draft/review/active/deprecated/archived/terminated}}', 'active')
    $text = $text.Replace('{{pending/in_progress/paused/blocked/done/terminated}}', 'in_progress')
    $text = $text.Replace('{{项目/事项/里程碑/工作包/领域}}', '事项')
    $text = $text.Replace('{{high/medium/low}}', 'medium')
    $text = $text.Replace('{{global/project/shared}}', 'global')
    $text = $text.Replace('project_ids: []', 'project_ids: []')
    $text = $text.Replace('relations: []', 'relations: []')
    $text = $text.Replace('tags: []', 'tags: ["topic/客户端运行治理"]')
    $text = $text.Replace('version: "1.0.1"', 'version: "1.00"')
    $text = $text.Replace('created: "2026-12-02 21:53:17 +0800"', 'created: "' + $Now.ToString('yyyy-MM-dd HH:mm') + '"')
    $text = $text.Replace('{{creator}}', 'Codex')
    $text = $text.Replace('{{工作台标题}}', $title)
    $text = $text.Replace('{{事项工作台 / 话题工作台}}', $(if ($Scope -eq 'item') { '事项工作台' } else { '话题工作台' }))
    $text = $text.Replace('{{事项名称}}', $ItemName)
    $text = $text.Replace('{{话题ID或—}}', $(if ($Scope -eq 'topic') { $TopicName } else { '—' }))
    $text = $text.Replace('{{目标}}', '维护客户端结构化运行摘要、注册与必要快照')
    $text = $text.Replace('{{state}}', '进行中')
    $text = $text.Replace('{{摘要}}', '客户端冷启动已建立运行治理事项')
    $text = $text.Replace('{{下一步}}', '按需登记运行摘要、审计引用和脚本')
    $text = $text.Replace('{{负责人}}', '客户端 AI')
    $text = $text.Replace('{{YYYY-MM-DD}}', $Now.ToString('yyyy-MM-dd'))
    $text = $text.Replace('{{G01}}', 'G01')
    $text = $text.Replace('{{主题}}', '运行治理')
    $text = $text.Replace('{{综合结论}}', '运行资料由本事项统一承接')
    $text = $text.Replace('{{为什么重要}}', '避免原生日志和业务事项混放')
    $text = $text.Replace('{{话题工作台ID/明细ID/70文件链接}}', '本工作台')
    $text = $text.Replace('{{current/stale/superseded}}', 'current')
    $text = $text.Replace('{{来源链接}}', '本工作台')
    $text = $text.Replace('{{范围}}', '结构化运行摘要、注册、脚本和必要审计快照')
    $text = $text.Replace('{{来源}}', 'BZ167-版本管理标准 / BZ229-事项容器架构标准')
    $text = $text.Replace('{{排除项}}', 'AI 原生日志全文、密钥与无归属业务文件')
    $text = $text.Replace('{{RQ01}}', 'RQ01')
    $text = $text.Replace('{{目标/规划/需求}}', '目标')
    $text = $text.Replace('{{内容}}', '提供稳定的 runtime_management 本地落点')
    $text = $text.Replace('{{candidate/active/deferred/rejected/promoted}}', 'active')
    $text = $text.Replace('{{P0-P3}}', 'P0')
    $text = $text.Replace('{{任务ID或—}}', 'T01')
    $text = $text.Replace('{{T01}}', 'T01')
    $text = $text.Replace('{{任务}}', '初始化运行治理面')
    $text = $text.Replace('{{RQ/决策ID}}', 'RQ01')
    $text = $text.Replace('{{pending/active/blocked/review/done/cancelled}}', 'active')
    $text = $text.Replace('{{未开始/进行中/阻塞/待验收/完成/取消}}', '进行中')
    $text = $text.Replace('{{证据链接}}', '本工作台')
    $text = $text.Replace('{{BZ/LS/STD}}', 'BZ167')
    $text = $text.Replace('{{名称}}', '版本管理标准')
    $text = $text.Replace('{{规范文档/Skill/脚本/模板/Schema/配置/检查清单/其他}}', '规范文档')
    $text = $text.Replace('{{global/local}}', 'global')
    $text = $text.Replace('{{candidate/project-current/archived}}', 'project-current')
    $text = $text.Replace('{{路径或资料登记键}}', 'BZ167-版本管理标准')
    $text = $text.Replace('{{D-YYYYMMDD-01}}', 'D-' + $Now.ToString('yyyyMMdd') + '-01')
    $text = $text.Replace('{{决策}}', '运行治理事项采用 BZ229-v2')
    $text = $text.Replace('{{理由}}', '内部入口由工作台承担，不建立 README')
    $text = $text.Replace('{{影响}}', '运行资料使用工作台、注册表和 70 话题结构')
    $text = $text.Replace('{{YYYY-MM-DD HH:MM}}', $Now.ToString('yyyy-MM-dd HH:mm'))
    $text = $text.Replace('{{事件}}', '客户端冷启动初始化')
    $text = $text.Replace('{{产出}}', '事项工作台、文件库注册表和运行治理话题')
    $text = $text.Replace('{{需求/任务/标准ID}}', 'RQ01 / T01 / BZ167')
    $text = $text.Replace('{{tool/instance}}', 'obsidian/local-client')
    $text = $text.Replace('{{session://{{tool}}/{{instance}}/{{session_id}}/{{turn_range}}}}', '—')
    $text = $text.Replace('{{turn_ids}}', '—')
    $text = $text.Replace('{{章节锚点}}', '§10')
    $text = $text.Replace('{{live/exported/unavailable}}', 'live')
    $text = $text.Replace('{{链接}}', '本工作台')
    $text = $text.Replace('{{链接或—}}', $(if ($Scope -eq 'topic') { '本工作台' } else { '—' }))
    $text = $text.Replace('{{创建时间}}', $Now.ToString('yyyy-MM-dd HH:mm'))
    $text = [regex]::Replace($text, '(?m)^> 模板实例化时.*\r?\n?', '')
    $text = [regex]::Replace($text, '\{\{[^{}]+\}\}', '待补充')
    return $text
}

function New-BZ229RegistryContent {
    param(
        [string]$ItemId,
        [string]$ItemName,
        [string]$TopicGroup,
        [string]$TopicFolderName
    )

    $templatePath = Join-Path $LoganRoot 'A-标准层\A30-标准库\BZ123-层规范\层规范-K-事项层\MB109-事项容器模板\模板-紧凑\SX文件库注册表.md'
    if (-not (Test-Path -LiteralPath $templatePath -PathType Leaf)) {
        throw "BZ229-v2 文件库注册表模板不存在: $templatePath"
    }
    $text = [IO.File]::ReadAllText($templatePath, [Text.Encoding]::UTF8).TrimStart([char]0xFEFF)
    $title = "$ItemId-$ItemName-文件库注册表"
    $text = $text.Replace('{{模板名称}}', $title)
    $text = $text.Replace('{{模板ID}}', $title)
    $text = $text.Replace('type: "模板文档"', 'type: "事项文件库注册表"')
    $text = $text.Replace('{{SX{n}}}', $ItemId)
    $text = $text.Replace('created: "2026-12-02 21:53:17 +0800"', 'created: "' + $Now.ToString('yyyy-MM-dd HH:mm') + '"')
    $text = $text.Replace('{{creator}}', 'Codex')
    $text = $text.Replace('{{事项名称}}', "$ItemId-$ItemName")
    $text = $text.Replace('{{创建时间}}', $Now.ToString('yyyy-MM-dd HH:mm'))
    $text = [regex]::Replace($text, '(?m)^> 模板实例化时.*\r?\n?', '')
    $placeholder = '| {{YYMMDD-话题}} | {{文件名或子文件夹}} | {{来源}} | {{YYMMDD}} | {{YYYYMMDD-HHMMSS}} | {{#资料/类型}} | {{一至三句摘要}} | {{工作台#章节/ID}} | {{pending/active/missing/superseded/archived}} |'
    $rows = @(
        "| $TopicGroup | $TopicFolderName-话题工作台.md | 客户端冷启动 | $($Now.ToString('yyMMdd')) | $($Now.ToString('yyyyMMdd-HHmmss')) | #资料/运行治理 | 本话题入口与局部状态 | 事项工作台#12-关键入口 | active |",
        "| $TopicGroup | active | 客户端冷启动 | $($Now.ToString('yyMMdd')) | $($Now.ToString('yyyyMMdd-HHmmss')) | #资料/运行治理 | 当前运行摘要与控制面 | 事项工作台#2-当前状态 | active |",
        "| $TopicGroup | archive | 客户端冷启动 | $($Now.ToString('yyMMdd')) | $($Now.ToString('yyyyMMdd-HHmmss')) | #资料/归档 | 历史运行快照 | 事项工作台#10-推进记录 | active |"
    ) -join "`n"
    $text = $text.Replace($placeholder, $rows)
    $text = [regex]::Replace($text, '\{\{[^{}]+\}\}', '待补充')
    return $text
}

function Initialize-ClientRuntimeGovernance {
    param([string]$Root)

    $k30Root = Join-Path $Root 'K-事项层\K30-事项库'
    if (-not (Test-Path -LiteralPath $k30Root -PathType Container)) {
        New-Item -ItemType Directory -Force -Path $k30Root | Out-Null
        $script:createdDirs++
    }

    $registryPath = Join-Path $Root 'K-事项层\K20-事项注册\事项注册表-Item-Registry.md'
    $registryText = if (Test-Path -LiteralPath $registryPath -PathType Leaf) { [IO.File]::ReadAllText($registryPath, [Text.Encoding]::UTF8) } else { '' }
    $used = @([regex]::Matches($registryText, '(?m)^\|\s*SX(\d+)\s*\|') | ForEach-Object { [int]$_.Groups[1].Value })
    $nextNumber = if ($used.Count -gt 0) { ([Math]::Max(99, ($used | Measure-Object -Maximum).Maximum)) + 1 } else { 100 }
    $itemId = "SX$nextNumber"
    $itemName = '客户端运行治理'
    $itemFolderName = "$itemId-$itemName"
    $itemDir = Join-Path $k30Root $itemFolderName
    $itemRegistryPath = "K30-事项库/$itemFolderName"
    $itemPathRel = "K-事项层/$itemRegistryPath"
    $topicName = '运行治理'
    $topicGroup = "$($Now.ToString('yyMMdd'))-$topicName"
    $topicFolderName = "$itemFolderName-$topicGroup"
    $libraryRoot = Join-Path $itemDir "$itemFolderName-70-文件库"
    $topicRoot = Join-Path $libraryRoot $topicFolderName

    foreach ($dir in @(
        $itemDir,
        $libraryRoot,
        $topicRoot,
        (Join-Path $topicRoot 'active'),
        (Join-Path $topicRoot 'active\注册'),
        (Join-Path $topicRoot 'active\管理'),
        (Join-Path $topicRoot 'active\管理\脚本'),
        (Join-Path $topicRoot 'active\记录'),
        (Join-Path $topicRoot 'archive')
    )) {
        if (-not (Test-Path -LiteralPath $dir -PathType Container)) {
            New-Item -ItemType Directory -Force -Path $dir | Out-Null
            $script:createdDirs++
        }
    }

    $itemWorkbenchPath = Join-Path $itemDir "$itemFolderName-事项工作台.md"
    if (Write-Utf8BomFileIfMissing -Path $itemWorkbenchPath -Content (New-BZ229WorkbenchContent -Scope item -ItemId $itemId -ItemName $itemName -TopicName $topicName -TopicFolderName $topicFolderName)) { $script:createdFiles++ }

    $fileRegistryPath = Join-Path $itemDir "$itemFolderName-文件库注册表.md"
    if (Write-Utf8BomFileIfMissing -Path $fileRegistryPath -Content (New-BZ229RegistryContent -ItemId $itemId -ItemName $itemName -TopicGroup $topicGroup -TopicFolderName $topicFolderName)) { $script:createdFiles++ }

    $topicWorkbenchPath = Join-Path $topicRoot "$topicFolderName-话题工作台.md"
    if (Write-Utf8BomFileIfMissing -Path $topicWorkbenchPath -Content (New-BZ229WorkbenchContent -Scope topic -ItemId $itemId -ItemName $itemName -TopicName $topicName -TopicFolderName $topicFolderName)) { $script:createdFiles++ }

    if ($registryText -and $registryText -notmatch ('(?m)^\|\s*' + [regex]::Escape($itemId) + '\s*\|')) {
        $row = "| $itemId | $itemName | active | 事项 | $($Now.ToString('yyyy-MM-dd')) | $itemRegistryPath | BZ229-v2 客户端运行治理事项；运行资料位于 70-文件库运行治理话题 |"
        $updatedRegistry = $registryText -replace '(?m)(\r?\n)(## 使用说明)', ("`n$row`n`n`$2")
        $updatedRegistry = $updatedRegistry -replace '(?m)^version:\s*"?1\.00"?\s*$', 'version: "1.01"'
        $updatedRegistry = $updatedRegistry -replace '(?m)^updated:\s*"[^"]+"\s*$', ('updated: "' + $Now.ToString('yyyy-MM-dd HH:mm') + '"')
        $updatedRegistry = $updatedRegistry -replace '(?m)(## 变更记录\s*\r?\n)', ("`$1`n- v1.01 ($($Now.ToString('yyyy-MM-dd HH:mm'))): 注册客户端运行治理事项 $itemId。`n")
        [IO.File]::WriteAllText($registryPath, $updatedRegistry, [Text.UTF8Encoding]::new($true))
        $script:createdFiles++
    }

    $logRegistryPath = Join-Path $Root 'K-事项层\K20-事项注册\AI日志源注册表-Agent-Log-Source-Registry.md'
    $logRegistry = @"
---
title: "AI日志源注册表"
id: "agent-log-source-registry"
type: "注册表"
status: "current"
version: "1.00"
created: "$($Now.ToString('yyyy-MM-dd HH:mm'))"
updated: "$($Now.ToString('yyyy-MM-dd HH:mm'))"
---

# AI日志源注册表

| 工具 | 实例 | 日志类型 | adapter_id | 稳定引用 | 状态 |
|---|---|---|---|---|---|
| Codex | local-client | session/runtime | codex-native | session://codex/local-client/{session_id}/{turn_id} | active |

> 原生日志只读；事项只保存摘要和稳定引用。

## 变更记录

- v1.00 ($($Now.ToString('yyyy-MM-dd HH:mm'))): 客户端冷启动创建。
"@
    if (Write-Utf8BomFileIfMissing -Path $logRegistryPath -Content $logRegistry) { $script:createdFiles++ }

    $ledgerPath = Join-Path $Root 'K-事项层\K20-事项注册\跨工具日志访问授权台账.md'
    $ledger = @"
---
title: "跨工具日志访问授权台账"
id: "cross-agent-log-access-ledger"
type: "权限台账"
status: "current"
version: "1.00"
created: "$($Now.ToString('yyyy-MM-dd HH:mm'))"
updated: "$($Now.ToString('yyyy-MM-dd HH:mm'))"
---

# 跨工具日志访问授权台账

| 授权ID | 读取方 | 日志源工具 | 日志范围 | 用途 | 权限 | 状态 |
|---|---|---|---|---|---|---|
| — | 暂无授权 | — | — | — | read-only | — |

## 变更记录

- v1.00 ($($Now.ToString('yyyy-MM-dd HH:mm'))): 客户端冷启动创建。
"@
    if (Write-Utf8BomFileIfMissing -Path $ledgerPath -Content $ledger) { $script:createdFiles++ }

    $runtimeRel = "$itemPathRel/$itemFolderName-70-文件库/$topicFolderName"
    $bindingPath = Join-Path $Root 'K-事项层\K20-事项注册\实例启动绑定.json'
    $binding = if (Test-Path -LiteralPath $bindingPath -PathType Leaf) {
        try { Get-Content -LiteralPath $bindingPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $null }
    } else { $null }
    if ($null -eq $binding) {
        $binding = [pscustomobject][ordered]@{
            schema_version = '1.0'
            instance_id = 'logan-client'
            instance_role = 'client'
            authority_instance = 'logan'
            fail_closed_on_missing = $true
            roles = [pscustomobject]@{}
            registries = [pscustomobject][ordered]@{
                item_registry = 'K-事项层/K20-事项注册/事项注册表-Item-Registry.md'
                agent_log_sources = 'K-事项层/K20-事项注册/AI日志源注册表-Agent-Log-Source-Registry.md'
                agent_log_access_ledger = 'K-事项层/K20-事项注册/跨工具日志访问授权台账.md'
            }
            capabilities = [pscustomobject][ordered]@{ canonical_paths_verified = $true }
        }
    }
    if ($null -eq $binding.roles) { $binding | Add-Member -NotePropertyName roles -NotePropertyValue ([pscustomobject]@{}) -Force }
    $sha = (Get-FileHash -LiteralPath $topicWorkbenchPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $role = [pscustomobject][ordered]@{
        semantic_name = '系统运行与日志治理'
        item_id = $itemId
        path = "$runtimeRel/$topicFolderName-话题工作台.md"
        content_root = $runtimeRel
        sha256 = $sha
    }
    $binding.roles | Add-Member -NotePropertyName runtime_management -NotePropertyValue $role -Force
    [IO.File]::WriteAllText($bindingPath, ($binding | ConvertTo-Json -Depth 10), [Text.UTF8Encoding]::new($false))
    $script:createdFiles++
    return $runtimeRel
}

# 客户端 Logan 内目标：K。A 层由发布包同步；T/Y/V/U/Z/H/B/F/Q/S 均为退役层，不得重建。
$specs = @(
    (New-Spec 'K-事项层' 'k-layer' 'business' '承载事项推进与管理入口，正式事项进入 K30 事项库。' @('K02-草稿箱','K10-事项导航','K20-事项注册','K30-事项库','K90-事项管理区','K98-回收站') @{ 'K02-草稿箱'='未定稿事项、临时规划与待归类收件'; 'K10-事项导航'='事项总览、看板与状态视图'; 'K20-事项注册'='事项注册表与字段字典'; 'K30-事项库'='正式事项实体库'; 'K90-事项管理区'='事项流程性管理材料'; 'K98-回收站'='废弃事项与迁移备份' } @('K20-事项注册\事项注册表-Item-Registry.md','K10-事项导航\K1002-事项总导航.md','K10-事项导航\K1004-本周推进看板.md','K10-事项导航\K1006-重大项目.md','K10-事项导航\K1008-重复事项.md','K10-事项导航\K1010-重要且紧急事项.md','K10-事项导航\K1012-重要事项.md','K10-事项导航\K1014-紧急事项.md','K10-事项导航\K1016-普通事项.md','K10-事项导航\K1018-待办汇总.md','K10-事项导航\K1020-待处理事项.md','K10-事项导航\K1022-进行中事项.md','K10-事项导航\K1024-已暂停事项.md','K10-事项导航\K1026-已终止事项.md','K10-事项导航\K1028-已完成事项.md','K10-事项导航\K1030-主题导航.md'))
)

$createdDirs = 0
$createdFiles = 0
foreach ($spec in $specs) {
    $layerPath = Join-Path $LoganRoot $spec.Name
    if (-not (Test-Path -LiteralPath $layerPath -PathType Container)) { New-Item -ItemType Directory -Force -Path $layerPath | Out-Null; $createdDirs++ }
    foreach ($dir in $spec.Dirs) {
        $dirPath = Join-Path $layerPath $dir
        if (-not (Test-Path -LiteralPath $dirPath -PathType Container)) { New-Item -ItemType Directory -Force -Path $dirPath | Out-Null; $createdDirs++ }
    }
    foreach ($rel in $spec.KeyFiles) {
        $title = [IO.Path]::GetFileNameWithoutExtension($rel)
        $kind = if ($rel -match '注册|Registry|登记') { '注册表' } elseif ($rel -match '导航|看板|事项|收件|发件|回滚|发布') { '导航' } else { '说明' }
        if (Write-Utf8BomFileIfMissing -Path (Join-Path $layerPath $rel) -Content (New-IndexDocContent -Title $title -Id (($title -replace '[^A-Za-z0-9\u4e00-\u9fa5-]+','-').Trim('-')) -Kind $kind -Layer $spec.Name)) { $createdFiles++ }
    }
}

if ([string]::IsNullOrWhiteSpace($runtimeRel)) {
    $runtimeRel = Initialize-ClientRuntimeGovernance -Root $LoganRoot
    $RuntimeRoot = [IO.Path]::GetFullPath((Join-Path $LoganRoot ($runtimeRel -replace '/','\')))
}

# K 运行摘要面：由 runtime_management 角色解析，不建立 Logan 一级目录，也不进入 A 层发布面。
if ($RuntimeRoot) {
    if (-not (Test-Path -LiteralPath $RuntimeRoot -PathType Container)) { New-Item -ItemType Directory -Force -Path $RuntimeRoot | Out-Null; $createdDirs++ }
    foreach ($dir in @('active','active\注册','active\管理','active\管理\脚本','active\记录','archive')) {
        $dirPath = Join-Path $RuntimeRoot $dir
        if (-not (Test-Path -LiteralPath $dirPath -PathType Container)) { New-Item -ItemType Directory -Force -Path $dirPath | Out-Null; $createdDirs++ }
    }
} else {
    Write-Warning 'runtime_management.content_root 未解析；跳过运行摘要面创建，不创建 Logan 库外日志目录'
}

# 根 AGENTS.md：客户端本地实例（BZ213 MUST-02）。缺失时从 A 层 AGENTS-模板 派生「待适配」骨架；
# 服务端目录已存在根 AGENTS.md，此处为无操作，不会影响服务端。
$agentsTarget = Join-Path $LoganRoot 'AGENTS.md'
if (-not (Test-Path -LiteralPath $agentsTarget -PathType Leaf)) {
    $agentsTemplatePath = Join-Path $LoganRoot 'A-标准层\A30-标准库\BZ219-模板管理标准\AGENTS-模板.md'
    if (Test-Path -LiteralPath $agentsTemplatePath -PathType Leaf) {
        if (New-ClientAgentsFromTemplate -TemplatePath $agentsTemplatePath -TargetPath $agentsTarget -Now $Now.ToString('yyyy-MM-dd HH:mm')) { $createdFiles++ }
    }
}

if ($BootstrapBaseline) {
    if ([string]::IsNullOrWhiteSpace($ReleaseTag)) {
        throw 'BootstrapBaseline 需要 ReleaseTag'
    } elseif ([string]::IsNullOrWhiteSpace($BootstrapSource)) {
        throw 'BootstrapBaseline 需要 BootstrapSource；必须用正式 Release A 层证明当前文件集合'
    } else {
        $upgradeScript = Join-Path $LoganRoot 'A-标准层\A30-标准库\BZ167-版本管理标准\BZ167-版本管理标准-客户端更新skill\scripts\Invoke-LoganClientUpgrade.ps1'
        if (Test-Path -LiteralPath $upgradeScript -PathType Leaf) {
            & (Get-Process -Id $PID).Path -NoProfile -ExecutionPolicy Bypass -File $upgradeScript -Action bootstrap-baseline -LoganRoot $LoganRoot -TargetSource $BootstrapSource -TargetTag $ReleaseTag -ConfirmBootstrap -Json | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "同步账本初始化失败，退出码 $LASTEXITCODE" }
        } else {
            Write-Warning "未找到升级事务脚本，无法初始化 SHA-256 同步账本: $upgradeScript"
        }
    }
}

[pscustomobject]@{
    ScriptVersion = $ScriptVersion
    LoganRoot = $LoganRoot
    RuntimeRoot = $RuntimeRoot
    CreatedDirs = $createdDirs
    CreatedFiles = $createdFiles
    Status = 'OK'
} | Format-List
exit 0

