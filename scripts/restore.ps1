<#
  CasacaHub - restauração a partir de um zip do backup.ps1.  Roda NO SERVIDOR.

  Por padrão é SIMULAÇÃO: mostra o que faria. Para valer, use -Apply.

    .\restore.ps1                                  # simula com o zip mais recente
    .\restore.ps1 -Apply                           # restaura tudo
    .\restore.ps1 -Apply -Services Radarr,Sonarr   # só alguns
    .\restore.ps1 -Apply -ServerConfig             # também reimporta tarefas agendadas e HKCU Run
    .\restore.ps1 -Zip "M:\CASACAHUB BKPS\casacahub-....zip" -Apply

  Para cada serviço: encerra os processos, guarda a pasta atual em <pasta>.antes-restore
  (só a última), copia a do backup por cima, apaga -wal/-shm órfãos e religa pela entrada do HKCU Run.

  Por SSH não roda direto (token elevado quebra permissões dos apps): ele se reagenda como
  tarefa "CasacaHub Restaurar" no usuário normal e mostra o log em %TEMP%\casacahub-restore.log.
#>
param(
  [string]$Zip,
  [string[]]$Services,
  [switch]$Apply,
  [switch]$ServerConfig,
  [switch]$NoStart,
  [switch]$NoSnapshot,
  [switch]$InTask
)
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'targets.ps1')
$log = Join-Path $env:TEMP 'casacahub-restore.log'
function Log($m) { $l = "$(Get-Date -Format s) $m"; Write-Output $l; Add-Content $log $l }

