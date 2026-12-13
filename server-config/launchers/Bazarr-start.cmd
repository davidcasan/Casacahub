@echo off
rem Inicia o Bazarr (http://localhost:6767) - legendas pt-BR para Radarr/Sonarr
cd /d "C:\Users\Casaca Server\Apps\Bazarr"
"C:\Users\Casaca Server\Apps\Bazarr\venv\Scripts\python.exe" bazarr.py --no-update -c "C:\ProgramData\Bazarr" > "C:\Users\Casaca Server\Apps\Bazarr\bazarr-console.log" 2>&1
