# server-config

Configuração da casa em volta dos serviços, copiada do CASACASERVER (192.168.0.95) em 2026-12-13.
Serve de base para o instalador refazer o servidor se ele morrer.

- `launchers/`: `*-start.cmd/.vbs` de cada serviço (portas, pastas, versão do Node), `Seerr-build.ps1`, scripts de firewall.
- `tasks/`: tarefas agendadas exportadas (XML). Reimportar com `Register-ScheduledTask -Xml (Get-Content x.xml -Raw) -TaskName ...`.
- `startup-run.json`: entradas de HKCU\...\Run (inicialização com o Windows).
- `firewall.json`: regras de entrada criadas à mão.
- `emulatorjs-netplay/`: `package.json` e `iniciar.vbs` que só existiam no servidor (usados pela tarefa "Playarr Netplay (iniciar)"). Destino final: repositório do Playarr.

As tarefas "Dark Kitchen - *" são de outro projeto, mas rodam no mesmo servidor.
Nada aqui deve conter chaves de API: elas ficam nos bancos/config de cada app e entram pelo backup, não pelo git.
