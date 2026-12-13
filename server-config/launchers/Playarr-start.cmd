@echo off
rem Inicia o Playarr com janela de console, para ver erros. Normalmente use Playarr-start.vbs.
set "PLAYARR_DATA=C:\Users\Casaca Server\Apps\Playarr\data"
set "PLAYARR_PORT=8790"
cd /d "C:\Users\Casaca Server\Apps\Playarr\backend"
"C:\Users\Casaca Server\Apps\Playarr\.venv\Scripts\python.exe" -m uvicorn app.main:app --host 0.0.0.0 --port 8790 --no-access-log
pause
