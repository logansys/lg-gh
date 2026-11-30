<#
.SYNOPSIS
  重复会话笔记清理（FH-BZ222 T1 / FH-NL124）——规则 A：保留「创建日目录 + 文件最大」的那份

.DESCRIPTION
  同一会话（同一 thread_id）在库外归档出现多份笔记时：
    · 保留：目录日期 = 会话创建日期，且文件最大的那份（内容最全、落点合规）
    · 迁移：其余副本（笔记 MD + 同名 JSONL 成对）移入指定的库外隔离目录，保留原相对路径（可回滚）
  默认 -DryRun：只出清单不移动；-Apply 才真正移动，并在目标目录写 MANIFEST。

.EXAMPLE
  pwsh -File Remove-DuplicateSessionNotes.ps1 -DryRun
  pwsh -File Remove-DuplicateSessionNotes.ps1 -Apply
#>
[CmdletBinding()]
param(
  [string]$LibraryRoot,
  [string]$RecycleRoot,
  [string]$BatchName = "",
  [switch]$DryRun,
  [switch]$Apply,
  [int]$SampleLimit = 10
)

$ErrorActionPreference = "Stop"
if ([string]::IsNullOrWhiteSpace($LibraryRoot) -or [string]::IsNullOrWhiteSpace($RecycleRoot)) {
  throw 'LibraryRoot and RecycleRoot are required; H-会话层 is retired'
}
if ($LibraryRoot -match '(^|[\\/])H-会话层([\\/]|$)' -or $RecycleRoot -match '(^|[\\/])H-会话层([\\/]|$)') {
  throw 'H-会话层 is retired; use Logan-external archive and quarantine roots'
}
$Utf8Bom = [System.Text.UTF8Encoding]::new($true)
$UuidRe = [regex]'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
if (-not $BatchName) { $BatchName = "重复笔记清理-" + (Get-Date -Format "yyyyMMdd") }
$recycleDir = Join-Path $RecycleRoot $BatchName

# 收集候选笔记
$notes = @()
foreach ($dir in (Get-ChildItem -LiteralPath $LibraryRoot -Directory | Where-Object { $_.Name -notmatch "cursor" -and $_.Name -notmatch "历史版本" })) {
  foreach ($f in (Get-ChildItem -LiteralPath $dir.FullName -File -Filter "*.md" | Where-Object { $_.Name -like "rollout-*" -or $_.Name -like "网页*" })) {
    $m = $UuidRe.Match($f.Name)
    if (-not $m.Success) {
      # 文件名被截短时用 frontmatter 兜底（source_thread_id / session_id / id）
      $head = [System.IO.File]::ReadAllText($f.FullName)
      $m = $UuidRe.Match($head.Substring(0, [Math]::Min(1200, $head.Length)))
      if (-not $m.Success) { continue }
    }
    $created = [regex]::Match($f.Name, 'rollout-(\d{4}-\d{2}-\d{2})').Groups[1].Value
    $notes += [pscustomobject]@{
      Id = $m.Value; Dir = $dir.Name; Created = $created; Size = $f.Length
      MdPath = $f.FullName; Base = $f.BaseName
    }
  }
}

$groups = $notes | Group-Object Id | Where-Object { $_.Count -gt 1 }
$plan = @()
foreach ($g in $groups) {
  $cand = @($g.Group | Where-Object { $_.Dir -eq $_.Created })
  $pool = if ($cand.Count -gt 0) { $cand } else { @($g.Group) }
  $keep = $pool | Sort-Object Size, Dir -Descending | Select-Object -First 1
  foreach ($f in $g.Group) {
    if ($f.MdPath -eq $keep.MdPath) { continue }
    $relMd = $f.MdPath.Substring($LibraryRoot.Length).TrimStart("\")
    $srcJsonl = [System.IO.Path]::ChangeExtension($f.MdPath, ".jsonl")
    $relJsonl = $relMd -replace '\.md$', '.jsonl'
    $plan += [pscustomobject]@{
      Id = $f.Id; Keep = $keep.MdPath; MoveMd = $f.MdPath; MoveJsonl = $(if (Test-Path -LiteralPath $srcJsonl) { $srcJsonl } else { "" })
      RelMd = $relMd; RelJsonl = $relJsonl; Dir = $f.Dir; Size = $f.Size
    }
  }
}

$moveMdCount = @($plan).Count
$moveJsonlCount = @($plan | Where-Object { $_.MoveJsonl }).Count
$moveBytes = ($plan | Measure-Object -Property Size -Sum).Sum

Write-Output "=== 重复会话笔记清理（规则 A：创建日目录 + 最大文件） ==="
Write-Output "重复会话组=$($groups.Count) 待迁移笔记=$moveMdCount 待迁移同名JSONL=$moveJsonlCount 迁移体积=$([Math]::Round($moveBytes/1MB,1)) MB"
Write-Output "模式=$(if ($Apply) { 'APPLY' } else { 'DRY-RUN' }) 回收目标=$recycleDir"
Write-Output "--- 抽样（前 $SampleLimit 条） ---"
$plan | Select-Object -First $SampleLimit | ForEach-Object {
  Write-Output ("  迁 " + $_.Dir + "/" + [System.IO.Path]::GetFileName($_.MoveMd) + "  [" + [Math]::Round($_.Size/1KB) + "KB]")
  Write-Output ("     保留 " + $_.Keep.Substring($LibraryRoot.Length).TrimStart("\"))
}

if ($Apply -and $moveMdCount -gt 0) {
  New-Item -ItemType Directory -Force -Path $recycleDir | Out-Null
  $manifest = New-Object System.Collections.Generic.List[string]
  $manifest.Add("# 重复笔记清理迁移清单（规则 A）")
  $manifest.Add("# 批次: $BatchName  执行时间: " + (Get-Date -Format "yyyy-MM-dd HH:mm"))
  $manifest.Add("# 规则: 同一会话保留「目录日期=会话创建日期且文件最大」的那份；其余成对迁移（笔记+同名JSONL）")
  $manifest.Add("")
  foreach ($p in $plan) {
    foreach ($pair in @(@{ src = $p.MoveMd; rel = $p.RelMd }, @{ src = $p.MoveJsonl; rel = $p.RelJsonl })) {
      if (-not $pair.src) { continue }
      $dest = Join-Path $recycleDir $pair.rel
      $destDir = Split-Path $dest -Parent
      New-Item -ItemType Directory -Force -Path $destDir | Out-Null
      [System.IO.File]::Move($pair.src, $dest)
      $manifest.Add($pair.rel)
    }
  }
  [System.IO.File]::WriteAllText((Join-Path $recycleDir "迁移清单-MANIFEST.md"), (($manifest -join "`n") + "`n"), $Utf8Bom)
  Write-Output "已迁移 $moveMdCount 份笔记 + $moveJsonlCount 份 JSONL → $recycleDir"
  Write-Output "迁移清单: " + (Join-Path $recycleDir "迁移清单-MANIFEST.md")
}
elseif ($DryRun -or -not $Apply) {
  Write-Output "（DRY-RUN：未移动任何文件；确认后加 -Apply 执行）"
}

exit 0
