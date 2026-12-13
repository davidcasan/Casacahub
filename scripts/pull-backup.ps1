<#
  CasacaHub - cópia do backup do servidor para este PC.
  Roda NESTE PC (tarefa "CasacaHub Backup - copiar"): busca por SSH o zip mais recente
  de D:\CasacaHub-backups no CASACASERVER e mantém só ele em $Dest.
  Usa o alias SSH do ~/.ssh/config (chave, sem senha).
#>
param(
  [string]$Dest = 'M:\CASACAHUB BKPS',
  [string]$SshHost = 'darkkitchen-servidor',
  [string]$RemoteDir = 'D:/CasacaHub-backups',
  # OpenSSH do Git: o do Windows recusa o ~/.ssh/config por causa das permissões do arquivo
  [string]$GitBin = 'C:\Program Files\Git\usr\bin'
)
$ErrorActionPreference = 'Continue'
New-Item -ItemType Directory -Force $Dest | Out-Null
Set-Location -LiteralPath $Dest  # scp do Git confunde 'M:' com nome de host: usar caminhos relativos
$log = Join-Path $Dest 'copia.log'
function Log($m) { $l = "$(Get-Date -Format s) $m"; Write-Output $l; Add-Content $log $l }

try {
  $name = (& "$GitBin\ssh.exe" -o BatchMode=yes $SshHost "(Get-ChildItem '$RemoteDir\casacahub-*.zip' | Sort-Object Name -Descending | Select-Object -First 1).Name" | Select-Object -Last 1)
  if ($name) { $name = $name.Trim() }
  if (-not $name) { Log 'ERRO nenhum backup encontrado no servidor'; exit 1 }

  $target = Join-Path $Dest $name
  if (Test-Path $target) { Log "OK $name já está aqui"; exit 0 }

  $tmp = "$target.part"
  & "$GitBin\scp.exe" -q -o BatchMode=yes "${SshHost}:$RemoteDir/$name" "$name.part"
  if ($LASTEXITCODE -ne 0) { Remove-Item $tmp -Force -ErrorAction SilentlyContinue; Log "ERRO scp ($LASTEXITCODE)"; exit 1 }

  # Confere integridade antes de apagar o anterior
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $z = [System.IO.Compression.ZipFile]::OpenRead($tmp); $n = $z.Entries.Count; $z.Dispose()
  Move-Item $tmp $target -Force
  & "$GitBin\scp.exe" -q -o BatchMode=yes "${SshHost}:$RemoteDir/$($name -replace '\.zip$','.log')" .

  Get-ChildItem $Dest -Filter 'casacahub-*' | Where-Object { $_.BaseName -ne [IO.Path]::GetFileNameWithoutExtension($name) } | Remove-Item -Force
  Log ("OK {0} copiado ({1:N0} MB, {2} arquivos)" -f $name, ((Get-Item $target).Length / 1MB), $n)
} catch {
  Log "ERRO $_"; exit 1
}
