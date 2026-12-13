<#
  CasacaHub - instalador do CASACASERVER. Roda NO SERVIDOR, na sessão normal do usuário
  (área de trabalho/RDP; não por SSH, nem "como administrador").

    .\install.ps1                 # só confere: o que está instalado e o que falta
    .\install.ps1 -Resolve        # confere também se todos os downloads existem (sem baixar)
    .\install.ps1 -Apply          # instala o que falta + launchers, inicialização, tarefas, firewall
    .\install.ps1 -Apply -RestoreFrom "M:\CASACAHUB BKPS\casacahub-....zip"   # e restaura o backup
    .\install.ps1 -Apply -Only Radarr,Sonarr                                  # só alguns

  Servidor zerado, do começo:
    1. Windows + usuário "Casaca Server", logado.
    2. Baixar este repositório (git clone ou zip) para C:\Users\Casaca Server\Apps\CasacaHub
    3. powershell -ExecutionPolicy Bypass -File installer\install.ps1 -Apply -RestoreFrom <zip do backup>
    4. Aceitar um único pedido de administrador (Jellyfin, qBittorrent, Node, NetBird, firewall).
    5. No fim ele roda scripts\integrations.ps1 -Fix.

  O que já existe é pulado: rodar de novo é seguro.
#>
param(
  [switch]$Apply,
  [switch]$Resolve,
  [string[]]$Only,
  [string]$RestoreFrom,
  [string]$Components = "$PSScriptRoot\components.json",
  [switch]$SkipServerConfig,
  [switch]$AdminPart,          # uso interno: parte elevada
  [string]$AdminPlan
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$Root = Split-Path $PSScriptRoot -Parent
$U = 'C:\Users\Casaca Server'
$A = "$U\Apps"
$Cfg = "$Root\server-config"
$Dl = "$A\_dl"
$LogFile = "$env:TEMP\casacahub-install.log"
function Log($m, $c = 'Gray') { $l = "$(Get-Date -Format s) $m"; Write-Host $m -ForegroundColor $c; Add-Content $LogFile $l }
function X($s) { $s -replace '\{A\}', $A -replace '\{U\}', $U }
$gh = @{ 'User-Agent' = 'casacahub-installer'; Accept = 'application/vnd.github+json' }
if ($env:GITHUB_TOKEN) { $gh.Authorization = "Bearer $env:GITHUB_TOKEN" }

# ------------------------------------------------------------------ parte elevada
if ($AdminPart) {
  $plan = Get-Content $AdminPlan -Raw | ConvertFrom-Json
  foreach ($s in $plan) {
    try {
      Log "[admin] $($s.desc)" Cyan
      switch ($s.kind) {
        'exe'     { $p = Start-Process $s.file -ArgumentList $s.args -Wait -PassThru; if ($p.ExitCode) { throw "código $($p.ExitCode)" } }
        'msi'     { $p = Start-Process msiexec.exe -ArgumentList '/i', "`"$($s.file)`"", '/qn', '/norestart' -Wait -PassThru; if ($p.ExitCode) { throw "código $($p.ExitCode)" } }
        'winget'  { $wa = @('install', '--id', $s.id, '-e', '--silent', '--accept-package-agreements', '--accept-source-agreements', '--scope', 'machine')
                    if ($s.version) { $wa += @('--version', $s.version) }
                    & winget @wa; if ($LASTEXITCODE) { throw "winget $LASTEXITCODE" } }
        'reg'     { New-Item -Path $s.key -Force | Out-Null
                    foreach ($p in $s.values.PSObject.Properties) { Set-ItemProperty $s.key $p.Name $p.Value } }
        'fw'      { if (-not (Get-NetFirewallRule -DisplayName $s.rule.Name -ErrorAction SilentlyContinue)) {
                      $fa = @{ DisplayName = $s.rule.Name; Direction = 'Inbound'; Action = 'Allow'; Profile = $s.rule.Profile }
                      if ($s.rule.Protocol -and $s.rule.Protocol -ne 'Any') { $fa.Protocol = $s.rule.Protocol }
                      if ($s.rule.LocalPort -and $s.rule.LocalPort -ne 'Any') { $fa.LocalPort = $s.rule.LocalPort -split ',' }
                      if ($s.rule.Program -and $s.rule.Program -ne 'Any') { $fa.Program = $s.rule.Program }
                      New-NetFirewallRule @fa | Out-Null } }
      }
    } catch { Log "[admin] ERRO $($s.desc): $_" Red }
  }
  exit
}

# ------------------------------------------------------------------ verificações
if ($env:SSH_CLIENT -and $Apply) { throw 'Não rode -Apply por SSH: o token elevado do SSH deixa arquivos sem permissão para o usuário normal. Use a sessão da área de trabalho.' }
$me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if ($Apply -and $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw 'Rode sem "Executar como administrador": as partes que precisam de admin pedem permissão sozinhas.' }
Remove-Item $LogFile -ErrorAction SilentlyContinue
$mode = if ($Apply) { 'INSTALANDO' } elseif ($Resolve) { 'CONFERINDO DOWNLOADS' } else { 'CONFERINDO' }
Log "== CasacaHub install - $mode" Cyan

$comps = (Get-Content $Components -Raw | ConvertFrom-Json).components
if ($Only) { $Only = @($Only | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() }); $comps = $comps | Where-Object { $_.name -in $Only } }
$admin = New-Object System.Collections.ArrayList

# ------------------------------------------------------------------ downloads
function Get-Release($repo, $tag) {
  $api = if ($tag -eq 'latest') { "https://api.github.com/repos/$repo/releases/latest" } else { "https://api.github.com/repos/$repo/releases/tags/$tag" }
  Invoke-RestMethod $api -Headers $gh
}
function Resolve-Url($c) {
  switch ($c.type) {
    'node-zip'   { "https://nodejs.org/dist/v$($c.version)/node-v$($c.version)-win-x64.zip" }
    'node-msi'   { "https://nodejs.org/dist/v$($c.version)/node-v$($c.version)-x64.msi" }
    'source-zip' { "https://github.com/$($c.repo)/archive/refs/tags/$($c.tag).zip" }
    { $_ -in 'github-zip', 'github-exe' } {
      $r = Get-Release $c.repo $c.tag
      $a = $r.assets | Where-Object { $_.name -match $c.asset } | Select-Object -First 1
      if (-not $a) { throw "nenhum arquivo '$($c.asset)' na release $($r.tag_name)" }
      $a.browser_download_url }
    'web-exe' {
      $html = (Invoke-WebRequest $c.index -UseBasicParsing).Content
      $m = [regex]::Matches($html, $c.asset) | ForEach-Object { $_.Value } | Sort-Object -Unique | Select-Object -Last 1
      if (-not $m) { throw "nenhum '$($c.asset)' em $($c.index)" }
      $c.index.TrimEnd('/') + '/' + $m }
    default { $null }
  }
}
function Test-Url($link) {
  try { $r = Invoke-WebRequest $link -Method Head -UseBasicParsing -MaximumRedirection 5; $r.StatusCode -lt 400 } catch { $false }
}
function Get-File($link) {
  New-Item -ItemType Directory -Force $Dl | Out-Null
  $f = Join-Path $Dl ([IO.Path]::GetFileName(([uri]$link).AbsolutePath))
  if (-not (Test-Path $f)) { Log "   baixando $link"; Invoke-WebRequest $link -OutFile "$f.part" -UseBasicParsing; Move-Item "$f.part" $f }
  $f
}
function Expand-Into($zip, $dir) {
  # extrai e, se o zip tiver uma única pasta raiz, sobe o conteúdo dela
  $tmp = "$Dl\x-$([guid]::NewGuid().ToString('N').Substring(0,8))"
  Expand-Archive $zip $tmp -Force
  $items = @(Get-ChildItem $tmp)
  $src = if ($items.Count -eq 1 -and $items[0].PSIsContainer) { $items[0].FullName } else { $tmp }
  New-Item -ItemType Directory -Force $dir | Out-Null
  & robocopy $src $dir /E /NFL /NDL /NJH /NJS /NP | Out-Null
  Remove-Item $tmp -Recurse -Force
}
function Get-Python($ver) {
  $p = "$U\AppData\Local\Python\pythoncore-$ver-64\python.exe"
  if (Test-Path $p) { return $p }
  throw "Python $ver não encontrado (instale o componente 'Python $ver' antes)"
}
function Invoke-In($dir, $cmd, $nodeDir) {
  $old = $env:PATH
  if ($nodeDir) { $env:PATH = "$nodeDir;$env:PATH" }
  Push-Location $dir
  try {
    Log "   > $cmd"
    $ErrorActionPreference = 'Continue'
    cmd.exe /c $cmd 2>&1 | ForEach-Object { Add-Content $LogFile "     $_" }
    if ($LASTEXITCODE) { throw "falhou ($LASTEXITCODE): $cmd" }
  } finally { $ErrorActionPreference = 'Stop'; Pop-Location; $env:PATH = $old }
}

# ------------------------------------------------------------------ launchers primeiro (Seerr-build.ps1 mora aqui)
if ($Apply -and -not $SkipServerConfig) {
  Log '== launchers' Cyan
  New-Item -ItemType Directory -Force $A, 'C:\CASACASERVER\Novelarr' | Out-Null
  Get-ChildItem "$Cfg\launchers" -File | Where-Object { $_.Name -notlike 'Novelarr-*' } | ForEach-Object {
    if (-not (Test-Path "$A\$($_.Name)")) { Copy-Item $_.FullName $A; Log "   $($_.Name)" } }
  Get-ChildItem "$Cfg\launchers\Novelarr-*" | ForEach-Object {
    if (-not (Test-Path "C:\CASACASERVER\Novelarr\$($_.Name)")) { Copy-Item $_.FullName 'C:\CASACASERVER\Novelarr\'; Log "   $($_.Name)" } }
}

# ------------------------------------------------------------------ componentes
$missing = 0
foreach ($c in $comps) {
  $check = X $c.check
  $have = Test-Path $check
  $dir = if ($c.dir) { X $c.dir }
  if ($have) { Log ("  OK     {0}" -f $c.name) Green }
  else { Log ("  FALTA  {0}" -f $c.name) Yellow; $missing++ }

  if ($Resolve) {
    try {
      $url = Resolve-Url $c
      if ($url) { if (Test-Url $url) { Log "         download ok: $url" DarkGray } else { Log "         download QUEBRADO: $url" Red } }
      elseif ($c.type -eq 'git') {
        $ErrorActionPreference = 'Continue'
        $r = & git -c credential.interactive=never ls-remote $c.url HEAD 2>&1 | Where-Object { $_ -match '^[0-9a-f]{40}\s' }
        $ErrorActionPreference = 'Stop'
        if ($r) { Log "         git ok: $($c.url)" DarkGray }
        elseif ($c.private) { Log "         git PRIVADO: $($c.url) - antes do -Apply, faça login no GitHub neste usuário (ex.: gh auth login)" Yellow }
        else { Log "         git INACESSÍVEL: $($c.url)" Red } }
      elseif ($c.type -eq 'winget') { Log "         winget: $($c.id) $($c.version)" DarkGray }
      elseif ($c.type -eq 'python') { Log "         python install manager: py install $($c.version)" DarkGray }
    } catch { Log "         download QUEBRADO: $_" Red }
  }
  if (-not $Apply -or $have) { continue }

  try {
    switch ($c.type) {
      'python' {
        if (Get-Command py -ErrorAction SilentlyContinue) { Invoke-In $env:TEMP "py install $($c.version)" }
        else { [void]$admin.Add(@{ kind = 'winget'; id = 'Python.PythonInstallManager'; desc = 'Python install manager' }); Log '   (Python install manager vai na parte de admin; rode o instalador de novo depois)' Yellow }
      }
      'node-zip'   { Expand-Into (Get-File (Resolve-Url $c)) $dir }
      'node-msi'   { [void]$admin.Add(@{ kind = 'msi'; file = (Get-File (Resolve-Url $c)); desc = "Node.js $($c.version)" }) }
      'github-zip' { Expand-Into (Get-File (Resolve-Url $c)) $dir }
      'web-exe'    { [void]$admin.Add(@{ kind = 'exe'; file = (Get-File (Resolve-Url $c)); args = $c.args; desc = $c.name }) }
      'github-exe' { [void]$admin.Add(@{ kind = 'exe'; file = (Get-File (Resolve-Url $c)); args = $c.args; desc = $c.name }) }
      'winget'     { [void]$admin.Add(@{ kind = 'winget'; id = $c.id; version = $c.version; desc = $c.name }) }
      'source-zip' { Expand-Into (Get-File (Resolve-Url $c)) $dir }
      'git'        { Invoke-In (Split-Path $dir) "git clone `"$($c.url)`" `"$dir`"" }
    }
    if ($c.registry) {
      $vals = @{}; foreach ($p in $c.registry.values.PSObject.Properties) { $vals[$p.Name] = X $p.Value }
      [void]$admin.Add(@{ kind = 'reg'; key = $c.registry.key; values = $vals; desc = "registro $($c.name)" })
    }
    if ($c.extra) { & robocopy (Join-Path $Root $c.extra) $dir /E /NFL /NDL /NJH /NJS /NP | Out-Null }
    if ($c.venv) {
      $py = Get-Python $c.venv.python
      Invoke-In $dir "`"$py`" -m venv $($c.venv.dir)"
      Invoke-In $dir "$($c.venv.dir)\Scripts\python.exe -m pip install --upgrade pip"
      Invoke-In $dir "$($c.venv.dir)\Scripts\python.exe -m pip install -r $($c.venv.requirements)"
    }
    $nd = if ($c.node) { X $c.node }
    foreach ($cmd in @($c.commands)) { if ($cmd) { Invoke-In $dir ($cmd -replace '\{node\}', $nd) $nd } }
    if ($c.build) { Invoke-In $dir "powershell -NoProfile -ExecutionPolicy Bypass -File `"$(X $c.build)`"" }
    if (Test-Path $check) { Log "   instalado" Green } elseif ($c.admin -or $c.type -in 'winget', 'github-exe', 'web-exe', 'node-msi') { Log '   (termina na parte de admin)' DarkGray } else { Log "   AVISO: $check ainda não existe" Yellow }
  } catch { Log "   ERRO $($c.name): $_" Red }
}

# ------------------------------------------------------------------ inicialização, tarefas, firewall
if (-not $SkipServerConfig -and -not $Only) {
  Log '== inicialização com o Windows (HKCU Run)' Cyan
  $runPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
  $run = Get-Content "$Cfg\startup-run.json" -Raw | ConvertFrom-Json
  $cur = Get-ItemProperty $runPath
  foreach ($p in $run.PSObject.Properties) {
    if ($p.Name -like 'Mozilla*') { continue }
    if ($cur.($p.Name) -eq $p.Value) { continue }
    Log "  $($p.Name)"
    if ($Apply) { Set-ItemProperty $runPath $p.Name $p.Value }
  }
  Log '== tarefas agendadas' Cyan
  Get-ChildItem "$Cfg\tasks\*.xml" | Where-Object { $_.BaseName -notmatch '^(OneDrive|MicrosoftEdge|Google|Nv|CasacaHub Restaurar)' } | ForEach-Object {
    if (Get-ScheduledTask -TaskName $_.BaseName -ErrorAction SilentlyContinue) { return }
    Log "  $($_.BaseName)"
    if ($Apply) { Register-ScheduledTask -TaskName $_.BaseName -Xml (Get-Content $_.FullName -Raw) | Out-Null }
  }
  Log '== firewall' Cyan
  $fw = @(Get-Content "$Cfg\firewall.json" -Raw | ConvertFrom-Json)
  foreach ($r in $fw) {
    if ($r.Action -ne 'Allow') { continue }
    if (Get-NetFirewallRule -DisplayName $r.Name -ErrorAction SilentlyContinue) { continue }
    Log "  $($r.Name)"
    [void]$admin.Add(@{ kind = 'fw'; rule = $r; desc = "firewall: $($r.Name)" })
  }
}

# ------------------------------------------------------------------ parte de admin (um pedido só)
if ($Apply -and $admin.Count) {
  Log "== $($admin.Count) passo(s) precisam de administrador: aceite o pedido do Windows" Cyan
  $planFile = "$env:TEMP\casacahub-admin-plan.json"
  $admin | ConvertTo-Json -Depth 6 | Set-Content $planFile -Encoding UTF8
  $p = Start-Process powershell.exe -Verb RunAs -Wait -PassThru -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-AdminPart', '-AdminPlan', "`"$planFile`""
  Log "   parte de admin terminou (código $($p.ExitCode))"
} elseif ($admin.Count) {
  Log "  ($($admin.Count) passo(s) de admin seriam pedidos)" DarkGray
}

# ------------------------------------------------------------------ restaurar + religar
if ($Apply -and $RestoreFrom) {
  Log '== restaurando backup' Cyan
  & "$Root\scripts\restore.ps1" -Zip $RestoreFrom -Apply
  Log '== aguardando serviços subirem (60 s)' Cyan
  Start-Sleep 60
  & "$Root\scripts\integrations.ps1" -Fix
}

Log ''
if ($Apply) { Log "Fim. Log completo: $LogFile" Cyan }
elseif ($missing) { Log "$missing componente(s) faltando. Para instalar: -Apply" Yellow }
else { Log 'Tudo instalado.' Green }
