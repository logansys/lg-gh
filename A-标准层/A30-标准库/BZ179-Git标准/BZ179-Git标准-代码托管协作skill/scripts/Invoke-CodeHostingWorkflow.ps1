<#
Invoke-CodeHostingWorkflow.ps1

统一处理 GitHub/Gitee 的只读诊断、clone、sync、branch、Release 下载和反馈草稿。
不自动发送邮件，不自动 push/PR/Issue/Release。

示例：
  .\Invoke-CodeHostingWorkflow.ps1 -Action doctor -Repository loganos/logan -Provider gitee
  .\Invoke-CodeHostingWorkflow.ps1 -Action clone -Repository loganos/logan -Provider gitee -Branch publish/a-layer -TargetPath D:\work\logan
  .\Invoke-CodeHostingWorkflow.ps1 -Action sync -RepositoryPath D:\work\logan
  .\Invoke-CodeHostingWorkflow.ps1 -Action prepare-branch -RepositoryPath D:\work\logan -Branch fix/example -BaseBranch main
  .\Invoke-CodeHostingWorkflow.ps1 -Action download-release -Repository loganos/logan -Provider gitee -AssetPattern 'Logan-*.zip' -OutputDirectory C:\downloads
  .\Invoke-CodeHostingWorkflow.ps1 -Action feedback-draft -ReportType bug -Title 'Example' -Expected 'A' -Actual 'B' -OutputDirectory .\feedback
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('doctor','clone','sync','prepare-branch','download-release','feedback-draft')]
    [string]$Action,

    [ValidateSet('auto','github','gitee')]
    [string]$Provider = 'auto',

    [string]$Repository,
    [string]$TargetPath,
    [string]$RepositoryPath = '.',
    [string]$Branch,
    [string]$BaseBranch = 'HEAD',
    [string]$Remote = 'origin',
    [string]$Tag = 'latest',
    [string]$AssetPattern = '*.zip',
    [string]$OutputDirectory,
    [int]$Depth = 0,
    [switch]$Update,

    [ValidateSet('bug','feature','skill-feedback','upgrade')]
    [string]$ReportType = 'bug',
    [string]$Title,
    [string]$Summary,
    [string]$Expected,
    [string]$Actual,
    [string]$Steps,
    [string]$Evidence,
    [string]$Impact,
    [string]$Suggested,
    [string]$RecurrenceKey,

    [switch]$Force
)

$ErrorActionPreference = 'Stop'
$ScriptVersion = '1.00'
$Utf8Bom = New-Object System.Text.UTF8Encoding($true)
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$env:GIT_TERMINAL_PROMPT = '0'

if ($PSVersionTable.PSVersion.Major -lt 6) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}

function Write-Result {
    param([hashtable]$Result)
    $Result | ConvertTo-Json -Depth 10
}

function Protect-FeedbackText {
    param([string]$Text)
    if ($null -eq $Text) { return '' }
    $value = $Text
    $value = [regex]::Replace($value, 'sk-[A-Za-z0-9_\-]{12,}', 'sk-***MASKED***')
    $value = [regex]::Replace($value, 'gh[pousr]_[A-Za-z0-9]{20,}', 'gh*_***MASKED***')
    $value = [regex]::Replace($value, '(?i)(authorization\s*:\s*(?:bearer|token)\s+)\S+', '$1***MASKED***')
    $value = [regex]::Replace($value, '(?i)((?:token|password|secret|api[_-]?key)\s*[:=]\s*)\S+', '$1***MASKED***')
    return $value
}

