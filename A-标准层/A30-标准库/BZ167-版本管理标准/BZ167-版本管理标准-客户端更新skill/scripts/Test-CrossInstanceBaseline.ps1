[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$ReferenceCsv,
    [Parameter(Mandatory)][string]$CandidateCsv,
    [string]$ReferenceVersionColumn = 'version',
    [string]$CandidateVersionColumn = 'version',
    [string]$ReferenceHashColumn = 'sha256',
    [string]$CandidateHashColumn = 'sha256',
    [string]$OutputPath,
    [switch]$FailOnMismatch
)

$ErrorActionPreference = 'Stop'

function Read-Baseline {
    param(
        [string]$Path,
        [string]$VersionColumn,
        [string]$HashColumn,
        [string]$Side
    )
    $rows = @(Import-Csv -LiteralPath $Path)
    $map = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::OrdinalIgnoreCase)
    $issues = [Collections.Generic.List[object]]::new()
    foreach ($row in $rows) {
        if (-not $row.relative_path) {
            $issues.Add([pscustomobject]@{side=$Side;code='missing_path';path='';details='relative_path is empty'})
            continue
        }
        $path = ([string]$row.relative_path).Trim().Replace('\','/')
        if ($map.ContainsKey($path)) {
            $issues.Add([pscustomobject]@{side=$Side;code='duplicate_path';path=$path;details='duplicate relative_path'})
            continue
        }
        $version = if ($row.PSObject.Properties.Name -contains $VersionColumn) { ([string]$row.$VersionColumn).Trim() } else { '' }
        $hash = if ($row.PSObject.Properties.Name -contains $HashColumn) { ([string]$row.$HashColumn).Trim().ToLowerInvariant() } else { '' }
        if ($hash -and $hash -notmatch '^[0-9a-f]{64}$') {
            $issues.Add([pscustomobject]@{side=$Side;code='invalid_hash';path=$path;details=$hash})
        }
        $map[$path] = [pscustomobject]@{path=$path;version=$version;sha256=$hash}
    }
    return [pscustomobject]@{rows=$map;issues=$issues;count=$rows.Count}
}

$reference = Read-Baseline $ReferenceCsv $ReferenceVersionColumn $ReferenceHashColumn 'reference'
$candidate = Read-Baseline $CandidateCsv $CandidateVersionColumn $CandidateHashColumn 'candidate'
$details = [Collections.Generic.List[object]]::new()

foreach ($issue in @($reference.issues) + @($candidate.issues)) { $details.Add($issue) }

$keys = @($reference.rows.Keys) + @($candidate.rows.Keys | Where-Object { -not $reference.rows.ContainsKey($_) })
foreach ($path in ($keys | Sort-Object -Unique)) {
    $hasReference = $reference.rows.ContainsKey($path)
    $hasCandidate = $candidate.rows.ContainsKey($path)
    if ($hasReference -and -not $hasCandidate) {
        $details.Add([pscustomobject]@{code='reference_only';path=$path;reference_version=$reference.rows[$path].version;candidate_version='';reference_sha256=$reference.rows[$path].sha256;candidate_sha256=''})
        continue
    }
    if (-not $hasReference -and $hasCandidate) {
        $details.Add([pscustomobject]@{code='candidate_only';path=$path;reference_version='';candidate_version=$candidate.rows[$path].version;reference_sha256='';candidate_sha256=$candidate.rows[$path].sha256})
        continue
    }
    $r = $reference.rows[$path]
    $c = $candidate.rows[$path]
    if ([string]::IsNullOrWhiteSpace($r.version) -or [string]::IsNullOrWhiteSpace($c.version)) {
        $code = 'missing_version'
    } elseif ($r.version -eq $c.version -and $r.sha256 -eq $c.sha256) {
        $code = 'identical'
    } elseif ($r.version -eq $c.version) {
        $code = 'same_version_hash_mismatch'
    } elseif ($r.sha256 -eq $c.sha256) {
        $code = 'version_metadata_mismatch'
    } else {
        $code = 'version_and_content_changed'
    }
    $details.Add([pscustomobject]@{code=$code;path=$path;reference_version=$r.version;candidate_version=$c.version;reference_sha256=$r.sha256;candidate_sha256=$c.sha256})
}

$summary = [ordered]@{
    status = if (@($details | Where-Object code -eq 'same_version_hash_mismatch').Count -gt 0) { 'blocked' } else { 'pass' }
    checked_at = Get-Date -Format 'yyyy-MM-ddTHH:mm:ss'
    reference_csv = [IO.Path]::GetFullPath($ReferenceCsv)
    candidate_csv = [IO.Path]::GetFullPath($CandidateCsv)
    reference_rows = $reference.count
    candidate_rows = $candidate.count
    identical = @($details | Where-Object code -eq 'identical').Count
    same_version_hash_mismatch = @($details | Where-Object code -eq 'same_version_hash_mismatch').Count
    version_metadata_mismatch = @($details | Where-Object code -eq 'version_metadata_mismatch').Count
    version_and_content_changed = @($details | Where-Object code -eq 'version_and_content_changed').Count
    reference_only = @($details | Where-Object code -eq 'reference_only').Count
    candidate_only = @($details | Where-Object code -eq 'candidate_only').Count
    missing_version = @($details | Where-Object code -eq 'missing_version').Count
    invalid_or_duplicate = @($details | Where-Object code -in @('missing_path','duplicate_path','invalid_hash')).Count
    details = @($details)
}

$json = $summary | ConvertTo-Json -Depth 8
if ($OutputPath) {
    [IO.File]::WriteAllText($OutputPath, $json, [Text.UTF8Encoding]::new($false))
}
$json
if ($FailOnMismatch -and $summary.same_version_hash_mismatch -gt 0) { exit 2 }
exit 0
