[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ManifestPath,
    [Parameter(Mandatory)][string]$LoganRoot,
    [string[]]$RuntimeDiscoveryRoots = @(),
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
$root = [IO.Path]::GetFullPath($LoganRoot).TrimEnd('\','/')
$manifestFull = [IO.Path]::GetFullPath($ManifestPath)
if (-not (Test-Path -LiteralPath $manifestFull -PathType Leaf)) { throw "Manifest missing: $manifestFull" }
$manifest = Get-Content -LiteralPath $manifestFull -Raw -Encoding UTF8 | ConvertFrom-Json

function Resolve-AuthorityPath([string]$Path) {
    $expanded = [Environment]::ExpandEnvironmentVariables($Path)
    if ($expanded -eq '~') { $expanded = $HOME }
    elseif ($expanded.StartsWith('~/') -or $expanded.StartsWith('~\')) { $expanded = Join-Path $HOME $expanded.Substring(2) }
    if ([IO.Path]::IsPathRooted($expanded)) { return [IO.Path]::GetFullPath($expanded) }
    return [IO.Path]::GetFullPath((Join-Path $root $expanded))
}

function Get-TreeFingerprint([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
        return [pscustomobject]@{exists=$false;files=0;bytes=0;sha256=$null}
    }
    $files = @(Get-ChildItem -LiteralPath $Path -Recurse -File | Where-Object {
        $_.FullName -notmatch '[\\/]历史版本-' -and
        $_.FullName -notmatch '[\\/]__pycache__[\\/]' -and
        $_.FullName -notmatch '[\\/]\.git[\\/]'
    } | Sort-Object FullName)
    $lines = foreach ($file in $files) {
        $relative = $file.FullName.Substring($Path.TrimEnd('\','/').Length).TrimStart('\','/').Replace('\','/')
        "$relative`t$($file.Length)`t$((Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant())"
    }
    $joined = $lines -join "`n"
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($joined))) -replace '-','').ToLowerInvariant() }
    finally { $sha.Dispose() }
    [pscustomobject]@{exists=$true;files=$files.Count;bytes=($files | Measure-Object Length -Sum).Sum;sha256=$hash}
}

function Get-ToolIdFromRuntimePath([string]$Path) {
    $normalized = $Path.Replace('\','/').ToLowerInvariant()
    if ($normalized.Contains('/.codex/')) { return 'codex' }
    if ($normalized.Contains('/.workbuddy/')) { return 'workbuddy' }
    if ($normalized.Contains('/.qclaw/')) { return 'qclaw' }
    if ($normalized.Contains('/.claude/')) { return 'claude' }
    if ($normalized.Contains('/.agents/')) { return 'agent-tools' }
    return 'other'
}

$results = [System.Collections.Generic.List[object]]::new()
$managedRuntimePaths = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
foreach ($entry in @($manifest.entries)) {
    $source = Resolve-AuthorityPath $entry.authority_source
    $sourceTree = Get-TreeFingerprint $source
    $recordedSourceHash = ([string]$entry.source_tree_sha256).Trim().ToLowerInvariant()
    $adaptations = @($entry.adaptations)
    if ($adaptations.Count -eq 0 -and $entry.runtime_roots) {
        $adaptations = @($entry.runtime_roots | ForEach-Object {
            [pscustomobject]@{
                tool_id='codex'
                runtime_path=$_
                adapter_id='identity'
                adapter_source=''
                adapter_version=''
                contract_version=''
                runtime_tree_sha256=$entry.runtime_tree_sha256
            }
        })
    }
    $runtimeRows = foreach ($adaptation in $adaptations) {
        $runtimePath = Resolve-AuthorityPath $adaptation.runtime_path
        [void]$managedRuntimePaths.Add($runtimePath)
        $runtimeTree = Get-TreeFingerprint $runtimePath
        $recordedRuntimeHash = ([string]$adaptation.runtime_tree_sha256).Trim().ToLowerInvariant()
        $adapterId = ([string]$adaptation.adapter_id).Trim()
        $state = if (-not $sourceTree.exists -or -not $runtimeTree.exists) { 'error' }
            elseif (-not $recordedSourceHash -or -not $recordedRuntimeHash -or -not $adapterId -or -not $adaptation.adapter_version -or -not $adaptation.contract_version) { 'unverified' }
            elseif ($recordedSourceHash -ne $sourceTree.sha256 -or $recordedRuntimeHash -ne $runtimeTree.sha256) { 'manifest-stale' }
            elseif ($adapterId -eq 'identity' -and $sourceTree.sha256 -ne $runtimeTree.sha256) { 'diverged' }
            else { 'deployed_from_source' }
        [pscustomobject]@{
            tool_id=([string]$adaptation.tool_id).Trim()
            runtime_path=$runtimePath
            adapter_id=$adapterId
            adapter_version=([string]$adaptation.adapter_version).Trim()
            contract_version=([string]$adaptation.contract_version).Trim()
            runtime_files=$runtimeTree.files
            runtime_sha256=$runtimeTree.sha256
            state=$state
        }
    }
    $overall = if (@($runtimeRows | Where-Object state -ne 'deployed_from_source').Count -eq 0) { 'deployed_from_source' }
        elseif (@($runtimeRows | Where-Object state -eq 'diverged').Count -gt 0) { 'diverged' }
        elseif (@($runtimeRows | Where-Object state -eq 'manifest-stale').Count -gt 0) { 'manifest-stale' }
        elseif (@($runtimeRows | Where-Object state -eq 'unverified').Count -gt 0) { 'unverified' }
        else { 'error' }
    $results.Add([pscustomobject]@{
        skill_id=$entry.skill_id
        authority_type=$entry.authority_type
        authority_source=$source
        source_exists=$sourceTree.exists
        source_files=$sourceTree.files
        source_sha256=$sourceTree.sha256
        state=$overall
        runtime=$runtimeRows
    })
}

$unmanaged = [System.Collections.Generic.List[object]]::new()
foreach ($discovery in $RuntimeDiscoveryRoots) {
    $discoveryPath = Resolve-AuthorityPath $discovery
    if (-not (Test-Path -LiteralPath $discoveryPath -PathType Container)) { continue }
    foreach ($dir in Get-ChildItem -LiteralPath $discoveryPath -Directory -ErrorAction SilentlyContinue) {
        if ($dir.Name -eq '.system') { continue }
        $skillFile = Join-Path $dir.FullName 'SKILL.md'
        if (-not (Test-Path -LiteralPath $skillFile -PathType Leaf)) { continue }
        if ($managedRuntimePaths.Contains($dir.FullName)) { continue }
        $text = [IO.File]::ReadAllText($skillFile, [Text.Encoding]::UTF8)
        $skillId = if ($text -match '(?m)^\s{2}skill_id:\s*["'']?([^"''\r\n]+)') { $Matches[1].Trim() }
            elseif ($text -match '(?m)^name:\s*["'']?([^"''\r\n]+)') { $Matches[1].Trim() } else { $dir.Name }
        $unmanaged.Add([pscustomobject]@{skill_id=$skillId;tool_id=(Get-ToolIdFromRuntimePath $dir.FullName);runtime_path=$dir.FullName;state='runtime-only'})
    }
}

$critical = @($results | Where-Object state -ne 'deployed_from_source').Count + $unmanaged.Count
$report = [ordered]@{
    schema_version='2.0'
    generated_at=(Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    manifest=$manifestFull
    entry_count=$results.Count
    unmanaged_count=$unmanaged.Count
    critical_count=$critical
    status=if($critical -eq 0){'pass'}else{'fail'}
    entries=@($results)
    unmanaged=@($unmanaged)
}

$output = $report | ConvertTo-Json -Depth 8
if ($Json) { $output } else { $report | Format-List }
if ($critical -gt 0) { exit 1 }
