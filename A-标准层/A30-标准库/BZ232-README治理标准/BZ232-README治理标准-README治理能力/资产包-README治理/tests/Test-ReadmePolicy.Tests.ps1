[CmdletBinding()]
param(
    [string]$Root
)

$ErrorActionPreference = 'Stop'
$policy = Join-Path $PSScriptRoot '..\scripts\Test-ReadmePolicy.ps1'
if (-not $Root) {
    $Root = Join-Path ([IO.Path]::GetTempPath()) ('bz232-readme-tests-' + [guid]::NewGuid().ToString('N'))
}
New-Item -ItemType Directory -Force -Path $Root | Out-Null
$a = Join-Path $Root 'A-标准层\A10-标准导航'
$k = Join-Path $Root 'K-事项层'
$scripts = Join-Path $k 'scripts'
$tests = Join-Path $k 'tests'
$snapshot = Join-Path $k '事务快照'
$newDir = Join-Path $k 'NewDir'
$runtimeDir = Join-Path $k 'RuntimeDir'
foreach ($dir in @($a, $scripts, $tests, $snapshot, $newDir, $runtimeDir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }

$utf8Bom = [Text.UTF8Encoding]::new($true)
$utf8 = [Text.UTF8Encoding]::new($false)
function Write-TestFile {
    param([string]$Path, [string]$Text, [datetime]$Mtime, [bool]$Bom = $true)
    [IO.File]::WriteAllText($Path, $Text, $(if ($Bom) { $utf8Bom } else { $utf8 }))
    (Get-Item -LiteralPath $Path).LastWriteTime = $Mtime
}

$old = [datetime]'2026-01-01T00:00:00'
$new = (Get-Date).AddMinutes(1)
Write-TestFile -Path (Join-Path $a 'README.md') -Mtime $new -Text @'
---
readme_exception: "approved"
status: "current"
---

# Approved
'@
Write-TestFile -Path (Join-Path $k 'README.md') -Mtime $old -Text @'
---
status: "legacy-readme"
---

# Legacy
'@
Write-TestFile -Path (Join-Path $k 'README-部署说明.md') -Mtime $new -Text @'
---
status: "current"
---

# Variant
'@
Write-TestFile -Path (Join-Path $newDir 'README.md') -Mtime $new -Text '# Violation'
Write-TestFile -Path (Join-Path $snapshot 'README.md') -Mtime $new -Text '# Excluded'
Write-TestFile -Path (Join-Path $scripts 'Create-Readme.ps1') -Mtime $new -Text "New-Item -Path 'README.md' -ItemType File -Force"
Write-TestFile -Path (Join-Path $tests 'Fixture.ps1') -Mtime $new -Text "# README-POLICY-TEST`nNew-Item -Path 'README.md' -ItemType File -Force"
Write-TestFile -Path (Join-Path $scripts 'External-Release.ps1') -Mtime $new -Text "# README-POLICY-EXTERNAL`n@('README.md') | ForEach-Object { New-Item -Path `$_ -ItemType File -Force }"
Write-TestFile -Path (Join-Path $scripts 'Retired-Creator.ps1') -Mtime $new -Text "# README-POLICY-RETIRED`nNew-Item -Path 'README.md' -ItemType File -Force"

$registryPath = Join-Path $Root 'README例外注册表.json'
$registry = [ordered]@{
    schema_version = '1.0'
    standard = 'BZ232'
    entries = @(
        [ordered]@{
            id = 'A10'
            path_glob = 'A-标准层/A10-标准导航/README.md'
            kind = 'external-human-deliverable'
            owner = 'test'
            purpose = 'test'
            evidence = 'test'
            review_due = '2099-01-01'
            status = 'approved'
        }
    )
}
[IO.File]::WriteAllText($registryPath, ($registry | ConvertTo-Json -Depth 8), $utf8)

function Invoke-Policy {
    param([string[]]$ExtraArgs = @())
    $raw = & $policy -Root $Root -ExceptionRegistryPath $registryPath -ScanCreators -Json -NoExit @ExtraArgs
    return (($raw | ForEach-Object { $_.ToString() }) -join "`n") | ConvertFrom-Json
}

$base = Invoke-Policy
$checks = [ordered]@{
    approved_pass = (@($base.results | Where-Object { $_.path -eq 'A-标准层/A10-标准导航/README.md' -and $_.classification -eq 'PASS' }).Count -eq 1)
    legacy = (@($base.results | Where-Object { $_.path -eq 'K-事项层/README.md' -and $_.classification -eq 'LEGACY' }).Count -eq 1)
    variant = (@($base.results | Where-Object { $_.path -eq 'K-事项层/README-部署说明.md' -and $_.classification -eq 'VARIANT' }).Count -eq 1)
    violation = (@($base.results | Where-Object { $_.path -eq 'K-事项层/NewDir/README.md' -and $_.classification -eq 'VIOLATION' }).Count -eq 1)
    snapshot_excluded = (@($base.results | Where-Object { $_.path -like '*事务快照*' }).Count -eq 0)
    creator = (@($base.creator_findings | Where-Object { $_.classification -eq 'CREATOR' -and $_.path -eq 'K-事项层/scripts/Create-Readme.ps1' }).Count -eq 1)
    test_fixture = (@($base.creator_findings | Where-Object { $_.classification -eq 'TEST' -and $_.path -eq 'K-事项层/tests/Fixture.ps1' }).Count -eq 1)
    external_exception = (@($base.creator_findings | Where-Object { $_.classification -eq 'EXTERNAL' -and $_.path -eq 'K-事项层/scripts/External-Release.ps1' }).Count -eq 1)
    retired_creator = (@($base.creator_findings | Where-Object { $_.classification -eq 'RETIRED' -and $_.path -eq 'K-事项层/scripts/Retired-Creator.ps1' }).Count -eq 1)
}

$baselinePath = Join-Path $Root 'readme-baseline.json'
& $policy -Root $Root -ExceptionRegistryPath $registryPath -WriteBaselinePath $baselinePath -Json -NoExit | Out-Null
Write-TestFile -Path (Join-Path $runtimeDir 'README.md') -Mtime $new -Text '# Runtime created'
$after = & $policy -Root $Root -ExceptionRegistryPath $registryPath -BaselinePath $baselinePath -Json -NoExit |
    ForEach-Object { $_.ToString() } | Out-String | ConvertFrom-Json
$checks.runtime_added = ($after.runtime_added -ge 1 -and @($after.runtime_added_findings | Where-Object { $_.path -eq 'K-事项层/RuntimeDir/README.md' }).Count -eq 1)

$failed = @($checks.GetEnumerator() | Where-Object { -not $_.Value })
$output = [ordered]@{
    status = if ($failed.Count -eq 0) { 'pass' } else { 'fail' }
    root = $Root
    passed = $checks.Count - $failed.Count
    total = $checks.Count
    checks = $checks
}
$output | ConvertTo-Json -Depth 8
if ($failed.Count -gt 0) { exit 1 }
exit 0