# --- Por SSH: reagenda como tarefa do usuário e acompanha ---
if ($env:SSH_CLIENT -and -not $InTask) {
  $argv = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-InTask')
  if ($Zip)          { $argv += @('-Zip', "`"$Zip`"") }
  if ($Services)     { $argv += @('-Services', ($Services -join ',')) }
  if ($Apply)        { $argv += '-Apply' }
  if ($ServerConfig) { $argv += '-ServerConfig' }
  if ($NoStart)      { $argv += '-NoStart' }
  if ($NoSnapshot)   { $argv += '-NoSnapshot' }
  $sid = ([System.Security.Principal.WindowsIdentity]::GetCurrent()).User.Value
  $a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ($argv -join ' ')
  $p = New-ScheduledTaskPrincipal -UserId $sid -LogonType Interactive
  Register-ScheduledTask -TaskName 'CasacaHub Restaurar' -Action $a -Principal $p -Force | Out-Null
  Remove-Item $log -ErrorAction SilentlyContinue
  Start-ScheduledTask 'CasacaHub Restaurar'
  Write-Output 'Rodando como tarefa "CasacaHub Restaurar"...'
  $seen = 0
  do {
    Start-Sleep 3
    if (Test-Path $log) { $lines = @(Get-Content $log); $lines | Select-Object -Skip $seen; $seen = $lines.Count }
  } while ((Get-ScheduledTask 'CasacaHub Restaurar').State -eq 'Running')
  if (Test-Path $log) { @(Get-Content $log) | Select-Object -Skip $seen }
  Unregister-ScheduledTask 'CasacaHub Restaurar' -Confirm:$false
  exit
}

if ($InTask) { Remove-Item $log -ErrorAction SilentlyContinue }
if ($Services) { $Services = @($Services | ForEach-Object { $_ -split "," } | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
$mode = if ($Apply) { 'APLICANDO' } else { 'SIMULAÇÃO (use -Apply para valer)' }

if (-not $Zip) {
  $Zip = Get-ChildItem 'D:\CasacaHub-backups\casacahub-*.zip' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $Zip -or -not (Test-Path $Zip)) { Log "ERRO zip não encontrado: $Zip"; exit 1 }
Log "$mode - zip: $Zip"

$work = Join-Path $env:TEMP 'casacahub-restore'
Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
Expand-Archive $Zip $work -Force
Log 'zip extraído'

$sel = $Targets | Where-Object { -not $Services -or $_.name -in $Services -or ($_.name -eq 'qBittorrent-ini' -and 'qBittorrent' -in $Services) }
$sel = @($sel | Where-Object { Test-Path (Join-Path $work "data\$($_.name)") })
if (-not $sel) { Log ('ERRO nada a restaurar (nomes válidos: ' + (($Targets.name) -join ', ') + ')'); exit 1 }

$runKey = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'

function Stop-Target($t) {
  $all = @(Get-CimInstance Win32_Process)
  $procs = @($all | Where-Object {
    $_.ProcessId -ne $PID -and ("$($_.ExecutablePath) $($_.CommandLine)" -match $t.stop) -and $_.CommandLine -notmatch 'restore\.ps1|backup\.ps1'
  })
  # inclui os filhos (ex.: cmd do launcher -> node do Seerr, que roda com caminho relativo)
  $ids = @{}; $procs | ForEach-Object { $ids[$_.ProcessId] = $true }
  do {
    $kids = @($all | Where-Object { $ids[$_.ParentProcessId] -and -not $ids[$_.ProcessId] -and $_.Name -ne 'conhost.exe' })
    $kids | ForEach-Object { $ids[$_.ProcessId] = $true; $procs += $_ }
  } while ($kids)
  # launchers (wscript/cmd com laço de reinício) primeiro, depois o resto
  $procs = @($procs | Sort-Object { if ($_.Name -match 'wscript|cmd') { 0 } else { 1 } })
  foreach ($p in $procs) {
    Log "  parar $($p.Name) ($($p.ProcessId))"
    if ($Apply) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
  }
  if ($Apply -and $procs) { Start-Sleep 3 }
}

$started = @{}
foreach ($t in $sel) {
  $src = Join-Path $work "data\$($t.name)"
  Log "== $($t.name) -> $($t.path)"
  Stop-Target $t

  if (-not $NoSnapshot -and (Test-Path $t.path)) {
    $snap = "$($t.path).antes-restore"
    Log "  guardar estado atual em $snap"
    if ($Apply) {
      Remove-Item $snap -Recurse -Force -ErrorAction SilentlyContinue
      $xd = @($t.exclude | ForEach-Object { Join-Path $t.path $_ })
      $rc = @($t.path, $snap, '/E', '/R:1', '/W:1', '/NFL', '/NDL', '/NJH', '/NJS', '/NP')
      if ($xd.Count) { $rc += '/XD'; $rc += $xd }
      & robocopy @rc | Out-Null
    }
  }

  # bancos restaurados: -wal/-shm antigos no destino corromperiam o banco novo
  Get-ChildItem $src -Recurse -File -Include *.db, *.sqlite, *.sqlite3 | ForEach-Object {
    $rel = $_.FullName.Substring($src.Length).TrimStart('\')
    foreach ($suf in '-wal', '-shm', '-journal') {
      $old = Join-Path $t.path "$rel$suf"
      if (Test-Path $old) { Log "  apagar $rel$suf"; if ($Apply) { Remove-Item $old -Force } }
    }
  }

  $n = (Get-ChildItem $src -Recurse -File).Count
  Log "  copiar $n arquivos do backup"
  if ($Apply) {
    & robocopy $src $t.path /E /R:2 /W:2 /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) { Log "  ERRO robocopy ($LASTEXITCODE)" }
  }
}

if ($ServerConfig -and (Test-Path "$work\server-config")) {
  Log '== server-config'
  Get-ChildItem "$work\server-config\tasks\*.xml" | ForEach-Object {
    $name = $_.BaseName
    if ($name -match '^(CasacaHub Restaurar|OneDrive|MicrosoftEdge|Google|Nv)') { return }
    $exists = [bool](Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue)
    Log ("  tarefa '$name'" + $(if ($exists) { ' (substituir)' } else { ' (criar)' }))
    if ($Apply) { Register-ScheduledTask -TaskName $name -Xml (Get-Content $_.FullName -Raw) -Force | Out-Null }
  }
  $run = Get-Content "$work\server-config\startup-run.json" -Raw | ConvertFrom-Json
  foreach ($pr in $run.PSObject.Properties) {
    if ($runKey.($pr.Name) -ne $pr.Value) {
      Log "  HKCU Run '$($pr.Name)'"
      if ($Apply) { Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' $pr.Name $pr.Value }
    }
  }
  $runKey = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
  Log '  firewall: não é reimportado automaticamente (precisa de admin): netsh advfirewall import server-config\firewall.wfw'
}

if (-not $NoStart) {
  foreach ($t in $sel) {
    if ($started[$t.run]) { continue }
    $started[$t.run] = $true
    $cmd = $runKey.($t.run)
    if (-not $cmd) { Log "AVISO sem entrada HKCU Run '$($t.run)': inicie $($t.name) à mão"; continue }
    Log "iniciar $($t.run)"
    if ($Apply) { Start-Process cmd.exe -ArgumentList '/c', "start `"`" $cmd" -WindowStyle Hidden }
  }
}

Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
Log 'fim. Depois de restaurar, rode integrations.ps1 para conferir as ligações entre os serviços.'
