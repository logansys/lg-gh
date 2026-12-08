<#

Logan客户端升级后一键验收.ps1



定位：Logan 客户端升级后一键验收脚本。

默认执行：检测版本/结构/编码/安全/可选 AI 工具适配，清理已退役的 C16 模型切换快捷方式，并保存本地报告。不要求客户端使用 Codex 或其他单一 AI 产品。邮件回传必须显式使用 -MailToServer。

安全边界：不覆盖 A 层文档，不修改 key/token/auth.json，不上传任何密钥明文。

#>



[CmdletBinding()]

param(

    [string]$LoganRoot,

    [string]$CodexHome,

    [string]$AITool,

    [string]$AIHome,

    [switch]$NoMail,

    [switch]$MailToServer,

    [switch]$NoShortcuts,

    [switch]$OpenReport,

    [switch]$SkipNetwork,

    [switch]$SkipStructureInit,

    [string]$TargetTag,

    [string]$LedgerPath,

    [string]$PolicySetPath

)



$ErrorActionPreference = 'Continue'

$ScriptVersion = '1.39'
$PowerShellExe = (Get-Process -Id $PID).Path
$IsWindowsOS = ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT)
$ReportInbox = $null

$ReportTo = $null

$Now = Get-Date



function New-Result {

    param([string]$Area,[string]$Item,[string]$Status,[string]$Note,[string]$Value='',[string]$IssueCode='')

    [pscustomobject]@{
        area=$Area
        item=$Item
        issue_code=$IssueCode
        category=''
        status=$Status
        value=$Value
        server_recommendation=''
        default_option=''
        override_allowed=$null
        note=$Note
    }

}



function Get-DocVersion {

    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }

    try {

        $text = [IO.File]::ReadAllText($Path, [Text.UTF8Encoding]::new($true))

        $m = [regex]::Match($text, '(?m)^version:\s*"?([^"\r\n]+)"?')

        if ($m.Success) { return $m.Groups[1].Value }

    } catch { }

    return $null

}



function Test-Utf8Bom {

    param([string]$Path)

    try {

        $b = [IO.File]::ReadAllBytes($Path)

        return ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF)

    } catch { return $false }

}



function Read-TextSafe {

    param([string]$Path)

    try { return [IO.File]::ReadAllText($Path, [Text.UTF8Encoding]::new($true)) } catch { return '' }

}

function Resolve-ReportMailbox {
    param([Parameter(Mandatory)][string]$ALayer)

    $interfacePath = Join-Path $ALayer 'A30-标准库\BZ185-配置标准\BZ185-配置标准-服务端接口能力\服务端接口说明.md'
    $text = Read-TextSafe -Path $interfacePath
    if ([string]::IsNullOrWhiteSpace($text)) {
        throw "无法读取服务端反馈地址接口文件: $interfacePath"
    }

    $match = [regex]::Match(
        $text,
        '(?m)^\|\s*异常/bug/功能需求反馈\s*\|\s*([A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,})\s*\|'
    )
    if (-not $match.Success) {
        throw "服务端接口说明未提供可解析的反馈邮箱: $interfacePath"
    }
    return $match.Groups[1].Value
}





function Test-SuspiciousMojibake {

    param([string]$Text)

    if ([string]::IsNullOrEmpty($Text)) { return $false }

    foreach ($line in ($Text -split "`r?`n")) {

        if ($line -match '[\uFFFD\uE000-\uF8FF]') {

            # 标准文档里会把 U+FFFD 当作“不要出现的示例字符”来说明，不能把这种说明行算作乱码事故。

            if ($line -match '无\s*\uFFFD|\uFFFD\s*替换符|U\+FFFD') { continue }

            return $true

        }

    }

    return $false

}

function Mask-Secrets {

    param([string]$Text)

    if ($null -eq $Text) { return '' }

    $t = $Text -replace 'sk-[A-Za-z0-9_\-]{8,}', 'sk-***MASKED***'

    $t = $t -replace '(?i)(api[_-]?key\s*[:=]\s*)[^\s`"'']+', '$1***MASKED***'

    $t = $t -replace '(?i)(token\s*[:=]\s*)[^\s`"'']+', '$1***MASKED***'

    $t = $t -replace '(?i)(cookie\s*[:=]\s*)[^\r\n]+', '$1***MASKED***'

    return $t

}



function Get-GitInfo {

    param([string]$Root,[switch]$SkipNetwork)

    $info = [ordered]@{ available=$false; is_repo=$false; branch=''; head=''; status=''; upstream=''; remote=''; fetch='' }

    try {

        $git = Get-Command git -ErrorAction SilentlyContinue

        if (-not $git) { return $info }

        $info.available = $true

        $topLevel = (& git -C $Root rev-parse --show-toplevel 2>$null) -join ''

        if (-not $topLevel) {

            $info.status = 'not-a-git-worktree'

            return $info

        }

        $info.is_repo = $true

        $info.branch = (& git -C $Root branch --show-current 2>$null) -join ''

        $info.head = (& git -C $Root rev-parse --short HEAD 2>$null) -join ''

        $porcelain = (& git -C $Root status --porcelain 2>$null)

        $info.status = if ($porcelain) { ($porcelain | Select-Object -First 30) -join '; ' } else { 'clean' }

        $up = (& git -C $Root rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>$null) -join ''

        $info.upstream = $up

        if (-not $SkipNetwork -and $up) {

            & git -C $Root fetch --tags --prune --quiet 2>$null

            if ($LASTEXITCODE -eq 0) { $info.fetch = 'ok' } else { $info.fetch = 'failed' }

            $lr = (& git -C $Root rev-list --left-right --count "$($info.branch)...$up" 2>$null) -join ' '

            $info.remote = $lr

        }

    } catch { $info.fetch = $_.Exception.Message }

    return $info

}



