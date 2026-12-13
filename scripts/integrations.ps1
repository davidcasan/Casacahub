<#
  CasacaHub - confere (e com -Fix, religa) as integrações entre os serviços. Roda NO SERVIDOR.
  Lê as chaves de API direto dos arquivos de configuração de cada app. Nunca imprime chaves.

    .\integrations.ps1        # só confere
    .\integrations.ps1 -Fix   # corrige o que der pela API

  Ligações:
    Prowlarr -> Radarr, Sonarr   (Settings > Apps)
    Radarr/Sonarr -> qBittorrent (só confere)
    Seerr -> Radarr, Sonarr, Jellyfin
    Bazarr -> Radarr, Sonarr
#>
param([switch]$Fix)
$ErrorActionPreference = 'Stop'
$Seerr  = 'C:\Users\Casaca Server\Apps\Seerr\config\settings.json'
$Bazarr = 'C:\ProgramData\Bazarr\config\config.yaml'
$port = @{ Radarr = 7878; Sonarr = 8989; Prowlarr = 9696; Seerr = 5055; Bazarr = 6767; Jellyfin = 8096 }
$script:bad = 0
function Ok($m)   { Write-Output "  OK    $m" }
function Bad($m)  { Write-Output "  FALHA $m"; $script:bad++ }
function Done($m) { Write-Output "  FEITO $m" }

function ArrKey($a) { ([xml](Get-Content "C:\ProgramData\$a\config.xml")).Config.ApiKey }
function ArrBase($a) { $b = ([xml](Get-Content "C:\ProgramData\$a\config.xml")).Config.UrlBase; if ($b) { $b } else { '' } }
$key = @{}; foreach ($a in 'Radarr', 'Sonarr', 'Prowlarr') { try { $key[$a] = ArrKey $a } catch { Bad "$a sem config.xml" } }
function Api($svc, $path, $method = 'Get', $body) {
  $h = @{ 'X-Api-Key' = $key[$svc] }
  $u = "http://127.0.0.1:$($port[$svc])$(ArrBase $svc)$path"
  if ($body) { Invoke-RestMethod $u -Method $method -Headers $h -ContentType 'application/json' -Body ($body | ConvertTo-Json -Depth 20) }
  else { Invoke-RestMethod $u -Method $method -Headers $h }
}

# --- Prowlarr -> Radarr/Sonarr ---
Write-Output 'Prowlarr -> Radarr/Sonarr'
try {
  $apps = @(Api Prowlarr '/api/v1/applications' | ForEach-Object { $_ })
  foreach ($a in 'Radarr', 'Sonarr') {
    $want = "http://localhost:$($port[$a])$(ArrBase $a)"
    $app = $apps | Where-Object { $_.implementation -eq $a } | Select-Object -First 1
    if (-not $app) {
      Bad "$a não está nos Apps do Prowlarr"
      if ($Fix) {
        $s = Api Prowlarr '/api/v1/applications/schema' | ForEach-Object { $_ } | Where-Object { $_.implementation -eq $a } | Select-Object -First 1
        $s.name = $a; $s.syncLevel = 'fullSync'
        foreach ($f in $s.fields) {
          switch ($f.name) { 'prowlarrUrl' { $f.value = 'http://localhost:9696' } 'baseUrl' { $f.value = $want } 'apiKey' { $f.value = $key[$a] } }
        }
        Api Prowlarr '/api/v1/applications' 'Post' $s | Out-Null; Done "$a adicionado ao Prowlarr"
      }
      continue
    }
    $f = @{}; $app.fields | ForEach-Object { $f[$_.name] = $_ }
    $issues = @()
    # a API devolve a chave mascarada (********): usa o botão "Test" do Prowlarr
    try { Api Prowlarr '/api/v1/applications/test' 'Post' $app | Out-Null } catch { $issues += 'teste de conexão falhou (chave?)' }
    if ($f.baseUrl.value -ne $want) { $issues += "endereço ($($f.baseUrl.value))" }
    if (-not $issues) { Ok $a; continue }
    Bad "${a} no Prowlarr: $($issues -join ', ')"
    if ($Fix) {
      $f.apiKey.value = $key[$a]; $f.baseUrl.value = $want
      Api Prowlarr "/api/v1/applications/$($app.id)" 'Put' $app | Out-Null; Done "$a atualizado no Prowlarr"
    }
  }
} catch { Bad "Prowlarr: $($_.Exception.Message)" }

