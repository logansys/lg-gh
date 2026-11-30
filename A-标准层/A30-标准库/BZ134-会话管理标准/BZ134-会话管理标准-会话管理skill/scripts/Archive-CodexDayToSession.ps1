[CmdletBinding()]
param(
    [string]$ArchiveDate = (Get-Date).ToString('yyyy-MM-dd'),
    [string]$CodexSessionsRoot = (Join-Path $env:USERPROFILE '.codex\sessions'),
    [string]$SessionRoot = '',
    [string]$ConverterPath = '',
    [string[]]$MainSources = @('vscode', 'cli', 'user'),
    [switch]$UpdateCursor = $true
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($SessionRoot)) {
    throw 'SessionRoot is required; pass an explicit Logan-external session archive root'
}
if ($SessionRoot -match '(^|[\\/])H-会话层([\\/]|$)') {
    throw 'H-会话层 is retired; pass a Logan-external archive root instead'
}

if ([string]::IsNullOrWhiteSpace($ConverterPath)) {
    $ConverterPath = Join-Path $PSScriptRoot 'Convert-CodexJsonlToSession.ps1'
}

function Convert-ToBeijingDate {
    param([Parameter(Mandatory)][string]$Timestamp)
    try {
        return ([DateTimeOffset]::Parse(
            $Timestamp,
            [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::AssumeUniversal
        ).ToOffset([TimeSpan]::FromHours(8))).ToString('yyyy-MM-dd')
    } catch {
        return $null
    }
}

function Read-JsonlShared {
    param([Parameter(Mandatory)][string]$Path)
    $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    try {
        $reader = [IO.StreamReader]::new($stream, [Text.UTF8Encoding]::new($false, $true), $true)
        try {
            while (-not $reader.EndOfStream) {
                $line = $reader.ReadLine()
                if ([string]::IsNullOrWhiteSpace($line)) { continue }
                $line
            }
        } finally {
            $reader.Dispose()
        }
    } finally {
        $stream.Dispose()
    }
}

function Get-SessionIdentity {
    param([Parameter(Mandatory)][string]$Path)
    foreach ($line in (Read-JsonlShared -Path $Path)) {
        try { $event = $line | ConvertFrom-Json -ErrorAction Stop } catch { continue }
        if ($event.type -ne 'session_meta' -or $null -eq $event.payload) { continue }
        $source = $event.payload.source
        $sourceName = if ($source -is [string]) { $source } else { 'wrapper' }
        return [pscustomobject]@{
            ThreadId = [string]$event.payload.id
            Source = $sourceName
            IsMain = ($source -is [string]) -and ($MainSources -contains $sourceName)
            StartTimestampUtc = [string]$event.timestamp
        }
    }
    return $null
}

function Test-HasVisibleMessageOnDate {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Date
    )
    foreach ($line in (Read-JsonlShared -Path $Path)) {
        try { $event = $line | ConvertFrom-Json -ErrorAction Stop } catch { continue }
        $timestamp = [string]$event.timestamp
        if ([string]::IsNullOrWhiteSpace($timestamp)) { continue }
        if ((Convert-ToBeijingDate -Timestamp $timestamp) -ne $Date) { continue }

        if ($event.type -eq 'event_msg' -and $event.payload.type -eq 'user_message') {
            if (-not [string]::IsNullOrWhiteSpace([string]$event.payload.message)) { return $true }
        }
        if ($event.type -eq 'response_item' -and $event.payload.type -eq 'message') {
            if ([string]$event.payload.role -in @('user', 'assistant')) { return $true }
        }
    }
    return $false
}

function Write-Utf8Bom {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Content
    )
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent)) {
        [IO.Directory]::CreateDirectory($parent) | Out-Null
    }
    [IO.File]::WriteAllText($Path, ([char]0xFEFF) + $Content, [Text.UTF8Encoding]::new($false))
}

$parsedDate = [DateTime]::MinValue
if (-not [DateTime]::TryParseExact(
    $ArchiveDate,
    'yyyy-MM-dd',
    [Globalization.CultureInfo]::InvariantCulture,
    [Globalization.DateTimeStyles]::None,
    [ref]$parsedDate
)) {
    throw "ArchiveDate 必须为 yyyy-MM-dd：$ArchiveDate"
}
if (-not (Test-Path -LiteralPath $CodexSessionsRoot -PathType Container)) {
    throw "Codex sessions 根目录不存在：$CodexSessionsRoot"
}
if (-not (Test-Path -LiteralPath $ConverterPath -PathType Leaf)) {
    throw "单会话转换器不存在：$ConverterPath"
}

