<#
.SYNOPSIS
  Convert Codex / QClaw JSONL session events into Logan 会话存档 Markdown archive.

.DESCRIPTION
  SK216 v1.34 - Dual-engine JSONL to 会话存档 readable conversation converter.
  Auto-detects Codex vs QClaw format from JSONL structure:
  - Codex: event.type="event_msg" + payload.type="user_message"
  - QClaw: type="message" + message.role="user"
  Reads JSONL with UTF-8 and FileShare.ReadWrite, extracts visible user/assistant
  messages, converts timestamps to Beijing time, merges fragments, and writes
  UTF-8 with BOM Markdown.
  v1.33: role=user 无 content_item_kinds 标记时按内容特征兜底判定主人发言
  （排除 AGENTS.md / environment_context / app-context 等注入块）。
  v1.34: 会话存档 frontmatter 统一为 session-archive/1.0 Schema——补 id / creator /
  commander / parent_standard / schema_version / extractor / content_hash，version 统一 "1.00"；
  对齐 模板/会话存档.md（字段 SSOT）与 scripts/validate-session-frontmatter.py。
#>

[CmdletBinding()]
param(
  [Parameter(Mandatory = $false)]
  [string]$JsonlPath,

  [Parameter(Mandatory = $false)]
  [switch]$Latest,

  [Parameter(Mandatory = $false)]
  [string]$CodexSessionsRoot = (Join-Path $env:USERPROFILE '.codex\sessions'),

  [Parameter(Mandatory = $false)]
  [string]$OutputPath,

  [Parameter(Mandatory = $false)]
  [string]$SessionId,

  [Parameter(Mandatory = $false)]
  [string]$ThreadId,
  [Parameter(Mandatory = $false)]
  [int]$MaxMessages = 0,

  [Parameter(Mandatory = $false)]
  [switch]$IncludeToolIndex,

  [Parameter(Mandatory = $false)]
  [switch]$IncludeTechnicalTranscript,

  [Parameter(Mandatory = $false)]
  [string]$SessionRoot = '',

  [Parameter(Mandatory = $false)]
  [string]$ArchiveDate,

  [Parameter(Mandatory = $false)]
  [string]$CursorPath,

  [Parameter(Mandatory = $false)]
  [string]$Keyword,

  [Parameter(Mandatory = $false)]
  [switch]$UpdateCursor,

  [Parameter(Mandatory = $false)]
  [switch]$Incomplete,

  [Parameter(Mandatory = $false)]
  [string]$Creator = 'logan-codex-260704'
)
Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

if ([string]::IsNullOrWhiteSpace($SessionRoot)) {
    throw 'SessionRoot is required; pass an explicit Logan-external session archive root'
}
if ($SessionRoot -match '(^|[\\/])H-会话层([\\/]|$)') {
    throw 'H-会话层 is retired; pass a Logan-external archive root instead'
}

