' Inicia o Playarr com icone na bandeja, sem janela
Set sh = CreateObject("WScript.Shell")
sh.CurrentDirectory = "C:\Users\Casaca Server\Apps\Playarr\backend"
sh.Environment("Process")("PLAYARR_DATA") = "C:\Users\Casaca Server\Apps\Playarr\data"
sh.Environment("Process")("PLAYARR_PORT") = "8790"
sh.Run """C:\Users\Casaca Server\Apps\Playarr\.venv\Scripts\pythonw.exe"" -m app.tray", 0, False