$backupDirPattern = '[\\/](_repair_backups|ir_backups|_backup|backups?)[\\/]'
$allRawFiles = @(Get-ChildItem -LiteralPath $CodexSessionsRoot -Filter '*.jsonl' -File -Recurse)
$allFiles = @($allRawFiles | Where-Object { $_.FullName -notmatch $backupDirPattern })
$excludedBackupFiles = $allRawFiles.Count - $allFiles.Count
$results = [Collections.Generic.List[object]]::new()
$mainCandidates = [Collections.Generic.List[object]]::new()
$excludedWrappers = 0
$invalidSources = 0

# 会话 ID 覆盖判定：预先索引 会话存档 已存在 MD 的 thread_id（跨目录，含关键词重命名文件）
$coveredMdByThread = @{}
foreach ($mdFile in (Get-ChildItem -LiteralPath $SessionRoot -Filter '*.md' -File -Recurse -ErrorAction SilentlyContinue)) {
    if ($mdFile.BaseName -match '([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})') {
        $key = $Matches[1].ToLowerInvariant()
        if (-not $coveredMdByThread.ContainsKey($key)) { $coveredMdByThread[$key] = $mdFile.FullName }
    }
}
$cursorDir = Join-Path $SessionRoot 'cursor-data'

foreach ($file in $allFiles) {
    try {
        $identity = Get-SessionIdentity -Path $file.FullName
        if ($null -eq $identity -or [string]::IsNullOrWhiteSpace($identity.ThreadId)) {
            $invalidSources++
            continue
        }
        if (-not $identity.IsMain) {
            $excludedWrappers++
            continue
        }
        if (Test-HasVisibleMessageOnDate -Path $file.FullName -Date $ArchiveDate) {
            $mainCandidates.Add([pscustomobject]@{ File = $file; Identity = $identity })
        }
    } catch {
        $results.Add([pscustomobject]@{
            ThreadId = ''
            Source = ''
            SessionStart = ''
            Jsonl = $file.FullName
            Status = 'scan-failed'
            Session = ''
            Error = $_.Exception.Message
        })
    }
}

foreach ($candidate in ($mainCandidates | Sort-Object { $_.File.FullName })) {
    $threadId = $candidate.Identity.ThreadId
    $sessionStartDate = ''
    if (-not [string]::IsNullOrWhiteSpace([string]$candidate.Identity.StartTimestampUtc)) {
        $sessionStartDate = Convert-ToBeijingDate -Timestamp ([string]$candidate.Identity.StartTimestampUtc)
    }
    $existingSession = ''
    if ($coveredMdByThread.ContainsKey($threadId.ToLowerInvariant())) {
        $existingSession = $coveredMdByThread[$threadId.ToLowerInvariant()]
    }
    $cursorUpToDate = $false
    if ($UpdateCursor) {
        $cursorFile = Join-Path $cursorDir ($candidate.File.BaseName + '.json')
        if (Test-Path -LiteralPath $cursorFile -PathType Leaf) {
            try {
                $cur = Get-Content -LiteralPath $cursorFile -Encoding UTF8 -Raw | ConvertFrom-Json
                if ([string]$cur.last_byte_offset -eq [string]$candidate.File.Length) { $cursorUpToDate = $true }
            } catch {
                $cursorUpToDate = $false
            }
        }
    }
    if ($UpdateCursor -and -not [string]::IsNullOrWhiteSpace($existingSession) -and $cursorUpToDate) {
        $results.Add([pscustomobject]@{
            ThreadId = $threadId
            Source = $candidate.Identity.Source
            SessionStart = $sessionStartDate
            Jsonl = $candidate.File.FullName
            Status = 'already-archived'
            会话存档 = $existingSession
            Error = ''
        })
        continue
    }
    $args = @{
        JsonlPath = $candidate.File.FullName
        ThreadId = $threadId
        SessionRoot = $SessionRoot
    }
    if ($UpdateCursor) { $args.UpdateCursor = $true }
    try {
        $converterOutput = @(& $ConverterPath @args 2>&1)
        if (-not $?) {
            throw "单会话转换器执行失败"
        }
        $converterText = @($converterOutput | ForEach-Object { [string]$_ })
        $alreadyArchived = @($converterText | Where-Object { $_ -match 'ALREADY_ARCHIVED=1' }).Count -gt 0
        $sessionRootPath = @($converterText | Where-Object {
            $_ -match '\.md$' -and (Test-Path -LiteralPath $_ -PathType Leaf)
        } | Select-Object -Last 1)
        if ($sessionRootPath.Count -ne 1) {
            throw "转换器未返回可验证的 会话存档 路径。输出：$($converterText -join ' | ')"
        }
        $results.Add([pscustomobject]@{
            ThreadId = $threadId
            Source = $candidate.Identity.Source
            SessionStart = $sessionStartDate
            Jsonl = $candidate.File.FullName
            Status = $(if ($alreadyArchived) { 'already-archived' } else { 'archived' })
            会话存档 = $sessionRootPath[0]
            Error = ''
        })
    } catch {
        $results.Add([pscustomobject]@{
            ThreadId = $threadId
            Source = $candidate.Identity.Source
            SessionStart = $sessionStartDate
            Jsonl = $candidate.File.FullName
            Status = 'archive-failed'
            Session = ''
            Error = $_.Exception.Message
        })
    }
}

