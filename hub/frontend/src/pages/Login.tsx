import { useState } from 'react'
import { api } from '../api'

export default function Login({ onDone }: { onDone: () => void }) {
  const [username, setUsername] = useState('')
  const [password, setPassword] = useState('')
  const [err, setErr] = useState('')
  const [busy, setBusy] = useState(false)

  const submit = async (e: React.FormEvent) => {
    e.preventDefault()
    setBusy(true)
    setErr('')
    try {
      await api('/auth/login', { method: 'POST', json: { username, password } })
      onDone()
    } catch (x) {
      setErr(x instanceof Error ? x.message : 'Falha no login')
    } finally {
      setBusy(false)
    }
  }

  const input =
    'w-full rounded-lg border border-ink-600 bg-ink-850 px-3 py-2.5 outline-none focus:border-brand-500'
  return (
    <div className="grid min-h-screen place-items-center px-4">
      <form onSubmit={submit} className="w-full max-w-sm space-y-4 rounded-2xl border border-ink-700 bg-ink-800 p-6">
        <div className="flex items-center gap-3">
          <img src="/logo.svg" className="size-12 drop-shadow-[0_0_16px_rgba(31,168,245,0.4)]" alt="" />
          <div>
            <h1 className="text-xl font-semibold tracking-tight">Casaca<span className="text-brand-400">Hub</span></h1>
            <p className="text-sm text-slate-400">Entre com sua conta do Jellyfin</p>
          </div>
        </div>
        <input className={input} placeholder="Usuário" autoComplete="username" value={username}
          onChange={(e) => setUsername(e.target.value)} autoFocus />
        <input className={input} placeholder="Senha" type="password" autoComplete="current-password" value={password}
          onChange={(e) => setPassword(e.target.value)} />
        {err && <p className="text-sm text-red-400">{err}</p>}
        <button disabled={busy || !username}
          className="w-full rounded-lg bg-brand-500 py-2.5 font-medium text-ink-950 hover:bg-brand-400 disabled:opacity-50">
          {busy ? 'Entrando…' : 'Entrar'}
        </button>
      </form>
    </div>
  )
}
