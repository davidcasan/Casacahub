' Inicia o Mylar3 sem janela visivel
Set sh = CreateObject("WScript.Shell")
sh.CurrentDirectory = "C:\Users\Casaca Server\Apps\Mylar3"
sh.Run """C:\Users\Casaca Server\Apps\Mylar3\venv\Scripts\pythonw.exe"" Mylar.py --datadir ""C:\Users\Casaca Server\Apps\Mylar3\data"" --nolaunch", 0, False
