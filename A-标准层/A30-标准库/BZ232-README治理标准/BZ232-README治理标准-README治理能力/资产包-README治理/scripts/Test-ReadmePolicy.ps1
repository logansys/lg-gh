<#
Test-ReadmePolicy.ps1

检查 Logan README 全生命周期治理是否符合 BZ232：
- 精确 README.md + 有效 YAML 例外 + 注册表记录 -> PASS
- 存量 README 或变体 -> LEGACY / LEGACY-VARIANT
- 新建未批准 README 或变体 -> VIOLATION / VARIANT
- 生产脚本自动创建 README -> CREATOR
- 隔离测试夹具 -> TEST（需包含 README-POLICY-TEST 标记）
- 运行前后新增 README -> RUNTIME-ADDED

默认扫描 A-标准层、K-事项层并跳过隐藏目录及历史/快照归档。
#>

[CmdletBinding()]
param(
    [string]$Root = 'D:\知识库\logan',
    [string]$ExceptionRegistryPath,
    [datetime]$PolicyEffective = [datetime]'2026-12-03T14:37:14',
    [switch]$FailOnLegacy,
    [switch]$FailOnVariants,
    [switch]$ScanCreators,
    [switch]$FailOnCreators,
    [string]$WriteBaselinePath,
    [string]$BaselinePath,
    [switch]$Json,
    [switch]$NoExit
)

$ErrorActionPreference = 'Stop'
$ScriptVersion = '1.1.0'
$Root = [IO.Path]::GetFullPath($Root)
if (-not $ExceptionRegistryPath) {
    $ExceptionRegistryPath = Join-Path $PSScriptRoot '..\README例外注册表.json'
}
$ExceptionRegistryPath = [IO.Path]::GetFullPath($ExceptionRegistryPath)
$scanRoots = @(
    (Join-Path $Root 'A-标准层'),
    (Join-Path $Root 'K-事项层')
) | Where-Object { Test-Path -LiteralPath $_ -PathType Container }

$excludedSegments = @(
    '\.git\',
    '\.obsidian\',
    '\.reasonix\',
    '\.workbuddy\',
    '\.workbuddy-ai\',
    '\.backup\',
    '\A98-回收站\',
    '\K98-回收站\',
    '\历史版本',
    '\事务快照',
    '\迁移前快照\',
    '\archive\',
    '\legacy-',
    '\tmp-',
    '\发布记录\',
    '\发布包装-',
    '\离线包\',
    '\模拟客户端\',
    '\removed-live-copy-',
    '\before\',
    '\after\',
    '\暂存\'
)

