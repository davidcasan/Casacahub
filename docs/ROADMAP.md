# CasacaHub — Roadmap

Servidor: CASACASERVER (Windows, 192.168.0.95), serviços nativos (sem Docker).

## Fase 0 — NetBird (manual, 5 min) ✅
- [ ] Painel NetBird: desativar "Peer login expiration" ou aumentar o prazo.
- [ ] Ou registrar o celular com **setup key** (não expira).
- Instalação do app NetBird no Android sempre exige confirmação do usuário.

## Fase 1 — Proxy reverso (base de tudo) ✅
Feito em 2026-12-13: Caddy na porta 80. `/radarr`, `/sonarr`, `/prowlarr`, `/bazarr` (URL Base configurada) e `/qbit`. Jellyfin, Seerr, Aurral, Playarr, Novelarr, Mylar3 e slskd seguem nas portas próprias (sem suporte a prefixo ou quebraria clientes).

- [x] Caddy iniciado com o Windows (HKCU Run + tarefa "Caddy (iniciar)").
- [x] "URL Base" em cada *arr.
- [x] Cabeçalhos `X-Frame-Options`/CSP ajustados para o hub embutir tudo. O Aurral (que bloqueia iframe) é servido sem eles na porta **13001**; o Jellyfin ganhou a porta **18096**. Nas duas, `/__hub/` vai para o hub (login automático).
- Ver [infra/caddy/Caddyfile](../infra/caddy/Caddyfile).

## Fase 2 — Backup, restauração e instalador ✅
1. Backup periódico (tarefa agendada): zips dos *arr, pasta de dados do Jellyfin, bancos SQLite, launchers.
2. Reinstalar (winget/choco/releases oficiais), registrar serviços/tarefas, portas, firewall.
3. Restaurar configuração.
4. **Religar integrações via API** (Prowlarr → Radarr/Sonarr, Seerr → Jellyfin/*arr).

Guardar no repositório (pasta `server-config/`):
- `*-start.cmd/.vbs` de cada serviço (portas, pastas, versão do Node)
- `Seerr-build.ps1`
- entradas de inicialização (HKCU Run), tarefas agendadas, regras de firewall
- `package.json` + `iniciar.vbs` do EmulatorJS-Netplay → mover para o repo do Playarr

Manifesto único dos serviços: [installer/services.json](../installer/services.json).

## Fase 3 — Hub web próprio ✅
No ar em **http://casacaserver.netbird.cloud** (endereço padrão: funciona por IPv4 e IPv6 na NetBird; na rede de casa também http://192.168.0.95). Código em `hub/` (FastAPI + React/Vite/Tailwind, porta 8794 atrás do Caddy).

- Login com a conta do Jellyfin. Início com destaques (filme/série, álbum, playlist, livro, HQ), continuar assistindo, recentes, playlists, música, livros, HQ, jogos, pedidos e fila.
- Busca + pedir (temporadas específicas). Quem não pode pedir vê um aviso; em **Minha conta** cada pessoa pode ligar o Seerr/Overseerr/Jellyseerr da casa dela ("Pedir no meu servidor").
- Todo serviço abre **dentro do hub**, com o menu fixo e botão de tela cheia. Menu Buscar/Serviços em painel deslizante; Administração recolhível.
- **Usuários** (só admin): cria a pessoa com o mesmo nome e senha no Jellyfin, Seerr, Aurral, Playarr e Novelarr, sempre como usuário comum (contas já existentes são mantidas, só a senha é alinhada). Senha mínima de 8 caracteres (exigência do Aurral).
- **Login automático** nesses cinco serviços: a senha do hub fica cifrada (DPAPI) na sessão. Seerr/Playarr/Novelarr recebem o cookie de sessão pelo hub; Jellyfin/Aurral, pela página `/__hub/` servida na porta deles. Depois de atualizar o hub, cada pessoa sai e entra uma vez.
- Visual: logo de átomo azul, fonte Geist embutida (funciona offline), paleta azul/preto/branco.

- Widgets via API: busca global, fila de downloads, adicionados recentemente, pedidos, legendas faltando.
- Interface completa de cada serviço em iframe via proxy (uso avançado).
- APIs a conferir: Aurral (lklynet/aurral). Novelarr é próprio (davidcasan/Novelarr, porta 8792): API sob nosso controle.
- Referências/base: Homarr, Homepage, Organizr.

## Fase 4 — App Android (PWA + Capacitor)
- PWA instalável + APK via Capacitor.
- Ao assistir, abrir o app oficial do Jellyfin por deep link.

## Modo offline (só no APK)
Só o **app Android** precisa funcionar sem internet; o hub no navegador pode depender da conexão. No APK, a UI, os players de mídia, os leitores de livros/HQ e os emuladores funcionam **sem internet** para conteúdo já baixado:
- Service Worker com cache do app shell (UI abre offline).
- Downloads guardados no aparelho (Filesystem do Capacitor).
- Catálogo local do que foi baixado + progresso de leitura/reprodução, sincronizado quando voltar a conexão.
- Emuladores de ROM (EmulatorJS do Playarr): núcleos, BIOS e ROMs baixados ficam no aparelho; jogo baixado roda offline (saves locais, sincronizados depois). Netplay obviamente exige rede.
- Leitores embutidos: EPUB (epub.js/foliate-js), CBZ/CBR (HQ), PDF (pdf.js); player de áudio/vídeo HTML5 para arquivos locais.

## Transversal — Verificação de atualizações
- Tarefa agendada diária: consulta releases/tags/branches dos projetos originais (GitHub API) e compara com a versão instalada.
- Avisa o admin (widget no hub + notificação). Ver [scripts/check-updates.ps1](../scripts/check-updates.ps1).
