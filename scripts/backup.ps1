<#
  CasacaHub - backup das configurações do CASACASERVER.
  Roda NO SERVIDOR, pela tarefa agendada "CasacaHub Backup" (usuário normal, nunca por SSH:
  arquivos criados com o token elevado do SSH quebram as permissões dos apps).

  - Copia as pastas de dados de cada serviço (sem cache/logs/capas regeneráveis).
  - Bancos SQLite são copiados com a API de backup do SQLite (cópia consistente com o app rodando).
  - Exporta a "casa": launchers, tarefas agendadas, HKCU Run, regras de firewall.
  - Gera um zip por execução em $Dest e mantém os $Keep mais recentes.
  -Full inclui também metadados do Jellyfin e capas dos *arr (maior, regenerável).

  O zip contém chaves de API: fica no servidor, nunca vai para o git.
#>
param(
  [string]$Dest = "D:\CasacaHub-backups",
  [int]$Keep = 14,
  [switch]$Full
)
$ErrorActionPreference = 'Continue'
$U    = "C:\Users\Casaca Server"
$Apps = "$U\Apps"

# name = pasta no zip; path = origem; exclude = subpastas ignoradas (nomes de diretório)
$targets = @(
  @{ name='Radarr';      path='C:\ProgramData\Radarr';   exclude=@('logs','Backups','MediaCover','Sentry') }
  @{ name='Sonarr';      path='C:\ProgramData\Sonarr';   exclude=@('logs','Backups','MediaCover','Sentry') }
  @{ name='Prowlarr';    path='C:\ProgramData\Prowlarr'; exclude=@('logs','Backups','Sentry') }
  @{ name='Bazarr';      path='C:\ProgramData\Bazarr';   exclude=@('log','cache','backup') }
  @{ name='Seerr';       path="$Apps\Seerr\config";      exclude=@('logs','cache') }
  @{ name='Jellyfin';    path="$U\Videos\Jellyfin";      exclude=@('cache','log','metadata','transcodes') }
  @{ name='Aurral';      path='C:\ProgramData\Aurral';   exclude=@('logs','cache') }
  @{ name='Playarr';     path="$Apps\Playarr\data";      exclude=@('cache') }
  @{ name='Novelarr';    path='C:\CASACASERVER\Novelarr\data'; exclude=@('cache') }
  @{ name='qBittorrent'; path="$U\AppData\Local\qBittorrent";  exclude=@('logs') }
  @{ name='qBittorrent-ini'; path="$U\AppData\Roaming\qBittorrent"; exclude=@() }
  @{ name='Mylar3';      path="$Apps\Mylar3\data";       exclude=@('logs','cache') }
  @{ name='slskd';       path='C:\ProgramData\slskd';    exclude=@('logs') }
)
if ($Full) {
  foreach ($t in $targets) { $t.exclude = @($t.exclude | Where-Object { $_ -notin 'metadata','MediaCover' }) }
}

$stamp = Get-Date -Format 'yyyy-MM-dd_HHmm'
$work  = Join-Path $env:TEMP "casacahub-backup-$stamp"
New-Item -ItemType Directory -Force $work, $Dest | Out-Null
$log = Join-Path $work 'backup.log'
function Log($m) { $l = "$(Get-Date -Format s) $m"; Write-Output $l; Add-Content $log $l }

# Prefere o python.exe real (o atalho de WindowsApps cria um processo filho)
$py = Get-ChildItem "$env:LOCALAPPDATA\Python\pythoncore-*\python.exe" -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1 -ExpandProperty FullName
if (-not $py) { $py = (Get-Command python -ErrorAction SilentlyContinue).Source }
if (-not $py) { $py = (Get-Command py -ErrorAction SilentlyContinue).Source }
$sqliteCopy = @'
import sqlite3, sys
src, dst = sys.argv[1], sys.argv[2]
s = sqlite3.connect(f"file:{src}?mode=ro", uri=True, timeout=30)
d = sqlite3.connect(dst)
with d: s.backup(d)
d.close(); s.close()
'@
$sqliteScript = Join-Path $work '_sqlite_copy.py'
Set-Content $sqliteScript $sqliteCopy -Encoding utf8