$archived = @($results | Where-Object { $_.Status -in @('archived', 'already-archived') })
$alreadyArchivedCount = @($results | Where-Object Status -eq 'already-archived').Count
$failures = @($results | Where-Object { $_.Status -notin @('archived', 'already-archived') })
$reportPath = Join-Path (Join-Path $SessionRoot $ArchiveDate) "存档覆盖报告-$ArchiveDate.md"
$lines = [Collections.Generic.List[string]]::new()
$lines.Add('---')
$lines.Add("title: `"$ArchiveDate Codex主会话存档覆盖报告`"")
$lines.Add('type: 会话存档覆盖报告')
$lines.Add("archive_date: `"$ArchiveDate`"")
$lines.Add("generated: `"$(Get-Date -Format 'yyyy-MM-dd HH:mm')`"")
$lines.Add("scanned_jsonl_count: $($allFiles.Count)")
$lines.Add("excluded_backup_file_count: $excludedBackupFiles")
$lines.Add("eligible_main_thread_count: $($mainCandidates.Count)")
$lines.Add("archived_main_thread_count: $($archived.Count)")
$lines.Add("already_archived_count: $alreadyArchivedCount")
$lines.Add("excluded_wrapper_count: $excludedWrappers")
$lines.Add("failed_count: $($failures.Count)")
$lines.Add('---')
$lines.Add('')
$lines.Add("# $ArchiveDate Codex主会话存档覆盖报告")
$lines.Add('')
$lines.Add('| thread_id | source | 会话起始 | 状态 | 会话存档 | JSONL | 错误 |')
$lines.Add('|---|---|---|---|---|---|---|')
foreach ($item in ($results | Sort-Object ThreadId, Jsonl)) {
    $safeError = ([string]$item.Error).Replace('|', '\|').Replace("`r", ' ').Replace("`n", ' ')
    $lines.Add("| $($item.ThreadId) | $($item.Source) | $($item.SessionStart) | $($item.Status) | $($item.会话存档) | $($item.Jsonl) | $safeError |")
}
$lines.Add('')
$lines.Add("结论：按会话 ID 覆盖判定，应归档主任务 $($mainCandidates.Count) 个，成功 $($archived.Count) 个（其中已是最新 $alreadyArchivedCount 个），失败 $($failures.Count) 个；排除包装/子任务 $excludedWrappers 个、备份目录文件 $excludedBackupFiles 个。")
Write-Utf8Bom -Path $reportPath -Content ($lines -join "`r`n")

[pscustomobject]@{
    archive_date = $ArchiveDate
    scanned_jsonl_count = $allFiles.Count
    excluded_backup_file_count = $excludedBackupFiles
    eligible_main_thread_count = $mainCandidates.Count
    archived_main_thread_count = $archived.Count
    already_archived_count = $alreadyArchivedCount
    excluded_wrapper_count = $excludedWrappers
    failed_count = $failures.Count
    report_path = $reportPath
} | ConvertTo-Json -Depth 4

if ($failures.Count -gt 0) { exit 2 }

