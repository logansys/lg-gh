<#
Invoke-LoganClientUpgrade.ps1

定位：Logan 客户端 A 层升级的确定性事务入口。
边界：只处理 A-标准层；不覆盖 K 层业务数据；不自动合并本地/服务端冲突。

动作：
  bootstrap-baseline  在确认当前 A 层正好等于某正式 Release 时建立首份账本
  plan      生成只读升级计划
  apply     仅在计划 ready 且提供 -ConfirmApply 时执行
  verify    运行升级后一键验收
  rollback  从本脚本生成的快照恢复

示例：
  .\Invoke-LoganClientUpgrade.ps1 -Action plan -LoganRoot D:\知识库\logan -TargetSource D:\升级包\A-标准层 -BaseSource D:\旧版基准\A-标准层
  .\Invoke-LoganClientUpgrade.ps1 -Action apply -LoganRoot D:\知识库\logan -TargetSource D:\升级包\A-标准层 -ConfirmApply
  .\Invoke-LoganClientUpgrade.ps1 -Action verify -LoganRoot D:\知识库\logan
  .\Invoke-LoganClientUpgrade.ps1 -Action rollback -LoganRoot D:\知识库\logan -SnapshotPath <升级快照目录> -ConfirmRollback
#>
[CmdletBinding()]
param(
    [ValidateSet('bootstrap-baseline','plan','apply','verify','rollback')]
    [string]$Action = 'plan',

    [Parameter(Mandatory)]
    [string]$LoganRoot,

    [string]$TargetSource,
    [string]$BaseSource,
    [string]$TargetTag,
    [string]$BaseTag,
    [string]$PlanPath,
    [string]$LedgerPath,
    [string]$SnapshotPath,

    [switch]$ConfirmApply,
    [switch]$ConfirmBootstrap,
    [switch]$ConfirmRollback,
    [switch]$SkipVerify,
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
$ScriptVersion = '1.05'
$Utf8Bom = New-Object System.Text.UTF8Encoding($true)
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$excludePattern = '(^|/)(A02-草稿箱|A98-回收站)(/|$)|(^|/)(历史版本[^/]*|_历史版本[^/]*|_待归档|__pycache__|\.pytest_cache)(/|$)|\.py[co]$'
$allowedATop = @('A02-草稿箱','A10-标准导航','A20-标准注册','A30-标准库','A90-标准管理区','A98-回收站')

function Write-Result {
    param($Value)
    if ($Json) { $Value | ConvertTo-Json -Depth 14 }
    else { $Value | Format-List }
}

function Get-ALayerRoot {
    param([string]$Path)
    if (-not $Path) { throw '缺少路径参数' }
    $full = [IO.Path]::GetFullPath($Path)
    if ((Split-Path -Leaf $full) -eq 'A-标准层' -and (Test-Path -LiteralPath $full -PathType Container)) {
        return $full
    }
    $child = Join-Path $full 'A-标准层'
    if (Test-Path -LiteralPath $child -PathType Container) { return [IO.Path]::GetFullPath($child) }
    throw "未找到 A-标准层: $Path"
}

function Test-ExcludedPath {
    param([string]$RelativePath)
    return [bool]($RelativePath -match $excludePattern)
}

function Get-FileState {
    param([string]$Path)
    $extended = Get-ExtendedPath $Path
    $stream = [IO.File]::OpenRead($extended)
    try {
        $sha = [Security.Cryptography.SHA256]::Create()
        $md5 = [Security.Cryptography.MD5]::Create()
        try {
            $shaHash = ([BitConverter]::ToString($sha.ComputeHash($stream)) -replace '-', '').ToLowerInvariant()
            $stream.Position = 0
            $md5Hash = ([BitConverter]::ToString($md5.ComputeHash($stream)) -replace '-', '').ToLowerInvariant()
        } finally {
            $sha.Dispose()
            $md5.Dispose()
        }
    } finally {
        $stream.Dispose()
    }
    [ordered]@{
        sha256 = $shaHash
        md5 = $md5Hash
        size = ([IO.FileInfo]::new($extended)).Length
    }
}

function Get-ALayerMap {
    param([string]$Root)
    $map = [ordered]@{}
    foreach ($file in (Get-ChildItem -LiteralPath $Root -Recurse -File | Sort-Object FullName)) {
        $rel = $file.FullName.Substring($Root.Length + 1).Replace('\','/')
        if (Test-ExcludedPath $rel) { continue }
        $map[$rel] = Get-FileState $file.FullName
    }
    return $map
}

function Get-ManifestInfo {
    param([string]$ALayerRoot)
    $path = Join-Path $ALayerRoot '版本清单-Manifest.md'
    if (-not (Test-Path -LiteralPath $path)) { return [pscustomobject]@{manifest_version=$null;logan_version=$null} }
    $text = [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
    [pscustomobject]@{
        manifest_version = [regex]::Match($text, '(?m)^version:\s*"([^"]+)"').Groups[1].Value
        logan_version = [regex]::Match($text, '(?m)^logan_version:\s*"([^"]+)"').Groups[1].Value
    }
}

function Get-TemplateVersion {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $text = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)
    $templateVersion = [regex]::Match($text, '(?m)^template_version:\s*["'']?([^"''\r\n]+)').Groups[1].Value.Trim()
    if ($templateVersion) { return $templateVersion }
    return [regex]::Match($text, '(?m)^version:\s*["'']?([^"''\r\n]+)').Groups[1].Value.Trim()
}

function Resolve-RuntimeRoot {
    param([string]$Root)
    $binding = Join-Path $Root 'K-事项层/K20-事项注册/实例启动绑定.json'
    if (-not (Test-Path -LiteralPath $binding)) { return $null }
    try {
        $data = [IO.File]::ReadAllText($binding, [Text.Encoding]::UTF8) | ConvertFrom-Json
        $rel = [string]$data.roles.runtime_management.content_root
        if ($rel) { return [IO.Path]::GetFullPath((Join-Path $Root ($rel -replace '\\','/'))) }
    } catch { }
    return $null
}

function Get-LedgerData {
    param([string]$Path)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $null }
    try { return [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8) | ConvertFrom-Json } catch { return $null }
}

function Get-BaseMapFromLedger {
    param($Ledger)
    $map = [ordered]@{}
    if ($null -eq $Ledger -or $null -eq $Ledger.files) { return $map }
    foreach ($property in $Ledger.files.PSObject.Properties) {
        $entry = $property.Value
        $map[$property.Name] = [pscustomobject]@{
            sha256 = [string]$entry.sha256
            md5 = [string]$entry.md5
            size = [long]$entry.size
        }
    }
    return $map
}

function Get-UpgradePlan {
    param(
        [string]$Root,
        [string]$Target,
        [string]$Base,
        [string]$ReleaseTag,
        [string]$OriginalTag,
        [string]$Ledger
    )

    $localA = Get-ALayerRoot $Root
    $targetA = Get-ALayerRoot $Target
    $localMap = Get-ALayerMap $localA
    $targetMap = Get-ALayerMap $targetA
    $ledgerData = Get-LedgerData $Ledger
    $baseMap = if ($Base) { Get-ALayerMap (Get-ALayerRoot $Base) } else { Get-BaseMapFromLedger $ledgerData }

    $targetIds = @{}
    foreach ($rel in $targetMap.Keys) {
        foreach ($match in [regex]::Matches($rel, '\b(?:BZ|LS|SX)\d+\b')) {
            if (-not $targetIds.ContainsKey($match.Value)) { $targetIds[$match.Value] = @() }
            $targetIds[$match.Value] += $rel
        }
    }

    $keys = @($localMap.Keys + $targetMap.Keys + $baseMap.Keys | Sort-Object -Unique)
    $entries = New-Object System.Collections.Generic.List[object]
    $safeActions = New-Object System.Collections.Generic.List[object]
    $reviewItems = New-Object System.Collections.Generic.List[object]

    foreach ($rel in $keys) {
        $hasBase = $baseMap.Contains($rel)
        $hasLocal = $localMap.Contains($rel)
        $hasTarget = $targetMap.Contains($rel)
        $b = if ($hasBase) { [string]$baseMap[$rel].sha256 } else { $null }
        $l = if ($hasLocal) { [string]$localMap[$rel].sha256 } else { $null }
        $t = if ($hasTarget) { [string]$targetMap[$rel].sha256 } else { $null }
        $state = $null
        $disposition = $null

        if ($hasLocal -and -not $hasBase -and -not $hasTarget) {
            $state = 'added-local'
            $disposition = 'move-to-k-or-overlay-or-pr'
            foreach ($match in [regex]::Matches($rel, '\b(?:BZ|LS|SX)\d+\b')) {
                $token = $match.Value
                if ($targetIds.ContainsKey($token) -and $targetIds[$token] -notcontains $rel) {
                    $state = 'identity-collision'
                    $disposition = 'resolve-identity-before-apply'
                    break
                }
            }
        } elseif (-not $hasBase -and $hasTarget -and -not $hasLocal) {
            $state = 'upstream-added'
            $disposition = 'add'
        } elseif (-not $hasBase -and $hasLocal -and $hasTarget) {
            if ($l -eq $t) { $state = 'synced'; $disposition = 'none' }
            else { $state = 'baseline-missing'; $disposition = 'provide-base-or-review' }
        } elseif ($hasBase -and $hasLocal -and $hasTarget) {
            if ($l -eq $t) { $state = 'synced'; $disposition = 'none' }
            elseif ($l -eq $b) { $state = 'stale'; $disposition = 'replace-with-target' }
            elseif ($t -eq $b) { $state = 'user-customized'; $disposition = 'choose-overlay-or-discard-or-pr' }
            else { $state = 'diverged'; $disposition = 'three-way-review' }
        } elseif ($hasBase -and -not $hasTarget -and -not $hasLocal) {
            $state = 'upstream-removed'; $disposition = 'none'
        } elseif ($hasBase -and -not $hasTarget -and $hasLocal) {
            if ($l -eq $b) { $state = 'upstream-removed'; $disposition = 'archive-and-remove' }
            else { $state = 'upstream-removed-modified'; $disposition = 'review-before-removal' }
        } elseif ($hasBase -and $hasTarget -and -not $hasLocal) {
            $state = 'missing-local'; $disposition = 'restore-or-confirm-disable'
        } else {
            $state = 'baseline-missing'; $disposition = 'provide-base'
        }

        if ($hasLocal -and $rel -match '^([^/]+)/' -and $allowedATop -notcontains $matches[1]) {
            $state = 'structure-outdated'
            $disposition = 'migrate-structure-first'
        }

        $entry = [ordered]@{
            path = $rel
            state = $state
            disposition = $disposition
            local_sha256 = $l
            base_sha256 = $b
            target_sha256 = $t
            local_md5 = if ($hasLocal) { [string]$localMap[$rel].md5 } else { $null }
            target_md5 = if ($hasTarget) { [string]$targetMap[$rel].md5 } else { $null }
            size = if ($hasTarget) { [long]$targetMap[$rel].size } elseif ($hasLocal) { [long]$localMap[$rel].size } else { 0 }
        }
        $entries.Add([pscustomobject]$entry)

        if (@('stale','upstream-added') -contains $state) {
            $safeActions.Add([pscustomobject]@{ path=$rel; action='copy-target-to-local'; state=$state })
        } elseif ($state -eq 'upstream-removed' -and $disposition -eq 'archive-and-remove') {
            $safeActions.Add([pscustomobject]@{ path=$rel; action='archive-and-remove'; state=$state })
        } elseif (@('synced','upstream-removed') -notcontains $state) {
            $reviewItems.Add([pscustomobject]@{ path=$rel; state=$state; disposition=$disposition })
        }
    }

    $localAgents = Join-Path $Root 'AGENTS.md'
    $targetTemplate = Join-Path $targetA 'A30-标准库/BZ219-模板管理标准/AGENTS-模板.md'
    $localTemplateVersion = Get-TemplateVersion $localAgents
    $targetTemplateVersion = Get-TemplateVersion $targetTemplate
    if (-not $localTemplateVersion) {
        $reviewItems.Add([pscustomobject]@{ path='AGENTS.md'; state='agents-template-missing'; disposition='adapt-or-regenerate' })
    } elseif (-not $targetTemplateVersion) {
        $reviewItems.Add([pscustomobject]@{ path='AGENTS.md'; state='target-agents-template-missing'; disposition='verify-release-package' })
    } elseif ($targetTemplateVersion -and $localTemplateVersion -ne $targetTemplateVersion) {
        $reviewItems.Add([pscustomobject]@{ path='AGENTS.md'; state='agents-template-changed'; disposition='compare-and-adapt' })
    }

    $localInfo = Get-ManifestInfo $localA
    $targetInfo = Get-ManifestInfo $targetA
    $baseInfo = if ($Base) { Get-ManifestInfo (Get-ALayerRoot $Base) } else { [pscustomobject]@{manifest_version=[string]$ledgerData.manifest_version;logan_version=[string]$ledgerData.logan_version} }
    $effectiveBaseTag = if ($OriginalTag) { $OriginalTag } elseif ($ledgerData) { [string]$ledgerData.release_tag } else { $null }
    $effectiveTargetTag = $ReleaseTag
    if (-not $effectiveTargetTag) {
        $releaseFile = Join-Path (Split-Path -Parent $targetA) 'release.json'
        if (Test-Path -LiteralPath $releaseFile) {
            try { $effectiveTargetTag = [string](([IO.File]::ReadAllText($releaseFile, [Text.Encoding]::UTF8) | ConvertFrom-Json).release_version) } catch { }
        }
    }

    $status = if ($reviewItems.Count -eq 0) { 'ready' } else { 'review-required' }
    $result = [ordered]@{}
    $result['script_version'] = $ScriptVersion
    $result['generated_at'] = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz')
    $result['status'] = $status
    $result['logan_root'] = [IO.Path]::GetFullPath($Root)
    $result['local_a_layer'] = $localA
    $result['target_a_layer'] = $targetA
    $result['base_available'] = ($baseMap.Count -gt 0)
    $result['base_tag'] = $effectiveBaseTag
    $result['target_tag'] = $effectiveTargetTag
    $result['base_manifest_version'] = $baseInfo.manifest_version
    $result['target_manifest_version'] = $targetInfo.manifest_version
    $result['target_logan_version'] = $targetInfo.logan_version
    $result['local_manifest_version'] = $localInfo.manifest_version
    $result['local_agents_template_version'] = $localTemplateVersion
    $result['target_agents_template_version'] = $targetTemplateVersion
    $result['counts'] = [ordered]@{ files=$entries.Count; safe_actions=$safeActions.Count; review_items=$reviewItems.Count }
    $result['states'] = [object[]]$entries.ToArray()
    $result['safe_actions'] = [object[]]$safeActions.ToArray()
    $result['review_items'] = [object[]]$reviewItems.ToArray()
    return $result
}

function Write-UpgradePlan {
    param($Plan, [string]$Path)
    if (-not $Path) { return }
    $parent = Split-Path -Parent ([IO.Path]::GetFullPath($Path))
    if (-not (Test-Path -LiteralPath $parent)) { [IO.Directory]::CreateDirectory($parent) | Out-Null }
    [IO.File]::WriteAllText([IO.Path]::GetFullPath($Path), ($Plan | ConvertTo-Json -Depth 14), $Utf8NoBom)
}

function Get-ExtendedPath {
    param([string]$Path)
    $full = [IO.Path]::GetFullPath($Path)
    if ($env:OS -ne 'Windows_NT' -or $full.StartsWith('\\?\')) { return $full }
    if ($full.StartsWith('\\')) { return '\\?\UNC\' + $full.Substring(2) }
    return '\\?\' + $full
}

function Copy-FileAtomic {
    param([string]$Source, [string]$Destination)
    $parent = Split-Path -Parent $Destination
    [IO.Directory]::CreateDirectory((Get-ExtendedPath $parent)) | Out-Null
    $temp = $Destination + '.upgrade-' + [guid]::NewGuid().ToString('N')
    [IO.File]::Copy((Get-ExtendedPath $Source), (Get-ExtendedPath $temp), $true)
    if ([IO.File]::Exists((Get-ExtendedPath $Destination))) {
        [IO.File]::Delete((Get-ExtendedPath $Destination))
    }
    [IO.File]::Move((Get-ExtendedPath $temp), (Get-ExtendedPath $Destination))
}

function Remove-FileRobust {
    param([string]$Path)
    if ([IO.File]::Exists((Get-ExtendedPath $Path))) {
        [IO.File]::Delete((Get-ExtendedPath $Path))
    }
}

function Copy-DirectoryTree {
    param([string]$Source, [string]$Destination)
    $sourceFull = [IO.Path]::GetFullPath($Source)
    $destinationFull = [IO.Path]::GetFullPath($Destination)
    $sourceNative = Get-ExtendedPath $sourceFull
    $destinationNative = Get-ExtendedPath $destinationFull
    [IO.Directory]::CreateDirectory($destinationNative) | Out-Null

    foreach ($dir in [IO.Directory]::EnumerateDirectories($sourceNative, '*', [IO.SearchOption]::AllDirectories)) {
        $rel = $dir.Substring($sourceNative.Length).TrimStart([char[]]@('\','/'))
        [IO.Directory]::CreateDirectory((Get-ExtendedPath (Join-Path $destinationFull $rel))) | Out-Null
    }
    foreach ($file in [IO.Directory]::EnumerateFiles($sourceNative, '*', [IO.SearchOption]::AllDirectories)) {
        $rel = $file.Substring($sourceNative.Length).TrimStart([char[]]@('\','/'))
        $target = Get-ExtendedPath (Join-Path $destinationFull $rel)
        $parent = Split-Path -Parent $target
        if ($parent) { [IO.Directory]::CreateDirectory($parent) | Out-Null }
        [IO.File]::Copy($file, $target, $true)
    }
}

function Update-Ledger {
    param(
        [string]$Path,
        [string]$Root,
        [string]$TargetTagValue,
        [string]$ManifestVersion,
        [string]$LoganVersion,
        $TargetMap
    )
    if (-not $Path) { return }
    $policySetVersion = $script:PolicySetVersion
    $policyPath = Join-Path $Root 'A-标准层/A30-标准库/BZ170-客户端热升级标准/BZ170-客户端热升级标准-升级处置预案能力/升级处置预案.json'
    if (Test-Path -LiteralPath $policyPath -PathType Leaf) {
        try { $policySetVersion = [string](([IO.File]::ReadAllText($policyPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).policy_set_version) } catch { }
    }
    $parent = Split-Path -Parent ([IO.Path]::GetFullPath($Path))
    if (-not (Test-Path -LiteralPath $parent)) { [IO.Directory]::CreateDirectory($parent) | Out-Null }
    $files = [ordered]@{}
    foreach ($rel in $TargetMap.Keys) {
        $files[$rel] = [ordered]@{
            sha256 = [string]$TargetMap[$rel].sha256
            md5 = [string]$TargetMap[$rel].md5
            size = [long]$TargetMap[$rel].size
            status = 'synced'
        }
    }
    $data = [ordered]@{
        schema_version = '1.0'
        client_root = [IO.Path]::GetFullPath($Root)
        release_tag = $TargetTagValue
        manifest_version = $ManifestVersion
        logan_version = $LoganVersion
        policy_set_version = $policySetVersion
        baseline_state = 'valid_current'
        applied_at = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz')
        files = $files
    }
    [IO.File]::WriteAllText([IO.Path]::GetFullPath($Path), ($data | ConvertTo-Json -Depth 8), $Utf8NoBom)

    $mdPath = [IO.Path]::ChangeExtension([IO.Path]::GetFullPath($Path), '.md')
    $lines = @(
        '# 同步账本',
        '',
        "- Release：``$TargetTagValue``",
        "- Manifest：``$ManifestVersion``",
        "- 更新时间：$($data.applied_at)",
        '',
        '| path | sha256 | status |',
        '|---|---|---|'
    )
    foreach ($rel in $TargetMap.Keys) { $lines += "| $rel | $($TargetMap[$rel].sha256) | synced |" }
    [IO.File]::WriteAllText($mdPath, ($lines -join "`n"), $Utf8Bom)
}

function Invoke-Acceptance {
    param([string]$Root, [string]$TargetTag)
    $script = Join-Path $Root 'A-标准层/A30-标准库/BZ167-版本管理标准/BZ167-版本管理标准-客户端更新skill/scripts/Logan客户端升级后一键验收.ps1'
    if (-not (Test-Path -LiteralPath $script)) { throw "一键验收脚本不存在: $script" }
    $arguments = if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) {
        @('-NoProfile','-ExecutionPolicy','Bypass','-File',$script,'-LoganRoot',$Root,'-NoMail','-NoShortcuts')
    } else {
        @('-NoProfile','-File',$script,'-LoganRoot',$Root,'-NoMail','-NoShortcuts')
    }
    if ($TargetTag) { $arguments += @('-TargetTag',$TargetTag) }
    $quote = {
        param([string]$Value)
        if ($Value -match '[\s"]') { return '"' + ($Value -replace '"','\"') + '"' }
        return $Value
    }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = (Get-Process -Id $PID).Path
    $psi.Arguments = (($arguments | ForEach-Object { & $quote $_ }) -join ' ')
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $process = [System.Diagnostics.Process]::Start($psi)
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    $process.WaitForExit()
    $stdoutTask.Result | Out-Null
    $stderrTask.Result | Out-Null
    return $process.ExitCode
}

function Restore-Snapshot {
    param([string]$SnapshotDirectory, [string]$Root)
    $metaPath = Join-Path $SnapshotDirectory 'snapshot.json'
    if (-not (Test-Path -LiteralPath $metaPath)) { throw "快照元数据不存在: $metaPath" }
    $meta = [IO.File]::ReadAllText($metaPath, [Text.Encoding]::UTF8) | ConvertFrom-Json
    $snapshotA = Join-Path $SnapshotDirectory 'A-标准层'
    if (-not (Test-Path -LiteralPath $snapshotA -PathType Container)) { throw "快照 A 层不存在: $snapshotA" }
    foreach ($rel in @($meta.files.PSObject.Properties.Name)) {
        $source = Join-Path $snapshotA ($rel -replace '\\','/')
        $dest = Join-Path $Root ('A-标准层/' + ($rel -replace '\\','/'))
        Copy-FileAtomic -Source $source -Destination $dest
    }
    foreach ($rel in @($meta.added_paths)) {
        $dest = Join-Path $Root ('A-标准层/' + ($rel -replace '\\','/'))
        Remove-FileRobust -Path $dest
    }
    foreach ($archive in @($meta.archive_paths)) {
        $dest = Join-Path $Root ('A-标准层/' + ($archive -replace '\\','/'))
        Remove-FileRobust -Path $dest
    }
    if ($meta.ledger_path) {
        $ledgerTarget = [string]$meta.ledger_path
        $ledgerBackup = Join-Path $SnapshotDirectory 'ledger-before.json'
        if ($meta.ledger_existed -and (Test-Path -LiteralPath $ledgerBackup)) {
            Copy-FileAtomic -Source $ledgerBackup -Destination $ledgerTarget
        } elseif (Test-Path -LiteralPath $ledgerTarget) {
            Remove-FileRobust -Path $ledgerTarget
        }
        $ledgerMdTarget = [IO.Path]::ChangeExtension($ledgerTarget, '.md')
        $ledgerMdBackup = Join-Path $SnapshotDirectory 'ledger-before.md'
        if ($meta.ledger_md_existed -and (Test-Path -LiteralPath $ledgerMdBackup)) {
            Copy-FileAtomic -Source $ledgerMdBackup -Destination $ledgerMdTarget
        } elseif (Test-Path -LiteralPath $ledgerMdTarget) {
            Remove-FileRobust -Path $ledgerMdTarget
        }
    }
}

try {
    $rootFull = [IO.Path]::GetFullPath($LoganRoot)
    if (-not (Test-Path -LiteralPath (Join-Path $rootFull 'A-标准层'))) { throw "Logan 根目录无效: $rootFull" }
    $runtimeRoot = Resolve-RuntimeRoot $rootFull
    $script:PolicySetVersion = $null
    $policyPath = Join-Path $rootFull 'A-标准层/A30-标准库/BZ170-客户端热升级标准/BZ170-客户端热升级标准-升级处置预案能力/升级处置预案.json'
    if (Test-Path -LiteralPath $policyPath -PathType Leaf) {
        try { $script:PolicySetVersion = [string](([IO.File]::ReadAllText($policyPath, [Text.Encoding]::UTF8) | ConvertFrom-Json).policy_set_version) } catch { }
    }
    if (-not $LedgerPath) {
        if ($runtimeRoot) { $LedgerPath = Join-Path $runtimeRoot 'active/记录/同步账本-Sync-Ledger.json' }
    }

    if ($Action -eq 'verify') {
        $code = Invoke-Acceptance -Root $rootFull
        $out = [ordered]@{status=if($code -eq 0){'passed'}else{'failed'};action='verify';exit_code=$code;logan_root=$rootFull}
        Write-Result $out
        exit $code
    }

    if ($Action -eq 'bootstrap-baseline') {
        if (-not $ConfirmBootstrap) { throw 'bootstrap-baseline 需要 -ConfirmBootstrap' }
        if (-not $TargetTag) { throw 'bootstrap-baseline 需要 -TargetTag' }
        if (-not $LedgerPath) { throw 'bootstrap-baseline 无法解析 -LedgerPath' }
        if (-not $TargetSource) { throw 'bootstrap-baseline 需要 -TargetSource 以证明当前 A 层等于目标正式 Release' }
        $localA = Get-ALayerRoot $rootFull
        $localMap = Get-ALayerMap $localA
        $targetA = Get-ALayerRoot $TargetSource
        $targetMap = Get-ALayerMap $targetA
        $localKeys = @($localMap.Keys | Sort-Object)
        $targetKeys = @($targetMap.Keys | Sort-Object)
        if (($localKeys -join "`n") -ne ($targetKeys -join "`n")) {
            throw 'bootstrap-baseline 拒绝：本机 A 层与目标 Release 文件集合不一致'
        }
        foreach ($rel in $localKeys) {
            if ([string]$localMap[$rel].sha256 -ne [string]$targetMap[$rel].sha256) {
                throw "bootstrap-baseline 拒绝：文件 SHA-256 不一致 -> $rel"
            }
        }
        $info = Get-ManifestInfo $localA
        Update-Ledger -Path $LedgerPath -Root $rootFull -TargetTagValue $TargetTag -ManifestVersion $info.manifest_version -LoganVersion $info.logan_version -TargetMap $localMap
        Write-Result ([ordered]@{
            status='baseline-created'
            action='bootstrap-baseline'
            release_tag=$TargetTag
            manifest_version=$info.manifest_version
            files=$localMap.Count
            ledger=$LedgerPath
            warning='仅在确认当前 A 层等于该正式 Release 时使用；不得把已修改的 A 层当作 baseline。'
        })
        exit 0
    }

    if ($Action -eq 'rollback') {
        if (-not $ConfirmRollback) { throw 'rollback 需要 -ConfirmRollback' }
        if (-not $SnapshotPath) { throw 'rollback 需要 -SnapshotPath' }
        Restore-Snapshot -SnapshotDirectory $SnapshotPath -Root $rootFull
        Write-Result ([ordered]@{status='rolled-back';action='rollback';snapshot=$SnapshotPath;logan_root=$rootFull})
        exit 0
    }

    if (-not $TargetSource) { throw "$Action 需要 -TargetSource" }
    $plan = Get-UpgradePlan -Root $rootFull -Target $TargetSource -Base $BaseSource -ReleaseTag $TargetTag -OriginalTag $BaseTag -Ledger $LedgerPath
    Write-UpgradePlan -Plan $plan -Path $PlanPath

    if ($Action -eq 'plan') {
        Write-Result $plan
        if ($plan.status -ne 'ready') { exit 2 }
        exit 0
    }

    if ($Action -eq 'apply') {
        if (-not $ConfirmApply) { throw 'apply 需要 -ConfirmApply' }
        if ($plan.status -ne 'ready') {
            Write-Result ([ordered]@{status='blocked';action='apply';reason='plan requires review';plan=$plan})
            exit 2
        }
        if (-not $runtimeRoot -and -not $SnapshotPath) { throw '无法解析 runtime_management；apply 需要可写运行时根或 -SnapshotPath' }
        $transaction = 'upgrade-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,8)
        $snapshot = if ($SnapshotPath) { [IO.Path]::GetFullPath($SnapshotPath) } else { Join-Path $runtimeRoot ('active/记录/升级快照/' + $transaction) }
        if (Test-Path -LiteralPath $snapshot) { throw "快照目录已存在: $snapshot" }
        [IO.Directory]::CreateDirectory((Get-ExtendedPath $snapshot)) | Out-Null
        Copy-DirectoryTree -Source (Join-Path $rootFull 'A-标准层') -Destination (Join-Path $snapshot 'A-标准层')

        $targetA = Get-ALayerRoot $TargetSource
        $targetMap = Get-ALayerMap $targetA
        $addedPaths = @($plan.safe_actions | Where-Object state -eq 'upstream-added' | ForEach-Object path)
        $modifiedPaths = @($plan.safe_actions | Where-Object state -eq 'stale' | ForEach-Object path)
        $archivePaths = @()
        $snapshotMeta = [ordered]@{
            schema_version = '1.0'
            generator = "Invoke-LoganClientUpgrade.ps1 v$ScriptVersion"
            created_at = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz')
            from_tag = $plan.base_tag
            to_tag = $plan.target_tag
            files = (Get-ALayerMap (Join-Path $snapshot 'A-标准层'))
            added_paths = $addedPaths
            archive_paths = @()
            ledger_path = $LedgerPath
            ledger_existed = [bool]($LedgerPath -and (Test-Path -LiteralPath $LedgerPath))
            ledger_md_existed = [bool]($LedgerPath -and (Test-Path -LiteralPath ([IO.Path]::ChangeExtension($LedgerPath,'.md'))))
        }
        if ($snapshotMeta.ledger_existed) { Copy-FileAtomic -Source $LedgerPath -Destination (Join-Path $snapshot 'ledger-before.json') }
        if ($snapshotMeta.ledger_md_existed) { Copy-FileAtomic -Source ([IO.Path]::ChangeExtension($LedgerPath,'.md')) -Destination (Join-Path $snapshot 'ledger-before.md') }
        $archivePaths = @($plan.safe_actions | Where-Object { $_.action -eq 'archive-and-remove' } | ForEach-Object {
            'A98-回收站/上游移除-' + ($plan.target_tag -replace '[^A-Za-z0-9._-]','_') + '/' + $_.path
        })
        $snapshotMeta.archive_paths = $archivePaths
        [IO.File]::WriteAllText((Join-Path $snapshot 'snapshot.json'), ($snapshotMeta | ConvertTo-Json -Depth 10), $Utf8NoBom)

        try {
            foreach ($safeAction in $plan.safe_actions) {
                $rel = [string]$safeAction.path
                $targetFile = Join-Path $targetA ($rel -replace '\\','/')
                $localFile = Join-Path $rootFull ('A-标准层/' + ($rel -replace '\\','/'))
                if ($safeAction.action -eq 'copy-target-to-local') {
                    Copy-FileAtomic -Source $targetFile -Destination $localFile
                } elseif ($safeAction.action -eq 'archive-and-remove') {
                    $archiveRel = 'A98-回收站/上游移除-' + ($plan.target_tag -replace '[^A-Za-z0-9._-]','_') + '/' + $rel
                    $archiveFull = Join-Path $rootFull ('A-标准层/' + ($archiveRel -replace '\\','/'))
                    Copy-FileAtomic -Source $localFile -Destination $archiveFull
                    Remove-FileRobust -Path $localFile
                }
            }
            if ($LedgerPath) {
                Update-Ledger -Path $LedgerPath -Root $rootFull -TargetTagValue $plan.target_tag -ManifestVersion $plan.target_manifest_version -LoganVersion $plan.target_logan_version -TargetMap $targetMap
            }
            $verifyCode = if ($SkipVerify) { 0 } else { Invoke-Acceptance -Root $rootFull -TargetTag $plan.target_tag }
            if ($verifyCode -ne 0) {
                Restore-Snapshot -SnapshotDirectory $snapshot -Root $rootFull
                throw "升级后验收失败，已回滚。验收退出码: $verifyCode"
            }
            Write-Result ([ordered]@{
                status = 'upgraded'
                action = 'apply'
                from_tag = $plan.base_tag
                to_tag = $plan.target_tag
                changed_files = $plan.counts.safe_actions
                snapshot = $snapshot
                verification = if ($SkipVerify) { 'skipped' } else { 'passed' }
                ledger = $LedgerPath
            })
            exit 0
        } catch {
            if (Test-Path -LiteralPath $snapshot) {
                try { Restore-Snapshot -SnapshotDirectory $snapshot -Root $rootFull } catch { }
            }
            throw
        }
    }
} catch {
    Write-Result ([ordered]@{
        status = 'failed'
        action = $Action
        script_version = $ScriptVersion
        error = $_.Exception.Message
        error_type = $_.Exception.GetType().FullName
        stack = $_.ScriptStackTrace
    })
    exit 1
}
