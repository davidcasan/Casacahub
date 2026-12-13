@echo off
rem Inicia o FlareSolverr (http://localhost:8191) usado pelo Prowlarr para passar o Cloudflare
set "HEADLESS=true"
set "LOG_LEVEL=warning"
set "PORT=8191"
cd /d "C:\Users\Casaca Server\Apps\FlareSolverr"
"C:\Users\Casaca Server\Apps\FlareSolverr\flaresolverr.exe" >> "C:\Users\Casaca Server\Apps\FlareSolverr\flaresolverr.log" 2>&1
