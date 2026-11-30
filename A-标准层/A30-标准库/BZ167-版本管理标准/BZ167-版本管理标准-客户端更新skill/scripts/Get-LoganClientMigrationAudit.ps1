[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$LoganRoot,
    [string]$OutputPath
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($LoganRoot).TrimEnd('\','/')
$currentLayers = @('A-标准层','K-事项层')
$retiredLayers = @('T-记忆层','Y-邮件层','V-发布层','U-运行层','Z-临时层','H-会话层','B-标准孵化层','F-基础信息层','Q-输入层','S-输出层')
$issues = [System.Collections.Generic.List[object]]::new()

function Add-Issue([string]$Code,[string]$Path,[string]$Message) {
    $issues.Add([pscustomobject][ordered]@{code=$Code;path=$Path;message=$Message})
}

$layers = foreach ($name in ($currentLayers + $retiredLayers)) {
    $path = Join-Path $root $name
    $files = if (Test-Path -LiteralPath $path -PathType Container) {
        @(Get-ChildItem -LiteralPath $path -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\历史版本-' })
    } else { @() }
    [pscustomobject]@{
        layer=$name
        status=if ($retiredLayers -contains $name) {'retired'} else {'current'}
        exists=(Test-Path -LiteralPath $path -PathType Container)
        files=$files.Count
        bytes=($files | Measure-Object Length -Sum).Sum
    }
}

foreach ($r in ($layers | Where-Object { $_.status -eq 'retired' -and $_.exists })) {
    Add-Issue 'RETIRED_LAYER_PRESENT' $r.layer "退役层仍有 $($r.files) 个文件；必须先盘点、迁移、校验"
}

$registryPath = Join-Path $root 'K-事项层\K20-事项注册\事项注册表-Item-Registry.md'
$registryRows = @()
$registryHeader = @()
if (Test-Path -LiteralPath $registryPath -PathType Leaf) {
    $lines = @(Get-Content -LiteralPath $registryPath -Encoding UTF8)
    $headerLine = $lines | Where-Object { $_ -match '^\|\s*SX编号\s*\|' } | Select-Object -First 1
    if ($headerLine) {
        $registryHeader = @($headerLine.Trim().Trim('|') -split '\|' | ForEach-Object { $_.Trim() })
    } else {
        Add-Issue 'REGISTRY_HEADER' $registryPath '未找到 K20 标准主表头'
    }
    foreach ($line in $lines) {
        if ($line -notmatch '^\|\s*SX(\d+)\s*\|') { continue }
        $rowItemId = "SX$($Matches[1])"
        $cells = @($line.Trim().Trim('|') -split '\|' | ForEach-Object { $_.Trim() })
        if ($cells.Count -lt 3) { continue }
        $pathIndex = -1
        for ($i=0; $i -lt $registryHeader.Count; $i++) {
            if ($registryHeader[$i] -match '位置|路径') { $pathIndex = $i; break }
        }
        $registryRows += [pscustomobject]@{
            item_id=$rowItemId
            name=$cells[1]
            state=$cells[2]
            path=if ($pathIndex -ge 0 -and $pathIndex -lt $cells.Count) { $cells[$pathIndex] } else { '' }
            raw=$line
        }
    }
} else {
    Add-Issue 'REGISTRY_MISSING' $registryPath 'K20 事项注册表缺失'
}

$duplicateRegistry = $registryRows | Group-Object item_id | Where-Object Count -gt 1
foreach ($g in $duplicateRegistry) {
    Add-Issue 'REGISTRY_DUPLICATE_ID' $registryPath "$($g.Name) 重复 $($g.Count) 行"
}

$k30 = Join-Path $root 'K-事项层\K30-事项库'
$itemDirs = @()
if (Test-Path -LiteralPath $k30 -PathType Container) {
    $direct = @(Get-ChildItem -LiteralPath $k30 -Directory -ErrorAction SilentlyContinue)
    $itemDirs = @($direct | Where-Object Name -match '^SX\d+-')
    foreach ($unexpected in ($direct | Where-Object Name -notmatch '^SX\d+-')) {
        Add-Issue 'K30_NON_ITEM_DIR' $unexpected.FullName 'K30 只允许直接存放 SX 事项目录；事项区中间层已废止'
    }
}
foreach ($dir in $itemDirs) {
    if ($dir.Name -notmatch '^(SX\d+)-') { continue }
    $itemId = $Matches[1]
    $registered = @($registryRows | Where-Object item_id -eq $itemId)
    if ($registered.Count -eq 0 -and $itemId -ne 'SX99') { Add-Issue 'ITEM_UNREGISTERED' $dir.FullName "$itemId 存在实体但 K20 未登记" }
    $mainDoc = Join-Path $dir.FullName ($dir.Name + '.md')
    if (-not (Test-Path -LiteralPath $mainDoc -PathType Leaf)) { Add-Issue 'ITEM_MAIN_DOC_MISSING' $dir.FullName "$itemId 缺少根主文档 $($dir.Name).md" }
    if ($itemId -ne 'SX99' -and (Test-Path -LiteralPath $mainDoc -PathType Leaf)) {
        $text = [IO.File]::ReadAllText($mainDoc, [Text.Encoding]::UTF8)
        if ($text -match '(?m)^item_id:\s*["'']?([^"''\r\n]+)') {
            $docId = $Matches[1].Trim()
            if ($docId -ne $itemId) { Add-Issue 'ITEM_FIELD_MISMATCH' $mainDoc "目录 ID=$itemId，主文档 item_id=$docId" }
        } else {
            Add-Issue 'ITEM_FIELD_MISSING' $mainDoc "$itemId 主文档缺少 item_id"
        }
    }
    foreach ($entry in $registered) {
        if ($entry.path) {
            $normalized = $entry.path.Replace('/', '\')
            if (-not $dir.FullName.EndsWith('\' + $normalized, [StringComparison]::OrdinalIgnoreCase)) {
                Add-Issue 'REGISTRY_PATH_MISMATCH' $registryPath "$itemId 登记路径=$($entry.path)，实际=$($dir.FullName.Substring($root.Length+1))"
            }
        }
    }
    $legacyDirs = @(Get-ChildItem -LiteralPath $dir.FullName -Directory | Where-Object {
        $_.Name -match '^\d{2}-' -and $_.Name -notmatch '^(02|10|20|30|90|98)-'
    })
    foreach ($legacy in $legacyDirs) { Add-Issue 'ITEM_LEGACY_CONTAINER' $legacy.FullName '事项内仍是旧数字容器；需映射到 -文件库/-暂存 后重接链接' }
}

foreach ($entry in $registryRows) {
    if (-not ($itemDirs | Where-Object Name -like "$($entry.item_id)-*")) {
        Add-Issue 'REGISTRY_MISSING_ENTITY' $registryPath "$($entry.item_id) 已登记但 K30 未找到同名事项目录"
    }
}

$report = [ordered]@{
    schema_version='1.0'
    root=$root
    generated_at=(Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    layers=@($layers)
    registry_header=$registryHeader
    registry_rows=$registryRows.Count
    item_dirs=$itemDirs.Count
    issue_count=$issues.Count
    issues=@($issues)
}

$json = $report | ConvertTo-Json -Depth 8
if ($OutputPath) {
    $parent = Split-Path -Parent $OutputPath
    if ($parent) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
    [IO.File]::WriteAllText($OutputPath, $json, [Text.UTF8Encoding]::new($false))
}
$json
