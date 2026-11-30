[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$JsonlPath,
    [string]$SessionRoot = '',
    [switch]$Force
)

if ([string]::IsNullOrWhiteSpace($SessionRoot)) {
    throw 'SessionRoot is required; pass an explicit Logan-external session archive root'
}
if ($SessionRoot -match '(^|[\\/])H-会话层([\\/]|$)') {
    throw 'H-会话层 is retired; pass a Logan-external archive root instead'
}

function Convert-ToBeijingDate {
    param([Parameter(Mandatory=$true)][string]$Timestamp)
    try {
        return ([DateTimeOffset]::Parse($Timestamp, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal).ToOffset([TimeSpan]::FromHours(8))).ToString('yyyy-MM-dd')
    } catch { return $null }
}

function Convert-ToBeijingMinute {
    param([Parameter(Mandatory=$true)][string]$Timestamp)
    try {
        return ([DateTimeOffset]::Parse($Timestamp, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal).ToOffset([TimeSpan]::FromHours(8))).ToString('yyyy-MM-dd HH:mm')
    } catch { return $null }
}

function Read-JsonlShared {
    param([Parameter(Mandatory=$true)][string]$Path)
    $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    try {
        $reader = [IO.StreamReader]::new($stream, [Text.UTF8Encoding]::new($false, $true), $true)
        try { while (-not $reader.EndOfStream) { $line = $reader.ReadLine(); if (-not [string]::IsNullOrWhiteSpace($line)) { $line } } }
        finally { $reader.Dispose() }
    }
    finally { $stream.Dispose() }
}

function Write-TextFileSafe {
    [CmdletBinding()]
    param([string]$Path, [string]$Content, [switch]$NoBom)
    $dir = Split-Path -Parent $Path
    if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    try {
        if ($NoBom) { [System.IO.File]::WriteAllText($Path, $Content, [System.Text.UTF8Encoding]::new($false)) }
        else { [System.IO.File]::WriteAllText($Path, ([char]0xFEFF + $Content), [System.Text.UTF8Encoding]::new($false)) }
    }
    catch [System.UnauthorizedAccessException] {
        if ($NoBom) { $Content | Out-File -FilePath $Path -Encoding UTF8 }
        else { $Content | Out-File -FilePath $Path -Encoding UTF8 }
    }
}

# Resolve JSONL path
$resolvedJsonl = [IO.Path]::GetFullPath($JsonlPath)
if (-not (Test-Path $resolvedJsonl)) { Write-Error "JSONL not found: $resolvedJsonl"; return }
$fileInfo = Get-Item $resolvedJsonl
$sessionId = [IO.Path]::GetFileNameWithoutExtension($resolvedJsonl)

# Parse JSONL events
$events = @()
foreach ($line in (Read-JsonlShared -Path $resolvedJsonl)) {
    try { $ev = $line | ConvertFrom-Json -ErrorAction Stop } catch { continue }
    $events += $ev
}

if ($events.Count -eq 0) { Write-Warning "No events in JSONL: $resolvedJsonl"; return }

# Extract metadata
$firstTs = $null
$lastTs = $null
$source = "unknown"

foreach ($ev in $events) {
    if ($ev.type -eq 'session_meta' -and $null -ne $ev.payload) { $source = if ($ev.payload.source -is [string]) { $ev.payload.source } else { 'wrapper' } }
    if ($null -eq $firstTs -and $ev.timestamp) { $firstTs = $ev.timestamp }
    $lastTs = $ev.timestamp
}

$beijingDate = Convert-ToBeijingDate -Timestamp $firstTs
if ([string]::IsNullOrWhiteSpace($beijingDate)) { $beijingDate = (Get-Date).ToString('yyyy-MM-dd') }

# Extract context data from events
$turnContexts = @()
$worldStates = @()
$developerMessages = @()
$taskCompletes = @()
$threadSettings = @()
$errorCounts = @{user=0; asst=0; total=$events.Count}

