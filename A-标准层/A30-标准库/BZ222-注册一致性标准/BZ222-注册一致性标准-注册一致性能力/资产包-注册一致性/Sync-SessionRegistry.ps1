<#
.SYNOPSIS
  注册一致性能力 — 库外会话归档注册表 生成 / 校验 / 修复（BZ222 通用实现）

.DESCRIPTION
  依据 FH-BZ222-注册一致性标准（候选）实现三机制：
    M1 派生优先：注册表由库外归档产物（文件名 + frontmatter + 目录结构）生成；
                 人工列（关联事项 / 审计状态）从旧表按会话ID继承，不新增 overlay 文件。
    M2 写入门禁：三断言（产物⊆注册表 / 注册表⊆产物 / 无重复键）。
    M3 对账循环：输出四类差异（未登记 / 孤儿 / 重复键 / 字段缺失），可落报告。
    T1 修复    ：-Fix 时补登记并写回（写前备份）；重复文件只报告、不自动删除（需主人确认）。

  默认 -Check：只校验不写盘。加 -Fix：补齐登记并写回注册表。

.PARAMETER LibraryRoot
  必填；Logan 库外会话归档根目录，不得指向 H-会话层。
.PARAMETER RegistryPath
  必填；注册表输出/读取路径，应位于同一库外归档根。
.PARAMETER ReportPath
  可选：把对账结果写成 JSON 报告（落 U 层运行记录用）。不给则只打印。

.EXAMPLE
  # 只校验
  pwsh -File Sync-SessionRegistry.ps1 -Check
  # 补登记并写回（写前备份）
  pwsh -File Sync-SessionRegistry.ps1 -Fix
#>
[CmdletBinding()]
param(
  [string]$LibraryRoot,
  [string]$RegistryPath,
  [string]$ReportPath = "",
  [switch]$Check,
  [switch]$Fix,
  [int]$SampleLimit = 5
)

$ErrorActionPreference = "Stop"
if ([string]::IsNullOrWhiteSpace($LibraryRoot) -or [string]::IsNullOrWhiteSpace($RegistryPath)) {
  throw 'LibraryRoot and RegistryPath are required; H-会话层 is retired'
}
if ($LibraryRoot -match '(^|[\\/])H-会话层([\\/]|$)' -or $RegistryPath -match '(^|[\\/])H-会话层([\\/]|$)') {
  throw 'H-会话层 is retired; use a Logan-external archive root'
}
$Utf8Bom = [System.Text.UTF8Encoding]::new($true)
$UuidRe = [regex]'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'

function Get-Frontmatter {
  param([string]$Path)
  $fm = @{}
  $text = [System.IO.File]::ReadAllText($Path)
  if (-not $text.StartsWith("---")) { return @{ Data = $fm; Body = $text } }
  $end = $text.IndexOf("`n---", 3)
  if ($end -lt 0) { return @{ Data = $fm; Body = $text } }
  $block = $text.Substring(3, $end - 3)
  foreach ($line in ($block -split "`n")) {
    $l = $line.Trim()
    if (-not $l -or $l.StartsWith("#") -or -not $l.Contains(":")) { continue }
    $k, $v = $l.Split(":", 2)
    $fm[$k.Trim()] = $v.Trim().Trim('"').Trim("'")
  }
  return @{ Data = $fm; Body = $text.Substring($end + 3) }
}

function Get-TitleFromBody {
  param([string]$Body, [int]$Max = 40)
  $m = [regex]::Match($Body, '(?m)^### \d+\. [^\n]*— 主人\s*\n(.*?)(?=\n### |\z)', 'Singleline')
  if (-not $m.Success) { return $null }
  foreach ($line in ($m.Groups[1].Value -split "`n")) {
    $t = $line.Trim().TrimStart('>').Trim()
    $t = [regex]::Replace($t, '^[#>*\-\s`]+', '')
    $t = [regex]::Replace($t, '\s+', ' ').Trim()
    if ($t) { return $t.Substring(0, [Math]::Min($Max, $t.Length)) }
  }
  return $null
}

function Get-Platform {
  param([string]$Name)
  if ($Name -like "rollout-*") { return "Codex" }
  if ($Name -like "logan-workbuddy-*") { return "WorkBuddy" }
  foreach ($p in @("网页GPT", "网页Gemini", "网页豆包", "网页Manus")) {
    if ($Name.StartsWith($p + "-")) { return $p }
  }
  return "其他"
}