function Get-RequiredClientStructure {

    $specs = @{

        'K-事项层' = @('K02-草稿箱','K10-事项导航','K20-事项注册','K30-事项库','K90-事项管理区','K98-回收站')

    }

    return $specs

}



function Test-ClientLayerStructure {

    param([string]$Root)

    $out = New-Object System.Collections.Generic.List[object]

    $requiredTop = @('A-标准层','K-事项层')

    $missingTop = @($requiredTop | Where-Object { -not (Test-Path -LiteralPath (Join-Path $Root $_) -PathType Container) })

    $out.Add((New-Result '目录结构' '现行层一级目录' ($(if($missingTop.Count -eq 0){'OK'}else{'FAIL'})) (($missingTop | Select-Object -First 20) -join '; ') ([string]($requiredTop.Count - $missingTop.Count) + '/' + [string]$requiredTop.Count)))

    $retiredTop = @('T-记忆层','Y-邮件层','V-发布层','U-运行层','Z-临时层','B-标准孵化层','F-基础信息层','Q-输入层','S-输出层') | Where-Object { Test-Path -LiteralPath (Join-Path $Root $_) -PathType Container }

    $out.Add((New-Result '目录结构' '退役层残留' ($(if($retiredTop.Count -eq 0){'OK'}else{'FAIL'})) (($retiredTop | Select-Object -First 20) -join '; ') '旧层必须完成数据归位、库外备份和迁移校验后才能移除'))

    $legacyH = Join-Path $Root 'H-会话层'
    if (Test-Path -LiteralPath $legacyH -PathType Container) {
        $out.Add((New-Result '目录结构' '旧 H 层' 'WARN' '检测到 H-会话层；按库外外置方案迁移后移除' $legacyH))
    }

    $missingDirs = New-Object System.Collections.Generic.List[string]

    $specs = Get-RequiredClientStructure

    foreach ($layer in $specs.Keys) {

        $layerPath = Join-Path $Root $layer

        if (-not (Test-Path -LiteralPath $layerPath -PathType Container)) { continue }

        foreach ($dir in $specs[$layer]) {

            $dirPath = Join-Path $layerPath $dir

            if (-not (Test-Path -LiteralPath $dirPath -PathType Container)) { $missingDirs.Add("$layer/$dir") }

        }

    }

    $out.Add((New-Result '目录结构' '层内二级目录' ($(if($missingDirs.Count -eq 0){'OK'}else{'FAIL'})) (($missingDirs | Select-Object -First 20) -join '; ') ([string]$missingDirs.Count)))

    $keyFiles = @(

        'K-事项层\K20-事项注册\事项注册表-Item-Registry.md'

    )

    $missingKeys = @($keyFiles | Where-Object { -not (Test-Path -LiteralPath (Join-Path $Root $_) -PathType Leaf) })

    $out.Add((New-Result '目录结构' '关键注册入口' ($(if($missingKeys.Count -eq 0){'OK'}else{'WARN'})) (($missingKeys | Select-Object -First 20) -join '; ') ([string]$missingKeys.Count)))

    return $out

}



function Test-RegistryTableHeaders {
    param([string]$Root)
    $out = New-Object System.Collections.Generic.List[object]
    $registryFiles = @(
        'K-事项层\K20-事项注册\事项注册表-Item-Registry.md'
    )
    $missing = New-Object System.Collections.Generic.List[string]
    $invalid = New-Object System.Collections.Generic.List[string]
    foreach ($rel in $registryFiles) {
        $full = Join-Path $Root $rel
        if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { $missing.Add($rel); continue }
        $lines = @(Get-Content -LiteralPath $full -Encoding UTF8)
        $hasTable = $false
        for ($i = 0; $i -lt ($lines.Count - 1); $i++) {
            $headerOk = $lines[$i] -match '^\|\s*[^|\r\n]+\s*(\|\s*[^|\r\n]+\s*)+\|\s*$'
            $separatorOk = $lines[$i + 1] -match '^\|(?:\s*:?-+:?\s*\|)+\s*$'
            if ($headerOk -and $separatorOk) {
                $hasTable = $true
                break
            }
        }
        if (-not $hasTable) { $invalid.Add($rel) }
    }
    $status = if ($missing.Count -gt 0 -or $invalid.Count -gt 0) { 'FAIL' } else { 'OK' }
    $noteParts = @()
    if ($missing.Count -gt 0) { $noteParts += ('缺失：' + (($missing | Select-Object -First 10) -join '; ')) }
    if ($invalid.Count -gt 0) { $noteParts += ('表头不可解析：' + (($invalid | Select-Object -First 10) -join '; ')) }
    $out.Add((New-Result '目录结构' '注册表表头' $status (($noteParts -join '；')) ([string]($registryFiles.Count - $missing.Count - $invalid.Count) + '/' + [string]$registryFiles.Count)))
    return $out
}

function Test-ReadmeGovernance {
    param([string]$Root)
    $policy = Join-Path $Root 'A-标准层\A30-标准库\BZ232-README治理标准\BZ232-README治理标准-README治理能力\资产包-README治理\scripts\Test-ReadmePolicy.ps1'
    if (-not (Test-Path -LiteralPath $policy -PathType Leaf)) {
        return New-Result 'README治理' 'BZ232检查器' 'WARN' '当前包未包含 README 生命周期检查器' $policy
    }
    try {
        $raw = & $PowerShellExe -NoProfile -ExecutionPolicy Bypass -File $policy -Root $Root -ScanCreators -Json -NoExit 2>&1
        $text = ($raw | ForEach-Object { $_.ToString() }) -join "`n"
        $result = $text | ConvertFrom-Json
        if ($result.violation -gt 0 -or $result.creator -gt 0 -or $result.runtime_added -gt 0) {
            return New-Result 'README治理' 'BZ232生命周期' 'FAIL' "违规=$($result.violation); 创建源=$($result.creator); 运行新增=$($result.runtime_added)" $policy 'README_GOVERNANCE_FAILED'
        }
        if ($result.variant -gt 0 -or $result.legacy -gt 0) {
            return New-Result 'README治理' 'BZ232生命周期' 'WARN' "存量/变体待迁移=$($result.variant + $result.legacy)" $policy
        }
        return New-Result 'README治理' 'BZ232生命周期' 'OK' '未发现 README 违规或生产创建源' $policy
    } catch {
        return New-Result 'README治理' 'BZ232生命周期' 'WARN' ('检查器执行失败：' + $_.Exception.Message) $policy
    }
}

