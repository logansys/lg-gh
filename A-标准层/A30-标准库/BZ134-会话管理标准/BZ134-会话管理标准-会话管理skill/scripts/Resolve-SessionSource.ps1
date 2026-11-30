[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$RegistryPath,
    [string]$ArtifactPath,
    [string]$CodexHome,
    [string]$WorkBuddyHome,
    [string]$OutputPath,
    [switch]$IncludeEvents,
    [switch]$RequireResolved
)

$ErrorActionPreference = 'Stop'

if (-not $CodexHome) {
    $CodexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $HOME '.codex' }
}
if (-not $WorkBuddyHome) {
    $WorkBuddyHome = if ($env:WORKBUDDY_HOME) { $env:WORKBUDDY_HOME } else { Join-Path $HOME '.workbuddy' }
}

$CodexSessionsRoot = Join-Path $CodexHome 'sessions'
$WorkBuddyProjectsRoot = Join-Path $WorkBuddyHome 'projects'

function Read-SharedLines {
    param([Parameter(Mandatory)][string]$Path)
    $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    try {
        $reader = [IO.StreamReader]::new($stream, [Text.Encoding]::UTF8, $true)
        try {
            while (-not $reader.EndOfStream) { $reader.ReadLine() }
        } finally {
            $reader.Dispose()
        }
    } finally {
        $stream.Dispose()
    }
}

function Get-FullPath {
    param([string]$Path)
    return [IO.Path]::GetFullPath([Environment]::ExpandEnvironmentVariables($Path))
}

function Test-UnderRoot {
    param([string]$Path, [string]$Root)
    $full = (Get-FullPath $Path).TrimEnd('\', '/')
    $base = (Get-FullPath $Root).TrimEnd('\', '/')
    return $full.Equals($base, [StringComparison]::OrdinalIgnoreCase) -or
        $full.StartsWith($base + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)
}

function Find-SessionFile {
    param([string]$Tool, [string]$SessionId, [string]$NativePath)
    if ($NativePath -and (Test-Path -LiteralPath $NativePath -PathType Leaf)) {
        return Get-FullPath $NativePath
    }
    if ($Tool -eq 'codex') {
        if (-not (Test-Path -LiteralPath $CodexSessionsRoot -PathType Container)) { return $null }
        $match = Get-ChildItem -LiteralPath $CodexSessionsRoot -Recurse -File -Filter "*$SessionId.jsonl" -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($match) { return $match.FullName }
        return $null
    }
    if ($Tool -eq 'workbuddy') {
        if (-not (Test-Path -LiteralPath $WorkBuddyProjectsRoot -PathType Container)) { return $null }
        $match = Get-ChildItem -LiteralPath $WorkBuddyProjectsRoot -Recurse -File -Filter "$SessionId.jsonl" -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($match) { return $match.FullName }
        return $null
    }
    return $null
}

function Read-CodexSession {
    param([string]$Path, [string[]]$TurnIds)
    $wanted = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($id in @($TurnIds)) { if ($id) { [void]$wanted.Add($id) } }
    $currentTurn = $null
    $events = [Collections.Generic.List[object]]::new()
    foreach ($line in Read-SharedLines $Path) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try { $record = $line | ConvertFrom-Json } catch { continue }
        if ([string]$record.type -eq 'turn_context' -and $record.payload.turn_id) {
            $currentTurn = [string]$record.payload.turn_id
        }
        if ($record.payload.turn_id) { $currentTurn = [string]$record.payload.turn_id }
        if ($wanted.Contains([string]$currentTurn)) { $events.Add($record) }
    }
    return $events
}

function Read-WorkBuddySession {
    param([string]$Path, [string[]]$TurnIds)
    $wanted = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($id in @($TurnIds)) { if ($id) { [void]$wanted.Add($id) } }
    $currentTurn = $null
    $events = [Collections.Generic.List[object]]::new()
    foreach ($line in Read-SharedLines $Path) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try { $record = $line | ConvertFrom-Json } catch { continue }
        if ([string]$record.type -eq 'message' -and [string]$record.role -eq 'user' -and $record.id) {
            $currentTurn = [string]$record.id
        }
        if ($wanted.Contains([string]$currentTurn)) { $events.Add($record) }
    }
    return $events
}

