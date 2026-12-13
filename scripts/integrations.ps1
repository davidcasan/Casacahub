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
    Seerr: endereço externo do Jellyfin (links "assistir") = nome da NetBird
    Hub: portas do Caddy que embutem Jellyfin (18096) e Aurral (13001) com login automático
#>
param([switch]$Fix)
$ErrorActionPreference = 'Stop'
$Seerr  = 'C:\Users\Casaca Server\Apps\Seerr\config\settings.json'
$Bazarr = 'C:\ProgramData\Bazarr\config\config.yaml'
$PublicName = 'casacaserver.netbird.cloud'   # endereço padrão (funciona por IPv4 e IPv6 na NetBird)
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
$pUrl = "http://localhost:9696$(ArrBase Prowlarr)"
$synced = $false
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
          switch ($f.name) { 'prowlarrUrl' { $f.value = $pUrl } 'baseUrl' { $f.value = $want } 'apiKey' { $f.value = $key[$a] } }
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
    if ($f.prowlarrUrl.value -ne $pUrl) { $issues += "endereço do Prowlarr ($($f.prowlarrUrl.value))" }
    if (-not $issues) { Ok $a; continue }
    Bad "${a} no Prowlarr: $($issues -join ', ')"
    if ($Fix) {
      $f.apiKey.value = $key[$a]; $f.baseUrl.value = $want; $f.prowlarrUrl.value = $pUrl
      Api Prowlarr "/api/v1/applications/$($app.id)" 'Put' $app | Out-Null; Done "$a atualizado no Prowlarr"
      $synced = $true
    }
  }
  # reenvia os indexadores para Radarr/Sonarr com o endereço novo do Prowlarr
  if ($synced) { Api Prowlarr '/api/v1/command' 'Post' @{ name = 'ApplicationIndexerSync' } | Out-Null; Done 'sincronização de indexadores disparada' }
} catch { Bad "Prowlarr: $($_.Exception.Message)" }

# --- indexadores dentro de Radarr/Sonarr apontando para o endereço atual do Prowlarr ---
Write-Output 'Indexadores (Radarr/Sonarr -> Prowlarr)'
foreach ($a in 'Radarr', 'Sonarr') {
  try {
    $old = @(Api $a '/api/v3/indexer' | ForEach-Object { $_ } | Where-Object {
      $u = ($_.fields | Where-Object name -eq 'baseUrl').value
      $u -match '^http://localhost:9696/' -and -not $u.StartsWith("$pUrl/") })
    if (-not $old) { Ok "${a}: indexadores no endereço certo"; continue }
    Bad "${a}: $($old.Count) indexador(es) com endereço antigo do Prowlarr"
    if ($Fix) {
      foreach ($ix in $old) {
        $f = $ix.fields | Where-Object name -eq 'baseUrl'
        if ($f.value -match '/(\d+/)$') { $f.value = "$pUrl/$($matches[1])" }
        # forceSave: salva mesmo se o teste do indexador falhar (indexador fora do ar)
        Api $a "/api/v3/indexer/$($ix.id)?forceSave=true" 'Put' $ix | Out-Null
      }
      Done "${a}: $($old.Count) indexador(es) corrigido(s)"
    }
  } catch { Bad "${a} indexadores: $($_.Exception.Message)" }
}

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
      if ($e.apiKey -eq $key[$a] -and [int]$e.port -eq $port[$a] -and "$($e.baseUrl)" -eq (ArrBase $a)) { Ok "Seerr -> $($e.name)"; continue }
      Bad "Seerr -> $($e.name): chave, porta ou endereço base diferente"
      if ($Fix) {
        $e.apiKey = $key[$a]; $e.port = $port[$a]; $e.baseUrl = ArrBase $a
        $sid = $e.id; $body = $e | Select-Object * -ExcludeProperty id   # o Seerr recusa 'id' no corpo
        Invoke-RestMethod "http://127.0.0.1:5055/api/v1/settings/$($a.ToLower())/$sid" -Method Put -Headers $sh -ContentType 'application/json' -Body ($body | ConvertTo-Json -Depth 10) | Out-Null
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
  $ext = "http://${PublicName}:8096"
  if ("$($s.jellyfin.externalHostname)".TrimEnd('/') -eq $ext) { Ok 'Seerr: links do Jellyfin pelo nome da NetBird' } else {
    Bad "Seerr: endereço externo do Jellyfin é '$($s.jellyfin.externalHostname)' (esperado $ext)"
    if ($Fix) {
      Invoke-RestMethod 'http://127.0.0.1:5055/api/v1/settings/jellyfin' -Method Post -Headers @{ 'X-Api-Key' = $s.main.apiKey } -ContentType 'application/json' -Body (@{ externalHostname = $ext } | ConvertTo-Json) | Out-Null
      Done 'Seerr: endereço externo do Jellyfin atualizado'
    }
  }
} catch { Bad "Seerr: $($_.Exception.Message)" }

