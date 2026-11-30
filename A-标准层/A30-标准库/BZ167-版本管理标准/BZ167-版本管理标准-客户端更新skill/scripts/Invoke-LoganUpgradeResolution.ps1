<#
Invoke-LoganUpgradeResolution.ps1

定位：记录和汇总客户端未采纳 A 层升级预案默认建议的选择。
边界：只写客户端 runtime_management 下的处置事件和摘要；不发送邮件、不修改 K 业务数据。

动作：
  list    列出当前 A 层升级处置预案
  record  记录一个非默认处置选择
  digest  按问题、预案版本、选择和理由聚合生成待回传摘要
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('list','record','digest','mark-sent')]
    [string]$Action,

    [Parameter(Mandatory)]
    [string]$LoganRoot,

    [string]$IssueCode,
    [string]$Choice,
    [string]$ReasonCode,
    [string]$ReasonText,
    [string]$Scope = 'client',
    [string]$EvidenceDigest,
    [string]$DigestId,
    [string]$Receipt,
    [string]$PolicySetPath,
    [string]$OutputDirectory,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
$ScriptVersion = '1.00'
$Utf8Bom = New-Object System.Text.UTF8Encoding($true)
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-Result {
    param($Value)
    if ($Json) { $Value | ConvertTo-Json -Depth 12 }
    else { $Value | Format-List }
}

