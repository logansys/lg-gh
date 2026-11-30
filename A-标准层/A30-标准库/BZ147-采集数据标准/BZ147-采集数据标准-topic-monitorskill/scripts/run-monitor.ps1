# Logan Topic Monitor v2.3
param([switch]$DryRun, [string]$Topic, [string]$ConfigPath, [string]$Root)
$ErrorActionPreference = "Continue"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
function Resolve-LoganRoot([string]$Candidate) {
    if (-not $Candidate) { $Candidate = $scriptDir }
    $current = [IO.Path]::GetFullPath($Candidate)
    while ($current) {
        if ((Test-Path -LiteralPath (Join-Path $current 'AGENTS.md')) -and
            (Test-Path -LiteralPath (Join-Path $current 'A-标准层') -PathType Container) -and
            (Test-Path -LiteralPath (Join-Path $current 'K-事项层') -PathType Container)) {
            return $current
        }
        $parent = Split-Path -Parent $current
        if (-not $parent -or $parent -eq $current) { break }
        $current = $parent
    }
    return $null
}

$loganRoot = Resolve-LoganRoot($Root)
if (-not $loganRoot -and $env:LOGAN_ROOT) { $loganRoot = Resolve-LoganRoot($env:LOGAN_ROOT) }
if (-not $loganRoot) { Write-Host "[FATAL] Logan root not found; pass -Root explicitly"; exit 1 }

$cfgFile = if ($ConfigPath) { $ConfigPath } else { Join-Path $scriptDir "topics.json" }
if (-not (Test-Path $cfgFile)) { Write-Host "[FATAL] topics.json not found"; exit 1 }

$cfg = Get-Content $cfgFile -Raw -Encoding UTF8 | ConvertFrom-Json
$globalCfg = $cfg.config
$sourceRegistry = $cfg.sources
$topics = @($cfg.topics)
if ($Topic) { $topics = @($topics | Where-Object { $_.id -eq $Topic }) }

Write-Host ""
Write-Host "=== Logan Topic Monitor v2.3 ==="
Write-Host "Time: $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
Write-Host "Topics: $($topics.Count)"
$enabledSrcs = ($sourceRegistry | Get-Member -MemberType NoteProperty | ForEach-Object { $s = $sourceRegistry.$($_.Name); if ($s.enabled) { "$($s.name)($($s.domain))" } })
Write-Host "Sources: $($enabledSrcs -join ', ')"
Write-Host ""

$ts = Get-Date -Format "yyyyMMdd-HHmm"
$totalSaved = 0
$sourceStats = @{}

function Get-SafeFileName($name, $maxLen) {
    if (-not $maxLen) { $maxLen = 70 }
    $safe = $name -replace '[\\/:*?"<>|]', '_' -replace '\s+', '-'
    if ($safe.Length -gt $maxLen) { $safe = $safe.Substring(0, $maxLen) }
    return $safe
}

function Test-Blacklist($text, $blacklist) {
    foreach ($b in $blacklist) { if ($text -match $b) { return $true } }
    return $false
}

# ===== Parsers =====

function Parse-GitHubItems($items) {
    $results = @()
    foreach ($item in $items) {
        $d = ""; if ($item.description) { $d = $item.description.ToString() }
        $s = 0; if ($item.stargazers_count) { $s = $item.stargazers_count }
        $l = ""; if ($item.language) { $l = $item.language }
        $u = ""; if ($item.updated_at) { $u = $item.updated_at }
        $o = ""; if ($item.owner -and $item.owner.login) { $o = $item.owner.login }
        $t = ""; if ($item.topics) { $t = ($item.topics -join ', ') }
        $results += @{ Title=$item.full_name; Desc=$d; Stars=$s; Updated=$u; URL=$item.html_url; Owner=$o; RepoName=$item.name; Language=$l; Topics=$t; HasContent=$true }
    }
    return $results
}

function Parse-NpmItems($objects) {
    $results = @()
    foreach ($obj in $objects) {
        $d = ""; if ($obj.package.description) { $d = $obj.package.description.ToString() }
        $results += @{ Title=$obj.package.name; Desc=$d; Stars=0; Updated=$obj.package.date; URL=$obj.package.links.npm; Owner=""; RepoName=$obj.package.name; Language="JavaScript"; Topics=""; HasContent=$false }
    }
    return $results
}