$ScriptVersion = '1.35'
$ExtractorLabel = 'Convert-CodexJsonlToSession.ps1 v' + $ScriptVersion
function Write-TextFileSandboxSafe {
  [CmdletBinding()]
  param(
    [Parameter(Mandatory=$true)][string]$Path,
    [Parameter(Mandatory=$true)][string]$Content,
    [switch]$NoBom
  )
  try {
    if ($NoBom) {
      [System.IO.File]::WriteAllText($Path, $Content, [System.Text.UTF8Encoding]::new($false))
    } else {
      [System.IO.File]::WriteAllText($Path, ([char]0xFEFF + $Content), [System.Text.UTF8Encoding]::new($false))
    }
  }
  catch [System.UnauthorizedAccessException] {
    Write-Warning "WriteAllText blocked by sandbox at '$Path'; falling back to Out-File (SK118 sandbox-safe write)"
    $dir = Split-Path -Parent $Path
    if (-not [string]::IsNullOrWhiteSpace($dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    $Content | Out-File -FilePath $Path -Encoding UTF8
  }
}
function Convert-ToBeijingMinute {
  param($Timestamp)
  if ($null -eq $Timestamp -or [string]::IsNullOrWhiteSpace([string]$Timestamp)) { return '' }
  $raw = [string]$Timestamp
  if ($raw -match '^\d{13}$') {
    return [DateTimeOffset]::FromUnixTimeMilliseconds([int64]$raw).ToOffset([TimeSpan]::FromHours(8)).ToString('yyyy-MM-dd HH:mm')
  }
  if ($raw -match '^\d{10}$') {
    return [DateTimeOffset]::FromUnixTimeSeconds([int64]$raw).ToOffset([TimeSpan]::FromHours(8)).ToString('yyyy-MM-dd HH:mm')
  }
  $dto = [DateTimeOffset]::Parse($raw, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal)
  return $dto.ToOffset([TimeSpan]::FromHours(8)).ToString('yyyy-MM-dd HH:mm')
}

function Get-HashText {
  param([string]$Text)
  $sha = [System.Security.Cryptography.SHA256]::Create()
  try {
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
    $hash = $sha.ComputeHash($bytes)
    return ([BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant()
  } finally {
    $sha.Dispose()
  }
}

function Convert-ArchiveVisibleText {
  param([string]$Text)
  if ($null -eq $Text) { return '' }
  $builder = [System.Text.StringBuilder]::new()
  foreach ($ch in $Text.ToCharArray()) {
    $code = [int][char]$ch
    if ($code -eq 0xFFFD) {
      [void]$builder.Append('[U+FFFD]')
    } elseif ($code -ge 0xE000 -and $code -le 0xF8FF) {
      [void]$builder.Append(('[PUA-U+{0:X4}]' -f $code))
    } else {
      [void]$builder.Append($ch)
    }
  }
  return $builder.ToString()
}

function Convert-ToBlockquote {
  param([string]$Text)
  if ($null -eq $Text) { return '>' }
  $lines = [regex]::Split($Text, "`r?`n")
  $out = foreach ($ln in $lines) {
    if ([string]::IsNullOrWhiteSpace($ln)) { '>' } else { '> ' + $ln }
  }
  return ($out -join "`n")
}

function Escape-CodeFence {
  param([string]$Text)
  if ($null -eq $Text) { return '' }
  $safeText = Convert-ArchiveVisibleText $Text
  return ($safeText -replace '```', '``\`')
}

function Escape-MarkdownTableValue {
  param($Value)
  if ($null -eq $Value) { return '' }
  $text = Convert-ArchiveVisibleText ([string]$Value)
  $text = $text -replace '\|', '\|'
  $text = $text -replace "`r?`n", '<br>'
  return $text
}

function Detect-Format {
  param([string]$Path)
  $fs = [System.IO.FileStream]::new($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
  try {
    $reader = [System.IO.StreamReader]::new($fs, [System.Text.UTF8Encoding]::new($false), $true)
    try {
      $linesScanned = 0
      while (($line = $reader.ReadLine()) -ne $null) {
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        $linesScanned++
        try { $event = $line | ConvertFrom-Json } catch { continue }

        if ($event.PSObject.Properties.Name -contains 'message') {
          $msg = $event.message
          if ($null -ne $msg -and ($msg.PSObject.Properties.Name -contains 'role')) {
            if ($msg.role -eq 'user' -or $msg.role -eq 'assistant') {
              return 'QClaw'
            }
          }
        }

        if ($event.type -eq 'event_msg' -or $event.type -eq 'response_item') {
          $payload = $event.payload
          if ($null -ne $payload -and ($payload.PSObject.Properties.Name -contains 'type')) {
            if ($payload.type -in @('user_message', 'agent_message', 'task_started', 'task_complete', 'message', 'reasoning', 'token_count')) {
              return 'Codex'
            }
          }
        }

        if ($linesScanned -ge 20) { break }
      }
    } finally { $reader.Dispose() }
  } finally { $fs.Dispose() }
  return 'Unknown'
}

function Read-FirstLineShared {
  param([string]$Path)
  $fs = [System.IO.FileStream]::new($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
  try {
    $reader = [System.IO.StreamReader]::new($fs, [System.Text.UTF8Encoding]::new($false), $true)
    try { return [string]$reader.ReadLine() }
    finally { $reader.Dispose() }
  }
  finally { $fs.Dispose() }
}

function Test-CodexSubagentJsonl {
  param([string]$Path)
  try {
    $firstLine = Read-FirstLineShared $Path
    if ([string]::IsNullOrWhiteSpace($firstLine)) { return $false }
    return ($firstLine -match '"thread_source"\s*:\s*"subagent"' -or
            $firstLine -match '"source"\s*:\s*\{\s*"subagent"')
  } catch {
    return $false
  }
}


function Test-CodexThreadJsonl {
  param([string]$Path, [string]$ExpectedThreadId)
  if ([string]::IsNullOrWhiteSpace($ExpectedThreadId)) { return $false }
  try {
    $firstLine = Read-FirstLineShared $Path
    if ([string]::IsNullOrWhiteSpace($firstLine)) { return $false }
    $escaped = [regex]::Escape($ExpectedThreadId)
    return ($firstLine -match '"session_id"\s*:\s*"' + $escaped + '"' -or
            $firstLine -match '"id"\s*:\s*"' + $escaped + '"')
  } catch {
    return $false
  }
}
function Find-LatestJsonl {
  param([string]$Root, [string]$ExpectedThreadId)
  if ([string]::IsNullOrWhiteSpace($Root) -or -not [System.IO.Directory]::Exists($Root)) {
    throw "Codex sessions root not found: $Root"
  }
  $files = @(Get-ChildItem -Path $Root -Filter '*.jsonl' -Recurse -ErrorAction Stop | Sort-Object LastWriteTime -Descending)
  if ($files.Count -eq 0) { throw "No JSONL files found under: $Root" }
  if (-not [string]::IsNullOrWhiteSpace($ExpectedThreadId)) {
    foreach ($file in $files) {
      if ((Test-CodexThreadJsonl $file.FullName $ExpectedThreadId) -and -not (Test-CodexSubagentJsonl $file.FullName)) {
        return $file.FullName
      }
    }
  }
  foreach ($file in $files) {
    if (-not (Test-CodexSubagentJsonl $file.FullName)) { return $file.FullName }
  }
  return $files[0].FullName
}

function Get-SafeCursorName {
  param([string]$Text)
  if ([string]::IsNullOrWhiteSpace($Text)) { return 'session' }
  return ([regex]::Replace($Text, '[^A-Za-z0-9._-]+', '-')).Trim('-')
}

function Count-BadChars {
  param([string]$Text)
  if ($null -eq $Text) { return 0 }
  $pattern = '[\uE000-\uF8FF]|' + [regex]::Escape([string][char]0xFFFD)
  return ([regex]::Matches($Text, $pattern)).Count
}
function Test-TechnicalTranscript {
  param([string]$Text)
  if ([string]::IsNullOrWhiteSpace($Text)) { return $false }
  return ($Text -match 'The following is the Codex agent history' -or
          $Text -match 'approval assessment' -or
          $Text -match '^\s*\[\d+\]\s+tool\s+' -or
          $Text -match 'tool shell_command call' -or
          $Text -match 'tool shell_command result')
}

function Convert-EmbeddedTranscriptRecord {
  param($Record)
  $expanded = New-Object System.Collections.Generic.List[object]
  if ($null -eq $Record -or [string]::IsNullOrWhiteSpace($Record.content)) { return $expanded }
  if ($Record.content -notmatch 'The following is the Codex agent history') { return $expanded }
  $lines = [regex]::Split([string]$Record.content, "`r?`n")
  foreach ($line in $lines) {
    $match = [regex]::Match($line, '^\[(\d+)\]\s+(user|assistant):\s*(.*)$')
    if (-not $match.Success) { continue }
    $role = $match.Groups[2].Value
    $content = $match.Groups[3].Value.Trim()
    if ([string]::IsNullOrWhiteSpace($content)) { continue }
    if (Test-TechnicalTranscript $content) { continue }
    [void]$expanded.Add([pscustomobject]@{
      role = $role
      message_time_beijing = $Record.message_time_beijing
      timestamp_utc = $Record.timestamp_utc
      turn_id = $Record.turn_id
      source_event_index = $Record.source_event_index
      merged_fragment_count = 1
      content = $content
    })
  }
  return $expanded
}

function Convert-ToReadableRecords {
  param($InputRecords)
  $readable = New-Object System.Collections.Generic.List[object]
  $excluded = 0
  foreach ($record in $InputRecords) {
    $expanded = Convert-EmbeddedTranscriptRecord $record
    if (@($expanded).Count -gt 0) {
      foreach ($item in @($expanded)) { [void]$readable.Add($item) }
      $excluded++
      continue
    }
    if ((-not $IncludeTechnicalTranscript) -and (Test-TechnicalTranscript $record.content)) {
      $excluded++
      continue
    }
    [void]$readable.Add($record)
  }
  return [pscustomobject]@{ Records = $readable; ExcludedTechnicalMessageCount = $excluded }
}
# ===== Codex Parser =====

function Get-CodexOutputText {
  param($Payload)
  if ($null -eq $Payload -or $null -eq $Payload.content) { return '' }
  $parts = New-Object System.Collections.Generic.List[string]
  foreach ($item in $Payload.content) {
    if ($null -ne $item -and $item.type -eq 'output_text' -and -not [string]::IsNullOrEmpty($item.text)) {
      [void]$parts.Add([string]$item.text)
    }
  }
  return ($parts -join "`n")
}

function Test-CodexInjectedUserText {
  # 判定 role=user 的 response_item 是否属于系统注入块（非主人发言）。
  param([string]$Text)
  if ([string]::IsNullOrWhiteSpace($Text)) { return $true }
  $trimmed = $Text.TrimStart()
  foreach ($prefix in @(
    '# AGENTS.md instructions',
    'These AGENTS.md instructions replace all previous',
    '<environment_context',
    '<app-context',
    '<user_instructions',
    '<system-reminder',
    '<turn_context',
    '<world_state'
  )) {
    if ($trimmed.StartsWith($prefix, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
  }
  $head = if ($trimmed.Length -gt 400) { $trimmed.Substring(0, 400) } else { $trimmed }
  if ($head.Contains('<INSTRUCTIONS>')) { return $true }
  return $false
}

function Get-CodexInputText {  param($Payload)
  if ($null -eq $Payload -or $null -eq $Payload.content) { return '' }
  $parts = New-Object System.Collections.Generic.List[string]
  foreach ($item in $Payload.content) {
    if ($null -ne $item -and $item.type -eq 'input_text' -and -not [string]::IsNullOrEmpty($item.text)) {
      [void]$parts.Add([string]$item.text)
    }
  }
  return ($parts -join "`n")
}

function Get-CodexTurnId {
  param($Payload)
  if ($null -eq $Payload) { return '' }
  if ($Payload.PSObject.Properties.Name -contains 'turn_id') { return [string]$Payload.turn_id }
  if ($Payload.PSObject.Properties.Name -contains 'internal_chat_message_metadata_passthrough') {
    $meta = $Payload.internal_chat_message_metadata_passthrough
    if ($null -ne $meta -and ($meta.PSObject.Properties.Name -contains 'turn_id')) { return [string]$meta.turn_id }
  }
  return ''
}

function Parse-CodexJsonl {
  param($Reader, [ref]$ParsedLines, [ref]$FailedLines, [ref]$LastEventTimestampUtc, [ref]$LastTurnId)

  $records = New-Object System.Collections.Generic.List[object]
  $toolIndex = New-Object System.Collections.Generic.List[object]
  $reasoningList = New-Object System.Collections.Generic.List[object]
  $currentTurnId = ''
  $eventIndex = 0

  while (($line = $Reader.ReadLine()) -ne $null) {
    if ([string]::IsNullOrWhiteSpace($line)) { continue }
    $eventIndex++
    try {
      $event = $line | ConvertFrom-Json
      $ParsedLines.Value++
    } catch {
      $FailedLines.Value++
      continue
    }

    if ($event.PSObject.Properties.Name -contains 'timestamp') { $LastEventTimestampUtc.Value = [string]$event.timestamp }
    $payload = $event.payload
    $payloadType = ''
    if ($null -ne $payload -and ($payload.PSObject.Properties.Name -contains 'type')) { $payloadType = [string]$payload.type }

    if ($event.type -eq 'event_msg' -and $payloadType -eq 'task_started') {
      $currentTurnId = Get-CodexTurnId $payload
      if (-not [string]::IsNullOrWhiteSpace($currentTurnId)) { $LastTurnId.Value = $currentTurnId }
      continue
    }

    if ($event.type -eq 'event_msg' -and $payloadType -eq 'user_message') {
      $message = ''
      if ($payload.PSObject.Properties.Name -contains 'message') { $message = [string]$payload.message }
      if (-not [string]::IsNullOrWhiteSpace($message)) {
        [void]$records.Add([pscustomobject]@{
          role = 'user'
          message_time_beijing = Convert-ToBeijingMinute $event.timestamp
          timestamp_utc = [string]$event.timestamp
          turn_id = $currentTurnId
          source_event_index = $eventIndex
          merged_fragment_count = 1
          content = $message.TrimEnd()
        })
      }
      continue
    }

    if ($event.type -eq 'response_item' -and $payloadType -eq 'message' -and $payload.role -eq 'user') {
      $isRealUserText = $false
      $hasKinds = $false
      if ($payload.PSObject.Properties.Name -contains 'internal_chat_message_metadata_passthrough') {
        $meta = $payload.internal_chat_message_metadata_passthrough
        if ($null -ne $meta -and $meta.PSObject.Properties.Name -contains 'content_item_kinds') {
          $hasKinds = $true
          if (@($meta.content_item_kinds) -contains 'user.text') { $isRealUserText = $true }
        }
      }
      if (-not $hasKinds) {
        # v1.22: 无 content_item_kinds 标记的来源（VS Code 早期会话）按内容特征兜底判定，
        # 排除 AGENTS.md / environment_context / app-context 等注入块后视为主人发言。
        $candidateText = Get-CodexInputText $payload
        if (-not [string]::IsNullOrWhiteSpace($candidateText) -and -not (Test-CodexInjectedUserText $candidateText)) {
          $isRealUserText = $true
        }
      }
      if ($isRealUserText) {
        $message = Get-CodexInputText $payload
        if (-not [string]::IsNullOrWhiteSpace($message)) {
          $turnId = Get-CodexTurnId $payload
          if ([string]::IsNullOrWhiteSpace($turnId)) { $turnId = $currentTurnId }
          if (-not [string]::IsNullOrWhiteSpace($turnId)) { $LastTurnId.Value = $turnId }
          [void]$records.Add([pscustomobject]@{
            role = 'user'
            message_time_beijing = Convert-ToBeijingMinute $event.timestamp
            timestamp_utc = [string]$event.timestamp
            turn_id = $turnId
            source_event_index = $eventIndex
            merged_fragment_count = 1
            content = $message.TrimEnd()
          })
        }
      }
      continue
    }

    if ($event.type -eq 'response_item' -and $payloadType -eq 'message' -and $payload.role -eq 'assistant') {
      $message = Get-CodexOutputText $payload
      if (-not [string]::IsNullOrWhiteSpace($message)) {
        $turnId = Get-CodexTurnId $payload
        if ([string]::IsNullOrWhiteSpace($turnId)) { $turnId = $currentTurnId }
        if (-not [string]::IsNullOrWhiteSpace($turnId)) { $LastTurnId.Value = $turnId }
        [void]$records.Add([pscustomobject]@{
          role = 'assistant'
          message_time_beijing = Convert-ToBeijingMinute $event.timestamp
          timestamp_utc = [string]$event.timestamp
          turn_id = $turnId
          source_event_index = $eventIndex
          merged_fragment_count = 1
          content = $message.TrimEnd()
        })
      }
      continue
    }

    if ($event.type -eq 'response_item' -and $payloadType -eq 'reasoning') {
      $reasonText = ''
      if ($payload.PSObject.Properties.Name -contains 'content') {
        foreach ($item in $payload.content) {
          if ($null -ne $item -and $item.type -eq 'reasoning_text' -and -not [string]::IsNullOrWhiteSpace([string]$item.text)) {
            $reasonText += [string]$item.text
          }
        }
      }
      if (-not [string]::IsNullOrWhiteSpace($reasonText)) {
        $turnId = Get-CodexTurnId $payload
        if ([string]::IsNullOrWhiteSpace($turnId)) { $turnId = $currentTurnId }
        if (-not [string]::IsNullOrWhiteSpace($turnId)) { $LastTurnId.Value = $turnId }
        [void]$reasoningList.Add([pscustomobject]@{
          role = 'assistant'
          message_time_beijing = Convert-ToBeijingMinute $event.timestamp
          timestamp_utc = [string]$event.timestamp
          turn_id = $turnId
          source_event_index = $eventIndex
          content = $reasonText.TrimEnd()
        })
      }
      continue
    }

    if ($IncludeToolIndex -and $event.type -eq 'response_item' -and $payloadType -ne 'message') {
      [void]$toolIndex.Add([pscustomobject]@{
        event_index = $eventIndex
        timestamp_utc = [string]$event.timestamp
        type = $payloadType
        turn_id = Get-CodexTurnId $payload
      })
    }
  }

  $merged = New-Object System.Collections.Generic.List[object]
  foreach ($record in $records) {
    if ($record.role -eq 'assistant' -and $merged.Count -gt 0) {
      $last = $merged[$merged.Count - 1]
      if ($last.role -eq 'assistant' -and $last.turn_id -eq $record.turn_id -and -not [string]::IsNullOrWhiteSpace($record.turn_id)) {
        $last.content = ($last.content + "`n`n" + $record.content).TrimEnd()
        $last.merged_fragment_count = [int]$last.merged_fragment_count + 1
        continue
      }
    }
    [void]$merged.Add($record)
  }

  return [pscustomobject]@{ Records = $merged; ToolIndex = $toolIndex; Reasoning = $reasoningList }
}

# ===== QClaw Parser (NEW in v1.2) =====

function Parse-QClawJsonl {
  param($Reader, [ref]$ParsedLines, [ref]$FailedLines, [ref]$LastEventTimestampUtc)

  $records = New-Object System.Collections.Generic.List[object]
  $toolIndex = New-Object System.Collections.Generic.List[object]
  $eventIndex = 0

  while (($line = $Reader.ReadLine()) -ne $null) {
    if ([string]::IsNullOrWhiteSpace($line)) { continue }
    $eventIndex++
    try {
      $event = $line | ConvertFrom-Json
      $ParsedLines.Value++
    } catch {
      $FailedLines.Value++
      continue
    }

    if ($event.type -ne 'message') { continue }

    if ($event.PSObject.Properties.Name -contains 'timestamp') {
      $LastEventTimestampUtc.Value = [string]$event.timestamp
    }

    $msg = $event.message
    if ($null -eq $msg) { continue }
    $role = ''
    if ($msg.PSObject.Properties.Name -contains 'role') { $role = [string]$msg.role }

    # Skip toolResult messages
    if ($role -eq 'toolResult') {
      if ($IncludeToolIndex) {
        $toolPreview = ''
        if ($msg.PSObject.Properties.Name -contains 'content' -and $null -ne $msg.content) {
          foreach ($c in $msg.content) {
            if ($null -ne $c -and $c.PSObject.Properties.Name -contains 'text') {
              $toolPreview += [string]$c.text
            }
          }
        }
        if ($toolPreview.Length -gt 200) { $toolPreview = $toolPreview.Substring(0, 200) + '...' }
        [void]$toolIndex.Add([pscustomobject]@{
          event_index = $eventIndex
          timestamp_utc = [string]$event.timestamp
          type = 'toolResult'
          name = ''
          preview = $toolPreview
        })
      }
      continue
    }

    if (($role -ne 'user') -and ($role -ne 'assistant')) { continue }

    # Extract text from content blocks
    $textParts = New-Object System.Collections.Generic.List[string]
    $toolCalls = New-Object System.Collections.Generic.List[string]
    $hasThinking = $false

    if ($msg.PSObject.Properties.Name -contains 'content' -and $null -ne $msg.content) {
      if ($msg.content -is [string]) {
        [void]$textParts.Add([string]$msg.content)
      } else {
        foreach ($c in $msg.content) {
          if ($null -eq $c) { continue }
          if ($c -is [string]) {
            [void]$textParts.Add([string]$c)
            continue
          }
          if ($c.PSObject.Properties.Name -contains 'type') {
            if ($c.type -eq 'text') {
              if ($c.PSObject.Properties.Name -contains 'text') {
                [void]$textParts.Add([string]$c.text)
              }
            }
            elseif ($c.type -eq 'thinking') {
              $hasThinking = $true
            }
            elseif ($c.type -eq 'toolCall') {
              $tcName = if ($c.PSObject.Properties.Name -contains 'name') { [string]$c.name } else { 'unknown' }
              [void]$toolCalls.Add($tcName)
            }
          }
        }
      }
    }

    $messageText = ($textParts -join "`n").TrimEnd()
    if ([string]::IsNullOrWhiteSpace($messageText)) { continue }

    $eventId = if ($event.PSObject.Properties.Name -contains 'id') { [string]$event.id } else { '' }
    $parentId = if ($event.PSObject.Properties.Name -contains 'parentId') { [string]$event.parentId } else { '' }

    $record = [pscustomobject]@{
      role = $role
      message_time_beijing = Convert-ToBeijingMinute $event.timestamp
      timestamp_utc = [string]$event.timestamp
      event_id = $eventId
      parent_id = $parentId
      source_event_index = $eventIndex
      has_thinking = $hasThinking
      tool_calls = ($toolCalls -join ', ')
      content = $messageText
    }
    [void]$records.Add($record)

    if ($IncludeToolIndex -and $toolCalls.Count -gt 0) {
      foreach ($tc in $toolCalls) {
        [void]$toolIndex.Add([pscustomobject]@{
          event_index = $eventIndex
          timestamp_utc = [string]$event.timestamp
          type = 'toolCall'
          name = $tc
          turn_id = $eventId
        })
      }
    }
  }

  return [pscustomobject]@{ Records = $records; ToolIndex = $toolIndex; Reasoning = (New-Object System.Collections.Generic.List[object]) }
}

# ===== Main Pipeline =====

if ($Latest -or [string]::IsNullOrWhiteSpace($JsonlPath)) {
  $JsonlPath = Find-LatestJsonl $CodexSessionsRoot $ThreadId
}
$resolvedJsonl = [System.IO.Path]::GetFullPath($JsonlPath)
if (-not [System.IO.File]::Exists($resolvedJsonl)) {
  throw "JSONL not found: $resolvedJsonl"
}

$fileInfo = Get-Item -LiteralPath $resolvedJsonl

$format = Detect-Format $resolvedJsonl
Write-Host "[SK118] Detected format: $format" -ForegroundColor Cyan

if ($format -eq 'Unknown') {
  throw "Unknown JSONL format: cannot determine if Codex or QClaw"
}

if ([string]::IsNullOrWhiteSpace($SessionId)) {
  $SessionId = [System.IO.Path]::GetFileNameWithoutExtension($resolvedJsonl)
}

# v1.34：仅传 -JsonlPath 时 ThreadId 可能为空，从文件名尾部 UUID 兜底推导
# （否则 frontmatter 的 id 会退化为 session-{date}-，source_confidence 也会误判为 unverified）
if ([string]::IsNullOrWhiteSpace($ThreadId) -and $SessionId.Length -ge 36) {
  $tail = $SessionId.Substring($SessionId.Length - 36)
  if ($tail -match '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$') {
    $ThreadId = $tail
  }
}

# ===== Cursor 幂等读取（P0-4）：会话已完整归档且源未变化时跳过重写 =====
$resolvedCursorPath = $CursorPath
if ($UpdateCursor -and [string]::IsNullOrWhiteSpace($resolvedCursorPath)) {
  $cursorDir = Join-Path $SessionRoot 'cursor-data'
  New-Item -ItemType Directory -Force -Path $cursorDir | Out-Null
  $resolvedCursorPath = Join-Path $cursorDir ((Get-SafeCursorName $SessionId) + '.json')
}
$existingCursor = $null
if ($UpdateCursor -and -not [string]::IsNullOrWhiteSpace($resolvedCursorPath) -and (Test-Path -LiteralPath $resolvedCursorPath -PathType Leaf)) {
  try {
    $existingCursor = Get-Content -LiteralPath $resolvedCursorPath -Encoding UTF8 -Raw | ConvertFrom-Json
  } catch {
    $existingCursor = $null
  }
}
$frozenKeyword = $Keyword
if ([string]::IsNullOrWhiteSpace($frozenKeyword) -and $null -ne $existingCursor -and ($existingCursor.PSObject.Properties.Name -contains 'keyword') -and -not [string]::IsNullOrWhiteSpace([string]$existingCursor.keyword)) {
  $frozenKeyword = [string]$existingCursor.keyword
}
if (-not [string]::IsNullOrWhiteSpace($frozenKeyword)) { $Keyword = $frozenKeyword }

$alreadyArchived = $false
$existingMdPath = ''
if ($null -ne $existingCursor) {
  $lenOk = ([string]$existingCursor.last_byte_offset -eq [string]$fileInfo.Length)
  $cursorArchiveDate = if ($existingCursor.PSObject.Properties.Name -contains 'archive_date') { [string]$existingCursor.archive_date } else { '' }
  $dateOk = $false
  if ([string]::IsNullOrWhiteSpace($cursorArchiveDate) -and [string]::IsNullOrWhiteSpace($ArchiveDate)) { $dateOk = $true }
  elseif (-not [string]::IsNullOrWhiteSpace($ArchiveDate) -and $cursorArchiveDate -eq $ArchiveDate) { $dateOk = $true }
  if ($lenOk -and $dateOk) {
    if (($existingCursor.PSObject.Properties.Name -contains 'md_path') -and -not [string]::IsNullOrWhiteSpace([string]$existingCursor.md_path)) {
      $cand = Join-Path $SessionRoot (([string]$existingCursor.md_path) -replace '/', [IO.Path]::DirectorySeparatorChar)
      if (Test-Path -LiteralPath $cand -PathType Leaf) { $existingMdPath = $cand }
    }
    if ([string]::IsNullOrWhiteSpace($existingMdPath) -and -not [string]::IsNullOrWhiteSpace($ThreadId)) {
      $foundMd = @(Get-ChildItem -LiteralPath $SessionRoot -Filter '*.md' -File -Recurse -ErrorAction SilentlyContinue | Where-Object { $_.BaseName -like "*$ThreadId*" })
      if ($foundMd.Count -ge 1) { $existingMdPath = $foundMd[0].FullName }
    }
    if (-not [string]::IsNullOrWhiteSpace($existingMdPath)) { $alreadyArchived = $true }
  }
}
if ($alreadyArchived) {
  Write-Host "[SK216] 会话已完整归档且源未变化，跳过重新生成（幂等）：$existingMdPath" -ForegroundColor Green
  Write-Output 'ALREADY_ARCHIVED=1'
  Write-Output "cursor=$resolvedCursorPath"
  Write-Output $existingMdPath
  return
}

$sourceLabel = if ($format -eq 'Codex') { 'codex-jsonl' } else { 'qclaw-jsonl' }
$sourceTitle = if ($format -eq 'Codex') { 'Codex JSONL' } else { 'QClaw JSONL' }
$sourceConfidence = 'unverified'
if ($format -eq 'Codex' -and -not [string]::IsNullOrWhiteSpace($ThreadId) -and (Test-CodexThreadJsonl $resolvedJsonl $ThreadId) -and -not (Test-CodexSubagentJsonl $resolvedJsonl)) {
  $sourceConfidence = 'verified-main-thread'
}

$parsedLines = 0
$failedLines = 0
$lastEventTimestampUtc = ''
$lastTurnId = ''

$fs = [System.IO.FileStream]::new($resolvedJsonl, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
try {
  $reader = [System.IO.StreamReader]::new($fs, [System.Text.UTF8Encoding]::new($false), $true)
  try {
    if ($format -eq 'Codex') {
      $result = Parse-CodexJsonl $reader ([ref]$parsedLines) ([ref]$failedLines) ([ref]$lastEventTimestampUtc) ([ref]$lastTurnId)
    } else {
      $result = Parse-QClawJsonl $reader ([ref]$parsedLines) ([ref]$failedLines) ([ref]$lastEventTimestampUtc)
    }
  } finally {
    $reader.Dispose()
  }
} finally {
  $fs.Dispose()
}

$records = $result.Records
$toolIndex = $result.ToolIndex
$reasoningRecords = $result.Reasoning

if ($null -eq $reasoningRecords) { $reasoningRecords = New-Object System.Collections.Generic.List[object] }

if (-not [string]::IsNullOrWhiteSpace($ArchiveDate)) {
  if ($ArchiveDate -notmatch '^\d{4}-\d{2}-\d{2}$') {
    throw "ArchiveDate must use yyyy-MM-dd: $ArchiveDate"
  }
  $filteredRecords = New-Object System.Collections.Generic.List[object]
  foreach ($record in $records) {
    if (-not [string]::IsNullOrWhiteSpace($record.message_time_beijing) -and $record.message_time_beijing.StartsWith($ArchiveDate)) {
      [void]$filteredRecords.Add($record)
    }
  }
  $records = $filteredRecords

  $filteredReasoning = New-Object System.Collections.Generic.List[object]
  foreach ($record in $reasoningRecords) {
    if (-not [string]::IsNullOrWhiteSpace($record.message_time_beijing) -and $record.message_time_beijing.StartsWith($ArchiveDate)) {
      [void]$filteredReasoning.Add($record)
    }
  }
  $reasoningRecords = $filteredReasoning
}

$readableResult = Convert-ToReadableRecords $records
$records = $readableResult.Records
$excludedTechnicalMessageCount = $readableResult.ExcludedTechnicalMessageCount

if ($MaxMessages -gt 0 -and $records.Count -gt $MaxMessages) {
  $records = [System.Collections.Generic.List[object]]($records | Select-Object -First $MaxMessages)
}

# ===== Output Generation =====

$firstTime = if (-not [string]::IsNullOrWhiteSpace($ArchiveDate)) { $ArchiveDate } elseif ($records.Count -gt 0) { $records[0].message_time_beijing.Substring(0, 10) } else { (Get-Date).ToString('yyyy-MM-dd') }
$archiveDateField = if (-not [string]::IsNullOrWhiteSpace($ArchiveDate)) { $ArchiveDate } else { $firstTime }
if ([string]::IsNullOrWhiteSpace($OutputPath)) {
  $outDir = Join-Path $SessionRoot $firstTime
  New-Item -ItemType Directory -Force -Path $outDir | Out-Null
  if ($format -eq 'QClaw') {
    $OutputPath = Join-Path $outDir ($firstTime + '-QClaw-' + $SessionId + '.md')
  } else {
    # D27 1:1 命名：{SessionId}[-{Keyword}].md（去日期前缀；关键词由 AI 提炼后重命名）
    if ([string]::IsNullOrWhiteSpace($Keyword)) {
      $OutputPath = Join-Path $outDir ($SessionId + '.md')
    } else {
      $OutputPath = Join-Path $outDir ($SessionId + '-' + $Keyword + '.md')
    }
  }
}
$outDirFinal = Split-Path -Parent $OutputPath
if (-not [string]::IsNullOrWhiteSpace($outDirFinal)) { New-Item -ItemType Directory -Force -Path $outDirFinal | Out-Null }

$contentSeed = ($records | ForEach-Object { $_.role + '|' + $_.timestamp_utc + '|' + $_.content }) -join "---SEP---"
$contentHash = Get-HashText $contentSeed
$sourceBadCharsCount = Count-BadChars $contentSeed
$archiveCreated = (Get-Date).ToString('yyyy-MM-dd HH:mm')

$sb = [System.Text.StringBuilder]::new()
[void]$sb.AppendLine('---')
[void]$sb.AppendLine('title: "' + $sourceTitle + ' 可读会话归档"')
[void]$sb.AppendLine('id: "session-' + $archiveDateField + '-' + $ThreadId.Replace('"','\"') + '"')
[void]$sb.AppendLine('type: session_archive')
[void]$sb.AppendLine('status: ' + $(if ($Incomplete) { 'draft' } else { 'current' }))
[void]$sb.AppendLine('version: "1.00"')
[void]$sb.AppendLine('created: "' + $archiveCreated + '"')
[void]$sb.AppendLine('updated: "' + $archiveCreated + '"')
[void]$sb.AppendLine('creator: "' + $Creator.Replace('"','\"') + '"')
[void]$sb.AppendLine('commander: 主人')
[void]$sb.AppendLine('parent_standard: BZ134-会话管理标准')
[void]$sb.AppendLine('schema_version: "session-archive/1.0"')
[void]$sb.AppendLine('extractor: "' + $ExtractorLabel + '"')
[void]$sb.AppendLine('source: ' + $sourceLabel)
[void]$sb.AppendLine('format: ' + $format)
[void]$sb.AppendLine('session_id: "' + $SessionId.Replace('"','\"') + '"')
[void]$sb.AppendLine('source_thread_id: "' + $ThreadId.Replace('"','\"') + '"')
[void]$sb.AppendLine('source_confidence: "' + $sourceConfidence.Replace('"','\"') + '"')
[void]$sb.AppendLine('originator: ' + $format)
[void]$sb.AppendLine('ai_tool: ' + $format)
[void]$sb.AppendLine('source_jsonl_path: "' + $resolvedJsonl.Replace('\','/').Replace('"','\"') + '"')
[void]$sb.AppendLine('message_timezone: Asia/Shanghai')
[void]$sb.AppendLine('archive_date: "' + $archiveDateField + '"')
[void]$sb.AppendLine('message_count: ' + $records.Count)
[void]$sb.AppendLine('archive_generated_at: "' + $archiveCreated + '"')
[void]$sb.AppendLine('last_byte_offset: ' + $fileInfo.Length)
[void]$sb.AppendLine('content_hash: "' + $contentHash + '"')
[void]$sb.AppendLine('archive_complete: ' + $(if ($Incomplete) { 'false' } else { 'true' }))
[void]$sb.AppendLine('---')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('# ' + $sourceTitle + ' 可读会话归档')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('## 1. 归档说明')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('| 项目 | 内容 |')
[void]$sb.AppendLine('|-------|-------|')
[void]$sb.AppendLine('| 当前线程ID | ' + (Escape-MarkdownTableValue $ThreadId) + ' |')
[void]$sb.AppendLine('| 来源可信度 | ' + (Escape-MarkdownTableValue $sourceConfidence) + ' |')
[void]$sb.AppendLine('| 原始JSONL路径 | ' + (Escape-MarkdownTableValue $resolvedJsonl) + ' |')
[void]$sb.AppendLine('| 来源格式 | ' + $format + ' |')
[void]$sb.AppendLine('| 归档日期 | ' + $archiveDateField + ' |')
[void]$sb.AppendLine('| 原始文件大小bytes | ' + $fileInfo.Length + ' |')
[void]$sb.AppendLine('| 已读取位置 | ' + $fileInfo.Length + ' |')
[void]$sb.AppendLine('| 最新事件时间UTC | ' + $lastEventTimestampUtc + ' |')
if ($format -eq 'Codex') {
  [void]$sb.AppendLine('| 最新turn_id | ' + $lastTurnId + ' |')
}
[void]$sb.AppendLine('| 内容哈希 | ' + $contentHash + ' |')
[void]$sb.AppendLine('| 原始乱码字符数 | ' + $sourceBadCharsCount + ' |')
[void]$sb.AppendLine('| 已解析行数 | ' + $parsedLines + ' |')
[void]$sb.AppendLine('| 解析失败行数 | ' + $failedLines + ' |')
[void]$sb.AppendLine('| 可读发言数 | ' + $records.Count + ' |')
[void]$sb.AppendLine('| 已隐藏技术记录数 | ' + $excludedTechnicalMessageCount + ' |')
[void]$sb.AppendLine('| 思考过程记录数 | ' + $reasoningRecords.Count + ' |')
if ($sourceBadCharsCount -gt 0) { [void]$sb.AppendLine('| 质量提醒 | 原始可见发言疑似包含乱码或替换字符；已保留原文，但正式入库前需要复核。 |') }
if (-not [string]::IsNullOrWhiteSpace($CursorPath)) { [void]$sb.AppendLine('| 游标文件路径 | ' + (Escape-MarkdownTableValue $CursorPath) + ' |') }
[void]$sb.AppendLine('')
[void]$sb.AppendLine('## 2. 可读对话')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('> 本节只保留“主人说了什么、AI 回复了什么”。工具调用、审批审查、执行历史等技术内容默认隐藏。')
[void]$sb.AppendLine('')

$index = 0
$lastDate = ''
foreach ($record in $records) {
  $index++
  $recDate = if ($record.message_time_beijing.Length -ge 10) { $record.message_time_beijing.Substring(0, 10) } else { '' }
  if ($recDate -ne $lastDate) {
    [void]$sb.AppendLine('**' + $recDate + '**')
    [void]$sb.AppendLine('')
    $lastDate = $recDate
  }
  $roleLabel = if ($record.role -eq 'user') { '主人' } else { 'AI' }
  [void]$sb.AppendLine('### ' + $index + '. ' + $record.message_time_beijing + ' — ' + $roleLabel)
  [void]$sb.AppendLine('')
  $safeContent = Convert-ArchiveVisibleText $record.content
  $safeContent = $safeContent.Trim()
  if ([string]::IsNullOrWhiteSpace($safeContent)) { $safeContent = '[空内容]' }
  [void]$sb.AppendLine((Convert-ToBlockquote $safeContent))
  [void]$sb.AppendLine('')
}

if ($IncludeToolIndex -and $toolIndex.Count -gt 0) {
  [void]$sb.AppendLine('## 3. Tool/Non-Text Event Index')
  [void]$sb.AppendLine('')
  [void]$sb.AppendLine('| No. | event_index | timestamp_utc | type | details |')
  [void]$sb.AppendLine('|-----|------------|---------------|------|---------|')
  $toolNo = 0
  foreach ($tool in $toolIndex) {
    $toolNo++
    $details = ''
    if ($tool.PSObject.Properties.Name -contains 'name' -and $tool.name) {
      $details = 'name=' + $tool.name
    }
    if ($tool.PSObject.Properties.Name -contains 'preview' -and $tool.preview) {
      $details += ' preview=' + (Escape-MarkdownTableValue $tool.preview)
    }
    [void]$sb.AppendLine('| ' + $toolNo + ' | ' + $tool.event_index + ' | ' + $tool.timestamp_utc + ' | ' + $tool.type + ' | ' + $details + ' |')
  }
  [void]$sb.AppendLine('')
}

[void]$sb.AppendLine('## Change Log')
[void]$sb.AppendLine('')
[void]$sb.AppendLine('- v1.00 (' + $archiveCreated + '): Auto-generated by ' + $ExtractorLabel + ' (format=' + $format + ', schema=session-archive/1.0).')

Write-TextFileSandboxSafe -Path $OutputPath -Content $sb.ToString()

# D27：JSONL 原始备份入 会话存档（按会话起始日期目录，与 MD 同目录）；源文件增长/更新后同步刷新备份（P0-3）
if (-not [string]::IsNullOrWhiteSpace($resolvedJsonl) -and (Test-Path -LiteralPath $resolvedJsonl)) {
  $jsonlBackupDir = Split-Path -Parent $OutputPath
  $jsonlBackup = Join-Path $jsonlBackupDir ([System.IO.Path]::GetFileName($resolvedJsonl))
  $needBackup = $false
  if (-not (Test-Path -LiteralPath $jsonlBackup)) {
    $needBackup = $true
  } else {
    $srcInfo = Get-Item -LiteralPath $resolvedJsonl
    $bakInfo = Get-Item -LiteralPath $jsonlBackup
    if ($srcInfo.Length -ne $bakInfo.Length -or $srcInfo.LastWriteTimeUtc -gt $bakInfo.LastWriteTimeUtc.AddSeconds(1)) {
      $needBackup = $true
    }
  }
  if ($needBackup) {
    Copy-Item -LiteralPath $resolvedJsonl -Destination $jsonlBackup
  }
}

if ($UpdateCursor) {
  if ([string]::IsNullOrWhiteSpace($CursorPath)) {
    $CursorPath = $resolvedCursorPath
  } else {
    $cursorDir = Split-Path -Parent $CursorPath
    if (-not [string]::IsNullOrWhiteSpace($cursorDir)) { New-Item -ItemType Directory -Force -Path $cursorDir | Out-Null }
  }
  $relMdPath = ''
  try {
    if ($OutputPath.StartsWith($SessionRoot, [StringComparison]::OrdinalIgnoreCase)) {
      $relMdPath = $OutputPath.Substring($SessionRoot.Length).TrimStart('\','/').Replace('\','/')
    }
  } catch {
    $relMdPath = ''
  }
  $cursor = [ordered]@{
    session_id = $SessionId
    source_jsonl_path = $resolvedJsonl
    source_format = $format
    last_byte_offset = $fileInfo.Length
    last_event_timestamp_utc = $lastEventTimestampUtc
    last_turn_id = $lastTurnId
    content_hash = $contentHash
    source_bad_chars_count = $sourceBadCharsCount
    archive_date = $ArchiveDate
    keyword = $Keyword
    md_path = $relMdPath
    visible_message_count = $records.Count
    excluded_technical_message_count = $excludedTechnicalMessageCount
    updated = $archiveCreated
  }
  $cursorJson = $cursor | ConvertTo-Json -Depth 5
  Write-TextFileSandboxSafe -Path $CursorPath -Content $cursorJson -NoBom
  Write-Output "cursor=$CursorPath"
}

Write-Output $OutputPath