function Get-RelativePath {
    param([string]$FullPath)
    return $FullPath.Substring($Root.Length).TrimStart('\', '/').Replace('\', '/')
}

function Test-ExcludedPath {
    param([string]$RelativePath)
    $normalized = '\' + $RelativePath.Replace('/', '\')
    foreach ($segment in $excludedSegments) {
        if ($normalized.Contains($segment)) { return $true }
    }
    return $false
}

function Get-ScopedFiles {
    param(
        [string[]]$ScanRoots,
        [string]$NameLike,
        [string[]]$Extensions = @()
    )
    $rg = Get-Command rg -ErrorAction SilentlyContinue
    foreach ($scanRoot in $ScanRoots) {
        if ($rg) {
            foreach ($file in (& $rg.Source --files --hidden $scanRoot 2>$null)) {
                $item = [IO.FileInfo]::new($file)
                if ($NameLike -and $item.Name -notlike $NameLike) { continue }
                if ($Extensions.Count -gt 0 -and $Extensions -notcontains $item.Extension.ToLowerInvariant()) { continue }
                $relative = Get-RelativePath -FullPath $item.FullName
                if (Test-ExcludedPath -RelativePath $relative) { continue }
                $item
            }
            continue
        }
        $stack = [System.Collections.Generic.Stack[string]]::new()
        $stack.Push($scanRoot)
        while ($stack.Count -gt 0) {
            $dir = $stack.Pop()
            $relativeDir = Get-RelativePath -FullPath $dir
            if ($relativeDir -and (Test-ExcludedPath -RelativePath $relativeDir)) { continue }
            try {
                foreach ($file in [IO.Directory]::EnumerateFiles($dir, '*', [IO.SearchOption]::TopDirectoryOnly)) {
                    $item = [IO.FileInfo]::new($file)
                    if ($NameLike -and $item.Name -notlike $NameLike) { continue }
                    if ($Extensions.Count -gt 0 -and $Extensions -notcontains $item.Extension.ToLowerInvariant()) { continue }
                    $relative = Get-RelativePath -FullPath $item.FullName
                    if (Test-ExcludedPath -RelativePath $relative) { continue }
                    $item
                }
                foreach ($child in [IO.Directory]::EnumerateDirectories($dir, '*', [IO.SearchOption]::TopDirectoryOnly)) {
                    $relativeChild = Get-RelativePath -FullPath $child
                    if (-not (Test-ExcludedPath -RelativePath $relativeChild)) { $stack.Push($child) }
                }
            } catch {
                continue
            }
        }
    }
}

function Get-FrontmatterValue {
    param([string]$Text, [string]$Key)
    $lines = $Text -split "`r?`n"
    if ($lines.Count -lt 2 -or $lines[0].TrimStart([char]0xFEFF).Trim() -ne '---') { return $null }
    foreach ($line in $lines[1..($lines.Count - 1)]) {
        if ($line.Trim() -eq '---') { break }
        if ($line -match ('^\s*' + [regex]::Escape($Key) + '\s*:\s*(.*)$')) {
            return $Matches[1].Trim().Trim('"').Trim("'")
        }
    }
    return $null
}

function Get-ReadmeKind {
    param([string]$FileName)
    $base = [IO.Path]::GetFileName($FileName)
    $extension = [IO.Path]::GetExtension($base).ToLowerInvariant()
    if ($extension -notin @('.md', '.txt')) { return $null }
    if ($base -ieq 'README.md') { return 'exact' }
    if ($base -match '^(?i)README(?:[-_.].*)?\.(?:md|txt)$' -or $base -match '^(?i).+[-_]README\.(?:md|txt)$') {
        return 'variant'
    }
    return $null
}

function Test-PathGlob {
    param([string]$Path, [string]$Pattern)
    $normalizedPath = $Path.Replace('\', '/')
    $normalizedPattern = $Pattern.Replace('\', '/')
    return [System.Management.Automation.WildcardPattern]::new(
        $normalizedPattern,
        [System.Management.Automation.WildcardOptions]::IgnoreCase
    ).IsMatch($normalizedPath)
}

function Get-ExceptionEntry {
    param([string]$Path, [object[]]$Entries)
    foreach ($entry in $Entries) {
        if ([string]$entry.status -ne 'approved') { continue }
        if (Test-PathGlob -Path $Path -Pattern ([string]$entry.path_glob)) { return $entry }
    }
    return $null
}

function Get-ReadmeFiles {
    $result = New-Object System.Collections.Generic.List[object]
    foreach ($item in (Get-ScopedFiles -ScanRoots $scanRoots -NameLike '*README*')) {
        $kind = Get-ReadmeKind -FileName $item.Name
        if (-not $kind) { continue }
        $relative = Get-RelativePath -FullPath $item.FullName
        $result.Add([pscustomobject]@{
            FullName = $item.FullName
            Relative = $relative
            Kind = $kind
            LastWriteTime = $item.LastWriteTime
        })
    }
    return @($result | Sort-Object Relative)
}

function Get-CreatorFindings {
    $extensions = @('.ps1', '.psm1', '.py', '.js', '.mjs', '.cjs', '.ts', '.bat', '.cmd', '.sh')
    $patterns = @(
        @{ code = 'create-file'; regex = '(?i)\bNew-Item\b[^\r\n]*readme' },
        @{ code = 'write-content'; regex = '(?i)\b(?:Set-Content|Out-File|Add-Content)\b[^\r\n]*readme' },
        @{ code = 'write-dotnet'; regex = '(?i)\b(?:WriteAllText|WriteAllBytes|AppendAllText)\b[^\r\n]*readme' },
        @{ code = 'write-wrapper'; regex = '(?i)\b(?:Write-Utf8BomFileIfMissing|Write-Utf8Bom)\b[^\r\n]*readme' },
        @{ code = 'copy-file'; regex = '(?i)\bCopy-Item\b[^\r\n]*readme' },
        @{ code = 'readme-special-generator'; regex = '(?i)\bNew-ReadmeContent\b|SX事项文件库-README' },
        @{ code = 'required-array'; regex = '(?i)@\([^\r\n]*readme\.md[^\r\n]*\)' }
    )

    $findings = New-Object System.Collections.Generic.List[object]
    foreach ($item in (Get-ScopedFiles -ScanRoots $scanRoots -Extensions $extensions)) {
        $relative = Get-RelativePath -FullPath $item.FullName
        if ($relative -ieq (Get-RelativePath -FullPath $PSCommandPath)) { continue }

        $lines = @(Get-Content -LiteralPath $item.FullName -Encoding utf8 -ErrorAction SilentlyContinue)
        $content = $lines -join "`n"
        $classification = if ($content -match 'README-POLICY-TEST') {
            'TEST'
        } elseif ($content -match 'README-POLICY-EXTERNAL') {
            'EXTERNAL'
        } elseif ($content -match 'README-POLICY-RETIRED') {
            'RETIRED'
        } else {
            'CREATOR'
        }
        for ($i = 0; $i -lt $lines.Count; $i++) {
            foreach ($pattern in $patterns) {
                if ($lines[$i] -match $pattern.regex) {
                    $findings.Add([pscustomobject]@{
                        path = $relative
                        line = $i + 1
                        code = $pattern.code
                        classification = $classification
                        text = $lines[$i].Trim()
                    })
                    break
                }
            }
        }
    }
    return @($findings | Sort-Object path, line, code)
}

function Get-ReadmeBaseline {
    param([object[]]$Files)
    $items = @($Files | ForEach-Object {
        [pscustomobject]@{
            path = $_.Relative
            kind = $_.Kind
            last_write_time = $_.LastWriteTime.ToString('o')
        }
    })
    return [ordered]@{
        schema_version = '1.0'
        standard = 'BZ232-README治理标准'
        generated_at = (Get-Date -Format 'o')
        root = $Root
        files = $items
    }
}

$registry = $null
$registryError = ''
if (Test-Path -LiteralPath $ExceptionRegistryPath -PathType Leaf) {
    try {
        $registry = Get-Content -LiteralPath $ExceptionRegistryPath -Raw -Encoding UTF8 | ConvertFrom-Json
    } catch {
        $registryError = $_.Exception.Message
    }
} else {
    $registryError = "例外注册表不存在: $ExceptionRegistryPath"
}
$registryEntries = if ($registry -and $registry.entries) { @($registry.entries) } else { @() }

$files = Get-ReadmeFiles
if ($WriteBaselinePath) {
    $baseline = Get-ReadmeBaseline -Files $files
    $baselineFull = [IO.Path]::GetFullPath($WriteBaselinePath)
    New-Item -ItemType Directory -Force -Path (Split-Path $baselineFull -Parent) | Out-Null
    [IO.File]::WriteAllText($baselineFull, ($baseline | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
}

$results = New-Object System.Collections.Generic.List[object]
foreach ($file in $files) {
    $text = [IO.File]::ReadAllText($file.FullName, [Text.Encoding]::UTF8)
    $exception = Get-FrontmatterValue -Text $text -Key 'readme_exception'
    $status = Get-FrontmatterValue -Text $text -Key 'status'
    $registered = if ($exception -eq 'approved') { Get-ExceptionEntry -Path $file.Relative -Entries $registryEntries } else { $null }
    $reviewDue = if ($registered) { [string]$registered.review_due } else { '' }
    $expired = $false
    if ($reviewDue) {
        try { $expired = [datetime]$reviewDue -lt (Get-Date).Date } catch { $expired = $true }
    }

    $classification = if ($file.Kind -eq 'variant') {
        if ($status -eq 'legacy-readme' -or $file.LastWriteTime -lt $PolicyEffective) { 'LEGACY-VARIANT' } else { 'VARIANT' }
    } elseif ($exception -eq 'approved') {
        if ($registryError -or -not $registered) { 'REGISTRY-MISSING' }
        elseif ($expired) { 'REGISTRY-EXPIRED' }
        else { 'PASS' }
    } elseif ($status -eq 'legacy-readme' -or $file.LastWriteTime -lt $PolicyEffective) {
        'LEGACY'
    } else {
        'VIOLATION'
    }

    $results.Add([pscustomobject]@{
        path = $file.Relative
        kind = $file.Kind
        classification = $classification
        status = $status
        readme_exception = $exception
        registry_id = if ($registered) { [string]$registered.id } else { '' }
        review_due = $reviewDue
    })
}

$creatorFindings = if ($ScanCreators) { Get-CreatorFindings } else { @() }
$runtimeAdded = @()
if ($BaselinePath) {
    $baselineFull = [IO.Path]::GetFullPath($BaselinePath)
    if (-not (Test-Path -LiteralPath $baselineFull -PathType Leaf)) {
        $runtimeAdded = @([pscustomobject]@{ path = $baselineFull; kind = 'baseline'; classification = 'RUNTIME-ADDED'; reason = 'baseline-missing' })
    } else {
        try {
            $baseline = Get-Content -LiteralPath $baselineFull -Raw -Encoding UTF8 | ConvertFrom-Json
            $before = @($baseline.files | ForEach-Object { [string]$_.path })
            $runtimeAdded = @($results | Where-Object { $_.path -notin $before } | ForEach-Object {
                [pscustomobject]@{ path = $_.path; kind = $_.kind; classification = 'RUNTIME-ADDED'; reason = 'new-after-baseline' }
            })
        } catch {
            $runtimeAdded = @([pscustomobject]@{ path = $baselineFull; kind = 'baseline'; classification = 'RUNTIME-ADDED'; reason = $_.Exception.Message })
        }
    }
}

$summary = [ordered]@{
    root = $Root
    exception_registry = $ExceptionRegistryPath
    total = $results.Count
    pass = @($results | Where-Object classification -eq 'PASS').Count
    legacy = @($results | Where-Object { $_.classification -in @('LEGACY', 'LEGACY-VARIANT') }).Count
    violation = @($results | Where-Object { $_.classification -in @('VIOLATION', 'VARIANT', 'REGISTRY-MISSING', 'REGISTRY-EXPIRED') }).Count
    variant = @($results | Where-Object { $_.kind -eq 'variant' }).Count
    creator = @($creatorFindings | Where-Object classification -eq 'CREATOR').Count
    creator_test = @($creatorFindings | Where-Object classification -eq 'TEST').Count
    creator_external = @($creatorFindings | Where-Object classification -eq 'EXTERNAL').Count
    creator_retired = @($creatorFindings | Where-Object classification -eq 'RETIRED').Count
    runtime_added = $runtimeAdded.Count
    registry_error = $registryError
    results = @($results | Sort-Object classification, path)
    creator_findings = @($creatorFindings)
    runtime_added_findings = @($runtimeAdded)
}

if ($Json) {
    $summary | ConvertTo-Json -Depth 10
} else {
    "ROOT: $Root"
    "TOTAL=$($summary.total) PASS=$($summary.pass) LEGACY=$($summary.legacy) VIOLATION=$($summary.violation) VARIANT=$($summary.variant) CREATOR=$($summary.creator) CREATOR_TEST=$($summary.creator_test) CREATOR_EXTERNAL=$($summary.creator_external) CREATOR_RETIRED=$($summary.creator_retired) RUNTIME_ADDED=$($summary.runtime_added)"
    $results | Sort-Object classification, path | ForEach-Object {
        "{0,-18} {1}" -f $_.classification, $_.path
    }
    $creatorFindings | ForEach-Object {
        "{0,-18} {1}:{2} [{3}] {4}" -f $_.classification, $_.path, $_.line, $_.code, $_.text
    }
    $runtimeAdded | ForEach-Object {
        "{0,-18} {1} [{2}]" -f $_.classification, $_.path, $_.reason
    }
}

$failed = $summary.violation -gt 0 -or
    $summary.runtime_added -gt 0 -or
    ($FailOnLegacy -and $summary.legacy -gt 0) -or
    ($FailOnVariants -and $summary.variant -gt 0) -or
    ($FailOnCreators -and $summary.creator -gt 0)
if (-not $NoExit) {
    if ($failed) { exit 1 }
    exit 0
}
