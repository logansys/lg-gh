<#
Logan客户端升级后一键验收.ps1（A 层根级入口）

定位：BZ170-客户端热升级标准 MUST-07a 规定的**A 层根级**客户端升级验收入口。
      该文件是 A 层根目录的**治理例外**（BZ170 MUST-07a 第 2 段允许），已在 `版本清单-Manifest.md` 登记。

行为：**只做参数透传**，真身在 BZ167 包内——不复制任何逻辑，避免双份维护与版本漂移。
真身：A-标准层/A30-标准库/BZ167-版本管理标准/BZ167-版本管理标准-客户端更新skill/scripts/Logan客户端升级后一键验收.ps1

用法（与真身一致）：
  powershell -ExecutionPolicy Bypass -File "A-标准层/Logan客户端升级后一键验收.ps1" -LoganRoot <Logan 根> [-TargetTag <正式tag>] [-AITool <工具ID>] [-AIHome <工具配置目录>] [-NoMail] [-NoShortcuts] [-SkipNetwork] [-SkipStructureInit] [-OpenReport]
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

$ErrorActionPreference = 'Stop'
$ScriptVersion = '1.03'

$realScript = Join-Path $PSScriptRoot 'A30-标准库\BZ167-版本管理标准\BZ167-版本管理标准-客户端更新skill\scripts\Logan客户端升级后一键验收.ps1'
if (-not (Test-Path -LiteralPath $realScript -PathType Leaf)) {
    Write-Error ("真身脚本不存在，无法验收: {0}" -f $realScript)
    exit 2
}

$forward = @{}
foreach ($k in @('LoganRoot', 'CodexHome', 'AITool', 'AIHome', 'TargetTag', 'LedgerPath', 'PolicySetPath')) {
    if ($PSBoundParameters.ContainsKey($k)) { $forward[$k] = $PSBoundParameters[$k] }
}
foreach ($k in @('NoMail', 'MailToServer', 'NoShortcuts', 'OpenReport', 'SkipNetwork', 'SkipStructureInit')) {
    if ($PSBoundParameters.ContainsKey($k)) { $forward[$k] = $true }
}

& $realScript @forward
exit $LASTEXITCODE
