# Pulls per-page view counts from the Google Analytics Data API (GA4) into content/analytics.json,
# which tools/build.ps1 already reads to score story popularity.
# Auth: service-account JSON key (PKCS#8) signed JWT -> OAuth2 access token. Pure PS 5.1 compatible.
# Usage: pwsh -File tools\get-ga4-views.ps1 -KeyPath content\ga4-key.json -PropertyId 123456789 [-Days 7] [-BasePath /oncoasia-site]
param(
  [string]$KeyPath = '',
  [string]$PropertyId = '',
  [int]$Days = 7,
  [string]$BasePath = '/oncoasia-site'
)
$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
if (-not $KeyPath) { $KeyPath = "$Root\content\ga4-key.json" }
$cfgPath = "$Root\content\ga4-config.json"
if (Test-Path -LiteralPath $cfgPath) {
  $cfg = [IO.File]::ReadAllText($cfgPath) | ConvertFrom-Json
  if ($cfg.propertyId) { $PropertyId = $cfg.propertyId }
  if ($cfg.basePath) { $BasePath = $cfg.basePath }
}
$tokPath = "$Root\content\ga4-token.json"
if (-not ((Test-Path -LiteralPath $KeyPath) -or (Test-Path -LiteralPath $tokPath))) { throw 'no GA4 credentials: provide content/ga4-key.json or content/ga4-token.json' }
if (-not $PropertyId) { throw 'no PropertyId (param or content/ga4-config.json)' }
if (-not $BasePath) { $BasePath = '' }

# --- DER helpers (PKCS#8 -> PKCS#1 -> RSAParameters) ---
function Read-DerLen([byte[]]$b, [ref]$i) {
  $len = $b[$i.Value]; $i.Value++
  if ($len -lt 0x80) { return $len }
  $n = $len -band 0x7F; $i.Value++
  $v = 0
  for ($k = 0; $k -lt $n; $k++) { $v = $v * 256 + $b[$i.Value]; $i.Value++ }
  return $v
}
function Import-Pkcs8([string]$pem) {
  $b64 = ($pem -replace '-----[^-]+-----', '') -replace '\s', ''
  $der = [Convert]::FromBase64String($b64)
  $i = 0
  if ($der[$i] -ne 0x30) { throw 'not a SEQUENCE' }
  $i++
  $null = Read-DerLen $der ([ref]$i)
  if ($der[$i] -ne 0x02) { throw 'expected version INTEGER' }
  $i++
  $null = Read-DerLen $der ([ref]$i)
  $i += $der[$i - 1]
  if ($der[$i] -ne 0x30) { throw 'expected algorithm SEQUENCE' }
  $i++
  $algLen = Read-DerLen $der ([ref]$i)
  $i += $algLen
  if ($der[$i] -ne 0x04) { throw 'expected OCTET STRING' }
  $i++
  $octLen = Read-DerLen $der ([ref]$i)
  $pkcs1 = $der[$i + 1 .. ($i + $octLen)]
  # parse PKCS#1 RSAPrivateKey
  $j = 0
  if ($pkcs1[$j] -ne 0x30) { throw 'not a PKCS1 SEQUENCE' }
  $j++
  $null = Read-DerLen $pkcs1 ([ref]$j)
  $nums = @()
  for ($n = 0; $n -lt 9; $n++) {
    if ($pkcs1[$j] -ne 0x02) { throw "expected INTEGER #$n" }
    $j++
    $len = Read-DerLen $pkcs1 ([ref]$j)
    $s = $j
    $hadZero = $false
    if ($pkcs1[$s] -eq 0 -and $len -gt 1) { $hadZero = $true; $s++; $len-- }
    $arr = @()
    for ($k = 0; $k -lt $len; $k++) { $arr += $pkcs1[$s + $k] }
    $j = $s + $len
    $nums += [byte[]]$arr
  }
  $rsa = New-Object System.Security.Cryptography.RSACryptoServiceProvider
  $p = New-Object System.Security.Cryptography.RSAParameters
  $p.Modulus = $nums[1]; $p.Exponent = $nums[2]; $p.D = $nums[3]
  $p.P = $nums[4]; $p.Q = $nums[5]; $p.DP = $nums[6]; $p.DQ = $nums[7]; $p.InverseQ = $nums[8]
  $rsa.ImportParameters($p)
  return $rsa
}
function B64Url([byte[]]$b) { return ([Convert]::ToBase64String($b)).TrimEnd('=').Replace('+', '-').Replace('/', '_') }

