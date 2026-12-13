@echo off
rem Inicia o Aurral (http://localhost:3001) - pedidos/descoberta/biblioteca de musica
set PATH=C:\Users\Casaca Server\Apps\node2613;C:\Users\Casaca Server\Apps\Aurral\bin;%PATH%
set NODE_ENV=production
set PORT=3001
set AURRAL_DATA_DIR=C:\ProgramData\Aurral
set LIBRARY_FOLDER=D:\Music
set FILE_BROWSE_ROOTS=D:\Music,E:\Downloads
cd /d "C:\Users\Casaca Server\Apps\Aurral"
"C:\Users\Casaca Server\Apps\node2613\node.exe" --max-semi-space-size=4 backend\server.ts > "C:\ProgramData\Aurral\console.log" 2>&1
