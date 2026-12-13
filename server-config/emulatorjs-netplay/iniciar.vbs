Set s = CreateObject("WScript.Shell")
s.Environment("PROCESS")("PORT") = "8791"
s.CurrentDirectory = "C:\Users\Casaca Server\Apps\EmulatorJS-Netplay"
s.Run """C:\Program Files\nodejs\node.exe"" server.js", 0, False