foreach ($ev in $events) {
    # turn_context
    if ($ev.type -eq 'turn_context') {
        $tc = [ordered]@{}
        $tc.turn_id = $ev.payload.turn_id
        $tc.cwd = $ev.payload.cwd
        if ($ev.payload.workspace_roots) { $tc.workspace_roots = @($ev.payload.workspace_roots) }
        if ($ev.payload.model) { $tc.model = $ev.payload.model }
        if ($ev.payload.comp_hash) { $tc.comp_hash = $ev.payload.comp_hash }
        if ($ev.payload.personality) { $tc.personality = $ev.payload.personality }
        if ($ev.payload.sandbox_policy) { $tc.sandbox_policy = $ev.payload.sandbox_policy }
        if ($ev.payload.permission_profile) { $tc.permission_profile = $ev.payload.permission_profile }
        if ($ev.payload.file_system_sandbox_policy) { $tc.file_system_sandbox_policy = $ev.payload.file_system_sandbox_policy }
        if ($ev.payload.approval_policy) { $tc.approval_policy = $ev.payload.approval_policy }
        if ($ev.payload.current_date) { $tc.current_date = $ev.payload.current_date }
        if ($null -ne $ev.payload.timezone) { $tc.timezone = $ev.payload.timezone }
        $bt = Convert-ToBeijingMinute -Timestamp $ev.timestamp
        if ($bt) { $tc.event_time = $bt }
        $turnContexts += $tc
    }
    # world_state
    if ($ev.type -eq 'world_state') {
        $ws = [ordered]@{}
        $ws.full = if ($ev.payload.full) { "true" } else { "false" }
        $bt = Convert-ToBeijingMinute -Timestamp $ev.timestamp
        if ($bt) { $ws.event_time = $bt }
        $state = $ev.payload.state
        if ($state) {
            if ($state.agents_md) { $ws.has_agents_md = "true"; $ws.agents_md_length = $state.agents_md.text.Length }
            if ($state.environments) { $ws.has_environments = "true" }
        }
        $worldStates += $ws
    }
    # response_item developer
    if ($ev.type -eq 'response_item' -and $ev.payload.role -eq 'developer') {
        $dm = [ordered]@{}
        $bt = Convert-ToBeijingMinute -Timestamp $ev.timestamp
        if ($bt) { $dm.event_time = $bt }
        $dm.content_blocks = 0
        $dm.total_text_length = 0
        if ($ev.payload.content) {
            $dm.content_blocks = $ev.payload.content.Count
            foreach ($block in $ev.payload.content) {
                if ($block.type -eq 'input_text' -and $block.text) { $dm.total_text_length += $block.text.Length }
            }
        }
        $dm.content = $ev.payload.content
        $developerMessages += $dm
    }
    # task_complete
    if ($ev.type -eq 'event_msg' -and $ev.payload.type -eq 'task_complete') {
        $tc = [ordered]@{}
        $bt = Convert-ToBeijingMinute -Timestamp $ev.timestamp
        if ($bt) { $tc.event_time = $bt }
        $tc.turn_id = $ev.payload.turn_id
        $tc.started_at = $ev.payload.started_at
        $tc.completed_at = $ev.payload.completed_at
        $tc.duration_ms = $ev.payload.duration_ms
        $tc.last_agent_message = if ($null -ne $ev.payload.last_agent_message -and $ev.payload.last_agent_message -ne '') { "present" } else { "null" }
        if ($ev.payload.error) { $tc.error_message = $ev.payload.error.message; $tc.error_info = $ev.payload.error.codex_error_info }
        $taskCompletes += $tc
    }
    # thread_settings_applied
    if ($ev.type -eq 'event_msg' -and $ev.payload.type -eq 'thread_settings_applied') {
        $ts = [ordered]@{}
        $bt = Convert-ToBeijingMinute -Timestamp $ev.timestamp
        if ($bt) { $ts.event_time = $bt }
        $ts.settings = $ev.payload.thread_settings
        $threadSettings += $ts
    }
    # Count user/assistant messages
    if ($ev.type -eq 'event_msg' -and $ev.payload.type -eq 'user_message') { $errorCounts.user++ }
    if ($ev.type -eq 'response_item' -and $ev.payload.role -eq 'assistant') { $errorCounts.asst++ }
}

# Generate companion file path
$contextDir = Join-Path $SessionRoot $beijingDate "_context"
$safeName = $sessionId -replace '[<>:"/\\|?*]', '_'
$contextPath = Join-Path $contextDir "$safeName-context.md"

# Check if already exists
if ((Test-Path $contextPath) -and -not $Force) {
    Write-Output "SKIP (exists, use -Force to overwrite): $contextPath"
    return
}

# Build context markdown
$sb = New-Object System.Text.StringBuilder

