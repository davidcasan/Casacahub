@echo off
rem Libera Aurral (porta 3001) e slskd (5030 web, 50300 Soulseek) no firewall.
rem Clique com o botao direito > Executar como administrador.

net session >nul 2>&1
if errorlevel 1 (
  echo Este script precisa ser executado como administrador.
  echo Clique com o botao direito nele e escolha "Executar como administrador".
  pause
  exit /b 1
)

rem Remove as regras de BLOQUEIO criadas quando o Windows perguntou e ninguem respondeu
netsh advfirewall firewall delete rule name=all program="C:\Users\Casaca Server\Apps\node26\node.exe"
netsh advfirewall firewall delete rule name=all program="C:\Users\Casaca Server\Apps\slskd\slskd.exe"
rem Restos de programas ja removidos
netsh advfirewall firewall delete rule name=all program="C:\Users\Casaca Server\Apps\navidrome\navidrome.exe"
netsh advfirewall firewall delete rule name=all program="C:\Users\Casaca Server\Apps\lidarr\lidarr.exe"

rem Aurral: rede local e NetBird (igual a regra do Jellyfin)
netsh advfirewall firewall add rule name="Aurral (3001)" dir=in action=allow protocol=TCP localport=3001 program="C:\Users\Casaca Server\Apps\node26\node.exe" profile=any enable=yes

rem slskd: interface web so na rede local; porta do Soulseek liberada para conexoes de outros usuarios
netsh advfirewall firewall add rule name="slskd web (5030)" dir=in action=allow protocol=TCP localport=5030 program="C:\Users\Casaca Server\Apps\slskd\slskd.exe" profile=private enable=yes
netsh advfirewall firewall add rule name="slskd Soulseek (50300)" dir=in action=allow protocol=TCP localport=50300 program="C:\Users\Casaca Server\Apps\slskd\slskd.exe" profile=any enable=yes

echo.
echo Pronto. Teste no celular: http://192.168.0.95:3001
pause
