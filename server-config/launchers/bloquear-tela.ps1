# Bloqueia a tela logo apos o login automatico.
# Chamado pela tarefa agendada "Bloquear tela no login" (via bloquear-tela.vbs, janela oculta).
# Chama LockWorkStation direto (rundll32 user32.dll,LockWorkStation nao funcionou nesta maquina)
# e tenta de novo ate o LogonUI (tela de bloqueio) aparecer na sessao do usuario.

Add-Type -Namespace W -Name U -MemberDefinition '[DllImport("user32.dll")] public static extern bool LockWorkStation();'
$sessao = (Get-Process -Id $PID).SessionId
$log = Join-Path $PSScriptRoot 'bloquear-tela.log'

# Espera o Explorer subir e o login assentar (no maximo ~60 s)
for ($i = 0; $i -lt 30; $i++) {
    $exp = Get-Process explorer -ErrorAction SilentlyContinue | Where-Object SessionId -eq $sessao
    if ($exp -and ((Get-Date) - ($exp | Sort-Object StartTime | Select-Object -First 1).StartTime).TotalSeconds -ge 5) { break }
    Start-Sleep -Seconds 2
}

# Tenta bloquear ate 10 vezes, conferindo se a tela de bloqueio apareceu
for ($t = 1; $t -le 10; $t++) {
    [void][W.U]::LockWorkStation()
    Start-Sleep -Seconds 3
    if (Get-Process LogonUI -ErrorAction SilentlyContinue | Where-Object SessionId -eq $sessao) {
        "$(Get-Date -Format s) bloqueado na tentativa $t" | Out-File $log -Append -Encoding utf8
        exit 0
    }
}
"$(Get-Date -Format s) FALHOU apos 10 tentativas" | Out-File $log -Append -Encoding utf8
exit 1
