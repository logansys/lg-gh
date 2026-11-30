# Logan Skill Upgrade Monitor
# Scans all Skills, detects upgrade opportunities, generates report
# Usage: monitor-upgrades.ps1 [-ReportOnly] [-AutoApply]

param(
    [switch]$ReportOnly,
    [switch]$AutoApply,
    [string]$Root,
    [string]$SkillsRoot,
    [string]$ReportDirectory
)

$ErrorActionPreference = "Continue"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

function Resolve-LoganRoot([string]$Candidate) {
    if (-not $Candidate) { $Candidate = $PSScriptRoot }
    $current = [IO.Path]::GetFullPath($Candidate)
    while ($current) {
        if ((Test-Path -LiteralPath (Join-Path $current 'AGENTS.md')) -and
            (Test-Path -LiteralPath (Join-Path $current 'A-标准层') -PathType Container) -and
            (Test-Path -LiteralPath (Join-Path $current 'K-事项层') -PathType Container)) {
            return $current
        }
        $parent = Split-Path -Parent $current
        if (-not $parent -or $parent -eq $current) { break }
        $current = $parent
    }
    return $null
}

$root = Resolve-LoganRoot($Root)
if (-not $root -and $env:LOGAN_ROOT) { $root = Resolve-LoganRoot($env:LOGAN_ROOT) }
if (-not $root) { Write-Host "[FATAL] Logan root not found; pass -Root explicitly"; exit 1 }

