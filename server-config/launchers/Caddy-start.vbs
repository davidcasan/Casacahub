' Inicia o Caddy (proxy do CasacaHub, porta 80) sem janela.
Set s = CreateObject("WScript.Shell")
s.Environment("PROCESS")("CASACAHUB_HUB") = "C:\Users\Casaca Server\Apps\CasacaHub\hub"
s.CurrentDirectory = "C:\Users\Casaca Server\Apps\caddy"
s.Run """C:\Users\Casaca Server\Apps\caddy\caddy.exe"" run --config ""C:\Users\Casaca Server\Apps\CasacaHub\infra\caddy\Caddyfile"" --adapter caddyfile", 0, False