[void]$sb.AppendLine("---")
[void]$sb.AppendLine("title: ""JSONL 上下文数据层 — $sessionId""")
[void]$sb.AppendLine("type: jsonl_context_archive")
[void]$sb.AppendLine("session_id: ""$sessionId""")
[void]$sb.AppendLine("source_jsonl: ""$resolvedJsonl""")
[void]$sb.AppendLine("archive_date: ""$beijingDate""")
[void]$sb.AppendLine("source: ""$source""")
[void]$sb.AppendLine("total_events: $($events.Count)")
[void]$sb.AppendLine("turn_context_count: $($turnContexts.Count)")
[void]$sb.AppendLine("world_state_count: $($worldStates.Count)")
[void]$sb.AppendLine("developer_message_count: $($developerMessages.Count)")
[void]$sb.AppendLine("task_complete_count: $($taskCompletes.Count)")
[void]$sb.AppendLine("thread_settings_count: $($threadSettings.Count)")
[void]$sb.AppendLine("user_message_count: $($errorCounts.user)")
[void]$sb.AppendLine("assistant_message_count: $($errorCounts.asst)")
[void]$sb.AppendLine("is_main_thread: $($errorCounts.user -gt 0 -or $errorCounts.asst -gt 0)")
[void]$sb.AppendLine("generated: ""$(Get-Date -Format 'yyyy-MM-dd HH:mm')""")
[void]$sb.AppendLine("---")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("# JSONL Context Data — $sessionId")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("> 本文由 SK118 `$(Extract-JsonlContextToSessionCompanion) 从原始 JSONL 抽取的非对话数据层，供话题存档流程（A2057 MUST-C10）使用。")
[void]$sb.AppendLine("> 与对应 会话存档（$beijingDate/$sessionId.md）配对使用。")
[void]$sb.AppendLine("")

# Turn Context
if ($turnContexts.Count -gt 0) {
    [void]$sb.AppendLine("## Turn Context")
    [void]$sb.AppendLine("")
    for ($i = 0; $i -lt $turnContexts.Count; $i++) {
        $tc = $turnContexts[$i]
        $isFirst = if ($i -eq 0) { "(首轮完整快照)" } else { "(轮次 $($i+1))" }
        [void]$sb.AppendLine("### Turn $($i+1) $isFirst")
        [void]$sb.AppendLine("")
        [void]$sb.AppendLine("- `turn_id`: $($tc.turn_id)")
        [void]$sb.AppendLine("- `event_time`: $($tc.event_time)")
        [void]$sb.AppendLine("- `cwd`: $($tc.cwd)")
        if ($tc.model) { [void]$sb.AppendLine("- `model`: $($tc.model)") }
        if ($tc.comp_hash) { [void]$sb.AppendLine("- `comp_hash`: $($tc.comp_hash)") }
        if ($tc.personality) { [void]$sb.AppendLine("- `personality`: $($tc.personality)") }
        if ($tc.approval_policy) { [void]$sb.AppendLine("- `approval_policy`: $($tc.approval_policy)") }
        if ($tc.current_date) { [void]$sb.AppendLine("- `current_date`: $($tc.current_date)") }
        if ($tc.timezone) { [void]$sb.AppendLine("- `timezone`: $($tc.timezone)") }
        if ($tc.workspace_roots) { [void]$sb.AppendLine('- `workspace_roots`: ' + ($tc.workspace_roots -join ', ')) }
        if ($tc.sandbox_policy) {
            [void]$sb.AppendLine("- **sandbox_policy**:")
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine('  ```json')
            [void]$sb.AppendLine("  " + ($tc.sandbox_policy | ConvertTo-Json -Depth 5 -Compress))
            [void]$sb.AppendLine('  ```')
            [void]$sb.AppendLine("")
        }
        if ($tc.permission_profile) {
            [void]$sb.AppendLine("- **permission_profile**:")
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine('  ```json')
            [void]$sb.AppendLine("  " + ($tc.permission_profile | ConvertTo-Json -Depth 3 -Compress))
            [void]$sb.AppendLine('  ```')
            [void]$sb.AppendLine("")
        }
        if ($tc.file_system_sandbox_policy) {
            [void]$sb.AppendLine("- **file_system_sandbox_policy**:")
            [void]$sb.AppendLine("")
            [void]$sb.AppendLine('  ```json')
            [void]$sb.AppendLine("  " + ($tc.file_system_sandbox_policy | ConvertTo-Json -Depth 3 -Compress))
            [void]$sb.AppendLine('  ```')
            [void]$sb.AppendLine("")
        }
        [void]$sb.AppendLine("")
    }
}

# World State
if ($worldStates.Count -gt 0) {
    [void]$sb.AppendLine("## World State")
    [void]$sb.AppendLine("")
    for ($i = 0; $i -lt $worldStates.Count; $i++) {
        $ws = $worldStates[$i]
        [void]$sb.AppendLine("### World State $($i+1) (full=$($ws.full))")
        [void]$sb.AppendLine("")
        [void]$sb.AppendLine("- `event_time`: $($ws.event_time)")
        if ($ws.has_agents_md) { [void]$sb.AppendLine("- `has_agents_md`: true (length: $($ws.agents_md_length) chars)") }
        if ($ws.has_environments) { [void]$sb.AppendLine("- `has_environments`: true") }
        [void]$sb.AppendLine("")
    }
}