# --- Radarr/Sonarr -> qBittorrent ---
Write-Output 'Radarr/Sonarr -> qBittorrent'
foreach ($a in 'Radarr', 'Sonarr') {
  try {
    $dc = @(Api $a '/api/v3/downloadclient' | ForEach-Object { $_ } | Where-Object { $_.implementation -eq 'QBittorrent' -and $_.enable })
    if (-not $dc) { Bad "$a sem qBittorrent ativo"; continue }
    $r = Api $a "/api/v3/downloadclient/test" 'Post' $dc[0]
    Ok "$a -> qBittorrent (teste passou)"
  } catch { Bad "${a} -> qBittorrent: $($_.Exception.Message)" }
}

# --- Seerr -> Radarr/Sonarr/Jellyfin ---
Write-Output 'Seerr -> Radarr/Sonarr/Jellyfin'
try {
  $s = Get-Content $Seerr -Raw | ConvertFrom-Json
  $sh = @{ 'X-Api-Key' = $s.main.apiKey }
  foreach ($a in 'Radarr', 'Sonarr') {
    $list = @($s.($a.ToLower()))
    if (-not $list) { Bad "Seerr sem $a configurado (configure em Settings > Services)"; continue }
    foreach ($e in $list) {
      if ($e.apiKey -eq $key[$a] -and [int]$e.port -eq $port[$a]) { Ok "Seerr -> $($e.name)"; continue }
      Bad "Seerr -> $($e.name): chave ou porta diferente"
      if ($Fix) {
        $e.apiKey = $key[$a]; $e.port = $port[$a]; $e.baseUrl = ArrBase $a
        Invoke-RestMethod "http://127.0.0.1:5055/api/v1/settings/$($a.ToLower())/$($e.id)" -Method Put -Headers $sh -ContentType 'application/json' -Body ($e | ConvertTo-Json -Depth 10) | Out-Null
        Done "Seerr -> $($e.name) atualizado"
      }
    }
  }
  $jk = $s.jellyfin.apiKey
  $jok = $false
  foreach ($h in @(@{ 'Authorization' = "MediaBrowser Token=`"$jk`"" }, @{ 'X-Emby-Token' = $jk })) {
    try { Invoke-RestMethod 'http://127.0.0.1:8096/System/Info' -Headers $h | Out-Null; $jok = $true; break } catch {}
  }
  if ($jok) { Ok 'Seerr -> Jellyfin' } else {
    Bad 'Seerr -> Jellyfin: chave recusada. Gere uma no Jellyfin (Painel > Chaves de API) e cole no Seerr (Settings > Jellyfin)'
  }
} catch { Bad "Seerr: $($_.Exception.Message)" }

# --- Bazarr -> Radarr/Sonarr ---
Write-Output 'Bazarr -> Radarr/Sonarr'
try {
  $y = Get-Content $Bazarr -Raw
  $bk = if ($y -match "(?ms)^auth:.*?\n\s+apikey:\s*'?([0-9a-f]+)") { $matches[1] }
  foreach ($a in 'Radarr', 'Sonarr') {
    $lc = $a.ToLower()
    $cur = if ($y -match "(?ms)^$($lc):.*?\n\s+apikey:\s*'?([0-9a-f]*)") { $matches[1] }
    if ($cur -eq $key[$a]) { Ok "Bazarr -> $a"; continue }
    Bad "Bazarr -> ${a}: chave diferente"
    if ($Fix -and $bk) {
      Invoke-RestMethod "http://127.0.0.1:6767/api/system/settings" -Method Post -Headers @{ 'X-API-KEY' = $bk } -Body @{ "settings-$lc-apikey" = $key[$a] } | Out-Null
      Done "Bazarr -> $a atualizado"
    }
  }
} catch { Bad "Bazarr: $($_.Exception.Message)" }

Write-Output ''
if ($script:bad) { Write-Output ("$($script:bad) problema(s)." + $(if (-not $Fix) { ' Rode com -Fix para corrigir.' } else { '' })); exit 1 }
Write-Output 'Tudo ligado.'