function Resolve-HostingInfo {
    param(
        [Parameter(Mandatory)][string]$Repo,
        [string]$RequestedProvider = 'auto'
    )

    $value = $Repo.Trim()
    $resolvedProvider = $RequestedProvider
    $ownerRepo = $null

    if ($value -match '^https?://([^/]+)/(.+?)(?:\.git)?/?$') {
        $hostName = $matches[1].ToLowerInvariant()
        $ownerRepo = $matches[2].Trim('/')
        if ($hostName -eq 'github.com' -or $hostName -like '*.github.com') {
            $resolvedProvider = 'github'
        } elseif ($hostName -eq 'gitee.com' -or $hostName -like '*.gitee.com') {
            $resolvedProvider = 'gitee'
        } else {
            throw "无法识别代码托管平台: $hostName"
        }
    } elseif ($value -match '^[^/\s]+/[^/\s]+$') {
        $ownerRepo = $value
    } else {
        throw 'Repository 必须是 URL 或 owner/repo'
    }

    $ownerRepo = $ownerRepo -replace '\.git$', ''
    if ($resolvedProvider -eq 'auto') {
        throw 'owner/repo 简写无法自动判断平台；请显式指定 -Provider github 或 gitee'
    }
    if ($ownerRepo -notmatch '^[^/]+/[^/]+$') {
        throw "仓库坐标无效: $ownerRepo"
    }

    $parts = $ownerRepo.Split('/')
    [pscustomobject]@{
        provider = $resolvedProvider
        owner = $parts[0]
        name = $parts[1]
        owner_repo = $ownerRepo
        clone_url = "https://$resolvedProvider.com/$ownerRepo.git"
    }
}

function Get-ApiHeaders {
    param([string]$HostingProvider)
    $headers = @{ 'User-Agent' = "Logan-CodeHostingWorkflow/$ScriptVersion" }
    if ($HostingProvider -eq 'github') {
        $token = if ($env:GH_TOKEN) { $env:GH_TOKEN } elseif ($env:GITHUB_TOKEN) { $env:GITHUB_TOKEN } else { $null }
        if (-not $token -and (Get-Command gh -ErrorAction SilentlyContinue)) {
            $tokenOutput = & gh auth token 2>$null
            if ($LASTEXITCODE -eq 0) { $token = (($tokenOutput | ForEach-Object { $_.ToString() }) -join '').Trim() }
        }
        if ($token) { $headers['Authorization'] = "Bearer $token" }
    } elseif ($HostingProvider -eq 'gitee') {
        $token = if ($env:GITEE_TOKEN) { $env:GITEE_TOKEN } else { $null }
        if ($token) { $headers['Authorization'] = "token $token" }
    }
    return $headers
}

function Invoke-Download {
    param(
        [Parameter(Mandatory)][string]$Uri,
        [Parameter(Mandatory)][string]$Path,
        [hashtable]$Headers
    )
    $params = @{ Uri = $Uri; OutFile = $Path }
    if ($null -ne $Headers -and $Headers.Count -gt 0) { $params['Headers'] = $Headers }
    if ($PSVersionTable.PSVersion.Major -lt 6) { $params['UseBasicParsing'] = $true }
    Invoke-WebRequest @params | Out-Null
}

function Get-LoganContext {
    $current = [IO.Path]::GetFullPath((Get-Location).Path)
    while ($current) {
        $manifest = Join-Path $current 'A-标准层\版本清单-Manifest.md'
        if (Test-Path -LiteralPath $manifest) {
            $manifestText = [IO.File]::ReadAllText($manifest, [Text.Encoding]::UTF8)
            $manifestVersion = [regex]::Match($manifestText, '(?m)^version:\s*"([^"]+)"').Groups[1].Value
            $loganVersion = [regex]::Match($manifestText, '(?m)^logan_version:\s*"([^"]+)"').Groups[1].Value
            $interfaceFile = Join-Path $current 'A-标准层\A30-标准库\BZ185-配置标准\BZ185-配置标准-服务端接口能力\服务端接口说明.md'
            $feedbackMailbox = $null
            if (Test-Path -LiteralPath $interfaceFile) {
                $interfaceText = [IO.File]::ReadAllText($interfaceFile, [Text.Encoding]::UTF8)
                $mailMatch = [regex]::Match($interfaceText, '(?m)^\|\s*异常/bug/功能需求反馈\s*\|\s*([^\s|]+@[^\s|]+)\s*\|')
                if ($mailMatch.Success) { $feedbackMailbox = $mailMatch.Groups[1].Value }
            }
            return [pscustomobject]@{
                root = $current
                manifest_version = $manifestVersion
                logan_version = $loganVersion
                feedback_mailbox = $feedbackMailbox
            }
        }
        $parent = Split-Path -Parent $current
        if (-not $parent -or $parent -eq $current) { break }
        $current = $parent
    }
    return $null
}

