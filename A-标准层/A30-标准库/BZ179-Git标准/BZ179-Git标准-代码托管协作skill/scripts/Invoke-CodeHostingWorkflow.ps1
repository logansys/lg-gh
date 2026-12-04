<#
Invoke-CodeHostingWorkflow.ps1

统一处理 GitHub/Gitee 的诊断、clone、sync、branch、Release 下载、受控发布和反馈草稿。
不自动发送邮件，不自动 push/PR/Issue；Release 发布必须显式调用 publish-release。

示例：
  .\Invoke-CodeHostingWorkflow.ps1 -Action doctor -Repository loganhk/lg-gh-hk -Provider github
  .\Invoke-CodeHostingWorkflow.ps1 -Action clone -Repository loganhk/lg-gh-hk -Provider github -Branch <contribution-branch> -TargetPath D:\work\logan-candidate
  .\Invoke-CodeHostingWorkflow.ps1 -Action resolve-remote -RepositoryPath D:\work\logan-candidate -Repository loganhk/lg-gh-hk -Provider github
  .\Invoke-CodeHostingWorkflow.ps1 -Action sync -RepositoryPath D:\work\logan
  .\Invoke-CodeHostingWorkflow.ps1 -Action prepare-branch -RepositoryPath D:\work\logan -Branch fix/example -BaseBranch publish/a-layer
  .\Invoke-CodeHostingWorkflow.ps1 -Action download-release -Repository logansys/lg-gh -Provider github -AssetPattern 'Logan-*.zip' -OutputDirectory C:\downloads
  .\Invoke-CodeHostingWorkflow.ps1 -Action publish-release -Repository logansys/lg-gh -Provider github -Tag v1.2.3 -ReleaseTitle 'Logan v1.2.3' -ReleaseNotesFile .\release-notes.md -AssetPath .\Logan.zip,.\Logan.zip.sha256 -Prerelease
  .\Invoke-CodeHostingWorkflow.ps1 -Action feedback-draft -ReportType bug -Title 'Example' -Expected 'A' -Actual 'B' -OutputDirectory .\feedback
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('doctor','clone','resolve-remote','sync','prepare-branch','download-release','publish-release','feedback-draft')]
    [string]$Action,

    [ValidateSet('auto','github','gitee')]
    [string]$Provider = 'auto',

    [string]$Repository,
    [string]$TargetPath,
    [string]$RepositoryPath = '.',
    [string]$Branch,
    [string]$BaseBranch = 'HEAD',
    [string]$Remote,
    [string]$Tag = 'latest',
    [string]$AssetPattern = '*.zip',
    [string]$OutputDirectory,
    [string[]]$AssetPath,
    [string]$ReleaseTitle,
    [string]$ReleaseNotesFile,
    [int]$Depth = 0,
    [switch]$Update,
    [switch]$Draft,
    [switch]$Prerelease,
    [switch]$DryRun,
    [switch]$AllowExistingRelease,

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
$ScriptVersion = '1.05'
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

