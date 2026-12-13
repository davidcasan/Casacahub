@echo off
rem Inicia o Seerr (http://localhost:5055) com o Node 22 portatil
set "NODE_ENV=production"
set "PORT=5055"
cd /d "C:\Users\Casaca Server\Apps\Seerr"
"C:\Users\Casaca Server\Apps\node22\node.exe" dist\index.js >> "C:\Users\Casaca Server\Apps\Seerr\config\seerr-console.log" 2>&1