function Get-ReleaseMetadata {
    param(
        [Parameter(Mandatory)]$Hosting,
        [string]$ReleaseTag = 'latest'
    )
    $headers = Get-ApiHeaders $Hosting.provider
    if ($Hosting.provider -eq 'gitee') {
        $endpoint = if ($ReleaseTag -eq 'latest') { 'latest' } else { 'tags/' + [uri]::EscapeDataString($ReleaseTag) }
        $uri = "https://gitee.com/api/v5/repos/$($Hosting.owner_repo)/releases/$endpoint"
    } elseif ($Hosting.provider -eq 'github') {
        $endpoint = if ($ReleaseTag -eq 'latest') { 'latest' } else { 'tags/' + [uri]::EscapeDataString($ReleaseTag) }
        $uri = "https://api.github.com/repos/$($Hosting.owner_repo)/releases/$endpoint"
    } else {
        throw "不支持的 provider: $($Hosting.provider)"
    }
    Invoke-RestMethod -Uri $uri -Headers $headers -Method Get -TimeoutSec 60
}

function Get-GitText {
    param([string]$RepoPath, [string[]]$Arguments)
    $output = & git -C $RepoPath @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw ("git 命令失败: git -C {0} {1}`n{2}" -f $RepoPath, ($Arguments -join ' '), ($output -join "`n"))
    }
    return (($output | ForEach-Object { $_.ToString() }) -join "`n").Trim()
}

