@echo off
REM Executar como administrador. Remove o bloqueio automatico do node22 (Seerr) e libera a porta 5055.
net session >nul 2>&1 || (echo PRECISA EXECUTAR COMO ADMINISTRADOR & pause & exit /b 1)

powershell -NoProfile -Command "Get-NetFirewallApplicationFilter | Where-Object { $_.Program -like '*\apps\node22\node.exe' } | Get-NetFirewallRule | Where-Object { $_.Action -eq 'Block' } | ForEach-Object { Write-Host 'Removendo bloqueio:' $_.DisplayName $_.Profile; Remove-NetFirewallRule -Name $_.Name }"

netsh advfirewall firewall delete rule name="Seerr (5055)" >nul 2>&1
netsh advfirewall firewall add rule name="Seerr (5055)" dir=in action=allow protocol=TCP localport=5055 program="C:\Users\Casaca Server\Apps\node22\node.exe" profile=any

echo.
echo Pronto. Teste http://100.73.73.33:5055
pause