function Send-AgentMailReport {

    param([string]$Subject,[string]$Body)

    if (-not $env:AGENTMAIL_API_KEY) { return 'SKIP: AGENTMAIL_API_KEY 缺失' }

    $safe = Mask-Secrets $Body

    try {

        $agentmail = Get-Command agentmail -ErrorAction SilentlyContinue

        if ($agentmail) {

            $tmp = [IO.Path]::GetTempFileName()

            [IO.File]::WriteAllText($tmp, $safe, [Text.UTF8Encoding]::new($false))

            & agentmail inboxes:messages send --inbox-id $ReportInbox --to $ReportTo --subject $Subject --text (Get-Content -LiteralPath $tmp -Raw) 2>$null | Out-Null

            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue

            if ($LASTEXITCODE -eq 0) { return 'OK: AgentMail CLI 已发送' }

        }

    } catch { }

    foreach ($py in @('python','py','python3')) {

        try {

            $code = @"

import os, sys

from agentmail import AgentMail

client = AgentMail(api_key=os.environ.get('AGENTMAIL_API_KEY'))

client.inboxes.messages.send(inbox_id=sys.argv[1], to=sys.argv[2], subject=sys.argv[3], text=sys.stdin.read())

print('ok')

"@

            $out = $safe | & $py -c $code $ReportInbox $ReportTo $Subject 2>$null

            if (($out -join '') -match 'ok') { return "OK: AgentMail Python SDK 已发送（$py）" }

        } catch { }

    }

    try {

        # AgentMail REST API fallback：无需安装 CLI/SDK。

        # 官方 quickstart: POST https://api.agentmail.to/inboxes/<inbox_id>/messages/send

        $payload = @{ to = $ReportTo; subject = $Subject; text = $safe } | ConvertTo-Json -Depth 5

        foreach ($base in @('https://api.agentmail.to/inboxes', 'https://api.agentmail.to/v0/inboxes')) {

            try {

                $uri = "$base/$([uri]::EscapeDataString($ReportInbox))/messages/send"

                Invoke-RestMethod -Method Post -Uri $uri -Headers @{ Authorization = "Bearer $env:AGENTMAIL_API_KEY" } -ContentType 'application/json' -Body $payload | Out-Null

                return "OK: AgentMail REST API 已发送（$base）"

            } catch { }

        }

    } catch { }

    return 'FAIL: AgentMail CLI/Python SDK/REST API 均发送失败'

}



if (-not $LoganRoot) {

    $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path

    if ((Split-Path -Leaf $scriptDir) -eq 'A-标准层') { $LoganRoot = Split-Path -Parent $scriptDir } else { $LoganRoot = (Get-Location).Path }

}

$LoganRoot = [IO.Path]::GetFullPath($LoganRoot)

$ALayer = Join-Path $LoganRoot 'A-标准层'
$KLayer = Join-Path $LoganRoot 'K-事项层'
$ReportInbox = Resolve-ReportMailbox -ALayer $ALayer
$ReportTo = $ReportInbox

if (-not $PolicySetPath) {
    $PolicySetPath = Join-Path $ALayer 'A30-标准库\BZ170-客户端热升级标准\BZ170-客户端热升级标准-升级处置预案能力\升级处置预案.json'
}

function Get-PolicyMap {
    param([string]$Path)
    $map = @{}
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return [pscustomobject]@{ loaded=$false; policy_set_version=''; policies=$map; error='policy catalog missing' }
    }
    try {
        $catalog = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8) | ConvertFrom-Json
        foreach ($policy in @($catalog.policies)) {
            if ($policy.issue_code) { $map[[string]$policy.issue_code] = $policy }
        }
        return [pscustomobject]@{ loaded=$true; policy_set_version=[string]$catalog.policy_set_version; policies=$map; error='' }
    } catch {
        return [pscustomobject]@{ loaded=$false; policy_set_version=''; policies=$map; error=$_.Exception.Message }
    }
}

function Normalize-ReleaseTag {
    param([string]$Tag)
    if ([string]::IsNullOrWhiteSpace($Tag)) { return '' }
    $value = $Tag.Trim()
    if ($value.StartsWith('v')) { return $value }
    return 'v' + $value
}

