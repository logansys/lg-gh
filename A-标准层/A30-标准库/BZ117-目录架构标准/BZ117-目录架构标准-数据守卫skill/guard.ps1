# SK110-数据守卫 — guard.ps1
# Logan 文件系统操作守卫核心脚本
# 版本: 2.0 | 创建: 2026-07-08 | creator: logan-codex | commander: logan-nh
# v2.0 (2026-11-22): K30 取消事项区，重复编号扫描恢复直接事项清单。
# v1.8 (2026-11-19): Z 顶层退役；历史检索仅跳过 A98/K98/历史版本，不再识别 Z 路径。
# v1.7 (2026-11-18): Y 顶层退役；YJ 扫描路径改由 K20 mail_management.content_root 解析。
# v1.6 (2026-11-17): V 层退役，移除 V30/FB 专属扫描；发布记录改由发布管理事项治理。
# v1.4 (2026-11-16): 创建目录预检只阻断目标编号冲突，不再因同目录其他历史重复编号误阻断唯一新编号。
# v1.3 (2026-11-06): 实例根显式解析；编号扫描切换为现行 A/K/Y/U/V 层，移除 P/Q/S 退役路径。

param(
    [Parameter(Mandatory=$true)]
    [ValidateSet("preflight", "enforce-encoding", "check-frontmatter", "log", "relink", "audit", "scan-duplicates")]
    [string]$Action,

    [string]$TargetPath,
    [string]$OldPath,
    [string]$NewPath,
    [string]$OperationType,
    [string]$AgentName = "unknown",
    [string]$LoganRoot
)

$ErrorActionPreference = "Stop"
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