function Read-MarkdownRegistry {
    param([string]$Path)
    $lines = @(Get-Content -LiteralPath $Path -Encoding UTF8)
    $headingIndex = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i].Trim() -eq '## 会话来源') { $headingIndex = $i; break }
    }
    if ($headingIndex -lt 0) { throw 'Missing 会话来源 table' }
    $headerIndex = -1
    for ($i = $headingIndex + 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i].Trim() -match '^\|') { $headerIndex = $i; break }
        if ($lines[$i].Trim().StartsWith('## ')) { break }
    }
    if ($headerIndex -lt 0) { throw 'Missing 会话来源 table header' }
    $headers = @($lines[$headerIndex].Trim().Trim('|').Split('|') | ForEach-Object { $_.Trim() })
    $requiredHeaders = @('工具','实例','session_id','turn_ids','关联对象','原生路径','路径作用域','采集时间','状态')
    foreach ($required in $requiredHeaders) {
        if ($required -notin $headers) { throw "Missing table column: $required" }
    }
    $sources = [Collections.Generic.List[object]]::new()
    for ($i = $headerIndex + 2; $i -lt $lines.Count; $i++) {
        $line = $lines[$i].Trim()
        if (-not $line.StartsWith('|')) { break }
        $cells = @($line.Trim('|').Split('|') | ForEach-Object { $_.Trim().Trim('`') })
        if ($cells.Count -ne $headers.Count) { throw "Malformed 会话来源 row at line $($i + 1)" }
        $row = [ordered]@{}
        for ($j = 0; $j -lt $headers.Count; $j++) { $row[$headers[$j]] = $cells[$j] }
        if ([string]::IsNullOrWhiteSpace([string]$row['工具'])) { continue }
        $turnTokens = @([string]$row['turn_ids'] -split '[,，;\s]+' | Where-Object { $_ })
        $sources.Add([pscustomobject]@{
            tool=[string]$row['工具']
            instance_id=[string]$row['实例']
            session_id=[string]$row['session_id']
            turn_ids=$turnTokens
            artifact_path=[string]$row['关联对象']
            native_path=[string]$row['原生路径']
            path_scope=[string]$row['路径作用域']
            captured_at=[string]$row['采集时间']
            status=[string]$row['状态']
        })
    }
    $itemMatch = [regex]::Match([IO.Path]::GetFileName($Path), '^(SX\d+)-')
    if (-not $itemMatch.Success) { throw 'Cannot resolve item_id from Markdown filename' }
    return [pscustomobject]@{schema_version='1.0';item_id=$itemMatch.Groups[1].Value;sources=@($sources)}
}

$extension = [IO.Path]::GetExtension($RegistryPath).ToLowerInvariant()
$registry = if ($extension -eq '.json') {
    Get-Content -LiteralPath $RegistryPath -Raw | ConvertFrom-Json
} elseif ($extension -eq '.md') {
    Read-MarkdownRegistry $RegistryPath
} else {
    throw "Unsupported registry extension: $extension"
}
if ([string]$registry.schema_version -ne '1.0') { throw 'Unsupported schema_version' }
if ([string]$registry.item_id -notmatch '^SX\d+$') { throw 'Invalid item_id' }

$results = [Collections.Generic.List[object]]::new()
$sources = @($registry.sources | Where-Object {
    -not $ArtifactPath -or [string]$_.artifact_path -eq $ArtifactPath
})
foreach ($source in $sources) {
    $tool = ([string]$source.tool).ToLowerInvariant()
    if ($tool -notin @('codex', 'workbuddy')) {
        $results.Add([pscustomobject]@{
            tool=$tool;instance_id=$source.instance_id;session_id=$source.session_id;artifact_path=$source.artifact_path
            status='unsupported_tool';resolved_path='';event_count=0;events=@()
        })
        continue
    }
    $resolved = Find-SessionFile -Tool $tool -SessionId ([string]$source.session_id) -NativePath ([string]$source.native_path)
    if (-not $resolved) {
        $results.Add([pscustomobject]@{
            tool=$tool;instance_id=$source.instance_id;session_id=$source.session_id;artifact_path=$source.artifact_path
            status='source_unavailable';resolved_path='';event_count=0;events=@()
        })
        continue
    }
    $allowedRoot = if ($tool -eq 'codex') { $CodexSessionsRoot } else { $WorkBuddyProjectsRoot }
    if (-not (Test-UnderRoot $resolved $allowedRoot)) {
        throw "Resolved path outside allowed root: $resolved"
    }
    $events = if ($tool -eq 'codex') {
        Read-CodexSession $resolved @($source.turn_ids)
    } else {
        Read-WorkBuddySession $resolved @($source.turn_ids)
    }
    $eventPayload = if ($IncludeEvents) { @($events) } else { @() }
    $results.Add([pscustomobject]@{
        tool=$tool
        instance_id=$source.instance_id
        session_id=$source.session_id
        artifact_path=$source.artifact_path
        status='resolved'
        resolved_path=$resolved
        event_count=$events.Count
        events=$eventPayload
    })
}

$unavailable = @($results | Where-Object status -ne 'resolved').Count
$summaryStatus = if ($unavailable -eq 0) { 'pass' } else { 'partial' }
$summary = [ordered]@{
    schema_version='1.0'
    checked_at=Get-Date -Format 'yyyy-MM-ddTHH:mm:ss'
    item_id=$registry.item_id
    requested=$sources.Count
    resolved=@($results | Where-Object status -eq 'resolved').Count
    unavailable=$unavailable
    status=$summaryStatus
    sources=@($results)
}
$json = $summary | ConvertTo-Json -Depth 20
if ($OutputPath) {
    [IO.File]::WriteAllText($OutputPath, $json, [Text.UTF8Encoding]::new($false))
}
$json
if ($RequireResolved -and $unavailable -gt 0) { exit 2 }
exit 0