function Get-ConciseCommandError {
    param(
        [object]$Value,
        [int]$MaxLength = 800
    )
    $text = (($Value | ForEach-Object { $_.ToString() }) -join "`n").Trim()
    $text = Protect-FeedbackText $text
    if ($text.Length -gt $MaxLength) {
        return $text.Substring(0, $MaxLength) + '...'
    }
    return $text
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

function Get-GitRemotes {
    param([Parameter(Mandatory)][string]$RepoPath)
    $names = & git -C $RepoPath remote 2>&1
    if ($LASTEXITCODE -ne 0) { throw '无法读取 git remote' }
    $rows = @()
    foreach ($item in @($names)) {
        $name = $item.ToString().Trim()
        if (-not $name) { continue }
        $fetchUrl = Get-GitText -RepoPath $RepoPath -Arguments @('remote','get-url',$name)
        $pushUrl = Get-GitText -RepoPath $RepoPath -Arguments @('remote','get-url','--push',$name)
        $rows += [pscustomobject]@{ name = $name; fetch_url = $fetchUrl; push_url = $pushUrl }
    }
    return @($rows)
}

function Get-NormalizedRemoteRepository {
    param([Parameter(Mandatory)][string]$Url)
    $value = $Url.Trim()
    $hostName = $null
    $ownerRepo = $null
    if ($value -match '^git@([^:]+):(.+?)(?:\.git)?/?$') {
        $hostName = $matches[1].ToLowerInvariant()
        $ownerRepo = $matches[2]
    } elseif ($value -match '^ssh://(?:[^@/]+@)?([^/]+)/(.+?)(?:\.git)?/?$') {
        $hostName = $matches[1].ToLowerInvariant()
        $ownerRepo = $matches[2]
    } elseif ($value -match '^https?://(?:[^@/]+@)?([^/]+)/(.+?)(?:\.git)?/?$') {
        $hostName = $matches[1].ToLowerInvariant()
        $ownerRepo = $matches[2]
    } else {
        return $null
    }
    $ownerRepo = ($ownerRepo.Trim('/') -replace '\.git$','')
    $provider = if ($hostName -eq 'github.com') { 'github' } elseif ($hostName -eq 'gitee.com') { 'gitee' } else { 'other' }
    return [pscustomobject]@{ provider = $provider; host = $hostName; owner_repo = $ownerRepo }
}

function Resolve-GitRemote {
    param(
        [Parameter(Mandatory)][string]$RepoPath,
        [string]$RequestedRemote,
        [string]$TargetRepository,
        [string]$RequestedProvider = 'auto',
        [string]$BranchName
    )
    $remotes = @(Get-GitRemotes -RepoPath $RepoPath)
    if ($remotes.Count -eq 0) { throw '仓库没有配置远端' }
    $target = $null
    if ($TargetRepository) { $target = Resolve-HostingInfo -Repo $TargetRepository -RequestedProvider $RequestedProvider }

    if ($RequestedRemote) {
        $selected = @($remotes | Where-Object { $_.name -eq $RequestedRemote })
        if ($selected.Count -ne 1) {
            $candidates = ($remotes | ForEach-Object { "$($_.name)=$($_.fetch_url)" }) -join '; '
            throw "指定远端不存在: $RequestedRemote。候选: $candidates"
        }
        if ($target) {
            foreach ($url in @($selected[0].fetch_url, $selected[0].push_url)) {
                $normalized = Get-NormalizedRemoteRepository -Url $url
                if (-not $normalized -or $normalized.provider -ne $target.provider -or $normalized.owner_repo -ne $target.owner_repo) {
                    throw "远端 $RequestedRemote 的 URL 与目标仓库 $($target.provider):$($target.owner_repo) 不匹配: $url"
                }
            }
        }
        return [pscustomobject]@{ remote = $selected[0]; resolution = 'explicit' }
    }

    if ($BranchName) {
        $upstreamRemote = & git -C $RepoPath for-each-ref '--format=%(upstream:remotename)' "refs/heads/$BranchName" 2>&1
        if ($LASTEXITCODE -ne 0) { throw '无法读取当前分支 upstream' }
        $upstreamName = (($upstreamRemote | ForEach-Object { $_.ToString() }) -join '').Trim()
        if ($upstreamName) {
            $selected = @($remotes | Where-Object { $_.name -eq $upstreamName })
            if ($selected.Count -eq 1) {
                if ($target) {
                    $normalized = Get-NormalizedRemoteRepository -Url $selected[0].fetch_url
                    if ($normalized -and ($normalized.provider -ne $target.provider -or $normalized.owner_repo -ne $target.owner_repo)) {
                        throw "upstream 远端 $upstreamName 指向 $($normalized.owner_repo)，与目标仓库 $($target.owner_repo) 不一致"
                    }
                }
                return [pscustomobject]@{ remote = $selected[0]; resolution = 'branch-upstream' }
            }
        }
    }

    if ($target) {
        $matchesByUrl = @($remotes | Where-Object {
            $normalized = Get-NormalizedRemoteRepository -Url $_.fetch_url
            $normalized -and $normalized.provider -eq $target.provider -and $normalized.owner_repo -eq $target.owner_repo
        })
        if ($matchesByUrl.Count -eq 1) {
            return [pscustomobject]@{ remote = $matchesByUrl[0]; resolution = 'repository-url-match' }
        }
        if ($matchesByUrl.Count -gt 1) {
            $candidates = ($matchesByUrl | ForEach-Object { "$($_.name)=$($_.fetch_url)" }) -join '; '
            throw "多个远端匹配目标仓库，拒绝猜选。候选: $candidates"
        }
    }

    if ($remotes.Count -eq 1) {
        return [pscustomobject]@{ remote = $remotes[0]; resolution = 'single-remote' }
    }

    $candidates = ($remotes | ForEach-Object { "$($_.name)=$($_.fetch_url)" }) -join '; '
    throw "存在多个远端且无法唯一解析。请检查 branch upstream 或显式提供 -Remote 与 -Repository。候选: $candidates"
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

            $repoFull = [IO.Path]::GetFullPath($RepositoryPath)
            if (Test-Path -LiteralPath (Join-Path $repoFull '.git')) {
                $branchName = if ($Branch) { $Branch } else { (Get-GitText -RepoPath $repoFull -Arguments @('branch','--show-current')) }
                $resolvedRemote = Resolve-GitRemote -RepoPath $repoFull -RequestedRemote $Remote -TargetRepository $Repository -RequestedProvider $Provider -BranchName $branchName
                $result['repository_path'] = $repoFull
                $result['resolved_remote'] = $resolvedRemote.remote.name
                $result['remote_resolution'] = $resolvedRemote.resolution
                $result['remote_fetch_url'] = $resolvedRemote.remote.fetch_url
                $result['remote_push_url'] = $resolvedRemote.remote.push_url
            }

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
            $result['remotes'] = @(Get-GitRemotes -RepoPath $targetFull)
        }

        'resolve-remote' {
            $repoFull = [IO.Path]::GetFullPath($RepositoryPath)
            if (-not (Test-Path -LiteralPath (Join-Path $repoFull '.git'))) { throw "不是 Git 仓库: $repoFull" }
            $branchName = if ($Branch) { $Branch } else { (Get-GitText -RepoPath $repoFull -Arguments @('branch','--show-current')) }
            $resolved = Resolve-GitRemote -RepoPath $repoFull -RequestedRemote $Remote -TargetRepository $Repository -RequestedProvider $Provider -BranchName $branchName
            $result['repository_path'] = $repoFull
            $result['branch'] = $branchName
            $result['remote'] = $resolved.remote.name
            $result['fetch_url'] = $resolved.remote.fetch_url
            $result['push_url'] = $resolved.remote.push_url
            $result['resolution'] = $resolved.resolution
            $result['candidates'] = @(Get-GitRemotes -RepoPath $repoFull)
        }

        'sync' {
            $repoFull = [IO.Path]::GetFullPath($RepositoryPath)
            if (-not (Test-Path -LiteralPath (Join-Path $repoFull '.git'))) { throw "不是 Git 仓库: $repoFull" }
            $statusText = & git -C $repoFull status --porcelain 2>&1
            if ($LASTEXITCODE -ne 0) { throw '无法读取 git status' }
            $dirty = @($statusText).Count -gt 0
            $branchName = if ($Branch) { $Branch } else { (Get-GitText -RepoPath $repoFull -Arguments @('branch','--show-current')) }
            if (-not $branchName) { throw '当前分支为空，无法 sync' }
            $resolvedRemote = Resolve-GitRemote -RepoPath $repoFull -RequestedRemote $Remote -TargetRepository $Repository -RequestedProvider $Provider -BranchName $branchName
            $remoteName = $resolvedRemote.remote.name
            & git -C $repoFull fetch $remoteName 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "git fetch 失败，退出码 $LASTEXITCODE" }
            $counts = Get-GitText -RepoPath $repoFull -Arguments @('rev-list','--left-right','--count',"HEAD...$remoteName/$branchName")
            $ahead, $behind = $counts -split '\s+'
            $result['repository_path'] = $repoFull
            $result['branch'] = $branchName
            $result['remote'] = $remoteName
            $result['remote_fetch_url'] = $resolvedRemote.remote.fetch_url
            $result['remote_push_url'] = $resolvedRemote.remote.push_url
            $result['remote_resolution'] = $resolvedRemote.resolution
            $result['dirty'] = $dirty
            $result['ahead'] = [int]$ahead
            $result['behind'] = [int]$behind
            if ($Update) {
                if ($dirty) { throw '工作区不干净，拒绝 Update' }
                if ([int]$ahead -gt 0 -or [int]$behind -gt 0) {
                    & git -C $repoFull merge --ff-only "$remoteName/$branchName"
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
            $assetUri = if ($hosting.provider -eq 'github' -and $asset.url) { [string]$asset.url } else { [string]$asset.browser_download_url }
            if ($hosting.provider -eq 'github') { $headers['Accept'] = 'application/octet-stream' }
            Invoke-Download -Uri $assetUri -Path $targetFile -Headers $headers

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
                $checksumUri = if ($hosting.provider -eq 'github' -and $checksumAsset[0].url) { [string]$checksumAsset[0].url } else { [string]$checksumAsset[0].browser_download_url }
                Invoke-Download -Uri $checksumUri -Path $checksumPath -Headers $headers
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

        'publish-release' {
            if (-not $Repository) { throw 'publish-release 需要 -Repository' }
            if (-not $Tag -or $Tag -eq 'latest') { throw 'publish-release 需要明确 -Tag，不能使用 latest' }
            if (-not $AssetPath -or @($AssetPath).Count -eq 0) { throw 'publish-release 需要至少一个 -AssetPath' }
            if ($Draft -and $Prerelease) { throw '-Draft 与 -Prerelease 不能同时使用' }

            $hosting = Resolve-HostingInfo -Repo $Repository -RequestedProvider $Provider
            if ($hosting.provider -ne 'github') { throw 'publish-release 当前只支持 GitHub' }

            $ghCommand = Get-Command gh -ErrorAction SilentlyContinue
            if (-not $ghCommand) { throw '未安装 GitHub CLI（gh）' }
            & gh auth status --hostname github.com 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw 'GitHub CLI 未认证，拒绝发布' }

            $notesFull = $null
            if ($ReleaseNotesFile) {
                $notesFull = [IO.Path]::GetFullPath($ReleaseNotesFile)
                if (-not (Test-Path -LiteralPath $notesFull -PathType Leaf)) { throw "发布说明文件不存在: $notesFull" }
                if ((Get-Item -LiteralPath $notesFull).Length -eq 0) { throw "发布说明文件为空: $notesFull" }
            }

            $assetRows = @()
            foreach ($item in @($AssetPath)) {
                if ([string]::IsNullOrWhiteSpace($item)) { continue }
                $assetFull = [IO.Path]::GetFullPath($item)
                if (-not (Test-Path -LiteralPath $assetFull -PathType Leaf)) { throw "资产文件不存在: $assetFull" }
                $assetInfo = Get-Item -LiteralPath $assetFull
                if ($assetInfo.Length -le 0) { throw "资产文件为空: $assetFull" }
                if ($assetInfo.Name -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') {
                    throw "Release 资产文件名必须使用 ASCII 字母、数字、点、下划线或短横线，避免 gh 自动改名: $($assetInfo.Name)"
                }
                $assetRows += [pscustomobject]@{
                    path = $assetFull
                    name = $assetInfo.Name
                    bytes = [long]$assetInfo.Length
                    sha256 = (Get-FileHash -LiteralPath $assetFull -Algorithm SHA256).Hash.ToLowerInvariant()
                }
            }
            if ($assetRows.Count -eq 0) { throw '没有可上传资产' }
            $duplicateNames = @($assetRows | Group-Object name | Where-Object Count -gt 1)
            if ($duplicateNames.Count -gt 0) { throw "资产文件名重复: $($duplicateNames.Name -join ', ')" }

            $titleValue = if ($ReleaseTitle) { $ReleaseTitle } else { $Tag }
            $releaseFields = 'databaseId,tagName,name,url,isDraft,isPrerelease,assets'
            $existingRaw = & gh release view $Tag --repo $hosting.owner_repo --json $releaseFields 2>&1
            $existingExit = $LASTEXITCODE
            $existingText = ($existingRaw | ForEach-Object { $_.ToString() }) -join "`n"
            $existingRelease = $null
            if ($existingExit -eq 0) {
                $existingRelease = $existingText | ConvertFrom-Json
            } elseif ($existingText -notmatch '(?i)release not found|HTTP 404|not found') {
                throw ('读取 Release 状态失败: ' + (Get-ConciseCommandError $existingRaw 500))
            }

            if (-not $existingRelease) {
                $encodedTag = [uri]::EscapeDataString($Tag)
                $tagRef = & gh api "repos/$($hosting.owner_repo)/git/ref/tags/$encodedTag" 2>&1
                if ($LASTEXITCODE -ne 0) {
                    throw "tag 不存在，拒绝自动创建: $Tag。请先由发布流程创建并推送 tag。"
                }
            } else {
                if (-not $AllowExistingRelease) { throw "Release 已存在: $Tag" }
                if ([bool]$existingRelease.isDraft -ne [bool]$Draft -or [bool]$existingRelease.isPrerelease -ne [bool]$Prerelease) {
                    throw '已有 Release 的 draft/prerelease 状态与请求不一致；本动作不修改已有元数据'
                }
            }

            $remoteByName = @{}
            if ($existingRelease) {
                foreach ($remoteAsset in @($existingRelease.assets)) {
                    if ($null -ne $remoteAsset) { $remoteByName[[string]$remoteAsset.name] = $remoteAsset }
                }
            }
            $missingAssets = @()
            foreach ($asset in $assetRows) {
                $remoteAsset = $remoteByName[$asset.name]
                if ($null -eq $remoteAsset) {
                    $missingAssets += $asset
                    continue
                }
                if ([long]$remoteAsset.size -ne [long]$asset.bytes) {
                    throw "已有资产大小不一致，拒绝覆盖: $($asset.name)（本地 $($asset.bytes)，远端 $($remoteAsset.size)）"
                }
            }

            $result['provider'] = $hosting.provider
            $result['repository'] = $hosting.owner_repo
            $result['tag'] = $Tag
            $result['release_title'] = $titleValue
            $result['draft'] = [bool]$Draft
            $result['prerelease'] = [bool]$Prerelease
            $result['dry_run'] = [bool]$DryRun
            $result['release_existed'] = [bool]$existingRelease

            if ($DryRun) {
                $result['external_action'] = 'none'
                $result['planned_assets'] = @($assetRows | Select-Object -First 20 | ForEach-Object {
                        [ordered]@{ name = $_.name; bytes = $_.bytes; sha256 = $_.sha256 }
                    })
                $result['planned_asset_count'] = $assetRows.Count
                $result['planned_asset_output_truncated'] = ($assetRows.Count -gt 20)
                if ($existingRelease) {
                    $result['planned_action'] = if ($missingAssets.Count -gt 0) { 'upload-missing-assets' } else { 'no-op-existing-release' }
                } else {
                    $result['planned_action'] = 'create-release-and-upload-assets'
                }
            } else {
                if ($existingRelease) {
                    if ($missingAssets.Count -gt 0) {
                        $uploadArgs = @('release','upload',$Tag) + @($missingAssets.path) + @('--repo',$hosting.owner_repo)
                        $uploadRaw = & gh @uploadArgs 2>&1
                        if ($LASTEXITCODE -ne 0) {
                            throw ('上传缺失资产失败: ' + (Get-ConciseCommandError $uploadRaw))
                        }
                        $result['external_action'] = 'uploaded-missing-assets'
                    } else {
                        $result['external_action'] = 'none-idempotent'
                    }
                } else {
                    $createArgs = @(
                        'release','create',$Tag,
                        '--repo',$hosting.owner_repo,
                        '--verify-tag',
                        '--title',$titleValue
                    )
                    if ($Draft) { $createArgs += '--draft' }
                    if ($Prerelease) { $createArgs += '--prerelease' }
                    if ($notesFull) {
                        $createArgs += @('--notes-file',$notesFull)
                    } else {
                        $createArgs += '--generate-notes'
                    }
                    $createArgs += @($assetRows.path)
                    $createRaw = & gh @createArgs 2>&1
                    if ($LASTEXITCODE -ne 0) {
                        throw ('创建 Release 或上传资产失败: ' + (Get-ConciseCommandError $createRaw))
                    }
                    $result['external_action'] = 'created-release-and-uploaded-assets'
                }

                $viewRaw = & gh release view $Tag --repo $hosting.owner_repo --json $releaseFields 2>&1
                if ($LASTEXITCODE -ne 0) {
                    throw ('发布后回读失败: ' + (Get-ConciseCommandError $viewRaw))
                }
                $releaseView = (($viewRaw | ForEach-Object { $_.ToString() }) -join "`n") | ConvertFrom-Json
                $verifiedByName = @{}
                foreach ($remoteAsset in @($releaseView.assets)) {
                    if ($null -ne $remoteAsset) { $verifiedByName[[string]$remoteAsset.name] = $remoteAsset }
                }
                foreach ($asset in $assetRows) {
                    $remoteAsset = $verifiedByName[$asset.name]
                    if ($null -eq $remoteAsset) { throw "发布后回读缺少资产: $($asset.name)" }
                    if ([long]$remoteAsset.size -ne [long]$asset.bytes) {
                        throw "发布后资产大小不一致: $($asset.name)"
                    }
                    if ($remoteAsset.digest) {
                        $remoteDigest = ([string]$remoteAsset.digest -replace '^sha256:','').ToLowerInvariant()
                        if ($remoteDigest -ne $asset.sha256) { throw "发布后资产 SHA-256 不一致: $($asset.name)" }
                    }
                }
                if ([bool]$releaseView.isDraft -ne [bool]$Draft) { throw '发布后 draft 状态不一致' }
                if ([bool]$releaseView.isPrerelease -ne [bool]$Prerelease) { throw '发布后 prerelease 状态不一致' }

                $result['release_id'] = [string]$releaseView.databaseId
                $result['release_url'] = [string]$releaseView.url
                $result['assets_verified'] = $true
                $result['asset_count'] = $assetRows.Count
                $result['assets'] = @($assetRows | Select-Object -First 20 | ForEach-Object {
                        $remoteAsset = $verifiedByName[$_.name]
                        [ordered]@{
                            name = $_.name
                            bytes = $_.bytes
                            sha256 = $_.sha256
                            remote_digest = if ($remoteAsset.digest) { [string]$remoteAsset.digest } else { $null }
                        }
                    })
                $result['asset_output_truncated'] = ($assetRows.Count -gt 20)
            }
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