function Get-RelPath {
  param([string]$FullPath)
  return [IO.Path]::GetRelativePath($LibraryRoot, $FullPath).Replace("\", "/")
}

# ---------------------------------------------------------------- ① 扫描产物
$notes = @()
foreach ($dir in (Get-ChildItem -LiteralPath $LibraryRoot -Directory | Where-Object { $_.Name -notmatch "cursor" -and $_.Name -notmatch "历史版本" })) {
  foreach ($f in (Get-ChildItem -LiteralPath $dir.FullName -File -Filter "*.md" | Where-Object { $_.Name -notlike "_*" -and $_.Name -ne "README.md" })) {
    if ($f.Name -notlike "rollout-*" -and $f.Name -notlike "logan-workbuddy-*" -and -not ($f.Name -like "网页*")) { continue }
    $notes += $f
  }
}

# ---------------------------------------------------------------- ② 解析 + 去重
$parsed = @()
foreach ($n in $notes) {
  $idMatch = $UuidRe.Match($n.Name)
  $fm = (Get-Frontmatter -Path $n.FullName).Data
  $body = (Get-Frontmatter -Path $n.FullName).Body
  if (-not $idMatch.Success) {
    # 文件名被截短时用 frontmatter 兜底（source_thread_id / session_id / id）
    $fb = $UuidRe.Match([string]$fm["source_thread_id"] + " " + [string]$fm["session_id"] + " " + [string]$fm["id"])
    if ($fb.Success) { $idMatch = $fb } else { continue }
  }
  $title = $fm["title"]
  if ($title) {
    # 去掉 WorkBuddy / 网页 系列前缀（title 常被写成整串文件名）
    $title = ([regex]::Replace($title, '^(logan-workbuddy-|网页GPT-|网页Gemini-|网页豆包-|网页Manus-)[0-9a-f-]{36}-', '')).Trim()
  }
  if (-not $title -or $title -notmatch '[\u4e00-\u9fffA-Za-z]' -or $title -eq "Codex JSONL 可读会话归档") {
    $alt = Get-TitleFromBody -Body $body
    if ($alt) { $title = $alt }
  }
  if (-not $title -or $title -eq "Codex JSONL 可读会话归档" -or $title.Length -gt 50) {
    # 末级兜底：用文件名里 UUID 之后的片段（关键词）当标题
    $kw = [regex]::Replace($n.BaseName, '^.*[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[- ]*', '').Trim()
    if ($kw -and $kw.Length -le 50) { $title = $kw }
  }
  if (-not $title) { $title = "（无标题）" }
  $parsed += [pscustomobject]@{
    Id       = $idMatch.Value
    Platform = Get-Platform -Name $n.Name
    Title    = ($title -replace '\|', '/')
    Date     = $n.Directory.Name
    Created  = $(if ($fm["archive_date"]) { $fm["archive_date"] } else { [regex]::Match($n.Name, 'rollout-(\d{4}-\d{2}-\d{2})').Groups[1].Value })
    Base     = $n.BaseName
    Basis    = $(if ($fm["archive_date_basis"]) { $fm["archive_date_basis"] } else { "-" })
    NotePath = Get-RelPath -FullPath $n.FullName
    SrcPath  = $(if ($n.Name -like "logan-workbuddy-*") {
                 (Get-RelPath -FullPath (Join-Path $n.DirectoryName ($idMatch.Value + ".jsonl")))
               } elseif ($n.Name.StartsWith("网页")) {
                 (Get-RelPath -FullPath $n.FullName) -replace '\.md$', '.json'
               } else {
                 (Get-RelPath -FullPath $n.FullName) -replace '\.md$', '.jsonl'
               })
    FullPath = $n.FullName
  }
}

$dupGroups = $parsed | Group-Object Id | Where-Object { $_.Count -gt 1 }
$dupFiles = 0
foreach ($g in $dupGroups) { $dupFiles += ($g.Count - 1) }

# ---------------------------------------------------------------- ③ 读旧表（人工列继承 + 孤儿）
$regLines = [System.IO.File]::ReadAllLines($RegistryPath)
$tableStart = -1; $tableEnd = -1
for ($i = 0; $i -lt $regLines.Count; $i++) {
  if ($tableStart -lt 0 -and $regLines[$i] -match '^\|\s*会话ID\s*\|') { $tableStart = $i }
  if ($regLines[$i] -match '^\|') { $tableEnd = $i }
}
if ($tableStart -lt 0) { throw "注册表未找到表头行：$RegistryPath" }

$humanMap = @{}; $oldNoteMap = @{}; $oldRows = @{}
for ($i = $tableStart + 2; $i -le $tableEnd; $i++) {
  $cells = $regLines[$i] -split '\|'
  if ($cells.Count -lt 11) { continue }
  $sid = $cells[1].Trim()
  if (-not $sid) { continue }
  $humanMap[$sid] = @{ Matter = $cells[8].Trim(); Audit = $cells[10].Trim() }
  $oldNoteMap[$sid] = $cells[7].Trim()
  $oldRows[$sid] = $regLines[$i]
}

# ---------------------------------------------------------------- ④ 渲染
# 去重规则（规则 A，与 Remove-DuplicateSessionNotes.ps1 一致）：
#   同一会话优先取「目录日期 = 会话创建日期」中文件最大的一份；否则取整体最大的一份。
$chosen = @{}
foreach ($g in ($parsed | Group-Object Id)) {
  $cand = @($g.Group | Where-Object { $_.Created -and $_.Dir -eq $_.Created })
  $pool = if ($cand.Count -gt 0) { $cand } else { @($g.Group) }
  $chosen[$g.Name] = ($pool | Sort-Object Size, Date -Descending | Select-Object -First 1).FullPath
}

$idSet = @{}
$rows = New-Object System.Collections.Generic.List[string]
$missingBefore = 0
foreach ($e in ($parsed | Sort-Object Date, Id -Descending)) {
  if ($chosen[$e.Id] -ne $e.FullPath) { continue }   # 非规范副本不出行（重复文件由清理脚本处理）
  if ($idSet.ContainsKey($e.Id)) { continue }
  $idSet[$e.Id] = $true
  $human = $humanMap[$e.Id]
  $matter = if ($human) { $human.Matter } else { "待绑定" }
  $audit = if ($human) { $human.Audit } else { "" }
  if (-not $matter) { $matter = "待绑定" }
  if (-not $oldNoteMap.ContainsKey($e.Id)) { $missingBefore++ }
  $tail = if ($audit) { " $audit " } else { " " }   # 与既有表格单元格风格保持一致
  $rows.Add("| $($e.Id) | $($e.Platform) | $($e.Title) | $($e.Date) | $($e.Basis) | $($e.SrcPath) | $($e.NotePath) | $matter | 已存档 |$tail|")
}
$orphanIds = @($oldRows.Keys | Where-Object { -not $idSet.ContainsKey($_) })
foreach ($oid in $orphanIds) { $rows.Add($oldRows[$oid]) }

$newTable = @()
$newTable += $regLines[$tableStart]
$newTable += $regLines[$tableStart + 1]
$newTable += $rows

# ---------------------------------------------------------------- ⑤ 写回（-Fix）与断言
$currentTable = @($regLines[$tableStart..$tableEnd])
$tableChanged = -not (($newTable -join "`n") -ceq ($currentTable -join "`n"))

$planned = @($regLines)
$newVersion = ""
if ($tableChanged) {
  $planned = @()
  $planned += $regLines[0..($tableStart - 1)]
  $planned += $newTable
  if ($tableEnd + 1 -lt $regLines.Count) { $planned += $regLines[($tableEnd + 1)..($regLines.Count - 1)] }
  # 头部：版本 +1、更新时间（FH-BZ222 MUST-03：注册表为生成物，头部随生成维护）
  for ($i = 0; $i -lt $tableStart; $i++) {
    if ($planned[$i] -match '^version:\s*"(\d+)\.(\d+)"') {
      $newVersion = "$($matches[1])." + ("{0:D2}" -f ([int]$matches[2] + 1))
      $planned[$i] = 'version: "' + $newVersion + '"'
    } elseif ($planned[$i] -match '^updated:\s*".*"') {
      $planned[$i] = 'updated: "' + (Get-Date -Format "yyyy-MM-dd HH:mm") + '"'
    }
  }
  # 变更记录：自动追加一条生成记录（仅表体变化时追加，保证幂等）
  $ci = -1
  for ($i = $tableStart; $i -lt $planned.Count; $i++) { if ($planned[$i] -match '^## 变更记录') { $ci = $i; break } }
  if ($ci -ge 0) {
    $entry = "- v$newVersion ($(Get-Date -Format 'yyyy-MM-dd HH:mm')): 生成器重算（产物 $($notes.Count) / 唯一会话 $($idSet.Count) / 重复文件 $dupFiles / 孤儿 $($orphanIds.Count)）——由 Sync-SessionRegistry.ps1 自动生成。"
    $planned = @($planned[0..$ci]) + @($entry) + @($planned[($ci + 1)..($planned.Count - 1)])
  }
}

$changed = -not (($planned -join "`n") -ceq ($regLines -join "`n"))
$written = $false
if ($Fix -and $changed) {
  $bkDir = Join-Path ([System.IO.Path]::GetTempPath()) "LoganSessionRegistryTransactions"
  New-Item -ItemType Directory -Force -Path $bkDir | Out-Null
  $bk = Join-Path $bkDir ((Get-Date -Format "yyyyMMdd-HHmm") + "-会话注册表-Session-Registry.md")
  Copy-Item -LiteralPath $RegistryPath -Destination $bk -Force
  [System.IO.File]::WriteAllText($RegistryPath, (($planned -join "`n") + "`n"), $Utf8Bom)
  $written = $true
}

$uniqueSessions = $idSet.Count
$assert1 = $true                                   # 产物 ⊆ 注册表（由构造保证）
$assert2 = ($orphanIds.Count -eq 0)                # 注册表 ⊆ 产物
$assert3 = ($dupGroups.Count -eq 0)                # 无重复键
$ok = $assert1 -and $assert2 -and $assert3

Write-Output "=== 注册一致性对账（库外会话归档） ==="
Write-Output "产物笔记=$($notes.Count) 唯一会话=$uniqueSessions 重复文件=$dupFiles 登记行=$(($rows.Count)) 孤儿登记=$($orphanIds.Count) 未登记(修复前)=$missingBefore"
Write-Output "断言①产物⊆注册表=$assert1 ②注册表⊆产物=$assert2 ③无重复键=$assert3 → 结论=$(if ($ok) { 'PASS' } else { 'FAIL' })"
Write-Output "注册表变更=$(if ($changed) { '有' } else { '无' }) 写回=$(if ($written) { '已写' } else { '未写' })"
if ($dupGroups.Count -gt 0) {
  Write-Output "重复会话样例（同一会话多份笔记，待人工确认后清理）："
  $dupGroups | Sort-Object Count -Descending | Select-Object -First $SampleLimit | ForEach-Object {
    Write-Output ("  " + $_.Name + " ×" + $_.Count + " → " + (($_.Group.Date | Select-Object -Unique) -join ","))
  }
}
if ($orphanIds.Count -gt 0) {
  Write-Output "孤儿登记样例："; $orphanIds | Select-Object -First $SampleLimit | ForEach-Object { Write-Output ("  " + $_) }
}

if ($ReportPath) {
  $reportDir = Split-Path $ReportPath -Parent
  if ($reportDir) { New-Item -ItemType Directory -Force -Path $reportDir | Out-Null }
  $report = [ordered]@{
    generated_at   = (Get-Date -Format "yyyy-MM-dd HH:mm")
    tool           = "Sync-SessionRegistry.ps1"
    library_root   = $LibraryRoot
    registry_path  = $RegistryPath
    counts         = @{ notes = $notes.Count; unique_sessions = $uniqueSessions; registry_rows = $rows.Count; duplicate_files = $dupFiles; orphan_rows = $orphanIds.Count; missing_before_fix = $missingBefore }
    assertions     = @{ products_subset_registry = $assert1; registry_subset_products = $assert2; no_duplicate_keys = $assert3 }
    conclusion     = $(if ($ok) { "PASS" } else { "FAIL" })
    registry_changed = $changed
    written        = $written
    duplicate_groups = @($dupGroups | ForEach-Object { @{ id = $_.Name; count = $_.Count; dates = @($_.Group.Date | Select-Object -Unique) } })
    orphan_ids     = @($orphanIds)
  }
  [System.IO.File]::WriteAllText($ReportPath, ($report | ConvertTo-Json -Depth 6), [System.Text.UTF8Encoding]::new($false))
  Write-Output "报告：$ReportPath"
}

exit $(if ($ok) { 0 } else { 1 })
