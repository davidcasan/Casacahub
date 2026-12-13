@echo off
rem Inicia o Mylar3 com janela de console, para ver erros. Normalmente use Mylar3-start.vbs.
cd /d "C:\Users\Casaca Server\Apps\Mylar3"
"C:\Users\Casaca Server\Apps\Mylar3\venv\Scripts\python.exe" Mylar.py --datadir "C:\Users\Casaca Server\Apps\Mylar3\data" --nolaunch
pause
