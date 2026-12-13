# CasacaHub

Hub central do CASACASERVER: um endereço só para Radarr, Sonarr, Prowlarr, Bazarr, Seerr, Jellyfin, Aurral, Novelarr, Playarr e cia., com painel próprio (widgets via API), instalador/backup/restauração do servidor, app Android (PWA + Capacitor) e modo offline para mídia, livros e HQ baixados.

- Plano completo: [docs/ROADMAP.md](docs/ROADMAP.md)
- Manifesto dos serviços: [installer/services.json](installer/services.json)
- Proxy reverso: [infra/caddy/Caddyfile](infra/caddy/Caddyfile)
- Verificação diária de atualizações: [scripts/check-updates.ps1](scripts/check-updates.ps1) (tarefa "CasacaHub Atualizacoes", 9h)
- Backup diário: [scripts/backup.ps1](scripts/backup.ps1) (tarefa "CasacaHub Backup", 4h, só o último em `D:\CasacaHub-backups`) + cópia para este PC: [scripts/pull-backup.ps1](scripts/pull-backup.ps1) (`M:\CASACAHUB BKPS`, 5h)
- Restauração: [scripts/restore.ps1](scripts/restore.ps1) (simula por padrão; `-Apply` para valer)
- Integrações entre serviços: [scripts/integrations.ps1](scripts/integrations.ps1) (`-Fix` religa)
- Instalador de servidor zerado: [installer/install.ps1](installer/install.ps1) + [installer/components.json](installer/components.json)
- Configuração do servidor (launchers, tarefas, firewall): `server-config/`

Segredos (chaves de API, tokens) ficam no servidor em `.env`, nunca no git.

## Acesso

- Hub: **http://casacaserver.netbird.cloud** (pela NetBird; prefira o nome ao IP 100.73.73.33, que falha em PCs com outra VPN na faixa 100.x). Na rede de casa: http://192.168.0.95.
- Contas: cada pessoa entra com o usuário e senha dela (os mesmos no Jellyfin, Seerr, Aurral, Playarr e Novelarr). Admin cria e ajusta em **Usuários**, no hub.
- Portas do Caddy: 80 (hub e *arr), 13001 (Aurral embutido), 18096 (Jellyfin embutido).

## No servidor

O repositório fica em `C:\Users\Casaca Server\Apps\CasacaHub` (mesma estrutura de pastas).

## Servidor zerado

1. Windows com o usuário "Casaca Server", logado na área de trabalho.
2. Instalar o Git e fazer login no GitHub (Playarr e Novelarr são repositórios privados).
3. Clonar este repositório em `C:\Users\Casaca Server\Apps\CasacaHub`.
4. Copiar o último backup de `M:\CASACAHUB BKPS` para o servidor.
5. `powershell -ExecutionPolicy Bypass -File installer\install.ps1 -Resolve` (confere downloads)
6. `powershell -ExecutionPolicy Bypass -File installer\install.ps1 -Apply -RestoreFrom <zip>`
   (aceitar um único pedido de administrador; no fim ele restaura e religa as integrações)
7. Firewall completo, se precisar: `netsh advfirewall import server-config\firewall.wfw` (de dentro do zip, como admin).

Nunca rode `-Apply` por SSH nem "como administrador".