function Parse-ArxivXml($xmlText) {
    $results = @()
    try {
        $xml = [xml]$xmlText
        $ns = New-Object Xml.XmlNamespaceManager $xml.NameTable
        $ns.AddNamespace("a", "http://www.w3.org/2005/Atom")
        $entries = $xml.SelectNodes("//a:entry", $ns)
        foreach ($entry in $entries) {
            $title = $entry.SelectSingleNode("a:title", $ns).InnerText
            $summary = $entry.SelectSingleNode("a:summary", $ns).InnerText
            $id = $entry.SelectSingleNode("a:id", $ns).InnerText
            $pub = $entry.SelectSingleNode("a:published", $ns).InnerText
            $authors = ($entry.SelectNodes("a:author/a:name", $ns) | ForEach-Object { $_.InnerText }) -join ', '
            $title = $title -replace '\s+', ' '
            $summary = $summary -replace '\s+', ' '
            $results += @{ Title=$title; Desc=$summary; Stars=0; Updated=$pub; URL=$id; Owner=$authors; RepoName=""; Language=""; Topics=""; HasContent=$false; ContentText=$summary }
        }
    } catch {}
    return $results
}

function Get-PubMedAbstracts($baseUrl, $endpoint, $pmids, $timeout) {
    $idList = ""
    $maxFetch = [Math]::Min(10, $pmids.Count)
    for ($i = 0; $i -lt $maxFetch; $i++) { $idList += $pmids[$i] + "," }
    $idList = $idList.TrimEnd(',')
    $url = "$baseUrl$endpoint" -replace '\{id\}', $idList
    try {
        $text = Invoke-RestMethod -Uri $url -TimeoutSec $timeout
        $articles = @{}
        $curId = $null; $curLines = @()
        foreach ($line in ($text -split "`r`n")) {
            if ($line -match '^PMID- (\d+)') {
                if ($curId) { $articles[$curId] = ($curLines -join "`n") }
                $curId = $matches[1]; $curLines = @()
            } elseif ($line -match '^AB  - (.*)') { $curLines += $matches[1] }
            elseif ($line -match '^TI  - (.*)') { $curLines += "TITLE: " + $matches[1] }
        }
        if ($curId) { $articles[$curId] = ($curLines -join "`n") }
        return $articles
    } catch { return @{} }
}

# ===== Main =====

