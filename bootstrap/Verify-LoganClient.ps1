[CmdletBinding()]
param(
    [string]$LoganRoot,
    [string]$TargetTag,
    [string]$AITool,
    [string]$AIHome
)

$ErrorActionPreference = 'Stop'
$ScriptVersion = '1.03'
if ([string]::IsNullOrWhiteSpace($LoganRoot)) {
    $LoganRoot = if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) { 'D:\知识库\logan' } else { Join-Path $HOME '知识库/logan' }
}
if ([string]::IsNullOrWhiteSpace($TargetTag)) {
    $bootstrapDir = Split-Path -Parent $PSCommandPath
    $packageRoot = Split-Path -Parent $bootstrapDir
    $releaseFile = Join-Path $packageRoot 'release.json'
    if (Test-Path -LiteralPath $releaseFile -PathType Leaf) {
        $release = Get-Content -LiteralPath $releaseFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if (-not [string]::IsNullOrWhiteSpace([string]$release.release_version)) {
            $TargetTag = 'v' + ([string]$release.release_version).TrimStart('v')
        }
    }
}

$verify = Join-Path $LoganRoot 'A-标准层/A30-标准库/BZ167-版本管理标准/BZ167-版本管理标准-客户端更新skill/scripts/Logan客户端升级后一键验收.ps1'
if (-not (Test-Path -LiteralPath $verify -PathType Leaf)) { throw "验收脚本不存在: $verify" }
$arguments = @('-NoProfile','-File',$verify,'-LoganRoot',$LoganRoot,'-NoMail','-NoShortcuts')
if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) {
    $arguments = @('-NoProfile','-ExecutionPolicy','Bypass','-File',$verify,'-LoganRoot',$LoganRoot,'-NoMail','-NoShortcuts')
}
if ($TargetTag) { $arguments += @('-TargetTag',$TargetTag) }
if ($AITool) { $arguments += @('-AITool',$AITool) }
if ($AIHome) { $arguments += @('-AIHome',$AIHome) }
$quote = {
    param([string]$Value)
    if ($Value -match '[\s"]') { return '"' + ($Value -replace '"','\"') + '"' }
    return $Value
}
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = (Get-Process -Id $PID).Path
$psi.Arguments = (($arguments | ForEach-Object { & $quote $_ }) -join ' ')
$psi.UseShellExecute = $false
$process = [System.Diagnostics.Process]::Start($psi)
$process.WaitForExit()
exit $process.ExitCode