# --- build and sign the JWT (only needed for the service-account path) ---
$jwt = $null
if (-not (Test-Path -LiteralPath $tokPath)) {
$key = [IO.File]::ReadAllText($KeyPath) | ConvertFrom-Json
$email = $key.client_email
$tokUri = if ($key.token_uri) { $key.token_uri } else { 'https://oauth2.googleapis.com/token' }
$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$header = B64Url ([Text.Encoding]::UTF8.GetBytes('{"alg":"RS256","typ":"JWT"}'))
$claims = B64Url ([Text.Encoding]::UTF8.GetBytes(('{"iss":"' + $email + '","scope":"https://www.googleapis.com/auth/analytics.readonly","aud":"' + $tokUri + '","exp":' + ($now + 3600) + ',"iat":' + $now + '}')))
$signingInput = [Text.Encoding]::UTF8.GetBytes($header + '.' + $claims)
$rsa = Import-Pkcs8 $key.private_key
$sig = $rsa.SignData($signingInput, [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
$jwt = $header + '.' + $claims + '.' + (B64Url $sig)
}

# --- obtain an access token: refresh token (device flow) if present, else service-account JWT ---
$tokPath = "$Root\content\ga4-token.json"
if (Test-Path -LiteralPath $tokPath) {
  $t = [IO.File]::ReadAllText($tokPath) | ConvertFrom-Json
  $body = 'grant_type=' + [uri]::EscapeDataString('refresh_token') + '&client_id=' + [uri]::EscapeDataString($t.clientId) + '&refresh_token=' + [uri]::EscapeDataString($t.refreshToken)
  $secPath = "$Root\content\ga4-client-secret.txt"
  if (Test-Path -LiteralPath $secPath) {
    $body += '&client_secret=' + [uri]::EscapeDataString(([IO.File]::ReadAllText($secPath)).Trim())
  }
  $tok = Invoke-RestMethod -Uri 'https://oauth2.googleapis.com/token' -Method Post -ContentType 'application/x-www-form-urlencoded' -Body $body -TimeoutSec 60
  if (-not $tok.access_token) { throw 'refresh failed: ' + ($tok | ConvertTo-Json -Depth 3 -Compress) }
} else {
  $body = 'grant_type=' + [uri]::EscapeDataString('urn:ietf:params:oauth:grant-type:jwt-bearer') + '&assertion=' + [uri]::EscapeDataString($jwt)
  $tok = Invoke-RestMethod -Uri $tokUri -Method Post -ContentType 'application/x-www-form-urlencoded' -Body $body -TimeoutSec 60
  if (-not $tok.access_token) { throw 'token exchange failed: ' + ($tok | ConvertTo-Json -Depth 3 -Compress) }
}

# --- run the report ---
$rep = @{
  dimensions = @(@{ name = 'pagePath' })
  metrics    = @(@{ name = 'screenPageViews' })
  dateRanges = @(@{ startDate = ($Days.ToString() + 'daysAgo'); endDate = 'today' })
  limit      = 2000
} | ConvertTo-Json -Depth 6 -Compress
$r = Invoke-RestMethod -Uri ("https://analyticsdata.googleapis.com/v1beta/properties/" + $PropertyId + ":runReport") -Method Post -Headers @{ Authorization = ('Bearer ' + $tok.access_token) } -ContentType 'application/json' -Body $rep -TimeoutSec 120
if ($r.error) { throw 'runReport error: ' + ($r.error.message | ConvertTo-Json -Depth 3) }

$out = [ordered]@{}
foreach ($row in @($r.rows | Where-Object { $_ -and $_.dimensionValues })) {
  $p = [string]$row.dimensionValues[0].value
  if (-not $p) { continue }
  if ($BasePath -and $p.StartsWith($BasePath)) { $p = $p.Substring($BasePath.Length); if (-not $p) { $p = '/' } }
  if (-not $p.StartsWith('/')) { $p = '/' + $p }
  $out[$p.ToLower()] = [double]$row.metricValues[0].value
}
$tmp = "$Root\content\analytics.json.tmp"
[IO.File]::WriteAllText($tmp, ($out | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))
Move-Item -LiteralPath $tmp -Destination "$Root\content\analytics.json" -Force
"wrote $($out.Count) page paths to content/analytics.json (last $Days days)"