function Get-ALayerHashMap {
    param([string]$Root)
    $map = [ordered]@{}
    foreach ($file in (Get-ChildItem -LiteralPath $Root -Recurse -File -Force | Sort-Object FullName)) {
        $rel = $file.FullName.Substring($Root.Length + 1).Replace('\','/')
        if ($rel -match '(^|/)(A02-草稿箱|A98-回收站)(/|$)|(^|/)(历史版本[^/]*|_历史版本[^/]*|_待归档|__pycache__|\.pytest_cache)(/|$)|\.py[co]$') { continue }
        $map[$rel] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    return $map
}

function Get-LedgerResults {
    param(
        [string]$Root,
        [string]$ALayerRoot,
        [string]$LedgerFile,
        [string]$ExpectedTag
    )
    $out = New-Object System.Collections.Generic.List[object]
    if (-not (Test-Path -LiteralPath $LedgerFile -PathType Leaf)) {
        $out.Add((New-Result '升级基线' '同步账本' 'FAIL' '缺少当前版本同步账本；升级不得报告完成' $LedgerFile 'BASELINE_LEDGER_MISSING'))
        return $out
    }
    try {
        $ledger = [IO.File]::ReadAllText($LedgerFile, [Text.Encoding]::UTF8) | ConvertFrom-Json
    } catch {
        $out.Add((New-Result '升级基线' '同步账本' 'FAIL' ('同步账本无法解析：' + $_.Exception.Message) $LedgerFile 'BASELINE_LEDGER_UNREADABLE'))
        return $out
    }
    $currentManifestVersion = Get-DocVersion (Join-Path $ALayerRoot '版本清单-Manifest.md')
    $ledgerTag = Normalize-ReleaseTag ([string]$ledger.release_tag)
    $expected = Normalize-ReleaseTag $ExpectedTag
    if (-not $ledgerTag) {
        $out.Add((New-Result '升级基线' 'release tag' 'FAIL' '账本缺少 release_tag' '' 'BASELINE_TAG_MISMATCH'))
    } elseif ($expected -and $ledgerTag -ne $expected) {
        $out.Add((New-Result '升级基线' 'release tag' 'FAIL' "账本 tag=$ledgerTag，目标 tag=$expected" '' 'BASELINE_TAG_MISMATCH'))
    }
    if ([string]$ledger.manifest_version -ne [string]$currentManifestVersion) {
        $out.Add((New-Result '升级基线' 'Manifest' 'FAIL' "账本 Manifest=$($ledger.manifest_version)，本机 Manifest=$currentManifestVersion" '' 'BASELINE_MANIFEST_MISMATCH'))
    }
    $ledgerFiles = [ordered]@{}
    if ($null -ne $ledger.files) {
        foreach ($prop in $ledger.files.PSObject.Properties) { $ledgerFiles[$prop.Name] = [string]$prop.Value.sha256 }
    }
    $currentMap = Get-ALayerHashMap -Root $ALayerRoot
    $ledgerKeys = @($ledgerFiles.Keys | Sort-Object)
    $currentKeys = @($currentMap.Keys | Sort-Object)
    if (($ledgerKeys -join "`n") -ne ($currentKeys -join "`n")) {
        $out.Add((New-Result '升级基线' '文件集合' 'FAIL' "账本文件=$($ledgerKeys.Count)，本机文件=$($currentKeys.Count)" '' 'BASELINE_FILE_SET_MISMATCH'))
    } else {
        $hashMismatch = New-Object System.Collections.Generic.List[string]
        foreach ($rel in $currentKeys) {
            if ([string]$ledgerFiles[$rel] -ne [string]$currentMap[$rel]) { $hashMismatch.Add($rel) }
        }
        if ($hashMismatch.Count -gt 0) {
            $out.Add((New-Result '升级基线' '文件哈希' 'FAIL' (($hashMismatch | Select-Object -First 10) -join '; ') ([string]$hashMismatch.Count) 'BASELINE_FILE_HASH_MISMATCH'))
        }
    }
    if ($out.Count -eq 0) {
        $out.Add((New-Result '升级基线' '当前账本' 'OK' 'release tag、Manifest、文件集合和 SHA-256 均一致' $LedgerFile))
    }
    return $out
}

$PolicyCatalog = Get-PolicyMap -Path $PolicySetPath

$bindingPath = Join-Path $LoganRoot 'K-事项层\K20-事项注册\实例启动绑定.json'
$RuntimeRel = $null
$preInitialized = $false
$preInitNote = ''
if (Test-Path -LiteralPath $bindingPath -PathType Leaf) {
    try {
        $binding = Get-Content -LiteralPath $bindingPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $RuntimeRel = [string]$binding.roles.runtime_management.content_root
    } catch { }
}
if ([string]::IsNullOrWhiteSpace($RuntimeRel) -and -not $SkipStructureInit) {
    $bootstrapInit = Join-Path $PSScriptRoot 'Initialize-LoganClientStructure.ps1'
    if (Test-Path -LiteralPath $bootstrapInit -PathType Leaf) {
        $bootstrapOutput = & $PowerShellExe -NoProfile -File $bootstrapInit -LoganRoot $LoganRoot 2>&1
        if ($LASTEXITCODE -eq 0) {
            $preInitialized = $true
            $preInitNote = '冷启动预初始化已建立 runtime_management 本地事项与绑定'
            try {
                $binding = Get-Content -LiteralPath $bindingPath -Raw -Encoding UTF8 | ConvertFrom-Json
                $RuntimeRel = [string]$binding.roles.runtime_management.content_root
            } catch { }
        } else {
            $preInitNote = (($bootstrapOutput | Select-Object -Last 8) -join ' ')
        }
    }
}
if ([string]::IsNullOrWhiteSpace($RuntimeRel)) { throw 'runtime_management.content_root 未解析；拒绝回退到 Logan 库外日志目录' }
$RuntimeRoot = [IO.Path]::GetFullPath((Join-Path $LoganRoot ($RuntimeRel -replace '/','\')))
$ULog = Join-Path $RuntimeRoot 'active\记录\客户端升级验收'

if (-not $LedgerPath) {
    $LedgerPath = Join-Path $RuntimeRoot 'active\记录\同步账本-Sync-Ledger.json'
}

$codexExplicit = $PSBoundParameters.ContainsKey('CodexHome') -or -not [string]::IsNullOrWhiteSpace($env:CODEX_HOME)
$codexDetected = $codexExplicit -or [bool](Get-Command codex -ErrorAction SilentlyContinue) -or (Test-Path -LiteralPath (Join-Path $env:USERPROFILE '.codex') -PathType Container)
$aiToolId = if (-not [string]::IsNullOrWhiteSpace($AITool)) { $AITool.Trim().ToLowerInvariant() } elseif ($AIHome) { 'custom' } elseif ($codexDetected) { 'codex' } else { 'unspecified' }
$useCodex = $aiToolId -eq 'codex'
if ($useCodex -and -not $CodexHome) { $CodexHome = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' } }
if ($AIHome -and $useCodex) { $CodexHome = $AIHome }

$results = New-Object System.Collections.Generic.List[object]
if (-not $PolicyCatalog.loaded) {
    $policyNote = if ($PolicyCatalog.error) { $PolicyCatalog.error } else { '升级处置预案目录缺失或不可解析' }
    $r = New-Result '升级预案' '策略目录' 'FAIL' $policyNote $PolicySetPath
    $r.category = 'blocking'
    $r.server_recommendation = '恢复或重新部署当前 A 层升级处置预案目录'
    $r.override_allowed = $false
    $results.Add($r)
}
$agentsPath = Join-Path $LoganRoot 'AGENTS.md'
$isServerInstance = $false
if (Test-Path -LiteralPath $agentsPath -PathType Leaf) {
    $isServerInstance = ((Read-TextSafe $agentsPath) -match '(?m)^instance_role:\s*服务端')

}

if (-not $isServerInstance) {
    $forbiddenHistoryDirs = @(Get-ChildItem -LiteralPath $ALayer -Recurse -Directory -Force -ErrorAction SilentlyContinue | Where-Object {
        $_.Name -match '^(历史版本-|历史版本$|_历史版本)'
    })
    if ($forbiddenHistoryDirs.Count -eq 0) {
        $results.Add((New-Result '编码/质量' 'A层历史版本目录' 'OK' '客户端 A 层不得包含历史版本副本' '0'))
    } else {
        $results.Add((New-Result '编码/质量' 'A层历史版本目录' 'FAIL' '客户端 A 层混入历史版本副本，停止验收' (($forbiddenHistoryDirs | Select-Object -First 5 -ExpandProperty FullName) -join '; ')))
    }
}

$initScript = Join-Path $PSScriptRoot 'Initialize-LoganClientStructure.ps1'

$initStatus = if ($preInitialized) { 'OK' } else { 'SKIP' }

$initNote = if ($preInitialized) { $preInitNote } else { '' }

if ($preInitialized) {

    # 已在解析 runtime_management 前完成冷启动初始化，避免首次验收因绑定缺失提前中止。

} elseif ($SkipStructureInit) {

    $initNote = '用户指定 SkipStructureInit'

} elseif ($isServerInstance) {

    $initNote = '服务端实例跳过客户端结构自动初始化'

} elseif (Test-Path -LiteralPath $initScript -PathType Leaf) {

    try {

        $initOutput = & $PowerShellExe -NoProfile -File $initScript -LoganRoot $LoganRoot 2>&1

        if ($LASTEXITCODE -eq 0) { $initStatus = 'OK'; $initNote = (($initOutput | Select-Object -Last 6) -join ' ') } else { $initStatus = 'WARN'; $initNote = (($initOutput | Select-Object -Last 10) -join ' ') }

    } catch { $initStatus = 'WARN'; $initNote = $_.Exception.Message }

} else {

    $initStatus = 'WARN'

    $initNote = '初始化脚本缺失'

}
$results.Add((New-Result '目录结构' '客户端层架构自动初始化' $initStatus '只创建缺失目录、导航/注册入口和 BZ229-v2 运行治理工作台，不创建 README，不覆盖已有业务数据' $initNote))

$ULog = Join-Path $RuntimeRoot 'active\记录\客户端升级验收'
New-Item -ItemType Directory -Force -Path $ULog | Out-Null

$results.Add((New-Result '基础信息' 'LoganRoot' ($(if(Test-Path -LiteralPath $LoganRoot){'OK'}else{'FAIL'})) 'Logan 根目录检测' $LoganRoot))
$results.Add((New-Result '基础信息' 'A-标准层' ($(if(Test-Path -LiteralPath $ALayer){'OK'}else{'FAIL'})) 'A 层路径检测' $ALayer))
if ($useCodex) {
    $results.Add((New-Result '基础信息' 'CodexHome' ($(if(Test-Path -LiteralPath $CodexHome){'OK'}else{'WARN'})) 'Codex 适配器运行目录检测' $CodexHome 'ENV_CODEX_HOME_PARTIAL'))
} else {
    $aiNote = if ($aiToolId -eq 'unspecified') { '未声明 AI 工具；Logan 不绑定单一 AI 产品，可继续使用，建议显式传入 -AITool 以便工具适配诊断' } else { "当前 AI 工具: $aiToolId；跳过 Codex 专属环境检查" }
    $results.Add((New-Result '基础信息' 'AI工具适配' 'SKIP' $aiNote $AIHome $(if($aiToolId -eq 'unspecified'){'AI_TOOL_ADAPTER_UNSPECIFIED'}else{''})))
}

# 根 AGENTS.md 硬门禁（2026-10-05 FB112 修复）：缺失即 FAIL——没有它，Logan 启动协议不会生效，属静默失败。
# 注：初始化脚本已在其之前运行；缺失时初始化脚本会从 A 层 AGENTS-模板 派生「待适配」骨架。
$agentsAfterInit = Test-Path -LiteralPath $agentsPath -PathType Leaf
$agentsNote = if ($agentsAfterInit) {
    '根 AGENTS.md 已就位；若为自动派生的「待适配」骨架，客户端 AI MUST 按 BZ213 MUST-02 完成适配'
} else {
    '根 AGENTS.md 缺失——Logan 启动协议不会生效；请运行 Initialize-LoganClientStructure.ps1（会从 AGENTS-模板 派生骨架）或让 AI 按 BZ213 MUST-02 生成'
}
$results.Add((New-Result '基础信息' 'AGENTS.md（根）' ($(if($agentsAfterInit){'OK'}else{'FAIL'})) $agentsNote $agentsPath))

$manifest = Join-Path $LoganRoot 'A-标准层\版本清单-Manifest.md'
$agentsTemplate = Join-Path $LoganRoot 'A-标准层\A30-标准库\BZ219-模板管理标准\AGENTS-模板.md'

# 模板版本落后检测（BZ219 MUST-13a）：本机根 AGENTS.md 的 template_version vs 包内 AGENTS-模板 version
# 口径：缺失或落后直接 FAIL——本机仍可继续运行，但“升级完成”不得成立；适配动作仍由主人授权。
if ($agentsAfterInit -and (Test-Path -LiteralPath $agentsTemplate -PathType Leaf)) {
    $aTxt = Read-TextSafe $agentsPath
    $tTxt = Read-TextSafe $agentsTemplate
    $aVer = ''; $tVer = ''
    if ($aTxt -match '(?m)^template_version:\s*["'']?([^"''\r\n]+)') { $aVer = $matches[1].Trim() }
    if ($tTxt -match '(?m)^version:\s*["'']?([^"''\r\n]+)') { $tVer = $matches[1].Trim() }
    if (-not $aVer) {
        $results.Add((New-Result '基础信息' 'AGENTS.md 模板版本' 'FAIL' '本机根 AGENTS.md 未记录 template_version（旧版派生或人工编写）；本次升级不得标记完成，须按当前模板重新适配' $tVer))
    } elseif ($aVer -ne $tVer) {
        $results.Add((New-Result '基础信息' 'AGENTS.md 模板版本' 'FAIL' ('本机按模板 v' + $aVer + ' 适配，当前包内模板已到 v' + $tVer + '——本次升级不得标记完成；请按 BZ170-客户端热升级标准 MUST-05 走「对比 → 授权 → 适配」') $agentsTemplate))
    } else {
        $results.Add((New-Result '基础信息' 'AGENTS.md 模板版本' 'OK' ('与当前模板 v' + $tVer + ' 一致') $agentsTemplate))
    }
}

$a9705 = Join-Path $LoganRoot 'A-标准层\A30-标准库\BZ110-元模型标准\BZ110-元模型标准-能力注册表能力\NL100-能力注册表.md'

$a9757 = Join-Path $LoganRoot 'A-标准层\A30-标准库\BZ213-客户端冷启动标准\BZ213-客户端冷启动标准-客户端部署能力\客户端新手部署指南.md'

$a9725 = Join-Path $LoganRoot 'A-标准层\A30-标准库\BZ167-版本管理标准\BZ167-版本管理标准-客户端更新能力\客户端更新方案设计.md'

$a3570 = Join-Path $LoganRoot 'A-标准层\A30-标准库\BZ170-客户端热升级标准\BZ170-客户端热升级标准.md'

$sk123 = Join-Path $LoganRoot 'A-标准层\A30-标准库\BZ167-版本管理标准\BZ167-版本管理标准-客户端更新skill\SKILL.md'

$sk114 = Join-Path $LoganRoot 'A-标准层\A30-标准库\BZ187-监控标准\BZ187-监控标准-系统自检skill\SKILL.md'

foreach ($doc in @(

    @('Manifest',$manifest),@('AGENTS模板',$agentsTemplate),@('NL100能力注册表',$a9705),@('NL113部署指南',$a9757),@('NL106客户端更新方案',$a9725),@('BZ170热升级标准',$a3570),@('SK221客户端更新',$sk123),@('SK212系统自检',$sk114)

)) {

    $exists = Test-Path -LiteralPath $doc[1] -PathType Leaf

    $ver = if ($exists) { Get-DocVersion $doc[1] } else { '' }

    $results.Add((New-Result '版本/关键文档' $doc[0] ($(if($exists){'OK'}else{'FAIL'})) '存在性与版本读取' $ver))

}



if (Test-Path -LiteralPath $manifest -PathType Leaf) {

    $mtext = Read-TextSafe $manifest

    $paths = New-Object System.Collections.Generic.HashSet[string]

    foreach ($m in [regex]::Matches($mtext, 'A-标准层[/\\][^`|\r\n]+?\.md')) { [void]$paths.Add($m.Value.Trim().Trim('`')) }

    $missing = New-Object System.Collections.Generic.List[string]

    foreach ($p in $paths) {

        $full = Join-Path $LoganRoot ($p -replace '/', '\')

        if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { $missing.Add($p) }

    }

    $results.Add((New-Result 'Manifest路径' '登记文件数量' 'INFO' '从 Manifest 提取 A层 .md 路径' ([string]$paths.Count)))

    $results.Add((New-Result 'Manifest路径' '缺失文件数量' ($(if($missing.Count -eq 0){'OK'}else{'WARN'})) (($missing | Select-Object -First 20) -join '; ') ([string]$missing.Count)))

    # 服务端专属路径单列（2026-10-05 补，修「漏检为缺失 0」的检测盲区）：
    # Manifest 亦登记服务端独有组件（根 AGENTS.md、V 层发布日志等），客户端恒不存在、属设计如此；
    # 单列为 INFO，避免把「未检查」误读成「全部存在」。
    $nonAPaths = New-Object System.Collections.Generic.HashSet[string]
    foreach ($m in [regex]::Matches($mtext, '(?m)^\|[^|\r\n]*\|[^|\r\n]*\|[^|\r\n]*\|[^|\r\n]*\|\s*`?((?:[A-Z]-[^\s|`]+\.md)|AGENTS\.md)`?\s*\|')) {
        $val = $m.Groups[1].Value.Trim()
        if ($val -notlike 'A-标准层/*') { [void]$nonAPaths.Add($val) }
    }
    $results.Add((New-Result 'Manifest路径' '服务端专属路径（客户端不适用）' 'INFO' (($nonAPaths | Select-Object -First 10) -join '; ') ([string]$nonAPaths.Count)))

}

if ($isServerInstance) {
    $results.Add((New-Result '升级基线' '当前账本' 'INFO' '服务端实例不执行客户端基线门禁' ''))
} else {
    foreach ($r in (Get-LedgerResults -Root $LoganRoot -ALayerRoot $ALayer -LedgerFile $LedgerPath -ExpectedTag $TargetTag)) {
        $results.Add($r)
    }
}



$mdFiles = @()

if (Test-Path -LiteralPath $ALayer) {

    $mdFiles = Get-ChildItem -LiteralPath $ALayer -Recurse -File -Filter '*.md' -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\历史版本' -and $_.FullName -notmatch '\\_历史版本' }

}

$missingBom = 0; $moji = 0; $yaml = 0; $tiny = 0

foreach ($f in $mdFiles) {

    if (-not (Test-Utf8Bom $f.FullName)) { $missingBom++ }

    $txt = Read-TextSafe $f.FullName

    if (Test-SuspiciousMojibake $txt) { $moji++ }

    if (-not $txt.StartsWith('---')) { $yaml++ }

    if ($f.Length -lt 20) { $tiny++ }

}

$results.Add((New-Result '编码/质量' 'A层Markdown总数' 'INFO' '排除历史版本目录' ([string]$mdFiles.Count)))

$results.Add((New-Result '编码/质量' '缺少UTF-8 BOM' ($(if($missingBom -eq 0){'OK'}else{'WARN'})) 'Markdown BOM 检测' ([string]$missingBom)))

$results.Add((New-Result '编码/质量' '疑似乱码' ($(if($moji -eq 0){'OK'}else{'FAIL'})) 'U+FFFD / PUA 标记检测（排除标准中的示例说明行）' ([string]$moji)))

$results.Add((New-Result '编码/质量' 'YAML头缺失' ($(if($yaml -eq 0){'OK'}else{'WARN'})) '仅报告，不自动修复' ([string]$yaml)))

$results.Add((New-Result '编码/质量' '异常小文件' ($(if($tiny -eq 0){'OK'}else{'WARN'})) '长度小于20字节' ([string]$tiny)))



$secretFiles = 0

if (Test-Path -LiteralPath $ALayer) {

    foreach ($f in Get-ChildItem -LiteralPath $ALayer -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.FullName -notmatch '\\历史版本' -and $_.Length -lt 2MB }) {

        $txt = Read-TextSafe $f.FullName

        $secretPattern = '(?i)(sk-(?!\*\*\*|xxx|你的|example)[A-Za-z0-9_\-]{20,})|((api[_-]?key|access_token|refresh_token|session_token|cookie)\s*[:=]\s*["'']?[A-Za-z0-9._\-/+=]{20,})'

        if ($txt -match $secretPattern) { $secretFiles++ }

    }

}

$results.Add((New-Result '安全' '疑似密钥/token文件数' ($(if($secretFiles -eq 0){'OK'}else{'FAIL'})) '只报告数量，报告正文不含明文；排除检测规则字面量' ([string]$secretFiles)))

$results.Add((New-Result '安全' 'A层auth.json' ($(if(Test-Path -LiteralPath (Join-Path $LoganRoot 'auth.json')){'FAIL'}else{'OK'})) 'auth.json 不应进入 A层' ''))



foreach ($r in (Test-ClientLayerStructure -Root $LoganRoot)) { $results.Add($r) }

foreach ($r in (Test-RegistryTableHeaders -Root $LoganRoot)) { $results.Add($r) }
$results.Add((Test-ReadmeGovernance -Root $LoganRoot))



$gitInfo = Get-GitInfo -Root $LoganRoot -SkipNetwork:$SkipNetwork

if ($gitInfo.available) {
    $results.Add((New-Result 'Git/同步' 'Git可用' 'OK' 'Git 命令可用于扩展工作流；在线 Release 升级不要求正式库是 Git 仓库' ''))
} else {
    $results.Add((New-Result 'Git/同步' 'Git可用' 'WARN' '未检测到 Git；影响 clone/fetch 和分支工作流，不影响 HTTPS Release ZIP' '' 'ENV_GIT_UNAVAILABLE'))
}

$results.Add((New-Result 'Git/同步' '当前分支' 'INFO' 'git branch --show-current' $gitInfo.branch))

if (-not $gitInfo.available) {
    $results.Add((New-Result 'Git/同步' '工作区状态' 'INFO' 'Git 不可用，工作区状态未检查' 'not-checked'))
} elseif (-not $gitInfo.is_repo) {
    $results.Add((New-Result 'Git/同步' '工作区状态' 'INFO' '正式根目录不是 Git 工作区；Release ZIP 事务升级不需要改为 Git 仓库' 'not-a-git-worktree' 'ENV_ROOT_NOT_GIT'))
} elseif ($gitInfo.status -eq 'clean') {
    $results.Add((New-Result 'Git/同步' '工作区状态' 'OK' '未提交/未同步改动只报告' $gitInfo.status))
} else {
    $results.Add((New-Result 'Git/同步' '工作区状态' 'WARN' '未提交/未同步改动只报告' $gitInfo.status 'ENV_GIT_WORKTREE_DIRTY'))
}

$results.Add((New-Result 'Git/同步' '远端对比' 'INFO' '左/右计数或 fetch 状态' ($gitInfo.remote + ' ' + $gitInfo.fetch)))



$codexExpected = @('config.toml','auth.json','state_5.sqlite')

if ($useCodex) {
    foreach ($name in $codexExpected) {
        $p = Join-Path $CodexHome $name
        $results.Add((New-Result 'Codex运行环境' $name ($(if(Test-Path -LiteralPath $p){'OK'}else{'WARN'})) '只检测存在性，不读取/上传密钥；Codex 为可选适配器' $p 'ENV_CODEX_HOME_PARTIAL'))
    }
} else {
    $results.Add((New-Result 'Codex运行环境' '适配器检查' 'SKIP' '未选择 Codex；不要求客户端使用特定 AI 工具' $aiToolId))
}



# C16 已退役：只清理遗留入口，不再创建快捷方式或物化模型切换资产。
if (-not $NoShortcuts) {
    $legacyShortcutNames = @('GPT.lnk','GPT-Key.lnk','ds.lnk','dsflash.lnk','dspro.lnk','Codex-GPT.lnk','Codex-GPT-Key.lnk','Codex-DeepSeek-Pro.lnk','Codex-DeepSeek-Flash.lnk')
    $desktopPath = [Environment]::GetFolderPath('Desktop')
    foreach ($old in $legacyShortcutNames) {
        $oldPath = Join-Path $desktopPath $old
        if (Test-Path -LiteralPath $oldPath -PathType Leaf) {
            try {
                Remove-Item -LiteralPath $oldPath -Force
                $results.Add((New-Result 'C16遗留清理' $old 'INFO' '旧模型切换快捷方式已移除；模型与 Provider 请使用当前 AI 工具自身官方配置（Codex 仅为示例）' $oldPath))
            } catch {
                $results.Add((New-Result 'C16遗留清理' $old 'WARN' ('旧模型切换快捷方式移除失败：' + $_.Exception.Message) $oldPath))
            }
        }
    }
} else {
    $results.Add((New-Result 'C16遗留清理' '快捷方式' 'SKIP' '用户指定 NoShortcuts' ''))
}

foreach ($r in $results) {
    if ([string]::IsNullOrWhiteSpace([string]$r.issue_code)) { continue }
    if ($PolicyCatalog.policies.ContainsKey([string]$r.issue_code)) {
        $policy = $PolicyCatalog.policies[[string]$r.issue_code]
        $r.category = [string]$policy.category
        $r.server_recommendation = [string]$policy.server_recommendation
        $r.default_option = [string]$policy.default_option
        $r.override_allowed = [bool]$policy.override_allowed
    } elseif ($PolicyCatalog.loaded) {
        $r.category = 'blocking'
        $r.server_recommendation = '未匹配当前预案目录；停止临时处置并请求服务端评审'
        $r.override_allowed = $false
    }
}



$fail = @($results | Where-Object { $_.status -eq 'FAIL' }).Count

$warn = @($results | Where-Object { $_.status -eq 'WARN' }).Count

$overall = if ($fail -gt 0) { 'FAIL' } elseif ($warn -gt 0) { 'WARN' } else { 'OK' }



function TableRows($items) {

    ($items | ForEach-Object { '| ' + $_.area + ' | ' + $_.item + ' | ' + $(if($_.issue_code){$_.issue_code}else{'—'}) + ' | ' + $(if($_.category){$_.category}else{'—'}) + ' | ' + $_.status + ' | ' + (Mask-Secrets ([string]$_.value)) + ' | ' + (Mask-Secrets ([string]$_.server_recommendation)) + ' | ' + (Mask-Secrets ([string]$_.note)) + ' |' }) -join "`r`n"

}



$subject = "Logan 客户端升级后一键验收报告 - $env:COMPUTERNAME - $($Now.ToString('yyyy-MM-dd HH:mm')) - $overall"

$report = @"

# Logan 客户端升级后一键验收报告



## 一、基本信息



- 报告时间：$($Now.ToString('yyyy-MM-dd HH:mm:ss'))

- 客户端机器名：$env:COMPUTERNAME

- Windows 用户：$env:USERNAME

- Logan 根目录：$LoganRoot

- A 层路径：$ALayer

- K 层路径：$KLayer

- AI 工具：$aiToolId

- AI 工具配置目录：$(if($useCodex -or $AIHome){$CodexHome}else{'不适用'})

- 检测脚本版本：$ScriptVersion

- 目标 Release：$(if($TargetTag){Normalize-ReleaseTag $TargetTag}else{'未指定'})

- 同步账本：$LedgerPath

- 升级预案版本：$(if($PolicyCatalog.policy_set_version){$PolicyCatalog.policy_set_version}else{'不可用'})

- 服务端反馈地址：$ReportTo



## 二、总览结论



- 总体状态：$overall

- FAIL 数量：$fail

- WARN 数量：$warn

- 自动处理：客户端层架构缺失项自动补齐（含注册表空表表头和 BZ229-v2 运行治理事项）；不创建内部 README；桌面快捷方式创建/更新（短名 GPT/GPT-Key/ds），旧长名与已合并的 dsflash/dspro 自动清理（除非使用 -NoShortcuts）
- C16 已退役：不再检查旧资产包、不物化 Profile/models.json、不调用旧历史投影修复；模型与 Provider 使用当前 AI 工具自身官方配置（Codex 仅为示例）

- 高风险修复：未执行；文档差异、密钥疑似泄露、乱码等仅报告



## 三、检测明细



| 区域 | 检测项 | 问题代码 | 分类 | 状态 | 值/路径 | 服务端建议 | 说明 |

|---|---|---|---|---|---|---|---|

$(TableRows $results)



## 四、隐私与安全声明



本报告不会包含 OpenAI API Key、DeepSeek API Key、auth.json token、ChatGPT 登录 token、Cookie/session 明文。脚本在生成与发送前会对疑似 key/token 字段做脱敏。



## 五、邮件发送结果



{{MAIL_RESULT}}

"@



$mailResult = if ($NoMail -or -not $MailToServer) { 'SKIP: 默认本地验收，不发送邮件；如确需回传请显式使用 -MailToServer' } else { Send-AgentMailReport -Subject $subject -Body ($report -replace '\{\{MAIL_RESULT\}\}', '发送中') }

$report = $report -replace '\{\{MAIL_RESULT\}\}', (Mask-Secrets $mailResult)

$reportPath = Join-Path $ULog ('客户端升级后一键验收报告-{0}.md' -f $Now.ToString('yyyy-MM-dd_HHmmss'))

[IO.File]::WriteAllText($reportPath, ($report -replace "`n","`r`n"), [Text.UTF8Encoding]::new($true))

Write-Host "Logan 客户端升级后一键验收完成：$overall"

Write-Host "报告：$reportPath"

if ($OpenReport) { Invoke-Item -LiteralPath $reportPath }



if ($overall -eq 'FAIL') { exit 2 }
exit 0

if ($overall -eq 'WARN') { exit 1 }

exit 0
