@echo off
rem Inicia o Novelarr com janela de console, para ver erros. Normalmente use Novelarr-start.vbs.
set "NOVELARR_DATA=C:\CASACASERVER\Novelarr\data"
set "NOVELARR_PORT=8792"
cd /d "C:\CASACASERVER\Novelarr\backend"
"C:\CASACASERVER\Novelarr\.venv\Scripts\python.exe" -m uvicorn app.main:app --host 0.0.0.0 --port 8792 --no-access-log
pause
