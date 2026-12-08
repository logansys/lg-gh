<#
Invoke-ReadmeGovernanceAudit.ps1

执行 BZ232 周期审计，并写入当前实例 runtime_management 记录面。
默认检查 README/变体、例外注册表、自动创建源；失败时返回 1。
#>

[CmdletBinding()]
param(
    [string]$Root = 'D:\知识库\logan',
    [switch]$NoWriteReport,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
$ScriptVersion = '1.0.0'
$Root = [IO.Path]::GetFullPath($Root)
$PolicyScript = Join-Path $PSScriptRoot 'Test-ReadmePolicy.ps1'
if (-not (Test-Path -LiteralPath $PolicyScript -PathType Leaf)) {
    throw "README 策略检查器不存在: $PolicyScript"
}

$raw = & $PolicyScript -Root $Root -ScanCreators -Json -NoExit
$result = (($raw | ForEach-Object { $_.ToString() }) -join "`n") | ConvertFrom-Json
$failed = $result.violation -gt 0 -or $result.creator -gt 0 -or $result.runtime_added -gt 0

$reportDir = $null
if (-not $NoWriteReport) {
    $bindingPath = Join-Path $Root 'K-事项层\K20-事项注册\实例启动绑定.json'
    if (-not (Test-Path -LiteralPath $bindingPath -PathType Leaf)) {
        throw "实例启动绑定不存在，无法解析运行记录面: $bindingPath"
    }
    $binding = Get-Content -LiteralPath $bindingPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $runtimeRel = [string]$binding.roles.runtime_management.content_root
    if ([string]::IsNullOrWhiteSpace($runtimeRel)) {
        throw 'runtime_management.content_root 未配置'
    }
    $runtimeRoot = [IO.Path]::GetFullPath((Join-Path $Root ($runtimeRel -replace '/', '\')))
    $reportDir = Join-Path $runtimeRoot 'active\记录\README治理'
    New-Item -ItemType Directory -Force -Path $reportDir | Out-Null
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $jsonPath = Join-Path $reportDir "README治理审计-$stamp.json"
    $mdPath = Join-Path $reportDir "README治理审计-$stamp.md"
    [IO.File]::WriteAllText($jsonPath, ($result | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))

    $md = @"
---
title: "README治理审计"
id: "readme-governance-audit-$stamp"
type: "运行审计报告"
status: "$(if ($failed) { 'failed' } else { 'passed' })"
created: "$(Get-Date -Format 'yyyy-MM-ddTHH:mm:ss')"
creator: "Codex"
owner: "主人"
related_standards: ["BZ232-README治理标准"]
---

# README治理审计

| 指标 | 值 |
|---|---:|
| README 候选总数 | $($result.total) |
| 已批准例外 | $($result.pass) |
| 存量待迁移 | $($result.legacy) |
| 违规 | $($result.violation) |
| 生产创建源 | $($result.creator) |
| 测试夹具 | $($result.creator_test) |
| 运行后新增 | $($result.runtime_added) |

## 结论

$(if ($failed) { '发现需要修复的 README 治理问题，发布与初始化门禁不得放行。' } else { '未发现新增违规或生产级自动创建源；存量 README 按迁移计划处理。' })

## 详细报告

- JSON：`$jsonPath`

## 变更记录

- v1.0.0（$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')）：执行 README 全生命周期审计。
"@
    [IO.File]::WriteAllText($mdPath, $md, [Text.UTF8Encoding]::new($true))
}

$output = [ordered]@{
    status = if ($failed) { 'failed' } else { 'passed' }
    report_dir = $reportDir
    result = $result
}
if ($Json) {
    $output | ConvertTo-Json -Depth 14
} else {
    "STATUS=$($output.status) TOTAL=$($result.total) PASS=$($result.pass) LEGACY=$($result.legacy) VIOLATION=$($result.violation) CREATOR=$($result.creator) RUNTIME_ADDED=$($result.runtime_added)"
    if ($reportDir) { "REPORT=$reportDir" }
}
if ($failed) { exit 1 }
exit 0
