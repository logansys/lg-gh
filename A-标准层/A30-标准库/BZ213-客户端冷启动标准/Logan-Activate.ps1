<#
Logan 一键激活脚本
口令：启动logan版本
定位：Logan 部署后的一键激活入口——先做环境身份判定，再分流：
  - 全新环境 → 冷启动（BZ213）：建层 + 验收 + 自检 + 留痕
  - A 层已就位但缺 AGENTS.md → 冷启动续跑：提示生成 AGENTS.md + 建层 + 验收 + 自检 + 留痕
  - 已有完整 Logan（真老用户）→ 热升级（BZ170）：不重建层、不碰业务数据
旧式“A-标准层改名为 A-标准层-旧 + 直接放新 A”不再允许绕过 BZ170 升级计划。
权威标准：BZ213-客户端冷启动标准 / BZ170-客户端热升级标准
触发方式：
  1. 对当前 AI 工具说「启动logan版本」
  2. 终端运行：pwsh -File Logan-Activate.ps1（Windows PowerShell 5.1 亦可）
  3. 双击 启动Logan版本.cmd
热升级计划：-LoganRoot <根> -TargetSource <新版包> [-BaseSource <旧A层>] -TargetTag <tag>
明确授权执行：再追加 -ApplyUpgrade
#>

[CmdletBinding()]
param(
    [string]$LoganRoot,
    [string]$TargetSource,
    [string]$BaseSource,
    [string]$TargetTag,
    [string]$BaseTag,
    [switch]$ApplyUpgrade
)

$ErrorActionPreference = "Continue"
$Now = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$PowerShellExe = (Get-Process -Id $PID).Path
if (-not $LoganRoot) {
    $probe = $PSScriptRoot
    while ($probe -and -not (Test-Path -LiteralPath (Join-Path $probe 'A-标准层') -PathType Container)) {
        $parent = Split-Path -Parent $probe
        if (-not $parent -or $parent -eq $probe) { break }
        $probe = $parent
    }
    $LoganRoot = if ($probe -and (Test-Path -LiteralPath (Join-Path $probe 'A-标准层') -PathType Container)) { $probe } else { (Get-Location).Path }
}

function Write-Step {
    param([string]$Msg)
    Write-Host ""
    Write-Host "==> $Msg" -ForegroundColor Cyan
}

Write-Host ""
Write-Host "==============================================" -ForegroundColor Green
Write-Host "  Logan 一键激活" -ForegroundColor Green
Write-Host "==============================================" -ForegroundColor Green