# --- Bazarr -> Radarr/Sonarr ---
Write-Output 'Bazarr -> Radarr/Sonarr'
function YSection($y, $name) { if ($y -match "(?ms)^$($name):\r?\n(.*?)(?=^\S)") { $matches[1] } else { '' } }
function YVal($sec, $k) { if ($sec -match "(?m)^\s+$($k):\s*'?([^'\r\n]*)'?") { $matches[1].Trim() } else { '' } }
try {
  $y = Get-Content $Bazarr -Raw
  $bk = YVal (YSection $y 'auth') 'apikey'
  $bBase = YVal (YSection $y 'general') 'base_url'
  foreach ($a in 'Radarr', 'Sonarr') {
    $lc = $a.ToLower(); $sec = YSection $y $lc
    $issues = @(); $form = @{}
    if ((YVal $sec 'apikey') -ne $key[$a]) { $issues += 'chave'; $form["settings-$lc-apikey"] = $key[$a] }
    if ((YVal $sec 'base_url') -ne (ArrBase $a)) { $issues += 'endereço base'; $form["settings-$lc-base_url"] = (ArrBase $a) }
    if (-not $issues) { Ok "Bazarr -> $a"; continue }
    Bad "Bazarr -> ${a}: $($issues -join ', ')"
    if ($Fix -and $bk) {
      Invoke-RestMethod "http://127.0.0.1:6767$bBase/api/system/settings" -Method Post -Headers @{ 'X-API-KEY' = $bk } -Body $form | Out-Null
      Done "Bazarr -> $a atualizado"
    }
  }
} catch { Bad "Bazarr: $($_.Exception.Message)" }

# --- Playarr/Novelarr -> Prowlarr ---
Write-Output 'Playarr/Novelarr -> Prowlarr'
$py = Get-ChildItem "$env:LOCALAPPDATA\Python\pythoncore-*\python.exe" -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
$readKv = @'
import sqlite3, sys, json
c = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro&immutable=1", uri=True)
print(json.dumps(dict(c.execute("select key, value from settings where key = 'api.key'").fetchall())))
'@
$kvFile = Join-Path $env:TEMP 'casacahub-kv.py'; Set-Content $kvFile $readKv -Encoding utf8
foreach ($app in @(
    @{ n = 'Playarr';  db = 'C:\Users\Casaca Server\Apps\Playarr\data\playarr.db'; port = 8790; embed = $false; host = 'localhost' },
    @{ n = 'Novelarr'; db = 'C:\CASACASERVER\Novelarr\data\novelarr.db';            port = 8792; embed = $true;  host = '127.0.0.1' })) {
  try {
    if (-not (Test-Path $app.db)) { continue }
    $kv = (& $py -I $kvFile $app.db) | ConvertFrom-Json
    $cur = Invoke-RestMethod "http://127.0.0.1:$($app.port)/api/settings" -Headers @{ 'X-Api-Key' = $kv.'api.key' }
    if ($cur.values) { $cur = $cur.values }
    $purl = "$($cur.'prowlarr.url')"
    $want = "http://$($app.host):9696$(ArrBase Prowlarr)"
    if ($purl.TrimEnd('/') -eq $want) { Ok "$($app.n) -> Prowlarr"; continue }
    Bad "$($app.n) -> Prowlarr: endereço $purl (esperado $want)"
    if ($Fix) {
      $vals = @{ 'prowlarr.url' = $want }
      $body = if ($app.embed) { @{ values = $vals } } else { $vals }
      Invoke-RestMethod "http://127.0.0.1:$($app.port)/api/settings" -Method Put -Headers @{ 'X-Api-Key' = $kv.'api.key' } -ContentType 'application/json' -Body ($body | ConvertTo-Json) | Out-Null
      Done "$($app.n) -> Prowlarr atualizado"
    }
  } catch { Bad "$($app.n): $($_.Exception.Message)" }
}
Remove-Item $kvFile -ErrorAction SilentlyContinue

# --- Hub: portas do Caddy para embutir Jellyfin/Aurral com login automático ---
Write-Output 'Hub (Caddy)'
foreach ($c in @(@{ n = 'hub'; p = 80; svc = 'jellyfin' }, @{ n = 'Jellyfin embutido'; p = 18096; svc = 'jellyfin' }, @{ n = 'Aurral embutido'; p = 13001; svc = 'aurral' })) {
  # sem sessão do hub, /__hub/sso redireciona direto ao serviço: prova que a rota chega no hub
  $code = 0
  try { $code = (Invoke-WebRequest "http://127.0.0.1:$($c.p)/__hub/sso/$($c.svc)" -UseBasicParsing -MaximumRedirection 0 -ErrorAction Stop).StatusCode }
  catch { if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode } }
  if ($code -in 302, 307) { Ok "$($c.n) (porta $($c.p))" } else { Bad "$($c.n) (porta $($c.p)): resposta $code. Confira o Caddyfile e se o hub está no ar" }
}

Write-Output ''
if ($script:bad) { Write-Output ("$($script:bad) problema(s)." + $(if (-not $Fix) { ' Rode com -Fix para corrigir.' } else { '' })); exit 1 }
Write-Output 'Tudo ligado.'
