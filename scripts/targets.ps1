# CasacaHub - lista única do que entra no backup/restauração (dot-source: . .\targets.ps1)
# name    = pasta dentro do zip (data\<name>)
# path    = pasta de dados no servidor
# exclude = subpastas regeneráveis que não entram no backup
# stop    = regex (caminho/linha de comando) dos processos que seguram a pasta
# run     = nome da entrada em HKCU\...\Run que inicia o serviço
$U    = 'C:\Users\Casaca Server'
$Apps = "$U\Apps"
$Targets = @(
  @{ name='Radarr';   path='C:\ProgramData\Radarr';   exclude=@('logs','Backups','MediaCover','Sentry'); stop='\\Radarr\\Radarr\.exe';     run='Radarr' }
  @{ name='Sonarr';   path='C:\ProgramData\Sonarr';   exclude=@('logs','Backups','MediaCover','Sentry'); stop='\\Sonarr\\Sonarr\.exe';     run='Sonarr' }
  @{ name='Prowlarr'; path='C:\ProgramData\Prowlarr'; exclude=@('logs','Backups','Sentry');              stop='\\Prowlarr\\Prowlarr\.exe'; run='Prowlarr' }
  @{ name='Bazarr';   path='C:\ProgramData\Bazarr';   exclude=@('log','cache','backup');                 stop='Apps\\Bazarr|Bazarr-start';  run='Bazarr' }
  @{ name='Seerr';    path="$Apps\Seerr\config";      exclude=@('logs','cache');                         stop='Apps\\Seerr|Seerr-start';    run='Seerr' }
  @{ name='Jellyfin'; path="$U\Videos\Jellyfin";      exclude=@('cache','log','metadata','transcodes');  stop='Jellyfin\\Server\\';          run='JellyfinTray' }
  @{ name='Aurral';   path='C:\ProgramData\Aurral';   exclude=@('logs','cache');                         stop='Apps\\Aurral|Aurral-start';  run='Aurral' }
  @{ name='Playarr';  path="$Apps\Playarr\data";      exclude=@('cache');                                stop='Apps\\Playarr|Playarr-start'; run='Playarr' }
  @{ name='Novelarr'; path='C:\CASACASERVER\Novelarr\data'; exclude=@('cache');                          stop='\\Novelarr\\';               run='Novelarr' }
  @{ name='qBittorrent';     path="$U\AppData\Local\qBittorrent";   exclude=@('logs'); stop='qbittorrent\.exe'; run='qBittorrent' }
  @{ name='qBittorrent-ini'; path="$U\AppData\Roaming\qBittorrent"; exclude=@();       stop='qbittorrent\.exe'; run='qBittorrent' }
  @{ name='Mylar3';   path="$Apps\Mylar3\data";       exclude=@('logs','cache');                         stop='Apps\\Mylar3|Mylar3-start';  run='Mylar3' }
  @{ name='slskd';    path='C:\ProgramData\slskd';    exclude=@('logs');                                 stop='slskd';                      run='slskd' }
  @{ name='CasacaHub'; path="$Apps\CasacaHub\data"; exclude=@();                                       stop='CasacaHub\\hub\\backend'; run='CasacaHub' }
)