foreach ($t in $topics) {
    Write-Host "--- [$($t.id)] $($t.name) (domain: $($t.domain)) ---"
    $outDir = Join-Path $loganRoot $t.output_dir
    New-Item -ItemType Directory -Path $outDir -Force | Out-Null

    $results = New-Object System.Collections.ArrayList
    $blacklist = @($globalCfg.blacklist_keywords)
    
    $searchKws = @()
    if ($t.keywords_en) { $searchKws += $t.keywords_en | ForEach-Object { @{kw=$_; lang='en'} } }
    if ($t.keywords_cn) { $searchKws += $t.keywords_cn | ForEach-Object { @{kw=$_; lang='cn'} } }
    
    foreach ($srcId in $t.sources) {
        $src = $null
        try { $src = $sourceRegistry.$srcId } catch {}
        if (-not $src -or -not $src.enabled) { continue }
        
        if (-not $sourceStats.ContainsKey($srcId)) {
            $sourceStats[$srcId] = @{ name=$src.name; domain=$src.domain; searches=0; results=0; errors=0 }
        }
        
        foreach ($sk in $searchKws) {
            $kw = $sk.kw
            $sourceStats[$srcId].searches++
            $perPage = [Math]::Min($t.max_results, $src.max_per_page)
            $searchUrl = $src.search_endpoint -replace '\{query\}', [uri]::EscapeDataString($kw)
            $searchUrl = $searchUrl -replace '\{per_page\}', $perPage
            $fullUrl = "$($src.base_url)$searchUrl"
            
            $headers = @{}
            try {
                $props = $src.headers | Get-Member -MemberType NoteProperty
                foreach ($prop in $props) { $headers[$prop.Name] = $src.headers.$($prop.Name) }
            } catch {}
            
            try {
                $resp = Invoke-RestMethod -Uri $fullUrl -Headers $headers -TimeoutSec $src.timeout_sec
                $parsedItems = @()
                
                if ($srcId -eq "github" -or $srcId -eq "gitee") {
                    $parsedItems = Parse-GitHubItems $resp.items
                } elseif ($srcId -eq "npm") {
                    $parsedItems = Parse-NpmItems $resp.objects
                } elseif ($srcId -eq "arxiv") {
                    $parsedItems = Parse-ArxivXml $resp
                } elseif ($srcId -eq "pubmed") {
                    $pmids = @()
                    if ($resp.esearchresult -and $resp.esearchresult.idlist) {
                        $pmids = @($resp.esearchresult.idlist)
                    }
                    if ($pmids.Count -gt 0) {
                        Start-Sleep -Milliseconds $src.content_rate_limit_ms
                        $abstracts = Get-PubMedAbstracts $src.base_url $src.content_endpoint $pmids $src.timeout_sec
                        foreach ($pmid in $pmids) {
                            $abst = ""
                            if ($abstracts.ContainsKey($pmid)) { $abst = $abstracts[$pmid] }
                            $parsedItems += @{ Title="PMID:$pmid"; Desc=$abst; Stars=0; Updated=""; URL="https://pubmed.ncbi.nlm.nih.gov/$pmid/"; Owner=""; RepoName=""; Language=""; Topics=""; HasContent=$false; ContentText=$abst }
                        }
                    }
                }
                
                $hitCount = 0
                foreach ($item in $parsedItems) {
                    $fullText = "$($item.Title) $($item.Desc) $($item.Topics)"
                    if (Test-Blacklist $fullText $blacklist) { continue }
                    $isChinese = $item.Desc -match '[\u4e00-\u9fff]'
                    [void]$results.Add(@{
                        Src=$srcId; SrcName=$src.name; SrcDomain=$src.domain
                        Kw=$kw; KwLang=$sk.lang
                        Title=$item.Title; Desc=$item.Desc; Stars=$item.Stars
                        Updated=$item.Updated; URL=$item.URL
                        Owner=$item.Owner; RepoName=$item.RepoName
                        IsChinese=$isChinese; Language=$item.Language; Topics=$item.Topics
                        HasContent=$item.HasContent; ContentText=$item.ContentText
                    })
                    $hitCount++
                }
                $sourceStats[$srcId].results += $hitCount
                Write-Host "  [$($src.name)] [$($sk.lang)] $kw -> $hitCount"
                Start-Sleep -Milliseconds $src.rate_limit_ms
            } catch {
                $sourceStats[$srcId].errors++
                $e = $_.Exception.Message
                if ($e.Length -gt 80) { $e = $e.Substring(0, 80) }
                Write-Host "  [WARN] [$($src.name)] $kw : $e"
            }
        }
    }

    if ($results.Count -eq 0) {
        Write-Host "  No results`n"
        continue
    }

    # Dedup + sort: Chinese first, then stars
    $seen = @{}; $deduped = @()
    foreach ($r in $results) {
        $key = $r.Title
        if ($key.Length -gt 80) { $key = $key.Substring(0, 80) }
        if (-not $seen.ContainsKey($key)) { $seen[$key] = $true; $deduped += $r }
    }
    $sorted = $deduped | Sort-Object @{Expression={$_.IsChinese}; Descending=$true}, Stars -Descending
    $cnCount = ($sorted | Where-Object { $_.IsChinese }).Count
    Write-Host "  Deduped: $($sorted.Count) (CN: $cnCount)"

    if ($DryRun) {
        $shown = 0
        foreach ($r in $sorted) {
            if ($shown -ge 10) { break }
            $cn = ""; if ($r.IsChinese) { $cn = "[CN]" }
            $st = ""; if ($r.Stars -gt 0) { $st = "S$($r.Stars)" }
            $title = $r.Title; if ($title.Length -gt 60) { $title = $title.Substring(0, 60) + "..." }
            Write-Host "    $cn $st [$($r.SrcName)] $title"
            $shown++
        }
        Write-Host ""
        continue
    }

    # Ensure output directory exists
    if (-not (Test-Path $outDir)) {
        New-Item -ItemType Directory -Path $outDir -Force | Out-Null
        Write-Host "  [DIR] Created: $outDir"
    }

    # Save files
    $idx = 0; $topicPrefix = Get-SafeFileName $t.name; $savedFiles = @()
    foreach ($r in $sorted) {
        $idx++
        $contentPrefix = Get-SafeFileName ($r.Title -replace '/', '-' -replace ':', '-' -replace '\|', '-')
        $fileName = "$topicPrefix-$($idx.ToString('D2'))-$contentPrefix.md"
        $filePath = Join-Path $outDir $fileName

        $lines = @()
        $lines += "---"
        $lines += "title: '$($r.Title)'"
        $lines += "topic: '$($t.name)'"
        $lines += "source: '$($r.SrcName)'"
        $lines += "source_id: '$($r.Src)'"
        $lines += "source_domain: '$($r.SrcDomain)'"
        $lines += "url: '$($r.URL)'"
        $lines += "stars: $($r.Stars)"
        $lines += "updated: '$($r.Updated)'"
        $lines += "collected: '$(Get-Date -Format "yyyy-MM-dd HH:mm")'"
        $lines += "search_keyword: '$($r.Kw)'"
        $lines += "is_chinese: $($r.IsChinese)"
        $lines += "---`n"
        $lines += "# $($r.Title)`n"
        $lines += "> **来源**: $($r.SrcName) ($($r.SrcDomain)) | S: $($r.Stars)"
        if ($r.Updated) { $lines += "> **日期**: $($r.Updated)" }
        $lines += "> **链接**: $($r.URL)`n"
        
        if ($r.Desc) {
            $dt = $r.Desc.ToString()
            $maxDesc = 1000
            if ($dt.Length -gt $maxDesc) { $dt = $dt.Substring(0, $maxDesc) + "..." }
            $lines += "## 摘要`n$dt`n"
        }
        
        if ($r.ContentText) {
            $lines += "## 内容`n$($r.ContentText)`n"
        } elseif ($r.HasContent -and $r.Owner -and $r.RepoName) {
            try {
                $src2 = $sourceRegistry.$($r.Src)
                $cu = $src2.content_endpoint -replace '\{owner\}', $r.Owner -replace '\{repo\}', $r.RepoName
                $ch = @{}
                try { $sp = $src2.headers | Get-Member -MemberType NoteProperty; foreach ($p in $sp) { $ch[$p.Name] = $src2.headers.$($p.Name) } } catch {}
                if ($src2.content_accept) { $ch["Accept"] = $src2.content_accept }
                $rm = Invoke-RestMethod -Uri "$($src2.base_url)$cu" -Headers $ch -TimeoutSec $src2.timeout_sec
                $rt = $rm.ToString()
                $maxLen = [int]$globalCfg.max_content_size_kb * 1024
                if ($rt.Length -gt $maxLen) { $rt = $rt.Substring(0, $maxLen) + "`n`n> [TRUNCATED]" }
                $lines += "## README`n$rt`n"
            } catch { $lines += "## README`n> Not available`n" }
        }
        
        $lines += "`n---`n*$(Get-Date -Format 'yyyy-MM-dd HH:mm') | $($r.SrcName)($($r.SrcDomain)) | $($t.name)*"

        try {
            [IO.File]::WriteAllText($filePath, ($lines -join "`r`n"), [Text.UTF8Encoding]::new($True))
            $savedFiles += $fileName; $totalSaved++
        } catch { Write-Host "  [ERROR] $fileName" }
    }

    Write-Host "  Files: $($savedFiles.Count) -> $outDir`n"
}

Write-Host "=== Source Stats ==="
foreach ($sid in $sourceStats.Keys | Sort-Object) {
    $st = $sourceStats[$sid]
    Write-Host "  [$($st.name)($($st.domain))] search=$($st.searches) hit=$($st.results) err=$($st.errors)"
}
Write-Host "`n=== Done: $totalSaved files ==="
