# OncoAsia auto-ingest: poll news RSS feeds, add new wire stories, refresh popularity, rebuild.
# Designed for Windows PowerShell 5.1, ASCII-only source so no BOM is required.
# Dedupe key is the normalized HEADLINE (feed redirect URLs change between fetches),
# and story slugs derive from that headline so re-fetches can never duplicate a page.
# Popularity: if content/analytics-config.json is enabled, pull 7-day page views from the
# Cloudflare Analytics GraphQL API into content/analytics.json; on any failure the build
# simply falls back to recency-only scoring. Safe to run concurrently (lock file).
param(
  [int]$MaxNew = 10,
  [int]$LookbackHours = 72
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$LogDir = Join-Path $Root 'logs'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$LogFile = Join-Path $LogDir 'ingest.log'
$LockFile = Join-Path $LogDir 'ingest.lock'

function Log([string]$m) {
  Add-Content -LiteralPath $LogFile -Value ((Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + '  ' + $m) -Encoding UTF8
}
function NormTitle([string]$s) {
  if (-not $s) { return '' }
  $t = $s.ToLower()
  $t = $t -replace '[^a-z0-9]+', ''
  return $t
}

if (Test-Path -LiteralPath $LockFile) {
  $ageMin = ((Get-Date) - (Get-Item -LiteralPath $LockFile).LastWriteTime).TotalMinutes
  if ($ageMin -lt 20) { Log 'skipped: another ingest run is active'; exit 0 }
}
Set-Content -LiteralPath $LockFile -Value (Get-Date).ToString('o')

try {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $UA = 'Mozilla/5.0 (compatible; OncoAsiaIngest/1.0)'

  # --- popularity refresh (Cloudflare Analytics GraphQL, config-gated) ---
  $anaCfgPath = "$Root\content\analytics-config.json"
  $anaOutPath = "$Root\content\analytics.json"
  $anaNote = 'analytics disabled'
  if (Test-Path -LiteralPath $anaCfgPath) {
    $cfg = [IO.File]::ReadAllText($anaCfgPath) | ConvertFrom-Json
    if ($cfg.enabled -and $cfg.zoneTag -and $cfg.apiToken) {
      $query = $cfg.query
      if (-not $query) {
        $query = 'query PagesViews($zoneTag: String!, $after: Time!, $before: Time!) { viewer { zones(filter: {zoneTag: $zoneTag}) { httpRequestsAdaptiveGroups(limit: 5000, filter: {datetimeAfter: $after, datetimeBefore: $before}) { count dimensions { clientRequestPath } } } } }'
      }
      $body = @{
        query     = $query
        variables = @{
          zoneTag = $cfg.zoneTag
          after   = (Get-Date).AddDays(-7).ToString('yyyy-MM-ddTHH:mm:ssZ')
          before  = (Get-Date).ToString('yyyy-MM-ddTHH:mm:ssZ')
        }
      } | ConvertTo-Json -Depth 6
      try {
        $r = Invoke-RestMethod -Uri 'https://api.cloudflare.com/client/v4/graphql' -Method Post -Headers @{ Authorization = ('Bearer ' + $cfg.apiToken) } -ContentType 'application/json' -Body $body -TimeoutSec 30
        $groups = @($r.data.viewer.zones[0].httpRequestsAdaptiveGroups)
        $ana = [ordered]@{}
        foreach ($g in $groups) {
          $p = [string]$g.dimensions.clientRequestPath
          if (-not $p) { continue }
          $ana[$p.ToLower()] = [double]$g.count
        }
        [IO.File]::WriteAllText($anaOutPath, ($ana | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))
        $anaNote = 'analytics pulled: ' + $ana.Count + ' paths'
      } catch {
        $anaNote = 'analytics FAILED (keeping last scores): ' + $_.Exception.Message
      }
    }
  }
  Log $anaNote

  # --- GA4 view counts (optional; runs when a refresh token or service-account key is present) ---
  $ga4Key = "$Root\content\ga4-key.json"
  $ga4Tok = "$Root\content\ga4-token.json"
  if ((Test-Path -LiteralPath $ga4Key) -or (Test-Path -LiteralPath $ga4Tok)) {
    try {
      $ga4Out = & (Join-Path $PSScriptRoot 'get-ga4-views.ps1') -KeyPath $ga4Key 2>&1 | Out-String
      Log ('ga4 views: ' + $ga4Out.Trim())
    } catch { Log ('ga4 fetch failed: ' + $_.Exception.Message) }
  }

  # --- feed polling ---
  $Topics = @(
    'Hengrui Pharmaceutical',
    'WuXi Biologics',
    'Akeso ivonescimab',
    'Innovent Biologics',
    'Simcere Pharmaceutical',
    'BeiGene',
    'HKEX 18A biotech',
    'NMPA oncology approval',
    'ADC biosimilar China',
    'China biotech licensing deal'
  )
  # which home grid a wire story joins (IPO table stays curated append-only)
  $topicSec = @{
    'HKEX 18A biotech'        = @('thirdparty')
    'NMPA oncology approval'  = @('policy')
    'China biotech licensing deal' = @('deals')
  }

  $artsPath = Join-Path $Root 'content\articles.json'
  $arts = [IO.File]::ReadAllText($artsPath) | ConvertFrom-Json

  # rebuild trigger: fire when articles.json changed outside the wire loop too
  $artsHash = (Get-FileHash -LiteralPath $artsPath -Algorithm SHA256).Hash
  $statePath = Join-Path $Root 'content\build-state.json'
  $stateHash = ''
  if (Test-Path -LiteralPath $statePath) {
    try { $stateHash = [string](([IO.File]::ReadAllText($statePath) | ConvertFrom-Json).hash) } catch { $stateHash = '' }
  }
  $corpusChanged = ($stateHash -ne $artsHash)

  $existingUrls = @{}
  $existingTitles = @{}
  foreach ($pr in $arts.PSObject.Properties) {
    $a = $pr.Value
    if ($a.sourceUrl) { $existingUrls[$a.sourceUrl.ToLower()] = $true }
    $existingTitles[(NormTitle $a.title)] = $true
  }

  # --- cross-source dedupe: token index over existing titles + rare-token doc-freq ---
  $stopWords = @('the','a','an','of','in','on','for','to','and','with','at','is','are','as','by','its','new','says','said','from','after','over','into','amid','taps','shows','show','report','reports','announce','announces','announced','inc','ltd','co','vs')
  function Toks([string]$s) {
    if (-not $s) { return @() }
    $w = $s.ToLower() -split '[^a-z0-9]+' | Where-Object { $_.Length -ge 3 -and $stopWords -notcontains $_ }
    return @($w | Select-Object -Unique)
  }
  $corpusToks = @{}
  $tokDf = @{}
  foreach ($pr in $arts.PSObject.Properties) {
    $t = Toks $pr.Value.title
    $corpusToks[$pr.Name] = $t
    foreach ($x in $t) { $tokDf[$x] = 1 + [int]$tokDf[$x] }
  }
  $artCount = @($arts.PSObject.Properties).Count
  $rareCut = [Math]::Max(2, [int]($artCount * 0.02))
  function TokSim([string[]]$ta, [string[]]$tb) {
    $sa = @{}
    foreach ($x in $ta) { $sa[$x] = 1 }
    $inter = 0
    foreach ($x in $tb) { if ($sa.ContainsKey($x)) { $inter++ } }
    $union = $ta.Count + $tb.Count - $inter
    if ($union -le 0) { return 0.0 }
    return $inter / [double]$union
  }
  function Find-DupStory([string]$title, [datetime]$pub) {
    $tk = Toks $title
    if ($tk.Count -lt 5) { return $null }
    $best = $null
    $bestJ = 0.0
    $bestRare = 0
    foreach ($pr in $arts.PSObject.Properties) {
      $a = $pr.Value
      $d = [datetime]::MinValue
      if (-not [datetime]::TryParse([string]$a.date, [ref]$d)) { continue }
      if ([Math]::Abs(($d - $pub).TotalDays) -gt 30) { continue }
      $ot = $corpusToks[$pr.Name]
      if (-not $ot -or $ot.Count -lt 5) { continue }
      $j = TokSim $tk $ot
      if ($j -le $bestJ) { continue }
      $rare = 0
      foreach ($x in $tk) {
        $dfx = 999
        if ($tokDf.ContainsKey($x)) { $dfx = [int]$tokDf[$x] }
        if ($dfx -le $rareCut -and ($ot -contains $x)) { $rare++ }
      }
      if ($j -ge 0.7 -or ($rare -ge 1 -and $j -ge 0.3)) {
        $best = $pr.Name
        $bestJ = $j
        $bestRare = $rare
      }
    }
    if (-not $best) { return $null }
    if ($bestJ -ge 0.7 -or ($bestRare -ge 1 -and $bestJ -ge 0.45)) {
      return @{ Id = $best; Action = 'link'; Score = $bestJ }
    }
    return @{ Id = $best; Action = 'flag'; Score = $bestJ }
  }

  $logPath = Join-Path $Root 'content\ingest-log.json'
  $seen = @()
  if (Test-Path -LiteralPath $logPath) {
    $seen = @(([IO.File]::ReadAllText($logPath) | ConvertFrom-Json).seen)
  }
  $seenSet = @{}
  foreach ($s in $seen) { $seenSet[[string]$s] = $true }

  $cutoff = (Get-Date).AddHours(-$LookbackHours)
  $md5 = [System.Security.Cryptography.MD5]::Create()

  function FetchFeed([string]$url) {
    try {
      $r = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 20 -UserAgent $UA
      return $r.Content
    } catch { return $null }
  }
  function StripTags([string]$s) {
    if (-not $s) { return '' }
    $t = $s -replace '<[^>]+>', ' '
    $t = $t -replace '&nbsp;', ' '
    $t = $t -replace '\s+', ' '
    return $t.Trim()
  }
  function HostOf([string]$u) {
    try { return ([uri]$u).Host } catch { return 'wire' }
  }

  $candidates = @()
  $feedOk = 0; $feedFail = 0
  # --- unified feed list: topic queries (google + bing) and direct publisher RSS ---
  $DirectFeeds = @(
    @{ Name = 'Fierce Biotech';  Url = 'https://www.fiercebiotech.com/rss.xml' },
    @{ Name = 'Fierce Pharma';   Url = 'https://www.fiercepharma.com/rss.xml' },
    @{ Name = 'Endpoints News';  Url = 'https://endpts.com/feed/' },
    @{ Name = 'Contract Pharma'; Url = 'https://www.contractpharma.com/feed/' }
  )
  $feedList = @()
  foreach ($topic in $Topics) {
    # query BOTH providers every cycle: Bing's RSS serves stale evergreen items and
    # Google's serves fresh ones; previously Google was only a fallback and nothing fresh arrived
    $qFresh = [uri]::EscapeDataString($topic + ' when:2d')
    $qAll = [uri]::EscapeDataString($topic)
    $feedList += @{
      Topic = $topic
      Src   = ''
      Kind  = 'agg'
      Urls  = @(
        ('https://news.google.com/rss/search?q=' + $qFresh + '&hl=en-US&gl=US&ceid=US:en'),
        ('https://www.bing.com/news/search?q=' + $qAll + '&format=rss')
      )
    }
  }
  foreach ($df in $DirectFeeds) {
    $feedList += @{ Topic = $df.Name; Src = $df.Name; Kind = 'direct'; Urls = @($df.Url) }
  }
  foreach ($f in $feedList) {
    $topic = $f.Topic
    $items = @()
    $topicOk = $false
    foreach ($u in $f.Urls) {
      $xmlText = FetchFeed $u
      if (-not $xmlText) { continue }
      try { $x = [xml]$xmlText } catch { continue }
      if ($x.rss -and $x.rss.channel) { $items += @($x.rss.channel.item); $topicOk = $true }
    }
    if (-not $topicOk) { $feedFail++; Log ('feed FAIL [' + $topic + ']'); continue }
    $feedOk++
    foreach ($it in $items) {
      $link = [string]$it.link
      $title = [string]$it.title
      $desc = [string]$it.description
      if (-not $link) { continue }
      $srcName = ''
      if ($it.source) {
        # Google News wraps the publisher in a <source> XmlElement; read InnerText directly
        try { $srcName = [string]$it.source.InnerText } catch { $srcName = '' }
        if (-not $srcName) { $srcName = [string]$it.source }
      }
      if (-not $srcName -and $f.Src) { $srcName = $f.Src }
      if (-not $srcName) { $srcName = HostOf $link }
      $pd = [string]$it.pubDate
      if (-not $pd) { continue }
      try { $pub = [datetime]::Parse($pd) } catch { continue }
      if ($pub -lt $cutoff) { continue }
      if ($srcName -and $title.EndsWith(' - ' + $srcName)) { $title = $title.Substring(0, $title.Length - $srcName.Length - 3) }
      # feeds often append ' - Publisher' where Publisher differs from the source element
      # (e.g. host www.aol.com vs suffix AOL.com): compare normalized keys instead
      $sufM = [regex]::Match($title, '^(.*) - ([A-Za-z0-9 .,&-]{2,40})$')
      if ($sufM.Success) {
        $k1 = (($sufM.Groups[2].Value) -replace '[^a-z0-9]', '') -replace '^www', ''
        $k2 = (($srcName) -replace '[^a-z0-9]', '') -replace '^www', ''
        if ($k1 -and ($k1 -eq $k2)) { $title = $sufM.Groups[1].Value.Trim() }
      }
      $title = $title.Trim()
      $nt = NormTitle $title
      if (-not $nt) { continue }
      if ($seenSet[$nt]) { continue }
      if ($existingTitles[$nt]) { continue }
      if ($existingUrls[$link.ToLower()]) { continue }
      $plain = StripTags $desc
      if ($plain.Length -gt 220) { $plain = $plain.Substring(0, 220).TrimEnd() + '...' }
      $candidates += [pscustomobject]@{ Topic = $topic; Link = $link; Title = $title; Norm = $nt; Snip = $plain; Src = $srcName; Kind = $f.Kind; Pub = $pub }
    }
  }

  # --- priority company feed: OncoC4 Inc. (private, US) - official news page, no RSS ---
  $ocHtml = FetchFeed 'https://oncoc4.com/en/news-resources/news/'
  if ($ocHtml) {
    $ocRx = [regex]'<div class="news-item"[^>]*data-content="(?<c>[\s\S]*?)"\s*>\s*<a href="(?<h>/en/news-resources/news/[^"]+)"\s+title="(?<t>[^"]*)"[^>]*>\s*<div class="published-date">(?<d>[^<]+)</div>'
    $ocItems = @($ocRx.Matches($ocHtml))
    foreach ($m in $ocItems) {
      $pd2 = [datetime]::MinValue
      if (-not [datetime]::TryParseExact($m.Groups['d'].Value, 'MMMM dd, yyyy', [System.Globalization.CultureInfo]::InvariantCulture, [System.Globalization.DateTimeStyles]::None, [ref]$pd2)) { continue }
      if ($pd2 -lt $cutoff) { continue }
      $ocTitle = ([System.Net.WebUtility]::HtmlDecode($m.Groups['t'].Value)).Trim()
      $ocNorm = NormTitle $ocTitle
      if (-not $ocNorm) { continue }
      if ($seenSet[$ocNorm]) { continue }
      if ($existingTitles[$ocNorm]) { continue }
      $ocLink = 'https://oncoc4.com' + $m.Groups['h'].Value
      if ($existingUrls[$ocLink.ToLower()]) { continue }
      $ocPlain = [System.Net.WebUtility]::HtmlDecode($m.Groups['c'].Value)
      $ocPlain = $ocPlain -replace '<[^>]+>', ' '
      $ocPlain = ($ocPlain -replace '\s+', ' ').Trim()
      if ($ocPlain.Length -gt 240) { $ocPlain = $ocPlain.Substring(0, 240).TrimEnd() + '...' }
      $candidates += [pscustomobject]@{ Topic = 'OncoC4'; Link = $ocLink; Title = $ocTitle; Norm = $ocNorm; Snip = $ocPlain; Src = 'OncoC4 (official)'; Kind = 'official'; Pub = $pd2 }
    }
    Log ('oncoc4 official page: ' + $ocItems.Count + ' items parsed')
  } else {
    Log 'oncoc4 official page FETCH FAIL'
  }

  # quality gate: direct trade publishers pass as-is; aggregator items must look
  # topically relevant and not match junk patterns (net-worth listicles, forum posts,
  # stock-quote pages, undervalued clickbait)
  $relRx = '(?i)(oncolog|cancer|tumor|biotech|bio|pharm|nmpa|fda|ema|mhra|hkex|star market|ipo|listing|licens|approval|approved|clinical|phase|trial|study|readout|investor|\badc\b|bispecific|car-t|antibod|vaccine|drug|therapeut|biosimilar|cdmo|\bcro\b|regulatory|reimburse|nhsa|indication|survival|\bos\b|\bpfs\b|\borr\b|biomarker|cell therapy|gene)'
  $junkRx = '(?i)(net worth|stock price|quote and history|price target|undervalued|overvalued|\bforum\b|podcast|dividend|earnings preview|ranked|top \d+)'
  $candidates = @($candidates | Where-Object {
      @('direct', 'official') -contains $_.Kind -or (
        (([string]$_.Title + ' ' + [string]$_.Snip) -match $relRx) -and
        (-not (([string]$_.Title + ' ' + [string]$_.Snip) -match $junkRx))
      )
    })
  $candidates = @($candidates | Sort-Object @{ Expression = { if ($_.Kind -eq 'official') { 0 } else { 1 } } }, @{ Expression = { $_.Pub }; Descending = $true })
  $added = @()
  $linked = @()
  $reviewQ = @()
  $addedNorms = @()
  $cycleNorms = @{}
  foreach ($c in $candidates) {
    if ($added.Count -ge $MaxNew) { break }
    if ($cycleNorms[$c.Norm]) { continue }
    $cycleNorms[$c.Norm] = $true
    $dupHit = Find-DupStory $c.Title $c.Pub
    if ($dupHit) {
      if ($dupHit.Action -eq 'link') {
        $tgt = $arts.PSObject.Properties[$dupHit.Id]
        if ($tgt) {
          $lk = @($tgt.Value.alsoCoveredBy) | Where-Object { $_ }
          $have = $false
          foreach ($x in $lk) { if ($x.url -eq $c.Link) { $have = $true } }
          if (-not $have) {
            $lkArr = @($lk) + @([pscustomobject]@{ source = $c.Src; url = $c.Link; date = $c.Pub.ToString('yyyy-MM-dd') })
            $tgt.Value | Add-Member -MemberType NoteProperty -Name alsoCoveredBy -Value $lkArr -Force
            $linked += $dupHit.Id
            Log ('dedup link: "' + $c.Title + '" -> ' + $dupHit.Id + ' (j=' + [math]::Round($dupHit.Score, 2) + ')')
          }
          $seenSet[$c.Norm] = $true
          continue
        }
      } else {
        # Add-Member, not plain assignment: [pscustomobject] has a fixed property set,
        # so $c.DupOf = x throws "property cannot be found" and kills the whole ingest run
        $c | Add-Member -MemberType NoteProperty -Name DupOf -Value $dupHit.Id -Force
        $reviewQ += [pscustomobject]@{ title = $c.Title; src = $c.Src; url = $c.Link; matched = $dupHit.Id; jaccard = [math]::Round($dupHit.Score, 3); at = (Get-Date).ToString('o') }
        Log ('dedup review: "' + $c.Title + '" flagged vs ' + $dupHit.Id)
      }
    }
    $bytes = $md5.ComputeHash([Text.Encoding]::UTF8.GetBytes($c.Norm))
    $slug = 'wire-' + ([BitConverter]::ToString($bytes).Replace('-', '').Substring(0, 10).ToLower())
    if ($arts.PSObject.Properties[$slug]) { continue }
    $autoNote = 'Discovered automatically from a news wire feed; the OncoAsia desk has not added commentary yet.'
    $secs = @('thirdparty')
    if ($topicSec.ContainsKey($c.Topic)) { $secs = $topicSec[$c.Topic] }
    $midDot = [string][char]0x00B7
    if ($c.Kind -eq 'official') {
      $obj = [ordered]@{
        eyebrow    = 'Official Release ' + $midDot + ' Oncology'
        sourceType = 'official'
        title      = $c.Title
        source     = $c.Src
        sourceUrl  = $c.Link
        date       = $c.Pub.ToString('yyyy-MM-dd')
        read       = '2 min'
        dek        = $c.Snip
        body       = @($c.Snip, $autoNote)
        sections   = @('official', 'thirdparty')
        wire       = $true
        priority   = $true
        pinUntil   = $c.Pub.AddDays(7).ToString('yyyy-MM-dd')
      }
    } else {
      $obj = [ordered]@{
        eyebrow    = 'Wire - ' + $c.Topic
        sourceType = 'thirdparty'
        title      = $c.Title
        source     = $c.Src
        sourceUrl  = $c.Link
        date       = $c.Pub.ToString('yyyy-MM-dd')
        read       = '1 min'
        dek        = $c.Snip
        body       = @($c.Snip, $autoNote)
        sections   = $secs
        wire       = $true
      }
    }
    $arts | Add-Member -MemberType NoteProperty -Name $slug -Value $obj -Force
    if ($c.DupOf) { $arts.PSObject.Properties[$slug].Value | Add-Member -MemberType NoteProperty -Name dupCandidateOf -Value $c.DupOf -Force }
    $added += $slug
    $addedNorms += $c.Norm
    $seenSet[$c.Norm] = $true
  }

  if ($reviewQ.Count -gt 0) {
    $rqPath = Join-Path $Root 'content\dedup-review.json'
    $rqOld = @()
    if (Test-Path -LiteralPath $rqPath) { try { $rqOld = @(([IO.File]::ReadAllText($rqPath) | ConvertFrom-Json)) } catch { $rqOld = @() } }
    $rqAll = (@($rqOld) + @($reviewQ)) | Select-Object -First 200
    [IO.File]::WriteAllText($rqPath, ($rqAll | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))
  }

  # rebuild when wires landed, when dedup linked coverage, or when articles.json
  # changed outside this loop (manual edits / seed merges)
  $needBuild = (($added.Count -gt 0) -or ($linked.Count -gt 0) -or $corpusChanged)
  if ($needBuild) {
    if (($added.Count -gt 0) -or ($linked.Count -gt 0)) {
      $tmp = $artsPath + '.tmp'
      [IO.File]::WriteAllText($tmp, ($arts | ConvertTo-Json -Depth 60), (New-Object System.Text.UTF8Encoding($false)))
      Move-Item -LiteralPath $tmp -Destination $artsPath -Force
      $seenList = @($addedNorms) + @($seen) | Select-Object -First 5000
      $logObj = [ordered]@{ seen = $seenList; lastRun = (Get-Date).ToString('o'); addedLast = $added }
      [IO.File]::WriteAllText($logPath, ($logObj | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))
    }
    $buildOut = (& (Join-Path $PSScriptRoot 'build.ps1') 2>&1 | Out-String)
    $lastGood = (@($buildOut -split "`n") | Where-Object { $_.Trim() } | Select-Object -Last 1)
    Log ('rebuilt site; build tail: ' + $lastGood.Trim())

    # --- publish to GitHub Pages when new stories landed (token file optional) ---
    $ghTokPath = "$Root\content\github-deploy.txt"
    if (Test-Path -LiteralPath $ghTokPath) {
      try {
        $ghTok = ([IO.File]::ReadAllText($ghTokPath)).Trim()
        $depOut = (& (Join-Path $PSScriptRoot 'deploy-github.ps1') -Token $ghTok -Repo 'jimdeyonker/oncoasia-site' 2>&1 | Out-String)
        $depTail = ((@($depOut -split "`n") | Where-Object { $_.Trim() } | Select-Object -Last 2) -join ' | ')
        Log ('deployed to GitHub: ' + $depTail)
      } catch { Log ('deploy FAILED: ' + $_.Exception.Message) }
    }

    # orphan cleanup: drop story pages whose article no longer exists in articles.json
    $storyDir = Join-Path $Root 'story'
    if (Test-Path -LiteralPath $storyDir) {
      $keep = @{}
      foreach ($pr2 in $arts.PSObject.Properties) { $keep[$pr2.Name.ToLower() + '.html'] = $true }
      foreach ($f in (Get-ChildItem -LiteralPath $storyDir -Filter '*.html')) {
        if (-not $keep[$f.Name.ToLower()]) { Remove-Item -LiteralPath $f.FullName -Force; Log ('orphan story page removed: ' + $f.Name) }
      }
    }
    $newHash = (Get-FileHash -LiteralPath $artsPath -Algorithm SHA256).Hash
    $stateObj = [ordered]@{ hash = $newHash; at = (Get-Date).ToString('o') }
    [IO.File]::WriteAllText($statePath, ($stateObj | ConvertTo-Json -Depth 3), (New-Object System.Text.UTF8Encoding($false)))
  }

  Log ('run complete: feeds ok=' + $feedOk + ' fail=' + $feedFail + ' candidates=' + $candidates.Count + ' added=' + $added.Count + ' linked=' + $linked.Count + ' rebuild=' + $needBuild)
} finally {
  Remove-Item -LiteralPath $LockFile -Force -ErrorAction SilentlyContinue
}