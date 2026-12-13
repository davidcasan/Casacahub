' Inicia o Novelarr com icone na bandeja (log em data\novelarr.log)
Set sh = CreateObject("WScript.Shell")
sh.CurrentDirectory = "C:\CASACASERVER\Novelarr\backend"
sh.Environment("Process")("NOVELARR_DATA") = "C:\CASACASERVER\Novelarr\data"
sh.Environment("Process")("NOVELARR_PORT") = "8792"
sh.Run """C:\CASACASERVER\Novelarr\.venv\Scripts\pythonw.exe"" -m app.serve", 0, False
