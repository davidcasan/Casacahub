@echo off
rem Inicia o slskd (http://localhost:5030) - cliente Soulseek usado pelo Aurral
rem Reinicia sozinho se o processo cair (o 0.26.x as vezes trava com excecao nao tratada)
cd /d "C:\Users\Casaca Server\Apps\slskd"
:loop
"C:\Users\Casaca Server\Apps\slskd\slskd.exe" --app-dir "C:\ProgramData\slskd" > "C:\ProgramData\slskd\console.log" 2>&1
echo %date% %time% slskd saiu com codigo %errorlevel%, reiniciando >> "C:\ProgramData\slskd\restarts.log"
ping -n 16 127.0.0.1 > nul
goto loop