if (-not $SkillsRoot) {
    $SkillsRoot = Join-Path ([Environment]::GetFolderPath('UserProfile')) '.codex/skills'
}
$codexSkills = [IO.Path]::GetFullPath($SkillsRoot)
if (-not (Test-Path -LiteralPath $codexSkills -PathType Container)) {
    Write-Host "[FATAL] Skill runtime root not found: $codexSkills"
    exit 1
}
if (-not $ReportDirectory) {
    $bindingPath = Join-Path $root 'K-事项层\K20-事项注册\实例启动绑定.json'
    $runtimeRel = $null
    if (Test-Path -LiteralPath $bindingPath -PathType Leaf) {
        try {
            $binding = Get-Content -LiteralPath $bindingPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $runtimeRel = [string]$binding.roles.runtime_management.content_root
        } catch { }
    }
    if ([string]::IsNullOrWhiteSpace($runtimeRel)) { throw 'runtime_management.content_root 未解析；拒绝回退到 Logan 库外日志目录' }
    $runtimeRoot = [IO.Path]::GetFullPath((Join-Path $root ($runtimeRel -replace '/','\')))
    $ReportDirectory = Join-Path $runtimeRoot 'active/记录/Skill升级检查'
}
$ReportDirectory = [IO.Path]::GetFullPath($ReportDirectory)
if (-not (Test-Path -LiteralPath $ReportDirectory)) {
    New-Item -ItemType Directory -Path $ReportDirectory -Force | Out-Null
}

# ============================================
# Collect all Skills with metadata
# ============================================
$skills = @()
Get-ChildItem $codexSkills -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne ".system" } | ForEach-Object {
    $md = Join-Path $_.FullName "SKILL.md"
    if (-not (Test-Path $md)) { return }
    $c = Get-Content $md -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
    if (-not $c) { return }
    
    $name = $_.Name
    $source = if ($c -match 'source:\s*"([^"]+)"') { $Matches[1] } else { "unknown" }
    $sourceUrl = if ($c -match 'source_url:\s*"([^"]+)"') { $Matches[1] } else { "" }
    $version = if ($c -match 'version:\s*"([^"]+)"') { $Matches[1] } else { "0.0" }
    $status = if ($c -match 'status:\s*(\w+)') { $Matches[1] } else { "unknown" }
    $dependsOn = if ($c -match 'depends_on:\s*\[([^\]]+)\]') { $Matches[1].Replace('"','').Replace(' ','') -split ',' } else { @() }
    
    $skills += [PSCustomObject]@{
        Name = $name
        Source = $source
        SourceUrl = $sourceUrl
        Version = $version
        Status = $status
        DependsOn = $dependsOn
        File = $md
    }
}

# ============================================
# Check for upgrades by source type
# ============================================
$upgrades = @()
$warnings = @()
$info = @()

# ---- Codex Market skills ----
$marketSkills = $skills | Where-Object { $_.Source -like "codex-market:*" }
$info += "Codex Market skills: $($marketSkills.Count) (upgrades via Codex app auto-update)"
if ($marketSkills.Count -gt 0) {
    # Check marketplace cache for version info
    $cacheFile = "$env:USERPROFILE\.codex\vendor_imports\skills-curated-cache.json"
    if (Test-Path $cacheFile) {
        $cache = Get-Content $cacheFile -Raw -Encoding UTF8 | ConvertFrom-Json -ErrorAction SilentlyContinue
        $info += "Market cache: available (last sync check via Codex)"
    }
}

# ---- GitHub skills ----
$githubSkills = $skills | Where-Object { $_.Source -like "github:*" }
if ($githubSkills.Count -gt 0) {
    $info += "GitHub skills: $($githubSkills.Count) (API check via gh or curl)"
    foreach ($gs in $githubSkills) {
        $repo = $gs.Source -replace 'github:', ''
        if ($repo -and $gs.SourceUrl) {
            # Try GitHub API (silent, as network may not be available)
            try {
                $apiUrl = $gs.SourceUrl -replace 'github\.com/', 'api.github.com/repos/' -replace '/$',''
                $apiUrl = "$apiUrl/releases/latest"
                $release = Invoke-RestMethod -Uri $apiUrl -TimeoutSec 10 -ErrorAction Stop
                $latestVer = $release.tag_name -replace '^v',''
                if ($latestVer -and $latestVer -ne $gs.Version) {
                    $upgrades += [PSCustomObject]@{
                        Skill = $gs.Name
                        Type = "github-release"
                        CurrentVersion = $gs.Version
                        LatestVersion = $latestVer
                        SourceUrl = $gs.SourceUrl
                        Risk = "medium"
                    }
                }
            } catch {
                $warnings += "GitHub API unreachable for $($gs.Name): $_"
            }
        }
    }
} else {
    $info += "No GitHub-sourced skills"
}

# ---- Logan self-built skills: check A-layer dependencies ----
$loganSkills = $skills | Where-Object { $_.Source -like "logan:*" -or $_.Source -eq "unknown" }
if ($loganSkills.Count -gt 0) {
    $info += "Logan self-built skills: $($loganSkills.Count) (tracking A-layer dependency changes)"
    
    foreach ($ls in $loganSkills) {
        if ($ls.DependsOn.Count -eq 0 -or $ls.DependsOn[0] -eq '') { continue }
        
        foreach ($dep in $ls.DependsOn) {
            $depClean = $dep.Trim()
            if (-not $depClean) { continue }
            
            # Check if dependency is a current A-layer standard.
            $bzMatch = $depClean -match '^(BZ\d+)'
            if ($bzMatch) {
                $stdNum = $Matches[1]
                $a30 = Join-Path $root 'A-标准层/A30-标准库'
                $stdPath = Get-ChildItem -LiteralPath $a30 -Directory | Where-Object { $_.Name -match "^$stdNum-" } | Select-Object -First 1
                
                if ($stdPath) {
                    $stdMd = Get-ChildItem $stdPath.FullName -Filter "*.md" -Recurse | Where-Object { $_.Name -notmatch '_历史版本' } | Select-Object -First 1
                    if ($stdMd) {
                        $stdContent = Get-Content $stdMd.FullName -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
                        $stdVersion = if ($stdContent -match 'version:\s*"([^"]+)"') { $Matches[1] } else { "?" }
                        $stdUpdated = if ($stdContent -match 'updated:\s*"([^"]+)"') { $Matches[1] } else { "?" }
                        
                        # Track the dependency in Logan authority, not the runtime skill copy.
                        $depFile = Join-Path $ReportDirectory "deps-$($ls.Name).json"
                        $depData = @{ skill = $ls.Name; dep = $depClean; stdVersion = $stdVersion; stdUpdated = $stdUpdated; checked = (Get-Date -Format "yyyy-MM-dd HH:mm") }
                        if (Test-Path $depFile) {
                            $oldData = Get-Content $depFile -Raw -Encoding UTF8 | ConvertFrom-Json
                            if ($oldData.stdVersion -ne $stdVersion) {
                                $upgrades += [PSCustomObject]@{
                                    Skill = $ls.Name
                                    Type = "dependency-change"
                                    CurrentVersion = $ls.Version
                                    LatestVersion = "$($ls.Version)+${depClean} upgraded"
                                    SourceUrl = ""
                                    Risk = "low"
                                    Detail = "${depClean}: $($oldData.stdVersion) -> $stdVersion"
                                }
                            }
                        }
                        $depData | ConvertTo-Json | Out-File $depFile -Encoding UTF8
                    }
                }
            }
        }
    }
} else {
    $info += "No Logan self-built skills"
}

# ============================================
# Generate Report
# ============================================
$now = Get-Date -Format "yyyy-MM-dd HH:mm"
$report = @"
---
title: "Skill升级报告"
date: "$now"
type: "upgrade-report"
source: "SK1-monitor-upgrades"
---

# Skill 升级报告 — $(Get-Date -Format 'yyyy-MM-dd')

## 概览

- 扫描 Skill 总数: $($skills.Count)
- 发现可升级: $($upgrades.Count)
- 警告: $($warnings.Count)

## 来源分布

| 来源 | 数量 |
|------|------|
| Codex 内置市场 | $($marketSkills.Count) |
| GitHub 外源 | $($githubSkills.Count) |
| Logan 自建 | $($loganSkills.Count) |

## 可升级项

"@

if ($upgrades.Count -eq 0) {
    $report += "`n无可用升级。`n"
} else {
    $report += "`n| Skill | 类型 | 当前版本 | 新版本 | 风险 |`n"
    $report += "|-------|------|---------|--------|------|`n"
    foreach ($u in $upgrades) {
        $report += "| $($u.Skill) | $($u.Type) | $($u.CurrentVersion) | $($u.LatestVersion) | $($u.Risk) |`n"
    }
}

$report += @"

## 警告

"@

if ($warnings.Count -eq 0) {
    $report += "`n无警告。`n"
} else {
    foreach ($w in $warnings) {
        $report += "- $w`n"
    }
}

$report += @"

## 信息

"@
foreach ($i in $info) {
    $report += "- $i`n"
}

$report += @"

---

## 变更记录
- v1.0 ($now): 自动生成
"@

# Write per-skill evolution records + summary
$summaryFile = Join-Path $ReportDirectory "summary-$(Get-Date -Format 'yyyyMMdd').md"
[System.IO.File]::WriteAllText($summaryFile, $report, [System.Text.UTF8Encoding]::new($True))

# Per-skill report
foreach ($u in $upgrades) {
    $safeSkill = $u.Skill -replace '[\\/:*?"<>|]', '_'
    $skillReport = Join-Path $ReportDirectory "upgrade-$safeSkill-$(Get-Date -Format 'yyyyMMdd-HHmm').md"
        $skillContent = @"
---
skill: "$($u.Skill)"
type: "upgrade-detected"
current_version: "$($u.CurrentVersion)"
latest_version: "$($u.LatestVersion)"
upgrade_type: "$($u.Type)"
risk: "$($u.Risk)"
detected: "$now"
---
# Skill升级检测: $($u.Skill)
当前版本: $($u.CurrentVersion) -> 新版本: $($u.LatestVersion)
类型: $($u.Type) | 风险: $($u.Risk)
"@
    [System.IO.File]::WriteAllText($skillReport, $skillContent, [System.Text.UTF8Encoding]::new($True))
}

# Output summary
Write-Host "========================================"
Write-Host " Skill Upgrade Monitor"
Write-Host "========================================"
Write-Host " Scanned : $($skills.Count) skills"
Write-Host " Upgrades: $($upgrades.Count)"
Write-Host " Warnings: $($warnings.Count)"
Write-Host " Summary : $summaryFile"
Write-Host "========================================"

if ($upgrades.Count -gt 0) {
    Write-Host ""
    Write-Host "Upgrade candidates (per-skill reports in SK{n}-30-进化记录/):"
    foreach ($u in $upgrades) {
        Write-Host "  [$($u.Type)] $($u.Skill): $($u.CurrentVersion) -> $($u.LatestVersion)"
    }
}

exit 0