function Get-MailManagementRoot([string]$Root) {
    $bindingPath = Join-Path $Root 'K-事项层\K20-事项注册\实例启动绑定.json'
    if (-not (Test-Path -LiteralPath $bindingPath -PathType Leaf)) { return $null }
    try {
        $binding = Get-Content -LiteralPath $bindingPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $role = $binding.roles.mail_management
        if ($null -eq $role -or [string]::IsNullOrWhiteSpace([string]$role.content_root)) { return $null }
        return (Join-Path $Root ([string]$role.content_root -replace '/','\'))
    } catch {
        return $null
    }
}

$envCandidate = [Environment]::GetEnvironmentVariable('LOGAN_ROOT', 'Process')
$LOGAN_ROOT = Resolve-LoganRoot($LoganRoot)
if (-not $LOGAN_ROOT -and $envCandidate) { $LOGAN_ROOT = Resolve-LoganRoot($envCandidate) }
if (-not $LOGAN_ROOT) { throw 'Logan root not found; pass -LoganRoot explicitly' }
function Resolve-LoganRuntimeRoot {
    param([string]$Root)
    $bindingPath = Join-Path $Root 'K-事项层\K20-事项注册\实例启动绑定.json'
    if (Test-Path -LiteralPath $bindingPath -PathType Leaf) {
        try {
            $binding = Get-Content -LiteralPath $bindingPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $rel = [string]$binding.roles.runtime_management.content_root
            if (-not [string]::IsNullOrWhiteSpace($rel)) {
                return [IO.Path]::GetFullPath((Join-Path $Root ($rel -replace '/','\')))
            }
        } catch { }
    }
    throw 'runtime_management.content_root 未解析；拒绝回退到 Logan 库外日志目录'
}
$RUNTIME_ROOT = Resolve-LoganRuntimeRoot $LOGAN_ROOT
$LOG_DIR = Join-Path $RUNTIME_ROOT 'active/记录/操作日志'

# Python 解释器探测（BZ223 校验器依赖）
$PY_CMD = $null
$PY_HEAD = @()
if (Get-Command py -ErrorAction SilentlyContinue) { $PY_CMD = "py"; $PY_HEAD = @("-3") }
elseif (Get-Command python -ErrorAction SilentlyContinue) { $PY_CMD = "python"; $PY_HEAD = @() }

# 确保日志目录存在
if (-not (Test-Path -LiteralPath $LOG_DIR)) {
    New-Item -ItemType Directory -Path $LOG_DIR -Force | Out-Null
}

# ============================================
# 工具函数
# ============================================

function Write-GuardLog {
    param([string]$Level, [string]$Message, [string]$Details = "")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logFile = Join-Path $LOG_DIR "guard-$(Get-Date -Format 'yyyyMMdd').md"
    $entry = "`n---`n**[$Level]** $timestamp | $Message  `n$Details`n"
    $encoding = [System.Text.UTF8Encoding]::new($True)
    if (-not (Test-Path -LiteralPath $logFile)) {
        [System.IO.File]::WriteAllText($logFile, "", $encoding)
    }
    [System.IO.File]::AppendAllText($logFile, $entry, $encoding)
}

function Test-Utf8Bom {
    param([string]$Path)
    if (-not (Test-Path $Path)) { return $false }
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    return ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
}

function Get-NextAvailableNumber {
    param([string]$ParentDir, [string]$PrefixPattern)
    $existing = Get-ChildItem $ParentDir -Directory | ForEach-Object {
        if ($_.Name -match "^$PrefixPattern(\d+)") { [int]$Matches[1] }
    }
    if ($existing.Count -eq 0) { return 1 }
    return ($existing | Measure-Object -Maximum).Maximum + 1
}

function Find-DuplicateNumbers {
    param([string]$ParentDir, [string]$PrefixPattern)
    $nums = @{}
    $dupes = @()
    Get-ChildItem $ParentDir -Directory | ForEach-Object {
        if ($_.Name -match "^($PrefixPattern\d+)") {
            $key = $Matches[1]
            if ($nums[$key]) {
                $dupes += "⚠️ 重复: $($_.Name) ←→ $($nums[$key])"
            } else {
                $nums[$key] = $_.Name
            }
        }
    }
    return $dupes
}

function Test-NamingCompliance {
    param([string]$Name, [string]$Type)
    # A1510 MUST-10: Skill文件夹 SK{n}-{中文名称}-Skill
    # A0505: 编号前缀规则
    switch ($Type) {
        "skill_folder" {
            return $Name -match '^SK\d+-.+'
        }
        "a_standard" {
            return $Name -match '^(BZ|NL|MB|SK)\d+-.+'
        }
        "item_folder" {
            return $Name -match '^SX\d+-.+'
        }
        "q_folder" {
            return $Name -match '^Q\d+-.+'
        }
        "s_folder" {
            return $Name -match '^S\d+-.+'
        }
        "p_pool" {
            return $Name -match '^P\d+-.+'
        }
        default {
            return $Name -match '^[A-Z]+\d+-.+'
        }
    }
}

# ============================================
# 核心动作
# ============================================

switch ($Action) {

    # ---- 预检拦截 ----
    "preflight" {
        Write-Host "SK110-数据守卫: 预检拦截 - $TargetPath"
        
        if ($OperationType -eq "create_directory" -and $TargetPath) {
            $parentDir = Split-Path $TargetPath -Parent
            $dirName = Split-Path $TargetPath -Leaf
            
            # 从目录名提取前缀
            if ($dirName -match '^([A-Z]+)(\d+)-') {
                $prefix = $Matches[1]
                $number = [int]$Matches[2]
                
                # 检查编号冲突
                $targetKey = "$prefix$number"
                $sameNumber = @(Get-ChildItem $parentDir -Directory | Where-Object {
                    $_.Name -match "^($([regex]::Escape($prefix))\d+)" -and $Matches[1] -eq $targetKey
                })
                if ($sameNumber.Count -gt 0) {
                    $msg = "编号冲突！`n目标编号 $targetKey 已存在于：`n" + (($sameNumber | ForEach-Object { $_.Name }) -join "`n")
                    Write-Host $msg -ForegroundColor Red
                    Write-GuardLog -Level "BLOCKED" -Message "编号冲突" -Details $msg
                    exit 1
                }
                
                # 验证命名合规
                if (-not (Test-NamingCompliance -Name $dirName -Type "skill_folder")) {
                    $msg = "命名不合规: $dirName（参考 A1510 MUST-10）"
                    Write-Host $msg -ForegroundColor Yellow
                    Write-GuardLog -Level "WARN" -Message "命名不合规" -Details $msg
                }
                
                Write-Host "预检通过: $dirName (编号 $prefix$number 无冲突)" -ForegroundColor Green
            }
        }
        
        if ($OperationType -eq "write_file" -and $TargetPath -and $TargetPath -match '\.md$') {
            Write-Host "SK110: 写文件预检 - $TargetPath（将强制UTF-8 BOM）" -ForegroundColor Cyan
        }
        
        exit 0
    }

    # ---- 编码强制 ----
    "enforce-encoding" {
        if (-not $TargetPath) { Write-Host "SK110: 缺少TargetPath"; exit 1 }
        
        $hasBom = Test-Utf8Bom -Path $TargetPath
        if ($hasBom) {
            Write-Host "✅ UTF-8 BOM: $TargetPath" -ForegroundColor Green
            exit 0
        } else {
            Write-Host "❌ 缺少 UTF-8 BOM: $TargetPath" -ForegroundColor Red
            Write-Host "   请使用 [System.IO.File]::WriteAllText(..., [System.Text.UTF8Encoding]::new(`$True)) 重写"
            Write-GuardLog -Level "BLOCKED" -Message "编码不合规" -Details "文件缺少UTF-8 BOM: $TargetPath"
            exit 1
        }
    }

    # ---- 操作日志 ----
    # ---- frontmatter 合规（BZ223）----
    "check-frontmatter" {
        if (-not $TargetPath) { Write-Host "SK110: 缺少TargetPath"; exit 1 }
        $fmValidator = Join-Path $LOGAN_ROOT 'A-标准层/A30-标准库/BZ223-YAML元数据标准/scripts/validate-frontmatter.py'
        if (-not (Test-Path -LiteralPath $fmValidator)) {
            Write-Host "❌ 未找到 BZ223 校验器: $fmValidator" -ForegroundColor Red
            Write-GuardLog -Level "BLOCKED" -Message "frontmatter校验器缺失" -Details $fmValidator
            exit 2
        }
        if (-not $PY_CMD) {
            Write-Host "⚠️ 未找到 Python 解释器，跳过 frontmatter 校验" -ForegroundColor Yellow
            exit 0
        }
        & $PY_CMD @PY_HEAD $fmValidator --path $TargetPath
        exit $LASTEXITCODE
    }

    # ---- 操作日志 ----
    "log" {
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        Write-GuardLog -Level "INFO" -Message $OperationType -Details @"
操作: $OperationType
目标: $TargetPath
时间: $timestamp
Agent: $AgentName
结果: success
"@
        Write-Host "SK110: 已记录操作日志 → $OperationType $TargetPath"
        exit 0
    }

    # ---- 重命名联动 ----
    "relink" {
        if (-not $OldPath -or -not $NewPath) {
            Write-Host "SK110: relink需要 OldPath 和 NewPath 参数"; exit 1
        }
        
        $oldRel = $OldPath -replace [regex]::Escape($LOGAN_ROOT), ""
        $newRel = $NewPath -replace [regex]::Escape($LOGAN_ROOT), ""
        
        Write-Host "SK110: 重命名联动扫描..."
        Write-Host "  旧路径: $oldRel"
        Write-Host "  新路径: $newRel"
        
        $affected = @()
        Get-ChildItem $LOGAN_ROOT -Recurse -Filter "*.md" | ForEach-Object {
            # 跳过归档区
            if ($_.FullName -match '(A98-回收站|K98-回收站|_历史版本)') { return }
            
            $content = [System.IO.File]::ReadAllText($_.FullName, [System.Text.UTF8Encoding]::new($True))
            $relPath = $_.FullName -replace [regex]::Escape($LOGAN_ROOT), ""
            
            # 检查包含旧路径的引用（多种格式）
            $patterns = @(
                [regex]::Escape($oldRel),
                [regex]::Escape($OldPath)
            )
            foreach ($pat in $patterns) {
                if ($content -match $pat) {
                    $affected += $relPath
                    $newContent = $content -replace $pat, $newRel
                    [System.IO.File]::WriteAllText($_.FullName, $newContent, [System.Text.UTF8Encoding]::new($True))
                    Write-Host "  已更新: $relPath" -ForegroundColor Yellow
                    break
                }
            }
        }
        
        if ($affected.Count -eq 0) {
            Write-Host "  无引用需要更新" -ForegroundColor Gray
        } else {
            Write-Host "  共更新 $($affected.Count) 个文件" -ForegroundColor Green
        }
        Write-GuardLog -Level "INFO" -Message "重命名联动" -Details "旧: $oldRel → 新: $newRel`n影响文件: $($affected.Count)"
        exit 0
    }

    # ---- 合规验证 ----
    "audit" {
        Write-Host "SK110-数据守卫: 合规验证 - $TargetPath"
        
        $issues = @()
        
        # 检查 UTF-8 BOM
        if ($TargetPath -match '\.md$') {
            if (-not (Test-Utf8Bom -Path $TargetPath)) {
                $issues += "❌ 编码: 缺少 UTF-8 BOM (A4010)"
            } else {
                Write-Host "  ✅ UTF-8 BOM" -ForegroundColor Green
            }
        }
        
        # 检查命名合规
        $dirName = Split-Path $TargetPath -Leaf
        if ($dirName -match '^SK\d+') {
            if ($dirName -notmatch '^SK\d+-.+') {
                $issues += "❌ 命名: Skill文件夹格式不符 (A1510 MUST-10)"
            } else {
                Write-Host "  ✅ 命名合规" -ForegroundColor Green
            }
        }
        
        # 检查编号唯一性
        $parentDir = Split-Path $TargetPath -Parent
        if (Test-Path $parentDir) {
            $dupes = Find-DuplicateNumbers -ParentDir $parentDir -PrefixPattern "SK"
            if ($dupes.Count -gt 0) {
                $issues += "❌ 编号冲突: $($dupes.Count) 个重复"
            } else {
                Write-Host "  ✅ 编号唯一" -ForegroundColor Green
            }
        }
        
        # 检查 frontmatter 合规（BZ223 旁路模式：只告警，不阻塞）
        if ($TargetPath -match '\.md$') {
            $fmValidator = Join-Path $LOGAN_ROOT 'A-标准层/A30-标准库/BZ223-YAML元数据标准/scripts/validate-frontmatter.py'
            if ((Test-Path -LiteralPath $fmValidator) -and $PY_CMD) {
                $fmOut = & $PY_CMD @PY_HEAD $fmValidator --path $TargetPath --quiet 2>&1 | Out-String
                if ($LASTEXITCODE -ne 0) {
                    Write-Host "  ⚠️ frontmatter: 存在不合规项（BZ223 旁路告警，不阻塞）" -ForegroundColor Yellow
                    Write-GuardLog -Level "WARN" -Message "frontmatter 不合规（旁路告警）" -Details ($fmOut.Trim())
                } else {
                    Write-Host "  ✅ frontmatter 合规" -ForegroundColor Green
                }
            } else {
                Write-Host "  ⚠️ frontmatter: 校验器或 Python 缺失，跳过" -ForegroundColor Yellow
            }
        }

        if ($issues.Count -gt 0) {
            Write-Host ($issues -join "`n") -ForegroundColor Red
            Write-GuardLog -Level "FAIL" -Message "合规验证失败" -Details ($issues -join "`n")
            exit 1
        }
        
        Write-Host "✅ 合规验证全部通过" -ForegroundColor Green
        exit 0
    }

    # ---- 全库扫描重复编号 ----
    "scan-duplicates" {
        Write-Host "SK110: 全库扫描重复编号..."
        $allIssues = @()
        
        $mailRoot = Get-MailManagementRoot $LOGAN_ROOT
        $scanSpecs = @(
            @{ Path = (Join-Path $LOGAN_ROOT 'A-标准层/A30-标准库'); Prefix = 'BZ'; Label = 'A30-BZ' },
            @{ Path = (Join-Path $LOGAN_ROOT 'K-事项层/K30-事项库'); Prefix = 'SX'; Label = 'K30-SX' },
            @{ Path = (Join-Path $RUNTIME_ROOT 'active/记录'); Prefix = 'YX'; Label = 'RUNTIME-YX' },
            @{ Path = (Join-Path $LOGAN_ROOT 'K-事项层/K30-事项库'); Prefix = 'FB'; Label = 'K30-FB' }
        )
        if ($mailRoot) { $scanSpecs += @{ Path = (Join-Path $mailRoot 'Y30-邮件库'); Prefix = 'YJ'; Label = 'MAIL-YJ' } }
        foreach ($spec in $scanSpecs) {
            if (-not (Test-Path -LiteralPath $spec.Path -PathType Container)) { continue }
            $dupes = Find-DuplicateNumbers -ParentDir $spec.Path -PrefixPattern $spec.Prefix
            if ($dupes.Count -gt 0) { $allIssues += "$($spec.Label):`n" + ($dupes -join "`n") }
        }
        
        if ($allIssues.Count -gt 0) {
            Write-Host ($allIssues -join "`n`n") -ForegroundColor Red
            Write-Host "`n共发现 $($allIssues.Count) 处编号重复" -ForegroundColor Red
        } else {
            Write-Host "✅ 全库编号唯一，无重复" -ForegroundColor Green
        }
        
        Write-GuardLog -Level "INFO" -Message "全库扫描" -Details "重复数: $($allIssues.Count)"
        exit 0
    }

    default {
        Write-Host "SK110: 未知操作 $Action"
        exit 1
    }
}