foreach ($t in $targets) {
  if (-not (Test-Path $t.path)) { Log "PULADO $($t.name): $($t.path) não existe"; continue }
  $to = Join-Path $work "data\$($t.name)"
  $xd = @($t.exclude | ForEach-Object { Join-Path $t.path $_ })
  # /XF: bancos e seus -wal/-shm são tratados abaixo
  $rc = @($t.path, $to, '/E', '/R:1', '/W:1', '/NFL', '/NDL', '/NJH', '/NJS', '/NP', '/XF', '*.db-wal', '*.db-shm', '*.sqlite-wal', '*.sqlite-shm', '*.db-journal')
  if ($xd.Count) { $rc += "/XD"; $rc += $xd }
  & robocopy @rc | Out-Null
  if ($LASTEXITCODE -ge 8) { Log "ERRO robocopy $($t.name) (código $LASTEXITCODE)" }

  # Recopia os bancos SQLite de forma consistente
  if ($py) {
    Get-ChildItem $t.path -Recurse -File -Include *.db, *.sqlite, *.sqlite3 -ErrorAction SilentlyContinue |
      Where-Object { $p = $_.FullName; -not ($xd | Where-Object { $p.StartsWith($_ + '\') }) } |
      ForEach-Object {
        $rel = $_.FullName.Substring($t.path.Length).TrimStart('\')
        $dst = Join-Path $to $rel
        New-Item -ItemType Directory -Force (Split-Path $dst) | Out-Null
        Remove-Item $dst -Force -ErrorAction SilentlyContinue
        # Limite de 120 s: alguns apps (ex.: Aurral server-owner.sqlite) seguram trava exclusiva
        $pr = Start-Process $py -ArgumentList '-I', "`"$sqliteScript`"", "`"$($_.FullName)`"", "`"$dst`"" -WindowStyle Hidden -PassThru
        if (-not $pr.WaitForExit(120000)) { $pr | Stop-Process -Force; Get-CimInstance Win32_Process -Filter "ParentProcessId=$($pr.Id)" | ForEach-Object { Stop-Process -Id $_.ProcessId -Force } }
        if (-not $pr.HasExited -or $pr.ExitCode -ne 0) { Log "AVISO sqlite $($t.name)\${rel} - backup online falhou, ficou a cópia de arquivo"; Copy-Item $_.FullName $dst -Force -ErrorAction SilentlyContinue }
      }
  }
  Log "OK $($t.name)"
}

# Backups nativos mais recentes dos *arr (servem para "Restore" pela própria UI)
foreach ($a in 'Radarr','Sonarr','Prowlarr') {
  $z = Get-ChildItem "C:\ProgramData\$a\Backups\scheduled\*.zip" -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if ($z) { New-Item -ItemType Directory -Force "$work\arr-native" | Out-Null; Copy-Item $z.FullName "$work\arr-native\" }
}

# A "casa": launchers, tarefas, inicialização, firewall
$h = "$work\server-config"
New-Item -ItemType Directory -Force "$h\launchers", "$h\tasks" | Out-Null
Get-ChildItem $Apps -File -Include *.cmd, *.vbs, *.ps1 -Depth 0 -ErrorAction SilentlyContinue | Copy-Item -Destination "$h\launchers"
Get-ChildItem "$Apps\*" -File -Include *.cmd, *.vbs, *.ps1 -ErrorAction SilentlyContinue | Copy-Item -Destination "$h\launchers"
Get-ChildItem 'C:\CASACASERVER\Novelarr\*' -File -Include *.cmd, *.vbs -ErrorAction SilentlyContinue | Copy-Item -Destination "$h\launchers"
Get-ScheduledTask | Where-Object { $_.TaskPath -eq '\' } | ForEach-Object {
  Export-ScheduledTask -TaskName $_.TaskName | Out-File -Encoding utf8 ("$h\tasks\" + ($_.TaskName -replace '[\\/:*?"<>|]', '_') + '.xml')
}
Get-ItemProperty HKCU:\Software\Microsoft\Windows\CurrentVersion\Run | Select-Object * -ExcludeProperty PS* | ConvertTo-Json | Out-File -Encoding utf8 "$h\startup-run.json"
& netsh advfirewall export "$h\firewall.wfw" | Out-Null
Log 'OK server-config'

# Compacta e aplica retenção
$zip = Join-Path $Dest "casacahub-$stamp.zip"
Compress-Archive -Path "$work\*" -DestinationPath $zip -CompressionLevel Optimal
Log ("ZIP {0} ({1:N0} MB)" -f $zip, ((Get-Item $zip).Length / 1MB))
Copy-Item $log (Join-Path $Dest "casacahub-$stamp.log")
Remove-Item $work -Recurse -Force
Get-ChildItem "$Dest\casacahub-*.zip" | Sort-Object Name -Descending | Select-Object -Skip $Keep | ForEach-Object {
  Remove-Item $_.FullName -Force
  Remove-Item ($_.FullName -replace '\.zip$', '.log') -Force -ErrorAction SilentlyContinue
}