# Developer Messages
if ($developerMessages.Count -gt 0) {
    [void]$sb.AppendLine("## Developer Messages")
    [void]$sb.AppendLine("")
    for ($i = 0; $i -lt $developerMessages.Count; $i++) {
        $dm = $developerMessages[$i]
        [void]$sb.AppendLine("### Developer Block $($i+1)")
        [void]$sb.AppendLine("")
        [void]$sb.AppendLine("- `event_time`: $($dm.event_time)")
        [void]$sb.AppendLine("- `content_blocks`: $($dm.content_blocks)")
        [void]$sb.AppendLine("- `total_text_length`: $($dm.total_text_length) chars")
        [void]$sb.AppendLine("")
        if ($dm.content) {
            for ($j = 0; $j -lt $dm.content.Count; $j++) {
                $block = $dm.content[$j]
                if ($block.type -eq 'input_text' -and $block.text) {
                    $text = $block.text
                    if ($text.Length -gt 3000) {
                        $text = $text.Substring(0, 3000) + "...[$(($block.text.Length - 3000)) 字符省略]"
                    }
                    # Truncate perms instructions to first 500 chars
                    $lines = $text -split "`n"
                    [void]$sb.AppendLine("**Block $($j+1): input_text ($($block.text.Length) chars)**")
                    [void]$sb.AppendLine("")
                    [void]$sb.AppendLine('```')
                    foreach ($tl in $lines) {
                        [void]$sb.AppendLine($tl)
                    }
                    [void]$sb.AppendLine('```')
                    [void]$sb.AppendLine("")
                }
            }
        }
    }
}

# Task Complete
if ($taskCompletes.Count -gt 0) {
    [void]$sb.AppendLine("## Task Complete Events")
    [void]$sb.AppendLine("")
    [void]$sb.AppendLine("| # | event_time | turn_id | duration_ms | last_agent_message | error |")
    [void]$sb.AppendLine("|---|---|---|---|---|---|")
    for ($i = 0; $i -lt $taskCompletes.Count; $i++) {
        $tc = $taskCompletes[$i]
        $err = if ($tc.error_message) { $tc.error_message.Substring(0, [Math]::Min(80, $tc.error_message.Length)) } else { "-" }
        [void]$sb.AppendLine("| $($i+1) | $($tc.event_time) | $($tc.turn_id) | $($tc.duration_ms) | $($tc.last_agent_message) | $err |")
    }
    [void]$sb.AppendLine("")
}

# Thread Settings
if ($threadSettings.Count -gt 0) {
    [void]$sb.AppendLine("## Thread Settings")
    [void]$sb.AppendLine("")
    for ($i = 0; $i -lt $threadSettings.Count; $i++) {
        $ts = $threadSettings[$i]
        [void]$sb.AppendLine("### Change $($i+1)")
        [void]$sb.AppendLine("")
        [void]$sb.AppendLine("- `event_time`: $($ts.event_time)")
        [void]$sb.AppendLine("")
        [void]$sb.AppendLine('  ```json')
        [void]$sb.AppendLine("  " + ($ts.settings | ConvertTo-Json -Depth 5 -Compress))
        [void]$sb.AppendLine('  ```')
        [void]$sb.AppendLine("")
    }
}

# Summary
[void]$sb.AppendLine("## Summary")
[void]$sb.AppendLine("")
[void]$sb.AppendLine("| Metric | Value |")
[void]$sb.AppendLine("|---|---|")
[void]$sb.AppendLine("| Total JSONL Events | $($events.Count) |")
[void]$sb.AppendLine("| Turn Context Events | $($turnContexts.Count) |")
[void]$sb.AppendLine("| World State Events | $($worldStates.Count) |")
[void]$sb.AppendLine("| Developer Messages | $($developerMessages.Count) |")
[void]$sb.AppendLine("| Task Complete Events | $($taskCompletes.Count) |")
[void]$sb.AppendLine("| Thread Settings Changes | $($threadSettings.Count) |")
[void]$sb.AppendLine("| User Messages | $($errorCounts.user) |")
[void]$sb.AppendLine("| Assistant Messages | $($errorCounts.asst) |")

# Write
Write-TextFileSafe -Path $contextPath -Content $sb.ToString()
Write-Output "OK: $contextPath"
