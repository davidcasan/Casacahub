# CasacaHub

Hub central do CASACASERVER: um endereço só para Radarr, Sonarr, Prowlarr, Bazarr, Seerr, Jellyfin, Aurral, Novelarr, Playarr e cia., com painel próprio (widgets via API), instalador/backup/restauração do servidor, app Android (PWA + Capacitor) e modo offline para mídia, livros e HQ baixados.

- Plano completo: [docs/ROADMAP.md](docs/ROADMAP.md)
- Manifesto dos serviços: [installer/services.json](installer/services.json)
- Proxy reverso: [infra/caddy/Caddyfile](infra/caddy/Caddyfile)
- Verificação diária de atualizações: [scripts/check-updates.ps1](scripts/check-updates.ps1)
- Configuração do servidor (launchers, tarefas, firewall): `server-config/`

Segredos (chaves de API, tokens) ficam no servidor em `.env`, nunca no git.
