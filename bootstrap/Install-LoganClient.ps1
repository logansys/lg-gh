[CmdletBinding()]
param(
    [string]$LoganRoot,
    [string]$AITool,
    [string]$AIHome,
    [switch]$SkipAcceptance
)

$ErrorActionPreference = 'Stop'
$ScriptVersion = '1.04'
if ([string]::IsNullOrWhiteSpace($LoganRoot)) {
    $LoganRoot = if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) { 'D:\知识库\logan' } else { Join-Path $HOME '知识库/logan' }
}

function Invoke-PowerShellFile {
    param([string]$ScriptPath, [string[]]$ScriptArguments)
    $arguments = @('-NoProfile','-File',$ScriptPath) + @($ScriptArguments)
    if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) {
        $arguments = @('-NoProfile','-ExecutionPolicy','Bypass') + $arguments[1..($arguments.Count - 1)]
    }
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
    $stdout = $stdoutTask.Result
    $stderr = $stderrTask.Result
    if ($stdout) { Write-Host $stdout.TrimEnd() }
    if ($stderr) { Write-Host $stderr.TrimEnd() }
    return $process.ExitCode
}

$bootstrapDir = Split-Path -Parent $PSCommandPath
$packageRoot = Split-Path -Parent $bootstrapDir
$sourceA = Join-Path $packageRoot 'A-标准层'
$releaseFile = Join-Path $packageRoot 'release.json'
$manifestFile = Join-Path $packageRoot '_package-manifest.json'

foreach ($required in @($sourceA, $releaseFile, $manifestFile)) {
    if (-not (Test-Path -LiteralPath $required)) { throw "发布包缺少: $required" }
}

$release = Get-Content -LiteralPath $releaseFile -Raw -Encoding UTF8 | ConvertFrom-Json
if ([string]::IsNullOrWhiteSpace([string]$release.release_version)) { throw 'release.json 缺少 release_version' }
$releaseTag = 'v' + ([string]$release.release_version).TrimStart('v')

$allowedTop = @('A-标准层','bootstrap','README.md','INSTALL.md','release.json','.gitignore','.gitattributes','_package-manifest.json')
$badTop = @(Get-ChildItem -LiteralPath $packageRoot -Force | Where-Object { $allowedTop -notcontains $_.Name })
$badDirs = @(Get-ChildItem -LiteralPath $sourceA -Recurse -Directory -Force | Where-Object {
    $_.Name -match '^(历史版本-|历史版本$|_历史版本|A02-草稿箱$|A98-回收站$|_待归档$|_package-source$|__pycache__$|\.pytest_cache$)'
})
if ($badTop.Count -gt 0 -or $badDirs.Count -gt 0) {
    throw "发布包洁净性失败: $((@($badTop.FullName) + @($badDirs.FullName)) -join '; ')"
}

$packageManifest = Get-Content -LiteralPath $manifestFile -Raw -Encoding UTF8 | ConvertFrom-Json
$manifestLines = [System.Collections.Generic.List[string]]::new()
foreach ($p in $packageManifest.files.PSObject.Properties) {
    $abs = Join-Path $packageRoot ($p.Name -replace '\\','/')
    if (-not (Test-Path -LiteralPath $abs -PathType Leaf)) { throw "包清单文件缺失: $($p.Name)" }
    $item = Get-Item -Force -LiteralPath $abs
    if ($item.Length -ne [long]$p.Value.size) { throw "包清单大小不符: $($p.Name)" }
    $md5 = (Get-FileHash -LiteralPath $abs -Algorithm MD5).Hash.ToLowerInvariant()
    if ($md5 -ne [string]$p.Value.md5) { throw "包清单 MD5 不符: $($p.Name)" }
    $manifestLines.Add("$($p.Name)|$md5")
}
$sha = [Security.Cryptography.SHA256]::Create()
try {
    $artifactHash = ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($manifestLines -join "`n")))) -replace '-','').ToLowerInvariant()
} finally { $sha.Dispose() }
if ($artifactHash -ne [string]$packageManifest.artifact_hash) {
    throw "包 artifact_hash 不符: $artifactHash"
}

$target = [IO.Path]::GetFullPath($LoganRoot)
if (Test-Path -LiteralPath $target) {
    $existing = @(Get-ChildItem -LiteralPath $target -Force)
    if ($existing.Count -gt 0) { throw "目标目录非空，停止安装: $target" }
} else {
    New-Item -ItemType Directory -Force -Path $target | Out-Null
}

Copy-Item -LiteralPath $sourceA -Destination $target -Recurse

$init = Join-Path $target 'A-标准层/A30-标准库/BZ167-版本管理标准/BZ167-版本管理标准-客户端更新skill/scripts/Initialize-LoganClientStructure.ps1'
$verify = Join-Path $target 'A-标准层/A30-标准库/BZ167-版本管理标准/BZ167-版本管理标准-客户端更新skill/scripts/Logan客户端升级后一键验收.ps1'
if (-not (Test-Path -LiteralPath $init)) { throw "初始化脚本不存在: $init" }
if (-not (Test-Path -LiteralPath $verify)) { throw "验收脚本不存在: $verify" }

$initExit = Invoke-PowerShellFile -ScriptPath $init -ScriptArguments @('-LoganRoot',$target,'-BootstrapBaseline','-BootstrapSource',$sourceA,'-ReleaseTag',$releaseTag)
if ($initExit -ne 0) { throw "客户端结构初始化失败，退出码 $initExit" }

if (-not $SkipAcceptance) {
    $verifyArgs = @('-LoganRoot',$target,'-TargetTag',$releaseTag,'-NoMail','-NoShortcuts')
    if ($AITool) { $verifyArgs += @('-AITool',$AITool) }
    if ($AIHome) { $verifyArgs += @('-AIHome',$AIHome) }
    $verifyExit = Invoke-PowerShellFile -ScriptPath $verify -ScriptArguments $verifyArgs
    if ($verifyExit -ne 0) { throw "客户端一键验收失败，退出码 $verifyExit" }
}

Write-Host "Logan $releaseTag 安装完成: $target"
