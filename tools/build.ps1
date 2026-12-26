# OncoAsia static site generator.
# Reads content/articles.json (+ optional content/analytics.json page views) and the live
# index.html (source of truth for CSS, nav, footer and the curated card bank in content/bank).
# Emits: story/<slug>.html per article, about/contact/privacy/terms/404, sitemap.xml, robots.txt,
# and regenerates the four home card grids between GEN markers using a score-based window:
#   score = recency(10*exp(-ageDays/21)) + popularity(6*log10(1+views7d)) + curated bank bonus(2)
# Capacity per grid is fixed; when a new story outscores a resident, the resident leaves the grid
# (its story page and sitemap entry stay). IPO Watch is a curated append-only table: untouched.
# Usage:  pwsh -File tools\build.ps1 [-Base https://oncoasia.com]
param(
  [string]$Base = 'https://oncoasia.com'
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$Utf8 = New-Object System.Text.UTF8Encoding($false)

$Cap = [ordered]@{ official = 3; thirdparty = 13; deals = 3; policy = 4 }

$raw  = [IO.File]::ReadAllText("$Root\index.html")
$arts = [IO.File]::ReadAllText("$Root\content\articles.json") | ConvertFrom-Json

$views = @{}
$anaPath = "$Root\content\analytics.json"
if (Test-Path -LiteralPath $anaPath) {
  $ana = [IO.File]::ReadAllText($anaPath) | ConvertFrom-Json
  foreach ($pr in $ana.PSObject.Properties) { $views[$pr.Name.ToLower()] = [double]$pr.Value }
}

# --- shared chrome extracted from the live page so story pages always match ---
$css    = [regex]::Match($raw, '(?s)<style>(.*?)</style>').Groups[1].Value
if (-not $css.Trim()) { $css = [IO.File]::ReadAllText("$Root\assets\site.css") }
$navRaw = [regex]::Match($raw, '(?s)<nav[\s\S]*?</nav>').Value
$fotRaw = [regex]::Match($raw, '(?s)<footer[\s\S]*?</footer>').Value
# the profile signup modal is required by the companies/markets widget pages (renderProfPanel's
# Create/Edit buttons call openProfileModal, which needs #profModal); extract it from index once
$profModal = [regex]::Match($raw, '(?s)<!-- profile signup modal -->.*?</form>\s*</div>\s*</div>').Value
if (-not $profModal.Trim()) { throw 'profile modal block not found in index (needed by companies/markets widget pages)' }

function Set-ChromePaths([string]$html, [string]$prefix) {
  $html = $html -replace 'href="#"',  ('href="' + $prefix + 'index.html"')
  $html = $html -replace 'href="#([\w-]+)"', ('href="' + $prefix + 'index.html#$1"')
  # bare root-page links (nav + footer) must be resolved relative to the page's own folder,
  # otherwise story/<slug>.html pages link to /story/<page>.html which does not exist
  $html = $html -replace 'href="(index|deals|industry|ipo|official|markets|companies|policy|about|contact)\.html(?=["#])', ('href="' + $prefix + '${1}.html')
  # the nav search icon's inline handler targets companies.html; keep it page-relative too
  $html = $html -replace "location\.href='companies\.html'", ("location.href='" + $prefix + "companies.html'")
  return $html
}
$navStory = Set-ChromePaths $navRaw '../'
$fotStory = Set-ChromePaths $fotRaw '../'
$navRoot  = Set-ChromePaths $navRaw ''
$fotRoot  = Set-ChromePaths $fotRaw ''

# --- type metadata, mirrors const TYPE_META in index.html ---
$TypeMeta = @{
  official    = @{ chip = 'type-official'; label = 'OFFICIAL RELEASE / FILING';  box = 'Primary source — company or exchange disclosure.' }
  thirdparty  = @{ chip = 'type-third';    label = 'THIRD-PARTY COVERAGE';       box = 'Third-party article — this page summarizes; the original lives at the source.' }
  internal    = @{ chip = 'type-internal'; label = 'ONCOASIA DESK';              box = 'OncoAsia editorial / rolling coverage.' }
  prospectus  = @{ chip = 'type-internal'; label = 'A1 PROSPECTUS SUMMARY';      box = 'Condensed by OncoAsia staff from the HKEX application proof (A1) — a draft document; not investment advice.' }
}

function Esc([string]$s) { if ($null -eq $s) { '' } else { [System.Net.WebUtility]::HtmlEncode($s) } }
function Plain([string]$s) {
  if ($null -eq $s) { return '' }
  $t = ($s -replace '<[^>]+>', ' ') -replace '\s+', ' '
  return $t.Trim()
}
function Clip([string]$s, [int]$n) {
  if ($s.Length -le $n) { return $s }
  $cut = $s.Substring(0, [Math]::Min($n, $s.Length))
  $sp  = $cut.LastIndexOf(' ')
  if ($sp -gt 80) { $cut = $cut.Substring(0, $sp) }
  return $cut.TrimEnd(' ,;:') + '…'
}
function SpList($arr) {
  if (-not $arr) { return '' }
  $items = @($arr)
  if ($items.Count -eq 0) { return '' }
  return '<ul>' + (($items | ForEach-Object { '<li>' + $_ + '</li>' }) -join '') + '</ul>'
}
# body paragraphs: bodySections = [{h,p,list}] (A1 prospectus summaries), else body[] + list[]
function BodyBlocks($a) {
  if ($a.bodySections -and @($a.bodySections).Count -gt 0) {
    $out = @()
    foreach ($s in @($a.bodySections)) {
      $h = ''
      if ($s.h) { $h = '<h3>' + (Esc $s.h) + '</h3>' }
      $p = @()
      if ($s.p) { $p = @($s.p | ForEach-Object { '<p>' + $_ + '</p>' }) }
      $out += $h + ($p -join '') + (SpList $s.list)
    }
    return ($out -join '')
  }
  $bp = ''
  if ($a.body) { $bp = (@($a.body) | ForEach-Object { '<p>' + $_ + '</p>' }) -join '' }
  return $bp + (SpList $a.list)
}

# --- Cloudflare email-protection cleanup: decode data-cfemail/#hex anchors to mailto ---
function Convert-CfEmailHex([string]$hex) {
  if ([string]::IsNullOrWhiteSpace($hex)) { return $null }
  try {
    $n = [int]($hex.Length / 2)
    if ($n -lt 1) { return $null }
    $bytes = New-Object byte[] $n
    for ($i = 0; $i -lt $n; $i++) { $bytes[$i] = [Convert]::ToByte($hex.Substring($i * 2, 2), 16) }
    $key = $bytes[0]
    $sb = New-Object System.Text.StringBuilder
    for ($i = 1; $i -lt $n; $i++) { [void]$sb.Append([char]($bytes[$i] -bxor $key)) }
    return $sb.ToString()
  } catch { return $null }
}
function Clean-CfEmail([string]$html) {
  if ([string]::IsNullOrWhiteSpace($html)) { return $html }
  if ($html.IndexOf('cdn-cgi/l/email-protection') -lt 0) { return $html }
  $rx = New-Object System.Text.RegularExpressions.Regex('<a\s+href="/cdn-cgi/l/email-protection[^"]*"[^>]*>.*?</a>', [System.Text.RegularExpressions.RegexOptions]::Singleline)
  foreach ($m in @($rx.Matches($html))) {
    $anchor = $m.Value
    $hex = $null
    if ($anchor -match 'data-cfemail="([0-9a-fA-F]+)"') { $hex = $Matches[1] }
    elseif ($anchor -match 'email-protection#([0-9a-fA-F]+)') { $hex = $Matches[1] }
    $email = Convert-CfEmailHex $hex
    $rep = if ($email -and $email -match '^[^@\s]+@[^@\s]+\.[^@\s]+$') { '<a href="mailto:' + $email + '">' + $email + '</a>' } else { '' }
    $html = $html.Replace($anchor, $rep)
  }
  return $html
}

# --- story page body, mirrors storyHtml() in index.html ---
function StoryBody($id, $a) {
  $tm = $TypeMeta[$a.sourceType]; if (-not $tm) { $tm = $TypeMeta['internal'] }
  $h = ''
  $h += '<div class="crumbs"><a href="../index.html">Home</a> › ' + (Esc $a.eyebrow) + '</div>'
  $h += '<header class="story-head"><span class="eyebrow">' + (Esc $a.eyebrow) + '</span><h1>' + (Esc $a.title) + '</h1>'
  if ($a.titleZh) { $h += '<div class="title-zh zh">' + (Esc $a.titleZh) + '</div>' }
  if ($a.dek)     { $h += '<p class="dek">' + (Esc $a.dek) + '</p>' }
  $h += '<div class="byline"><span class="src-chip ' + $tm.chip + '">' + $tm.label + '</span><span class="src-chip">' + (Esc $a.source) + '</span>'
  if ($a.ticker)  { $h += '<span class="src-chip">' + (Esc $a.ticker) + '</span>' }
  $h += '<span>' + (Esc $a.date) + ' · ' + (Esc $a.read) + ' read</span></div></header>'
  $h += '<div class="story-body">'
  if ($a.sourceType -eq 'official' -and $a.zh) {
    $h += '<span class="translate-badge">⇄ TRANSLATION-FIRST · 译文优先</span>'
    $h += '<div class="lang-band en"><span>ENGLISH — shown first (auto-translated)</span><span class="rule"></span></div>'
    if ($a.dateline) { $h += '<div class="dateline">' + (Esc $a.dateline) + '</div>' }
    $h += BodyBlocks $a
    $h += '<div class="lang-band zh"><span>原文 — ORIGINAL (CHINESE)</span><span class="rule"></span></div>'
    $h += '<div class="zh-block">'
    if ($a.titleZh) { $h += '<h2 class="zh">' + (Esc $a.titleZh) + '</h2>' }
    if ($a.zh.dateline) { $h += '<div class="dateline zh">' + (Esc $a.zh.dateline) + '</div>' }
    if ($a.zh.body) { $h += (@($a.zh.body) | ForEach-Object { '<p class="zh">' + $_ + '</p>' }) -join '' }
    $h += SpList $a.zh.list
    $h += '</div>'
  } else {
    if ($a.dateline) { $h += '<div class="dateline">' + (Esc $a.dateline) + '</div>' }
    $h += BodyBlocks $a
  }
  $h += '</div>'
  $h += '<div class="source-box"><div class="txt"><b>' + $tm.box + '</b>' + $(if ($a.source) { 'Source: ' + (Esc $a.source) } else { 'OncoAsia staff' }) + '</div>'
  if ($a.sourceUrl) {
    $lbl = if ($a.outLabel) { $a.outLabel } else { 'Read the original article' }
    $h += '<a class="btn primary" href="' + $a.sourceUrl + '" target="_blank" rel="noopener">' + (Esc $lbl) + ' <span class="out"></span></a>'
  }
  $h += '</div>'
  if ($a.alsoCoveredBy -and @($a.alsoCoveredBy).Count -gt 0) {
    $ac = @()
    foreach ($lk in @($a.alsoCoveredBy)) {
      if ($lk -and $lk.url) { $ac += '<a href="' + $lk.url + '" target="_blank" rel="noopener">' + (Esc $lk.source) + '</a>' }
    }
    if ($ac.Count -gt 0) { $h += '<div class="also-covered"><b>Also covered by:</b> ' + ($ac -join ' · ') + '</div>' }
  }
  if ($a.note) { $h += '<div class="sample-note">' + (Esc $a.note) + '</div>' }
  if ($a.related -and @($a.related).Count -gt 0) {
    $rel = @()
    foreach ($rid in @($a.related)) {
      $r = $arts.$rid
      if (-not $r) { continue }
      $rel += '<a href="' + $rid + '.html">' + (Esc $r.title) + '<small>' + (Esc $r.source) + ' · ' + (Esc $r.date) + '</small></a>'
    }
    if ($rel.Count -gt 0) { $h += '<div class="related"><h3>More from this thread</h3>' + ($rel -join '') + '</div>' }
  }
  $h += '<p class="sp-foot"><a href="../index.html">← Back to front page · 返回首页</a></p>'
  return (Clean-CfEmail $h)
}

function MetaDesc($a) {
  $src = $a.dek
  if (-not $src -and $a.body) { $src = @($a.body)[0] }
  if (-not $src -and $a.bodySections) {
    $s0 = @($a.bodySections)[0]
    if ($s0.p) { $src = @($s0.p)[0] }
  }
  return Clip (Plain $src) 160
}

function Page([string]$file, [string]$title, [string]$desc, [string]$canonical, [string]$bodyHtml, [string]$navHtml, [string]$fotHtml, [string]$jsonld) {
  $head = @"
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<!-- Google tag (gtag.js) -->
<script async src="https://www.googletagmanager.com/gtag/js?id=G-3WLEHN8GK3"></script>
<script>window.dataLayer = window.dataLayer || []; function gtag(){dataLayer.push(arguments);} gtag('js', new Date()); gtag('config', 'G-3WLEHN8GK3');</script>
<meta name="viewport" content="width=device-width, initial-scale=1">
<link rel="icon" type="image/svg+xml" href="data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCA2NCA2NCI+PHJlY3Qgd2lkdGg9IjY0IiBoZWlnaHQ9IjY0IiByeD0iMTQiIGZpbGw9IiMwZTJhNDciLz48dGV4dCB4PSIzMiIgeT0iNDUiIGZvbnQtZmFtaWx5PSJBcmlhbCxoZWx2ZXRpY2Esc2Fucy1zZXJpZiIgZm9udC1zaXplPSIzNiIgZm9udC13ZWlnaHQ9IjcwMCIgZmlsbD0iI2ZmZmZmZiIgdGV4dC1hbmNob3I9Im1pZGRsZSI+TzwvdGV4dD48L3N2Zz4=">
<title>$(Esc $title)</title>
<meta name="description" content="$(Esc $desc)">
<link rel="canonical" href="$canonical">
<meta property="og:site_name" content="OncoAsia">
<meta property="og:type" content="article">
<meta property="og:title" content="$(Esc $title)">
<meta property="og:description" content="$(Esc $desc)">
<meta property="og:url" content="$canonical">
<meta property="og:locale" content="en_US">
<meta name="twitter:card" content="summary">
<meta name="twitter:title" content="$(Esc $title)">
<meta name="twitter:description" content="$(Esc $desc)">
<style>$css</style>
$jsonld
</head>
<body>
$navHtml
<main class="wrap" style="max-width:860px">
$bodyHtml
</main>
$fotHtml
</body>
</html>
"@
  [IO.File]::WriteAllText($file, $head, $Utf8)
}

function NewsLd([string]$title, [string]$desc, [string]$date, [string]$canonical) {
  $ld = [ordered]@{
    '@context'      = 'https://schema.org'
    '@type'         = 'NewsArticle'
    'headline'      = $title
    'description'   = $desc
    'datePublished' = $date
    'inLanguage'    = 'en'
    'author'        = [ordered]@{ '@type' = 'Organization'; 'name' = 'OncoAsia' }
    'publisher'     = [ordered]@{ '@type' = 'Organization'; 'name' = 'OncoAsia' }
    'mainEntityOfPage' = $canonical
  }
  return '<script type="application/ld+json">' + ($ld | ConvertTo-Json -Depth 10 -Compress) + '</script>'
}

# --- scoring + home grid generation ---
function Get-Views([string]$slug) {
  $k = ('/story/' + $slug + '.html').ToLower()
  if ($views.ContainsKey($k)) { return $views[$k] }
  return 0
}
function BankPath([string]$sec, [string]$slug) {
  if ($sec -eq 'thirdparty') { return "$Root\content\bank\tp-$slug.html" }
  return "$Root\content\bank\$sec-$slug.html"
}
function Get-Score($a, [string]$slug, [bool]$hasBank) {
  $age = 0.0
  try { $age = ((Get-Date) - [datetime]::Parse([string]$a.date)).TotalDays } catch { $age = 0 }
  if ($age -lt 0) { $age = 0 }
  $rec = 10 * [Math]::Exp(-$age / 21)
  $pop = 6 * [Math]::Log(1 + (Get-Views $slug), 10)
  $cur = 0.0
  if ($hasBank) { $cur = 2 }
  if ($a.pinUntil) {
    try { if ((Get-Date) -le [datetime]::Parse([string]$a.pinUntil)) { return 1000 + $rec + $pop + $cur } } catch {}
  }
  return $rec + $pop + $cur
}
function GenericCard([string]$sec, [string]$slug, $a) {
  $prio = ''
  if ($a.pinUntil) {
    try { if ((Get-Date) -le [datetime]::Parse([string]$a.pinUntil)) { $prio = '<span class="src-chip prio">PRIORITY · OncoC4</span>' } } catch {}
  }
  if ($sec -eq 'thirdparty') {
    $cat = 'oncology'
    if ($a.eyebrow -like 'Wire - HKEX 18A*') { $cat = 'ipo' }
    elseif ($a.eyebrow -like 'Wire - NMPA*') { $cat = 'policy' }
    elseif ($a.eyebrow -like '*licensing*') { $cat = 'deals' }
    $wch = if ($a.sourceType -eq 'official') { 'Official release' } else { 'Wire · auto feed' }
    return '<article class="card" data-cat="' + $cat + '">' +
      $prio + '<span class="cat-chip">' + $wch + '</span>' +
      '<h3><a href="story/' + $slug + '.html">' + (Esc $a.title) + '</a></h3>' +
      '<p>' + (Esc (Plain $a.dek)) + '</p>' +
      '<div class="meta"><span class="src-chip">' + (Esc $a.source) + '</span> · ' + (Esc $a.date) + '</div>' +
      '</article>'
  }
  $och = if ($a.sourceType -eq 'official') { 'OFFICIAL RELEASE' } else { 'WIRE · AUTO FEED' }
  return '<div class="off-card">' +
    $prio + '<span class="src-chip official">' + $och + '</span><span class="src-chip">' + (Esc $a.source) + '</span>' +
    '<h3><a href="story/' + $slug + '.html">' + (Esc $a.title) + '</a></h3>' +
    '<p>' + (Esc (Plain $a.dek)) + '</p>' +
    '<div class="meta">' + (Esc $a.source) + ' · ' + (Esc $a.date) + ' · discovered automatically</div>' +
    '<div class="off-actions"><a class="btn ghost" href="story/' + $slug + '.html">Read the full story</a></div>' +
    '</div>'
}

$nl = if ($raw.Contains("`r`n")) { "`r`n" } else { "`n" }
$genLog = @()
# junk-pattern gate: stored wires matching these cannot occupy freshness slots or the ticker
$junkRx = '(?i)(net worth|stock price|quote and history|price target|undervalued|overvalued|\bforum\b|podcast|dividend|earnings preview|ranked|top \d+)'
foreach ($sec in @('official','thirdparty','deals','policy')) {
  $members = @()
  foreach ($pr in $arts.PSObject.Properties) {
    $a = $pr.Value
    if (-not $a.sections) { continue }
    $inSec = $false
    foreach ($s in @($a.sections)) { if ($s -eq $sec) { $inSec = $true; break } }
    if (-not $inSec) { continue }
    $bp = BankPath $sec $pr.Name
    $hasBank = Test-Path -LiteralPath $bp
    $members += [pscustomobject]@{ Slug = $pr.Name; Score = (Get-Score $a $pr.Name $hasBank); HasBank = $hasBank; IsWire = [bool]$a.wire; Date = [string]$a.date; Title = [string]$a.title }
  }
  # reserved freshness slots: the newest wires always surface (curated cards would
  # otherwise occupy every slot and new stories would never be visible on the home page)
  $reserve = [Math]::Min(4, [Math]::Max(1, $Cap[$sec] - 4))
  $fresh = @($members | Where-Object { $_.IsWire -and ($_.Title -notmatch $junkRx) } | Sort-Object -Property Date -Descending | Select-Object -First $reserve)
  $freshSet = @{}
  foreach ($f in $fresh) { $freshSet[$f.Slug] = $true }
  $rest = @($members | Where-Object { -not $freshSet[$_.Slug] } | Sort-Object -Property Score -Descending | Select-Object -First ($Cap[$sec] - $fresh.Count))
  $window = @($fresh) + @($rest)
  $cards = @()
  foreach ($m in $window) {
    $bp = BankPath $sec $m.Slug
    if ($m.HasBank) { $cards += ([IO.File]::ReadAllText($bp)).TrimEnd() }
    else { $cards += (GenericCard $sec $m.Slug $arts.($m.Slug)) }
  }
  $body = ($cards -join $nl)
  $pattern = '(<!-- GEN:' + $sec + ' -->)([\s\S]*?)(<!-- /GEN:' + $sec + ' -->)'
  $mcount = ([regex]::Matches($raw, $pattern)).Count
  if ($mcount -ne 1) { throw "marker GEN:$sec found $mcount times" }
  $raw = [regex]::Replace($raw, $pattern, ('${1}' + $nl + $body + $nl + '${3}'))
  $genLog += ('grid ' + $sec + ': ' + $window.Count + '/' + $Cap[$sec])
}
# --- breaking-bar wire ticker: four newest wires, each linking to its internal page ---
$wireProps = @($arts.PSObject.Properties | Where-Object { $_.Value.wire -and (([string]$_.Value.title) -notmatch $junkRx) } |
  Sort-Object { [string]$_.Value.date } -Descending | Select-Object -First 4)
$wireLines = @()
foreach ($wp in $wireProps) {
  $t = ([string]$wp.Value.title).Replace('\', '\\').Replace("'", "\'")
  $wireLines += ("  {t:'" + $t + "', a:()=>{location.href='story/" + $wp.Name + ".html';}},")
}
$wireBody = ($wireLines -join $nl)
$wirePattern = '(// GEN:wire)([\s\S]*?)(// /GEN:wire)'
if (([regex]::Matches($raw, $wirePattern)).Count -ne 1) { throw 'marker GEN:wire not found exactly once' }
$raw = [regex]::Replace($raw, $wirePattern, ('${1}' + $nl + $wireBody + $nl + '${3}'))
$genLog += ('wire ticker: ' + $wireLines.Count + ' entries')

# --- Rolling Coverage sidebar widget: dynamic heading date + four newest stories ---
$rollHead = '🔴 Rolling Coverage — ' + (Get-Date).ToString('MMM d')
$rollProps = @($arts.PSObject.Properties | Where-Object {
    (-not $_.Value.wire) -or (([string]$_.Value.title) -notmatch $junkRx)
  } | Sort-Object { [string]$_.Value.date } -Descending | Select-Object -First 4)
$rollLines = @()
foreach ($rp in $rollProps) {
  $title = Esc ([string]$rp.Value.title)
  $rollLines += ('          <div class="roll-item"><span class="roll-time">' + ([string]$rp.Value.date) + '</span><a href="story/' + $rp.Name + '.html">' + $title + '</a></div>')
}
$rollBody = ($rollLines -join $nl)
$rollHeadPattern = '(<!-- GEN:rollhead -->)([\s\S]*?)(<!-- /GEN:rollhead -->)'
if (([regex]::Matches($raw, $rollHeadPattern)).Count -ne 1) { throw 'marker GEN:rollhead not found exactly once' }
$raw = [regex]::Replace($raw, $rollHeadPattern, ('${1}' + (Esc $rollHead) + '${3}'))
$rollPattern = '(<!-- GEN:roll -->)([\s\S]*?)(<!-- /GEN:roll -->)'
if (([regex]::Matches($raw, $rollPattern)).Count -ne 1) { throw 'marker GEN:roll not found exactly once' }
$raw = [regex]::Replace($raw, $rollPattern, ('${1}' + $nl + $rollBody + $nl + '${3}'))
$genLog += ('rolling coverage: ' + $rollLines.Count + ' items')

# --- hero side column: four newest stories from official / deals / industry only ---
$heroSecMap = [ordered]@{ official = 'Official news'; deals = 'Deals'; thirdparty = 'Industry' }
$heroLabelMap = @{ 0 = 'Priority · OncoC4'; 1 = 'Deals'; 2 = 'Official news'; 3 = 'Industry' }
$heroProps = @($arts.PSObject.Properties | Where-Object {
    $a = $_.Value
    $ok = $true
    if (([string]$a.title) -match $junkRx) { $ok = $false }
    $inSec = $false
    foreach ($s in @($a.sections)) { if ($heroSecMap.Contains($s)) { $inSec = $true } }
    if (-not $inSec) { $ok = $false }
    $ok
  } | ForEach-Object {
    $a = $_.Value
    $tier = 9
    if ($a.pinUntil) {
      try { if ((Get-Date) -le [datetime]::Parse([string]$a.pinUntil)) { $tier = 0 } } catch {}
    }
    if ($tier -eq 9 -and @($a.sections) -contains 'deals') {
      # deals tier requires an actual transaction keyword and excludes
      # conference-attendance / preview headlines ("heads to JP Morgan" class)
      if (([string]$a.title) -match '(?i)(licens|acquisit|purchas|joint venture|\bjv\b|co-develop|option agreement|partnership|deal)' -and
          ([string]$a.title) -notmatch '(?i)(heads to|heads toward|preview|agenda|what to expect|conference calendar)') { $tier = 1 }
      else { if (@($a.sections) -contains 'thirdparty') { $tier = 3 } else { $tier = 9 } }
    }
    elseif (@($a.sections) -contains 'official') {
      $txt = ([string]$a.title + ' ' + [string]$a.eyebrow + ' ' + [string]$a.dek)
      if ($txt -match '(?i)(clinical|trial|phase|result|data|readout|survival|approval|licens|acquisit|partnership|deal)') { $tier = 2 }
    }
    elseif (@($a.sections) -contains 'thirdparty') { $tier = 3 }
    [pscustomobject]@{ Name = $_.Name; Tier = $tier; Date = [string]$a.date; Value = $a }
  } | Where-Object { $_.Tier -le 3 } |
    Sort-Object @{ Expression = { $_.Tier } }, @{ Expression = { [datetime]$_.Date }; Descending = $true } |
    Select-Object -First 5)
$heroLines = @()
foreach ($hp in @($heroProps | Select-Object -Skip 1)) {
  $a = $hp.Value
  $label = $heroLabelMap[$hp.Tier]
  $src = [string]$a.source
  if (-not $src) { $src = 'OncoAsia desk' }
  $heroLines += '      <article>'
  $heroLines += ('        <span class="eyebrow blue">' + (Esc $label) + '</span>')
  $heroLines += ('        <h3><a href="story/' + $hp.Name + '.html">' + (Esc ([string]$a.title)) + '</a></h3>')
  $heroLines += ('        <div class="meta"><span class="src-chip">' + (Esc $src) + '</span> ' + ([string]$a.date) + '</div>')
  $heroLines += '      </article>'
}
$heroBody = ($heroLines -join $nl)
$heroPattern = '(<!-- GEN:heroside -->)([\s\S]*?)(<!-- /GEN:heroside -->)'
if (([regex]::Matches($raw, $heroPattern)).Count -ne 1) { throw 'marker GEN:heroside not found exactly once' }
$raw = [regex]::Replace($raw, $heroPattern, ('${1}' + $nl + $heroBody + $nl + '${3}'))
$genLog += ('hero side: ' + (@($heroProps | Select-Object -Skip 1).Count) + ' items')

# --- hero lead: the single newest qualifying story ---
$lead = $heroProps[0]
$la = $lead.Value
$llabel = $heroLabelMap[$lead.Tier]
$lsrc = [string]$la.source
if (-not $lsrc) { $lsrc = 'OncoAsia desk' }
$dek = [string]$la.dek
if (-not $dek -and $la.body) { $dek = [string]@($la.body)[0] }
if ($dek.Length -gt 320) { $dek = $dek.Substring(0, 320).TrimEnd() + '...' }
$leadLines = @(
  ('      <span class="eyebrow">' + (Esc $llabel) + '</span>'),
  ('      <h1><a href="story/' + $lead.Name + '.html">' + (Esc ([string]$la.title)) + '</a></h1>'),
  ('      <p class="dek">' + (Esc $dek) + '</p>'),
  ('      <div class="byline"><span class="src-chip official">' + (Esc $llabel) + '</span> <span class="src-chip">' + (Esc $lsrc) + '</span> · ' + ([string]$la.date) + '</div>')
)
$leadBody = ($leadLines -join $nl)
$leadPattern = '(<!-- GEN:hero -->)([\s\S]*?)(<!-- /GEN:hero -->)'
if (([regex]::Matches($raw, $leadPattern)).Count -ne 1) { throw 'marker GEN:hero not found exactly once' }
$raw = [regex]::Replace($raw, $leadPattern, ('${1}' + $nl + $leadBody + $nl + '${3}'))
$genLog += ('hero lead: ' + $lead.Name)

[IO.File]::WriteAllText("$Root\index.html", $raw, $Utf8)

# --- section hub pages: real URLs for each section (analytics + SEO), cards from corpus ---
$navBlock = [regex]::Match($raw, '(?s)<nav class="mainnav">.*?</nav>').Value
$footBlock = [regex]::Match($raw, '(?s)<footer.*?</footer>').Value
if (-not $navBlock -or -not $footBlock) { throw 'nav/footer block not found in index for hub pages' }
# hub pages live at the site root and have no #profile section of their own, so their nav needs
# the same anchor resolution the static pages get (#profile -> index.html#profile, # -> index.html)
$navHub = Set-ChromePaths $navBlock ''
$assetV = (Get-Date).ToString('yyyyMMddHHmm')
$hubDefs = @(
  @{ File = 'deals.html';    Sec = 'deals';      Title = 'Deals';           Sub = 'Licensing, acquisition and partnership deals across China biotech and oncology, tracked as they happen.' },
  @{ File = 'industry.html'; Sec = 'thirdparty'; Title = 'Industry News';   Sub = 'Trade-wire coverage of China biotech and oncology: trials, data, approvals and corporate moves.' },
  @{ File = 'ipo.html';      Sec = 'ipo';        Title = 'IPO Watch';       Sub = 'HKEX 18A, STAR and other listings for China biotech: filings, scrutiny and milestones.' },
  @{ File = 'official.html'; Sec = 'official';   Title = 'Official Filings'; Sub = 'Official filings and releases: HKEXnews announcements and regulatory disclosures, English first.' },
  @{ File = 'policy.html';   Sec = 'policy';     Title = 'Policy & NMPA';   Sub = 'NMPA, NHSA, CDE and cross-border rules affecting China biotech and oncology.' }
)
foreach ($hd in $hubDefs) {
  if ($hd.Sec -eq 'ipo') {
    $members = @($arts.PSObject.Properties | Where-Object {
        ((([string]$_.Value.title) + ' ' + ([string]$_.Value.eyebrow)) -match '(?i)\bIPO\b') -and (([string]$_.Value.title) -notmatch $junkRx)
      } | Sort-Object { [string]$_.Value.date } -Descending)
  } else {
    $members = @($arts.PSObject.Properties | Where-Object {
        $a = $_.Value
        (([string]$a.title) -notmatch $junkRx) -and (@($a.sections) -contains $hd.Sec)
      } | Sort-Object { [string]$_.Value.date } -Descending)
  }
  $cards = @()
  foreach ($mp in @($members | Select-Object -First 60)) {
    $bp = BankPath $hd.Sec $mp.Name
    if ($bp -and (Test-Path -LiteralPath $bp)) { $cards += ([IO.File]::ReadAllText($bp)).TrimEnd() }
    else { $cards += (GenericCard $hd.Sec $mp.Name $mp.Value) }
  }
  $hub = '<!doctype html>' + $nl + '<html lang="en">' + $nl + '<head>' + $nl +
    '<meta charset="utf-8">' + $nl +
    '<meta name="viewport" content="width=device-width, initial-scale=1">' + $nl +
    '<title>' + (Esc $hd.Title) + ' · OncoAsia</title>' + $nl +
    '<meta name="description" content="' + (Esc $hd.Sub) + '">' + $nl +
    '<link rel="canonical" href="' + $Base + '/' + $hd.File + '">' + $nl +
    '<link rel="icon" type="image/svg+xml" href="assets/logos/logo1.svg">' + $nl +
    '<link rel="stylesheet" href="assets/site.css?v=' + $assetV + '">' + $nl + '</head>' + $nl + '<body>' + $nl +
    $navHub + $nl +
    '<main class="wrap"><div class="section-head"><h1>' + (Esc $hd.Title) + '</h1>' +
    '<span style="font-size:12px;color:var(--mut)">' + (Esc $hd.Sub) + '</span></div>' + $nl +
    '<div class="news-grid">' + $nl + ($cards -join $nl) + $nl + '</div>' + $nl
  if ($hd.Sec -eq 'ipo') {
    $hub += '<p class="section-sub">The full live table with catalyst void-by dates lives on the front page: <a href="index.html#ipo">IPO Watch</a>.</p>' + $nl
  }
  $hub += '</main>' + $nl + $footBlock + $nl + '</body></html>' + $nl
  [IO.File]::WriteAllText("$Root\$($hd.File)", $hub, $Utf8)
  $genLog += ('hub ' + $hd.File + ': ' + $cards.Count + ' cards')
}

# --- widget pages: companies / markets share assets/widgets.js ---
$coSec = [regex]::Match($raw, '(?s)<section class="wrap companies-sec" id="companies">.*?</section>').Value
$wlSec = [regex]::Match($raw, '(?s)<section class="wrap profile-sec" id="profile">.*?</section>').Value
$wlSec = $wlSec.Replace('href="#companies"', 'href="companies.html"')
if (-not $coSec -or -not $wlSec) { throw 'widget section skeletons not found in index' }
# widget pages carry their own #profile section (extracted below), so keep the nav-profile anchor
# local; only the dead nav-lang href="#" needs resolving to index.html (where the toggle lives)
$navW = $navBlock.Replace('href="#"', 'href="index.html"')
$widgetDefs = @(
  @{ File = 'companies.html'; Title = 'Public Companies';   Sub = 'Directory of China biotech and oncology listings with live delayed quotes and watchlist stars.'; Sections = @($coSec, $wlSec) },
  @{ File = 'markets.html';   Title = 'Markets · Watchlist'; Sub = 'Your starred companies with live delayed quotes.'; Sections = @($wlSec) }
)
foreach ($wd in $widgetDefs) {
  $body = '<!doctype html>' + $nl + '<html lang="en">' + $nl + '<head>' + $nl +
    '<meta charset="utf-8">' + $nl +
    '<meta name="viewport" content="width=device-width, initial-scale=1">' + $nl +
    '<title>' + (Esc $wd.Title) + ' · OncoAsia</title>' + $nl +
    '<meta name="description" content="' + (Esc $wd.Sub) + '">' + $nl +
    '<link rel="canonical" href="' + $Base + '/' + $wd.File + '">' + $nl +
    '<link rel="icon" type="image/svg+xml" href="assets/logos/logo1.svg">' + $nl +
    '<link rel="stylesheet" href="assets/site.css?v=' + $assetV + '">' + $nl + '</head>' + $nl + '<body>' + $nl +
    $navW + $nl + '<main>' + $nl + ($wd.Sections -join $nl) + $nl
  if ($wd.File -eq 'markets.html') { $body += '<div id="coGroups" hidden></div>' + $nl }
  $body += '</main>' + $nl + $profModal + $nl + '<div class="toast" id="toast"></div>' + $nl + $footBlock + $nl +
    '<script src="assets/widgets.js?v=' + $assetV + '"></script>' + $nl + '</body></html>' + $nl
  [IO.File]::WriteAllText("$Root\$($wd.File)", $body, $Utf8)
  $genLog += ('widget page ' + $wd.File + ': ' + $wd.Sections.Count + ' sections')
}

# --- generate story pages ---
New-Item -ItemType Directory -Force -Path "$Root\story" | Out-Null
$slugs = @($arts.PSObject.Properties | ForEach-Object { $_.Name })
foreach ($slug in $slugs) {
  $a   = $arts.$slug
  $can = "$Base/story/$slug.html"
  $desc = MetaDesc $a
  $ld = NewsLd $a.title $desc $a.date $can
  Page "$Root\story\$slug.html" ($a.title + ' — OncoAsia') $desc $can (StoryBody $slug $a) $navStory $fotStory $ld
}

# --- static pages ---
$static = [ordered]@{
  'about' = @(
    '<h1>About OncoAsia</h1>',
    '<p>OncoAsia is an independent market watch for China biotech and oncology: HKEX 18A filings, licensing deals, NMPA and CDE policy, trial readouts and listed-company moves — summarized in English first, with every original source linked.</p>',
    '<h2>How we work</h2>',
    '<ul>',
    '<li>Every story links to its primary source: company releases, exchange filings or the original publisher.</li>',
    '<li>Summaries are condensed for preview; figures are quoted from the source document.</li>',
    '<li>Where a release is Chinese-only, the English rendering is shown first with the 原文 below.</li>',
    '<li>Nothing on this site is investment advice or medical advice.</li>',
    '</ul>',
    '<p>Questions or corrections: <a href="mailto:contact@oncoasia.com">contact@oncoasia.com</a>.</p>'
  )
  'contact' = @(
    '<h1>Contact</h1>',
    '<p>Corrections, takedown requests, press enquiries and partnership proposals: <a href="mailto:contact@oncoasia.com">contact@oncoasia.com</a>.</p>',
    '<p><!-- TODO: replace contact@oncoasia.com with the live inbox before launch --></p>'
  )
  'privacy' = @(
    '<h1>Privacy Policy</h1>',
    '<p><em>Last updated: December 2026.</em></p>',
    '<h2>What we store</h2>',
    '<p>OncoAsia does not run a user account system. Your profile, newsletter preferences and company watchlist are stored only in your own browser (localStorage); nothing is transmitted to a server.</p>',
    '<h2>Analytics and advertising</h2>',
    '<p>When analytics or advertising is enabled, a privacy consent choice will be presented first for visitors in regions that require it, and cookies will be used only as described at that point.</p>',
    '<h2>External links</h2>',
    '<p>Stories link to official releases and publishers. Those sites have their own privacy practices.</p>',
    '<h2>Contact</h2>',
    '<p>Privacy questions: <a href="mailto:contact@oncoasia.com">contact@oncoasia.com</a>.</p>'
  )
  'terms' = @(
    '<h1>Terms of Use</h1>',
    '<p><em>Last updated: December 2026.</em></p>',
    '<h2>Informational content only</h2>',
    '<p>All content on OncoAsia is news summarization for information purposes. Nothing here is investment advice, medical advice, or an offer or solicitation regarding any security. Clinical data quoted from studies or releases does not constitute efficacy or safety claims by OncoAsia.</p>',
    '<h2>Accuracy</h2>',
    '<p>Summaries are condensed from linked primary sources and checked against them, but errors are possible; the linked source document always governs.</p>',
    '<h2>Third-party content</h2>',
    '<p>Trademarks, logos and article content belong to their respective owners and are used for reference and identification.</p>'
  )
  '404' = @(
    '<h1>Page not found</h1>',
    '<p>The page you asked for does not exist. It may have been renamed, or the link may be mistyped.</p>',
    '<p><a href="index.html">← Back to the front page</a></p>'
  )
}
foreach ($name in $static.Keys) {
  $bodyHtml = ($static[$name] -join "`n")
  $desc = 'OncoAsia — China biotech and oncology market watch.'
  $ld = ''
  if ($name -eq 'about') {
    $ld = '<script type="application/ld+json">' + ([ordered]@{ '@context' = 'https://schema.org'; '@type' = 'AboutPage'; 'name' = 'About OncoAsia' } | ConvertTo-Json -Depth 5 -Compress) + '</script>'
  }
  $file = if ($name -eq '404') { "$Root\404.html" } else { "$Root\$name.html" }
  Page $file ($name.Substring(0,1).ToUpper() + $name.Substring(1) + ' — OncoAsia') $desc "$Base/$name.html" $bodyHtml $navRoot $fotRoot $ld
}

# --- sitemap + robots ---
$today = (Get-Date).ToString('yyyy-MM-dd')
$urls = @('<url><loc>' + $Base + '/</loc><lastmod>' + $today + '</lastmod><changefreq>daily</changefreq><priority>1.0</priority></url>')
foreach ($slug in $slugs) {
  $d = $arts.$slug.date
  if (-not $d) { $d = $today }
  $urls += '<url><loc>' + $Base + '/story/' + $slug + '.html</loc><lastmod>' + $d + '</lastmod><changefreq>monthly</changefreq><priority>0.8</priority></url>'
}
foreach ($name in @('about', 'contact', 'privacy', 'terms')) {
  $urls += '<url><loc>' + $Base + '/' + $name + '.html</loc><lastmod>' + $today + '</lastmod><changefreq>yearly</changefreq><priority>0.3</priority></url>'
}
foreach ($hd in $hubDefs) {
  $urls += '<url><loc>' + $Base + '/' + $hd.File + '</loc><lastmod>' + $today + '</lastmod><changefreq>daily</changefreq><priority>0.6</priority></url>'
}
foreach ($wd in $widgetDefs) {
  $urls += '<url><loc>' + $Base + '/' + $wd.File + '</loc><lastmod>' + $today + '</lastmod><changefreq>daily</changefreq><priority>0.4</priority></url>'
}
$sm = '<?xml version="1.0" encoding="UTF-8"?>' + "`n" + '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">' + "`n" + ($urls -join "`n") + "`n" + '</urlset>' + "`n"
[IO.File]::WriteAllText("$Root\sitemap.xml", $sm, $Utf8)
$rb = "User-agent: *`nAllow: /`n`nSitemap: $Base/sitemap.xml`n"
[IO.File]::WriteAllText("$Root\robots.txt", $rb, $Utf8)

# --- report ---
"home grids: " + ($genLog -join ' | ')
"story pages: $($slugs.Count)"
"static pages: $($static.Keys.Count - 1) + 404.html"
"sitemap urls: $($urls.Count)"
$missing = @()
foreach ($slug in $slugs) {
  $f = "$Root\story\$slug.html"
  if (-not (Test-Path -LiteralPath $f)) { $missing += $slug; continue }
  $t = [IO.File]::ReadAllText($f)
  if ($t -notmatch '<h1>' -or $t -notmatch 'rel="canonical"' -or $t -notmatch 'application/ld\+json') { $missing += "$slug(head)" }
}
if ($missing.Count) { 'VALIDATION FAIL: ' + ($missing -join ', ') } else { 'validation OK: every story page has h1 + canonical + JSON-LD' }