try {
    $result = [ordered]@{
        status = 'ok'
        action = $Action
        script_version = $ScriptVersion
        timestamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz')
    }

    switch ($Action) {
        'doctor' {
            $gitCommand = Get-Command git -ErrorAction SilentlyContinue
            if (-not $gitCommand) { throw '未安装 Git' }
            $result['git_version'] = (& git --version 2>&1 | Select-Object -First 1).ToString()
            $ghCommand = Get-Command gh -ErrorAction SilentlyContinue
            if ($ghCommand) {
                $result['github_cli'] = (& gh --version 2>&1 | Select-Object -First 1).ToString()
                & gh auth status 2>&1 | Out-Null
                $result['github_cli_authenticated'] = ($LASTEXITCODE -eq 0)
            } else {
                $result['github_cli'] = 'not-installed'
                $result['github_cli_authenticated'] = $false
            }
            $result['powershell'] = $PSVersionTable.PSVersion.ToString()

            if ($Repository) {
                $hosting = Resolve-HostingInfo -Repo $Repository -RequestedProvider $Provider
                $result['provider'] = $hosting.provider
                $result['repository'] = $hosting.owner_repo
                $lsRemote = & git ls-remote --heads $hosting.clone_url 2>&1
                if ($LASTEXITCODE -eq 0) {
                    $result['remote_reachable'] = $true
                    $result['remote_lines'] = @($lsRemote).Count
                } else {
                    $result['status'] = 'degraded'
                    $result['remote_reachable'] = $false
                    $result['remote_error'] = (($lsRemote | ForEach-Object { $_.ToString() }) -join "`n")
                }
                if ($hosting.provider -eq 'github' -and $ghCommand) {
                    $apiCheck = & gh api "repos/$($hosting.owner_repo)" --jq '.full_name' 2>&1
                    $result['github_api_reachable'] = ($LASTEXITCODE -eq 0)
                    if ($LASTEXITCODE -ne 0) {
                        $result['github_api_error'] = (($apiCheck | ForEach-Object { $_.ToString() }) -join "`n")
                    }
                }
            }
        }

        'clone' {
            if (-not $Repository -or -not $TargetPath) { throw 'clone 需要 -Repository 和 -TargetPath' }
            $hosting = Resolve-HostingInfo -Repo $Repository -RequestedProvider $Provider
            $targetFull = [IO.Path]::GetFullPath($TargetPath)
            if (Test-Path -LiteralPath $targetFull) {
                if (@(Get-ChildItem -LiteralPath $targetFull -Force).Count -gt 0) { throw "目标目录非空: $targetFull" }
            }
            $args = @('clone')
            if ($Branch) { $args += @('--branch', $Branch) }
            if ($Depth -gt 0) { $args += @('--depth', [string]$Depth) }
            $args += @($hosting.clone_url, $targetFull)
            & git @args
            $cloneMethod = 'git'
            if ($LASTEXITCODE -ne 0) {
                $ghCommand = Get-Command gh -ErrorAction SilentlyContinue
                if ($hosting.provider -ne 'github' -or -not $ghCommand) {
                    throw "git clone 失败，退出码 $LASTEXITCODE"
                }
                $ghArgs = @('repo','clone',$hosting.owner_repo,$targetFull,'--')
                if ($Branch) { $ghArgs += @('--branch', $Branch) }
                if ($Depth -gt 0) { $ghArgs += @('--depth', [string]$Depth) }
                & gh @ghArgs
                if ($LASTEXITCODE -ne 0) { throw "git clone 和 gh repo clone 均失败，退出码 $LASTEXITCODE" }
                $cloneMethod = 'gh'
            }
            $result['provider'] = $hosting.provider
            $result['repository'] = $hosting.owner_repo
            $result['branch'] = $Branch
            $result['target_path'] = $targetFull
            $result['clone_method'] = $cloneMethod
        }

        'sync' {
            $repoFull = [IO.Path]::GetFullPath($RepositoryPath)
            if (-not (Test-Path -LiteralPath (Join-Path $repoFull '.git'))) { throw "不是 Git 仓库: $repoFull" }
            $statusText = & git -C $repoFull status --porcelain 2>&1
            if ($LASTEXITCODE -ne 0) { throw '无法读取 git status' }
            $dirty = @($statusText).Count -gt 0
            $branchName = if ($Branch) { $Branch } else { (Get-GitText -RepoPath $repoFull -Arguments @('branch','--show-current')) }
            if (-not $branchName) { throw '当前分支为空，无法 sync' }
            & git -C $repoFull fetch $Remote 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "git fetch 失败，退出码 $LASTEXITCODE" }
            $counts = Get-GitText -RepoPath $repoFull -Arguments @('rev-list','--left-right','--count',"HEAD...$Remote/$branchName")
            $ahead, $behind = $counts -split '\s+'
            $result['repository_path'] = $repoFull
            $result['branch'] = $branchName
            $result['dirty'] = $dirty
            $result['ahead'] = [int]$ahead
            $result['behind'] = [int]$behind
            if ($Update) {
                if ($dirty) { throw '工作区不干净，拒绝 Update' }
                if ([int]$ahead -gt 0 -or [int]$behind -gt 0) {
                    & git -C $repoFull merge --ff-only "$Remote/$branchName"
                    if ($LASTEXITCODE -ne 0) { throw "fast-forward 失败，退出码 $LASTEXITCODE" }
                    $result['updated'] = $true
                } else {
                    $result['updated'] = $false
                }
            }
        }

        'prepare-branch' {
            if (-not $Branch) { throw 'prepare-branch 需要 -Branch' }
            $repoFull = [IO.Path]::GetFullPath($RepositoryPath)
            if (-not (Test-Path -LiteralPath (Join-Path $repoFull '.git'))) { throw "不是 Git 仓库: $repoFull" }
            $statusText = & git -C $repoFull status --porcelain 2>&1
            if ($LASTEXITCODE -ne 0 -or @($statusText).Count -gt 0) { throw '工作区不干净，拒绝创建分支' }
            $existing = & git -C $repoFull branch --list $Branch 2>&1
            if ($LASTEXITCODE -ne 0) { throw '无法检查分支' }
            if (($existing -join '').Trim()) { throw "本地分支已存在: $Branch" }
            if ($BaseBranch -and $BaseBranch -ne 'HEAD') {
                & git -C $repoFull switch -c $Branch $BaseBranch
            } else {
                & git -C $repoFull switch -c $Branch
            }
            if ($LASTEXITCODE -ne 0) { throw "创建分支失败，退出码 $LASTEXITCODE" }
            $result['repository_path'] = $repoFull
            $result['branch'] = $Branch
            $result['base_branch'] = $BaseBranch
        }

        'download-release' {
            if (-not $Repository) { throw 'download-release 需要 -Repository' }
            $hosting = Resolve-HostingInfo -Repo $Repository -RequestedProvider $Provider
            $outputFull = if ($OutputDirectory) { [IO.Path]::GetFullPath($OutputDirectory) } else { (Get-Location).Path }
            if (-not (Test-Path -LiteralPath $outputFull)) { [IO.Directory]::CreateDirectory($outputFull) | Out-Null }
            $release = Get-ReleaseMetadata -Hosting $hosting -ReleaseTag $Tag
            $assets = @($release.assets)
            $assetMatches = @($assets | Where-Object { $_.name -like $AssetPattern })
            if ($assetMatches.Count -eq 0) { throw "Release 中无资产匹配: $AssetPattern" }
            if ($assetMatches.Count -gt 1) { throw "资产不唯一，请缩小 AssetPattern: $($assetMatches.name -join ', ')" }
            $asset = $assetMatches[0]
            $targetFile = Join-Path $outputFull $asset.name
            if ((Test-Path -LiteralPath $targetFile) -and -not $Force) { throw "目标文件已存在，使用 -Force 覆盖: $targetFile" }
            $headers = Get-ApiHeaders $hosting.provider
            Invoke-Download -Uri $asset.browser_download_url -Path $targetFile -Headers $headers

            $checksumAsset = @($assets | Where-Object { $_.name -eq ($asset.name + '.sha256') } | Select-Object -First 1)
            if ($checksumAsset.Count -eq 0) {
                $allChecksums = @($assets | Where-Object { $_.name -like '*.sha256' })
                if ($allChecksums.Count -gt 1) { throw "未找到与 $($asset.name) 同名的 SHA-256，且存在多个校验文件，拒绝猜选" }
                $checksumAsset = @($allChecksums | Select-Object -First 1)
            }
            $checksumVerified = $false
            $actualHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $targetFile).Hash.ToLowerInvariant()
            if ($checksumAsset.Count -gt 0) {
                $checksumPath = Join-Path $outputFull $checksumAsset[0].name
                Invoke-Download -Uri $checksumAsset[0].browser_download_url -Path $checksumPath -Headers $headers
                $checksumText = [IO.File]::ReadAllText($checksumPath, [Text.Encoding]::UTF8)
                $expectedMatch = [regex]::Match($checksumText, '(?i)\b[0-9a-f]{64}\b')
                if (-not $expectedMatch.Success) { throw "SHA-256 文件无法解析: $checksumPath" }
                $checksumVerified = ($expectedMatch.Value.ToLowerInvariant() -eq $actualHash)
                if (-not $checksumVerified) { throw "SHA-256 不匹配: $targetFile" }
            } else {
                $result['status'] = 'degraded'
            }
            $result['provider'] = $hosting.provider
            $result['repository'] = $hosting.owner_repo
            $result['tag'] = $release.tag_name
            $result['asset'] = $asset.name
            $result['output_file'] = $targetFile
            $result['bytes'] = (Get-Item -LiteralPath $targetFile).Length
            $result['sha256'] = $actualHash
            $result['checksum_verified'] = $checksumVerified
        }

        'feedback-draft' {
            if (-not $Title -or -not $Expected -or -not $Actual) {
                throw 'feedback-draft 至少需要 -Title、-Expected、-Actual'
            }
            $outputFull = if ($OutputDirectory) { [IO.Path]::GetFullPath($OutputDirectory) } else { (Get-Location).Path }
            if (-not (Test-Path -LiteralPath $outputFull)) { [IO.Directory]::CreateDirectory($outputFull) | Out-Null }
            $safeTitle = Protect-FeedbackText $Title
            $fileStem = ($safeTitle -replace '[^A-Za-z0-9\u4e00-\u9fff._-]', '-').Trim('-')
            if (-not $fileStem) { $fileStem = 'feedback' }
            $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
            $baseName = "$stamp-$ReportType-$fileStem"
            $mdPath = Join-Path $outputFull ($baseName + '.md')
            $jsonPath = Join-Path $outputFull ($baseName + '.json')

            $hostingInfo = $null
            $route = 'email'
            if ($Repository) {
                $hostingInfo = Resolve-HostingInfo -Repo $Repository -RequestedProvider $Provider
                $route = "$($hostingInfo.provider)-issue"
            }

            $loganContext = Get-LoganContext
            $environment = [ordered]@{
                timestamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz')
                computer = $env:COMPUTERNAME
                os = [Environment]::OSVersion.VersionString
                powershell = $PSVersionTable.PSVersion.ToString()
                user = $env:USERNAME
                current_directory = (Get-Location).Path
                logan_root = if ($loganContext) { $loganContext.root } else { $null }
                logan_version = if ($loganContext) { $loganContext.logan_version } else { $null }
                manifest_version = if ($loganContext) { $loganContext.manifest_version } else { $null }
            }
            $feedback = [ordered]@{
                report_type = $ReportType
                title = $safeTitle
                summary = Protect-FeedbackText $Summary
                expected = Protect-FeedbackText $Expected
                actual = Protect-FeedbackText $Actual
                steps = Protect-FeedbackText $Steps
                evidence = Protect-FeedbackText $Evidence
                impact = Protect-FeedbackText $Impact
                suggested = Protect-FeedbackText $Suggested
                recurrence_key = $RecurrenceKey
                provider = if ($hostingInfo) { $hostingInfo.provider } else { $null }
                repository = if ($hostingInfo) { $hostingInfo.owner_repo } else { $null }
                intended_route = $route
                feedback_mailbox = if ($loganContext) { $loganContext.feedback_mailbox } else { $null }
                environment = $environment
            }
            $md = @(
                "# [$ReportType] $safeTitle",
                '',
                "## 摘要",
                '',
                $feedback.summary,
                '',
                "## 环境",
                '',
                ('- Logan 版本: {0}' -f $(if ($loganContext) { $loganContext.logan_version } else { 'unknown' })),
                ('- Manifest: {0}' -f $(if ($loganContext) { $loganContext.manifest_version } else { 'unknown' })),
                ('- 反馈邮箱: {0}' -f $(if ($loganContext -and $loganContext.feedback_mailbox) { $loganContext.feedback_mailbox } else { '由服务端接口配置解析' })),
                ('- 计算机: {0}' -f $environment.computer),
                ('- 系统: {0}' -f $environment.os),
                ('- PowerShell: {0}' -f $environment.powershell),
                ('- 当前目录: `{0}`' -f $environment.current_directory),
                '',
                "## 预期行为",
                '',
                $feedback.expected,
                '',
                "## 实际行为",
                '',
                $feedback.actual,
                '',
                "## 复现步骤",
                '',
                $feedback.steps,
                '',
                "## 证据",
                '',
                $feedback.evidence,
                '',
                "## 影响与建议",
                '',
                $feedback.impact,
                '',
                $feedback.suggested,
                '',
                "## 路由",
                '',
                ('- 草案路由: `{0}`' -f $route),
                '- 外部提交前必须取得主人授权；邮件发送遵循 BZ168/BZ190/BZ215。',
                '- 本草案由脚本自动生成；不得包含 Token、Cookie、密码、私钥或完整 K 层业务数据。'
            ) -join "`n"
            [IO.File]::WriteAllText($mdPath, $md, $Utf8Bom)
            [IO.File]::WriteAllText($jsonPath, ($feedback | ConvertTo-Json -Depth 8), $Utf8NoBom)
            $result['report_type'] = $ReportType
            $result['output_markdown'] = $mdPath
            $result['output_json'] = $jsonPath
            $result['intended_route'] = $route
            $result['external_action'] = 'none'
        }
    }

    Write-Result -Result $result
} catch {
    $message = Protect-FeedbackText $_.Exception.Message
    Write-Result -Result ([ordered]@{
        status = 'failed'
        action = $Action
        script_version = $ScriptVersion
        timestamp = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss zzz')
        error = $message
    })
    exit 1
}
