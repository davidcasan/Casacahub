<#
  Verificação diária de atualizações dos projetos originais.
  Compara a última release/tag/commit no GitHub com o estado salvo e grava
  data\updates.json (lido pelo widget do hub). Opcional: -NotifyUrl (ntfy/webhook).
  Agendar: schtasks /Create /SC DAILY /ST 09:00 /TN "CasacaHub Updates" /TR "powershell -File ...\check-updates.ps1"
#>
param(
  [string]$Manifest = "$PSScriptRoot\..\installer\services.json",
  [string]$StateFile = "$PSScriptRoot\..\data\updates.json",
  [string]$NotifyUrl = $env:CASACAHUB_NOTIFY_URL,
  [string]$Token = $env:GITHUB_TOKEN
)
$ErrorActionPreference = 'Stop'
$headers = @{ 'User-Agent' = 'casacahub-update-check'; 'Accept' = 'application/vnd.github+json' }
if ($Token) { $headers.Authorization = "Bearer $Token" }

function Get-Latest($svc) {
  $repo = $svc.repo
  switch ($svc.versionSource) {
    'tags'   { $t = Invoke-RestMethod "https://api.github.com/repos/$repo/tags?per_page=1" -Headers $headers; return $t[0].name }
    'branch' { $r = Invoke-RestMethod "https://api.github.com/repos/$repo" -Headers $headers
               $c = Invoke-RestMethod "https://api.github.com/repos/$repo/commits/$($r.default_branch)" -Headers $headers
               return $c.sha.Substring(0,7) }
    default  { $r = Invoke-RestMethod "https://api.github.com/repos/$repo/releases/latest" -Headers $headers; return $r.tag_name }
  }
}
function Get-Branches($repo) {
  (Invoke-RestMethod "https://api.github.com/repos/$repo/branches?per_page=100" -Headers $headers).name
}

$services = (Get-Content $Manifest -Raw | ConvertFrom-Json).services
$state = @{}
if (Test-Path $StateFile) {
  (Get-Content $StateFile -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $state[$_.Name] = $_.Value }
}
$news = @()
foreach ($s in $services) {
  if (-not $s.repo -or $s.repo -eq 'TODO') { continue }
  try {
    $latest = Get-Latest $s
    $branches = @(Get-Branches $s.repo)
    $prev = $state[$s.name]
    $newBranches = if ($prev) { @($branches | Where-Object { $_ -notin $prev.branches }) } else { @() }
    $changed = $prev -and $prev.latest -ne $latest
    if ($changed) { $news += "$($s.name): $($prev.latest) -> $latest" }
    if ($newBranches.Count) { $news += "$($s.name): branch nova $($newBranches -join ', ')" }
    $state[$s.name] = [pscustomobject]@{
      latest = $latest; branches = $branches; checked = (Get-Date).ToString('s')
      updateAvailable = [bool]($changed -or ($prev -and $prev.updateAvailable))
    }
  } catch { Write-Warning "$($s.name): $_" }
}
New-Item -ItemType Directory -Force (Split-Path $StateFile) | Out-Null
$state | ConvertTo-Json -Depth 5 | Set-Content $StateFile -Encoding utf8
if ($news.Count) {
  $msg = "CasacaHub - atualizacoes:`n" + ($news -join "`n")
  Write-Output $msg
  if ($NotifyUrl) { Invoke-RestMethod -Method Post -Uri $NotifyUrl -Body $msg | Out-Null }
}