$LoganRoot = [IO.Path]::GetFullPath($LoganRoot)
$runtimeRel = $null
$bindingPath = Join-Path $LoganRoot 'K-事项层\K20-事项注册\实例启动绑定.json'
if (Test-Path -LiteralPath $bindingPath -PathType Leaf) {
    try {
        $binding = Get-Content -LiteralPath $bindingPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $runtimeRel = [string]$binding.roles.runtime_management.content_root
    } catch { }
}
$RuntimeRoot = if (-not [string]::IsNullOrWhiteSpace($runtimeRel)) { [IO.Path]::GetFullPath((Join-Path $LoganRoot ($runtimeRel -replace '/','\'))) } else { $null }
$agentsMd = Join-Path $LoganRoot "AGENTS.md"
$aLayer = Join-Path $LoganRoot "A-标准层"
$oldLayer = Join-Path $LoganRoot "A-标准层-旧"
$manifest = Join-Path $aLayer "版本清单-Manifest.md"
$syncIndex = Join-Path $aLayer "客户端同步索引.md"

# ---- 步骤 0：环境身份判定 ----
Write-Step "步骤 0/4：环境身份判定"

$hasAgents = Test-Path -LiteralPath $agentsMd -PathType Leaf
$hasALayer = Test-Path -LiteralPath $aLayer -PathType Container
$hasVersion = (Test-Path -LiteralPath $manifest -PathType Leaf) -or (Test-Path -LiteralPath $syncIndex -PathType Leaf)
$hasOldLayer = Test-Path -LiteralPath $oldLayer -PathType Container

if ($hasOldLayer) {
    Write-Host "[FAIL] 检测到旧式手动换层备份：$oldLayer" -ForegroundColor Red
    Write-Host "       禁止跳过升级计划直接验收；请使用“升级 Logan”三方事务流程" -ForegroundColor Red
}

$mode = ""

if ($hasALayer -and $hasVersion -and $hasAgents) {
    $mode = "hot-upgrade"
    Write-Host "[判定] 已有完整 Logan 环境（AGENTS.md + A-标准层 + 版本信息齐全）" -ForegroundColor Yellow
    if ($hasOldLayer) {
        Write-Host "  → 检测到旧式手动换层，必须重新执行正式升级计划" -ForegroundColor Red
        exit 1
    } else {
        Write-Host "  → 走 BZ170 升级计划；口令：升级 Logan" -ForegroundColor Yellow
    }
}
elseif ($hasALayer -and $hasVersion) {
    $mode = "cold-start-layer-ready"
    Write-Host "[判定] A 层已就位（含版本信息），但缺 AGENTS.md" -ForegroundColor Yellow
    Write-Host "  → 冷启动续跑：先生成 AGENTS.md，再建层" -ForegroundColor Yellow
}
elseif ($hasALayer -or $hasAgents) {
    Write-Host "[FAIL] 检测到 Logan 特征但缺版本信息（Manifest/同步索引），属未知状态" -ForegroundColor Red
    Write-Host "  先诊断版本基线，禁止直接建层或升级；请核对 A 层来源是否完整" -ForegroundColor Red
    exit 1
}
else {
    $mode = "cold-start"
    Write-Host "[判定] 目标路径无 Logan 环境特征，属全新环境 → 冷启动（BZ213）" -ForegroundColor Yellow
    if (Test-Path -LiteralPath $LoganRoot) {
        $items = Get-ChildItem -LiteralPath $LoganRoot -Force -ErrorAction SilentlyContinue
        if ($items.Count -gt 0) {
            Write-Host "[WARN] 目标路径已存在非空内容，属混装/未知场景，请先确认是否隔离非 Logan 文档" -ForegroundColor Yellow
        }
    }
}

# ---- 步骤 1：建层 / A 层同步 ----
if ($mode -eq "cold-start" -or $mode -eq "cold-start-layer-ready") {
    Write-Step "步骤 1/4：建立其他层骨架（BZ213 MUST-04）"
    if ($mode -eq "cold-start") {
        Write-Host "  [提示] 全新环境需先同步 A 层：git pull origin publish/a-layer，或拷贝 A 层离线包解压" -ForegroundColor DarkGray
    }
    if ($mode -eq "cold-start-layer-ready") {
        Write-Host "  [提示] 请让 AI 从 AGENTS-模板 适配生成根 AGENTS.md（BZ213 MUST-02）" -ForegroundColor DarkGray
    }
    $initScript = Join-Path $aLayer "A30-标准库\BZ167-版本管理标准\BZ167-版本管理标准-客户端更新skill\scripts\Initialize-LoganClientStructure.ps1"
    if (Test-Path -LiteralPath $initScript -PathType Leaf) {
        $out = & $PowerShellExe -NoProfile -File $initScript -LoganRoot $LoganRoot 2>&1
        $out | ForEach-Object { Write-Host "  $_" }
    } else {
        Write-Host "[WARN] 未找到 Initialize-LoganClientStructure.ps1，跳过建层" -ForegroundColor Yellow
    }
} else {
    Write-Step "步骤 1/4：热升级——三方计划（BZ170 MUST-04a~04d）"
    if (-not $TargetSource) {
        Write-Host "  [提示] 未提供新版来源。请让 AI 说“升级 Logan”，先下载/验证正式 Release，再执行升级事务。" -ForegroundColor Yellow
        exit 2
    }
    $upgradeScript = Join-Path $aLayer "A30-标准库\BZ167-版本管理标准\BZ167-版本管理标准-客户端更新skill\scripts\Invoke-LoganClientUpgrade.ps1"
    if (-not (Test-Path -LiteralPath $upgradeScript -PathType Leaf)) {
        Write-Host "[FAIL] 未找到统一升级事务脚本：$upgradeScript" -ForegroundColor Red
        exit 1
    }
    $upgradeArgs = @('-Action', $(if ($ApplyUpgrade) { 'apply' } else { 'plan' }), '-LoganRoot', $LoganRoot, '-TargetSource', $TargetSource, '-Json')
    if ($BaseSource) { $upgradeArgs += @('-BaseSource', $BaseSource) }
    if ($TargetTag) { $upgradeArgs += @('-TargetTag', $TargetTag) }
    if ($BaseTag) { $upgradeArgs += @('-BaseTag', $BaseTag) }
    if ($ApplyUpgrade) { $upgradeArgs += '-ConfirmApply' }
    & $PowerShellExe -NoProfile -ExecutionPolicy Bypass -File $upgradeScript @upgradeArgs
    $upgradeExit = $LASTEXITCODE
    exit $upgradeExit
}

# ---- 步骤 2：一键验收（含旧 C16 快捷方式清理）----
Write-Step "步骤 2/4：一键验收"
$acceptScript = Join-Path $aLayer "A30-标准库\BZ167-版本管理标准\BZ167-版本管理标准-客户端更新skill\scripts\Logan客户端升级后一键验收.ps1"
if (Test-Path -LiteralPath $acceptScript -PathType Leaf) {
    $out = & $PowerShellExe -NoProfile -File $acceptScript -LoganRoot $LoganRoot -NoMail 2>&1
    $out | ForEach-Object { Write-Host "  $_" }
} else {
    Write-Host "[WARN] 未找到验收脚本，跳过验收" -ForegroundColor Yellow
}

# ---- 步骤 3：脚本化自检 ----
Write-Step "步骤 3/4：脚本化自检"
$layers = @("A-标准层","K-事项层")
$missing = @()
foreach ($l in $layers) {
    if (-not (Test-Path -LiteralPath (Join-Path $LoganRoot $l) -PathType Container)) { $missing += $l }
}
if ($missing.Count -eq 0) {
    Write-Host "  [OK] 现行层一级目录完整"
} else {
    Write-Host "  [WARN] 缺失层：$($missing -join ', ')" -ForegroundColor Yellow
}
$legacyLayers = @("T-记忆层","Y-邮件层","V-发布层","U-运行层","Z-临时层","H-会话层","B-标准孵化层","F-基础信息层","Q-输入层","S-输出层") | Where-Object { Test-Path -LiteralPath (Join-Path $LoganRoot $_) -PathType Container }
if ($legacyLayers.Count -gt 0) {
    Write-Host "  [FAIL] 检测到旧架构目录：$($legacyLayers -join ', ')" -ForegroundColor Red
    Write-Host "         未完成旧层迁移，MUST NOT 视为升级完成。请按 Mike 升级指南完成备份、归位和校验后再退役旧层。" -ForegroundColor Red
}
Write-Host "  [OK] PowerShell $($PSVersionTable.PSVersion)"
if (Test-Path -LiteralPath $manifest) {
    Write-Host "  [OK] Manifest 存在"
} else {
    Write-Host "  [WARN] Manifest 缺失" -ForegroundColor Yellow
}
Write-Host "  [提示] 完整 26 项 AI 自检：对当前 AI 工具说 '自检'" -ForegroundColor DarkGray

# ---- 步骤 4：结果留痕 ----
Write-Step "步骤 4/4：结果留痕"
$uDir = if ($RuntimeRoot) { Join-Path $RuntimeRoot "active\记录\激活" } else { $null }
$logFile = if ($uDir) { Join-Path $uDir ("Logan激活记录-" + (Get-Date -Format "yyyyMMdd-HHmmss") + ".md") } else { $null }
try {
    if (-not $uDir) { throw 'runtime_management.content_root 未解析；拒绝回退到 Logan 库外日志目录' }
    if (-not (Test-Path -LiteralPath $uDir)) { New-Item -ItemType Directory -Force -Path $uDir | Out-Null }
    $modeZh = switch ($mode) {
        "cold-start" { "冷启动（BZ213）" }
        "cold-start-layer-ready" { "冷启动续跑（A 层已就位）" }
        "hot-upgrade" { "热升级（BZ170）" }
    }
    $buildZh = if ($mode -eq "hot-upgrade") { "跳过（已有环境热升级）" } else { "已执行 Initialize-LoganClientStructure" }
    $oldLayerZh = if ($hasOldLayer) { '检测到 A-标准层-旧' } else { '无' }
    $log = @"
# Logan 一键激活记录

- 时间：$Now
- LoganRoot：$LoganRoot
- 环境判定：$modeZh
- 旧 A 层备份：$oldLayerZh
- 建层：$buildZh
- 快捷方式：已执行一键验收（旧 C16 快捷方式清理；不再创建模型切换入口）
- 自检：脚本化部分完成，完整 AI 自检待触发
- 口令：启动logan版本
"@
    [IO.File]::WriteAllText($logFile, $log, [Text.UTF8Encoding]::new($true))
    Write-Host "  [OK] 激活记录：$logFile"
} catch {
    Write-Host "  [WARN] 留痕失败：$_" -ForegroundColor Yellow
}

Write-Host ""
Write-Host "==============================================" -ForegroundColor Green
Write-Host "  Logan 激活完成（$modeZh）" -ForegroundColor Green
Write-Host "==============================================" -ForegroundColor Green
Write-Host "  下一步："
Write-Host "  - 完整 AI 自检：对当前 AI 工具说 '自检'"
Write-Host "  - 模型与 Provider：使用当前 AI 工具自身官方配置（Codex 仅示例）"
Write-Host "  - 口令：对当前 AI 工具说「启动logan版本」或双击 启动Logan版本.cmd 可重复激活"
if ($hasOldLayer) {
    Write-Host "  - 旧 A 层备份仍在（A-标准层-旧），确认新版正常后请归档或删除"
}