function Resolve-RuntimeRoot {
    param([string]$Root)
    $bindingPath = Join-Path $Root 'K-事项层\K20-事项注册\实例启动绑定.json'
    if (-not (Test-Path -LiteralPath $bindingPath -PathType Leaf)) { throw "缺少实例启动绑定: $bindingPath" }
    $binding = [IO.File]::ReadAllText($bindingPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    $rel = [string]$binding.roles.runtime_management.content_root
    if ([string]::IsNullOrWhiteSpace($rel)) { throw 'runtime_management.content_root 未解析' }
    return [IO.Path]::GetFullPath((Join-Path $Root ($rel -replace '/','\')))
}

function Get-DocField {
    param([string]$Path, [string]$Field)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    $text = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)
    $m = [regex]::Match($text, '(?m)^' + [regex]::Escape($Field) + ':\s*["'']?([^"''\r\n]+)')
    if ($m.Success) { return $m.Groups[1].Value.Trim() }
    return ''
}

function Normalize-Tag {
    param([string]$Tag)
    if ([string]::IsNullOrWhiteSpace($Tag)) { return '' }
    $value = $Tag.Trim()
    if ($value.StartsWith('v')) { return $value }
    return 'v' + $value
}

function Get-LedgerTag {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    try { return Normalize-Tag ([string](([IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8) | ConvertFrom-Json).release_tag)) } catch { return '' }
}

function New-Digest {
    param(
        [string]$EventDirectory,
        [string]$DigestDirectory,
        [string]$PolicySetVersion
    )
    $eventPath = Join-Path $EventDirectory '处置选择-Events.jsonl'
    $events = New-Object System.Collections.Generic.List[object]
    if (Test-Path -LiteralPath $eventPath -PathType Leaf) {
        foreach ($line in [IO.File]::ReadAllLines($eventPath, [Text.Encoding]::UTF8)) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            try { $events.Add(($line | ConvertFrom-Json)) } catch { }
        }
    }
    [IO.Directory]::CreateDirectory($DigestDirectory) | Out-Null
    $groups = @{}
    foreach ($event in $events) {
        $key = @(
            [string]$event.policy_set_version,
            [string]$event.issue_code,
            [string]$event.client_choice,
            [string]$event.reason_code,
            [string]$event.scope,
            [string]$event.status
        ) -join '|'
        if (-not $groups.ContainsKey($key)) {
            $groups[$key] = [ordered]@{
                policy_set_version = [string]$event.policy_set_version
                issue_code = [string]$event.issue_code
                server_default = [string]$event.server_default
                client_choice = [string]$event.client_choice
                reason_code = [string]$event.reason_code
                scope = [string]$event.scope
                status = [string]$event.status
                count = 0
                first_selected_at = [string]$event.selected_at
                last_selected_at = [string]$event.selected_at
                event_ids = @()
            }
        }
        $item = $groups[$key]
        $item.count++
        $item.event_ids = @($item.event_ids) + @([string]$event.event_id)
        if ([string]$event.selected_at -lt [string]$item.first_selected_at) { $item.first_selected_at = [string]$event.selected_at }
        if ([string]$event.selected_at -gt [string]$item.last_selected_at) { $item.last_selected_at = [string]$event.selected_at }
    }
    $generatedAt = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz')
    $digestId = 'resolution-digest-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8)
    $items = @($groups.Values | Sort-Object issue_code, client_choice, reason_code)
    $digest = [ordered]@{
        schema_version = '1.0'
        digest_id = $digestId
        generated_at = $generatedAt
        generated_by = "Invoke-LoganUpgradeResolution.ps1 v$ScriptVersion"
        policy_set_version = $PolicySetVersion
        client_instance = [string]$env:COMPUTERNAME
        total_events = $events.Count
        pending_events = @($events | Where-Object { [string]$_.status -eq 'pending' }).Count
        items = $items
    }
    $jsonPath = Join-Path $DigestDirectory '处置选择-Digest.json'
    [IO.File]::WriteAllText($jsonPath, ($digest | ConvertTo-Json -Depth 10), $Utf8NoBom)
    $md = New-Object System.Collections.Generic.List[string]
    $md.Add('# 客户端升级处置选择摘要')
    $md.Add('')
    $md.Add("- 摘要 ID：$digestId")
    $md.Add("- 生成时间：$generatedAt")
    $md.Add("- 客户端：$env:COMPUTERNAME")
    $md.Add("- 预案版本：$PolicySetVersion")
    $md.Add("- 非默认选择事件：$($events.Count)")
    $md.Add("- 待回传事件：$($digest.pending_events)")
    $md.Add('')
    $md.Add('| issue_code | default | client_choice | reason_code | scope | status | count |')
    $md.Add('|---|---|---|---|---|---|---:|')
    foreach ($item in $items) {
        $md.Add("| $($item.issue_code) | $($item.server_default) | $($item.client_choice) | $($item.reason_code) | $($item.scope) | $($item.status) | $($item.count) |")
    }
    $mdPath = Join-Path $DigestDirectory '处置选择-Digest.md'
    [IO.File]::WriteAllText($mdPath, ($md -join "`r`n"), $Utf8Bom)
    return [ordered]@{
        digest_id = $digestId
        json_path = $jsonPath
        markdown_path = $mdPath
        total_events = $events.Count
        pending_events = $digest.pending_events
        items = $items.Count
    }
}

try {
    $rootFull = [IO.Path]::GetFullPath($LoganRoot)
    $ALayer = Join-Path $rootFull 'A-标准层'
    if (-not (Test-Path -LiteralPath $ALayer -PathType Container)) { throw "A-标准层 不存在: $ALayer" }
    if (-not $PolicySetPath) {
        $PolicySetPath = Join-Path $ALayer 'A30-标准库\BZ170-客户端热升级标准\BZ170-客户端热升级标准-升级处置预案能力\升级处置预案.json'
    }
    if (-not (Test-Path -LiteralPath $PolicySetPath -PathType Leaf)) { throw "升级处置预案不存在: $PolicySetPath" }
    $catalog = [IO.File]::ReadAllText($PolicySetPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    $policyMap = @{}
    foreach ($policy in @($catalog.policies)) { $policyMap[[string]$policy.issue_code] = $policy }
    $runtimeRoot = Resolve-RuntimeRoot $rootFull
    $eventDir = Join-Path $runtimeRoot 'active\记录\客户端升级处置'
    $digestDir = if ($OutputDirectory) { [IO.Path]::GetFullPath($OutputDirectory) } else { $eventDir }
    [IO.Directory]::CreateDirectory($eventDir) | Out-Null

    if ($Action -eq 'list') {
        Write-Result ([ordered]@{
            status = 'ok'
            policy_set_version = [string]$catalog.policy_set_version
            policy_path = $PolicySetPath
            policies = @($catalog.policies)
        })
        exit 0
    }

    if ($Action -eq 'record') {
        if ([string]::IsNullOrWhiteSpace($IssueCode)) { throw 'record 需要 -IssueCode' }
        if ([string]::IsNullOrWhiteSpace($Choice)) { throw 'record 需要 -Choice' }
        if (-not $policyMap.ContainsKey($IssueCode)) { throw "POLICY_UNMATCHED: $IssueCode" }
        $policy = $policyMap[$IssueCode]
        $optionIds = @($policy.options | ForEach-Object { [string]$_ })
        if ($optionIds -notcontains $Choice) { throw "选择不在预案 options 中: $Choice" }
        if ($Choice -eq [string]$policy.default_option) {
            Write-Result ([ordered]@{ status='no-op-default'; issue_code=$IssueCode; choice=$Choice })
            exit 0
        }
        if (-not [bool]$policy.override_allowed) { throw "该问题不允许非默认选择: $IssueCode" }
        if ([bool]$policy.reason_required -and [string]::IsNullOrWhiteSpace($ReasonCode) -and [string]::IsNullOrWhiteSpace($ReasonText)) {
            throw '该非默认选择需要 -ReasonCode 或 -ReasonText'
        }
        $manifestPath = Join-Path $ALayer '版本清单-Manifest.md'
        $ledgerPath = Join-Path $runtimeRoot 'active\记录\同步账本-Sync-Ledger.json'
        $event = [ordered]@{
            schema_version = '1.0'
            event_id = 'resolution-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8)
            client_instance = [string]$env:COMPUTERNAME
            policy_set_version = [string]$catalog.policy_set_version
            issue_code = $IssueCode
            category = [string]$policy.category
            server_default = [string]$policy.default_option
            client_choice = $Choice
            reason_code = [string]$ReasonCode
            reason_text = [string]$ReasonText
            scope = $Scope
            manifest_version = Get-DocField -Path $manifestPath -Field 'version'
            release_tag = Get-LedgerTag -Path $ledgerPath
            evidence_digest = [string]$EvidenceDigest
            selected_at = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz')
            status = 'pending'
        }
        $eventPath = Join-Path $eventDir '处置选择-Events.jsonl'
        [IO.File]::AppendAllText($eventPath, (($event | ConvertTo-Json -Compress) + "`n"), $Utf8NoBom)
        $digest = New-Digest -EventDirectory $eventDir -DigestDirectory $digestDir -PolicySetVersion ([string]$catalog.policy_set_version)
        Write-Result ([ordered]@{ status='recorded'; event=$event; digest=$digest })
        exit 0
    }

    if ($Action -eq 'digest') {
        $digest = New-Digest -EventDirectory $eventDir -DigestDirectory $digestDir -PolicySetVersion ([string]$catalog.policy_set_version)
        Write-Result ([ordered]@{ status='ok'; digest=$digest })
        exit 0
    }

    if ($Action -eq 'mark-sent') {
        if ([string]::IsNullOrWhiteSpace($DigestId)) { throw 'mark-sent 需要 -DigestId' }
        $digestPath = Join-Path $digestDir '处置选择-Digest.json'
        if (-not (Test-Path -LiteralPath $digestPath -PathType Leaf)) { throw "摘要不存在: $digestPath" }
        $digestData = [IO.File]::ReadAllText($digestPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
        if ([string]$digestData.digest_id -ne $DigestId) { throw "DigestId 不匹配: $DigestId" }
        $eventIds = @($digestData.items | ForEach-Object { @($_.event_ids) } | Where-Object { $_ } | Sort-Object -Unique)
        $eventPath = Join-Path $eventDir '处置选择-Events.jsonl'
        if (-not (Test-Path -LiteralPath $eventPath -PathType Leaf)) { throw "处置事件不存在: $eventPath" }
        $updated = New-Object System.Collections.Generic.List[string]
        $marked = 0
        $sentAt = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz')
        $sentFields = ',"sent_at":' + (ConvertTo-Json ([string]$sentAt) -Compress) + ',"digest_id":' + (ConvertTo-Json ([string]$DigestId) -Compress) + ',"receipt":' + (ConvertTo-Json ([string]$Receipt) -Compress)
        foreach ($line in [IO.File]::ReadAllLines($eventPath, [Text.Encoding]::UTF8)) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            $matched = $false
            foreach ($id in @($eventIds)) {
                if ($line.Contains('"event_id":"' + [string]$id + '"')) { $matched = $true; break }
            }
            if ($matched -and $line.Contains('"status":"pending"')) {
                $line = $line.Replace('"status":"pending"', '"status":"sent"' + $sentFields)
                $marked++
            }
            $updated.Add($line)
        }
        [IO.File]::WriteAllText($eventPath, (($updated -join "`n") + "`n"), $Utf8NoBom)
        $digest = New-Digest -EventDirectory $eventDir -DigestDirectory $digestDir -PolicySetVersion ([string]$catalog.policy_set_version)
        Write-Result ([ordered]@{ status='marked-sent'; marked_events=$marked; previous_digest_id=$DigestId; digest=$digest })
        exit 0
    }
} catch {
    Write-Result ([ordered]@{
        status = 'failed'
        action = $Action
        script_version = $ScriptVersion
        error = $_.Exception.Message
        error_type = $_.Exception.GetType().FullName
    })
    exit 1
}
