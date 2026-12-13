' Inicia o backend do CasacaHub (porta 8794, só local: o Caddy publica na porta 80) sem janela.
Set s = CreateObject("WScript.Shell")
s.CurrentDirectory = "C:\Users\Casaca Server\Apps\CasacaHub\hub\backend"
s.Run """C:\Users\Casaca Server\Apps\CasacaHub\hub\backend\.venv\Scripts\python.exe"" -m uvicorn app.main:app --host 127.0.0.1 --port 8794 --no-access-log", 0, False
