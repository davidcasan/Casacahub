import { useQuery, useQueryClient } from '@tanstack/react-query'
import clsx from 'clsx'
import { Grid2x2, House, LogOut, Search, UserRound, Users as UsersIcon, X } from 'lucide-react'
import { Account } from './components/Account'
import { Sheet } from './components/Sheet'
import { useEffect, useState } from 'react'
import { NavLink, Navigate, Route, Routes, useLocation, useNavigate } from 'react-router-dom'
import { ServiceGrid } from './components/ServiceGrid'
import { ApiError, api, type Me } from './api'
import Home from './pages/Home'
import Login from './pages/Login'
import SearchPage from './pages/Search'
import Services from './pages/Services'
import Users from './pages/Users'

type Panel = 'buscar' | 'servicos' | null

export default function App() {
  const qc = useQueryClient()
  const [panel, setPanel] = useState<Panel>(null)
  const [account, setAccount] = useState(false)
  const loc = useLocation()
  useEffect(() => setPanel(null), [loc.pathname, loc.search])
  useEffect(() => {
    const esc = (e: KeyboardEvent) => e.key === 'Escape' && setPanel(null)
    addEventListener('keydown', esc)
    return () => removeEventListener('keydown', esc)
  }, [])
  const me = useQuery({
    queryKey: ['me'],
    queryFn: () => api<Me>('/auth/me'),
    retry: (n, e) => !(e instanceof ApiError && e.status === 401) && n < 2,
    staleTime: Infinity,
  })

  if (me.isPending) return <div className="grid min-h-screen place-items-center text-slate-500">Carregando…</div>
  if (me.isError) return <Login onDone={() => qc.invalidateQueries()} />

  const logout = async () => {
    await api('/auth/logout', { method: 'POST' })
    qc.clear()
    location.href = '/'
  }

  const tabCls = (active: boolean) =>
    clsx(
      'flex flex-col items-center gap-0.5 rounded-lg px-3 py-1.5 text-[11px] font-medium transition sm:flex-row sm:gap-2 sm:text-sm',
      active ? 'text-brand-400' : 'text-slate-400 hover:text-slate-200',
    )
  const toggle = (p: Panel) => setPanel((v) => (v === p ? null : p))
  const onPath = (prefix: string) => loc.pathname.startsWith(prefix)

  return (
    <div className="min-h-screen pb-20 sm:pb-0">
      <header className="sticky top-0 z-20 border-b border-white/[0.06] bg-ink-900">
        <div className="mx-auto flex h-14 max-w-6xl items-center gap-4 px-4">
          <img src="/logo.svg" className="size-8 drop-shadow-[0_0_10px_rgba(31,168,245,0.35)]" alt="" />
          <span className="text-[17px] font-semibold tracking-tight">Casaca<span className="text-brand-400">Hub</span></span>
          <nav className="fixed inset-x-0 bottom-0 flex justify-around border-t border-ink-700 bg-ink-900 py-1 sm:static sm:ml-4 sm:justify-start sm:gap-1 sm:border-0 sm:bg-transparent sm:py-0">
            <NavLink to="/" end className={({ isActive }) => tabCls(isActive && !panel)}>
              <House className="size-5 sm:size-4" /> Início
            </NavLink>
            <button onClick={() => toggle('buscar')} className={tabCls(panel === 'buscar' || (!panel && onPath('/buscar')))}>
              <Search className="size-5 sm:size-4" /> Buscar
            </button>
            <button onClick={() => toggle('servicos')} className={tabCls(panel === 'servicos' || (!panel && onPath('/servicos')))}>
              <Grid2x2 className="size-5 sm:size-4" /> Serviços
            </button>
          </nav>
          <div className="ml-auto flex items-center gap-3 text-sm text-slate-400">
            <button onClick={() => setAccount(true)} title="Minha conta"
              className="flex items-center gap-1.5 rounded-md px-1.5 py-1 hover:bg-ink-800 hover:text-slate-200">
              <UserRound className="size-4 sm:hidden" /><span className="hidden sm:inline">{me.data.name}</span>
            </button>
            {me.data.isAdmin && (
              <NavLink to="/usuarios" title="Usuários"
                className={({ isActive }) => clsx('rounded-md p-1.5 hover:bg-ink-800 hover:text-slate-200', isActive && 'text-brand-400')}>
                <UsersIcon className="size-4" />
              </NavLink>
            )}
            <button onClick={logout} title="Sair" className="rounded-md p-1.5 hover:bg-ink-800 hover:text-slate-200">
              <LogOut className="size-4" />
            </button>
          </div>
        </div>
      </header>
      <DropPanel panel={panel} onClose={() => setPanel(null)} />
      <Sheet open={account} onClose={() => setAccount(false)}>
        {account && <Account me={me.data} onDone={() => setAccount(false)} />}
      </Sheet>
      <main className="mx-auto max-w-6xl px-4 py-6">
        <Routes>
          <Route path="/" element={<Home me={me.data} />} />
          <Route path="/buscar" element={<SearchPage />} />
          <Route path="/servicos" element={<Services />} />
          <Route path="/servicos/:id" element={<Services />} />
          {me.data.isAdmin && <Route path="/usuarios" element={<Users />} />}
          <Route path="*" element={<Navigate to="/" />} />
        </Routes>
      </main>
    </div>
  )
}

// Painel que desce por baixo do menu, sobre a tela.
function DropPanel({ panel, onClose }: { panel: Panel; onClose: () => void }) {
  const [last, setLast] = useState<Panel>(null)
  if (panel && panel !== last) setLast(panel)
  const show = last ?? panel
  const open = !!panel
  return (
    <>
      <div onClick={onClose}
        className={clsx('fixed inset-0 z-10 bg-black/60 backdrop-blur-sm transition-opacity duration-300', open ? 'opacity-100' : 'pointer-events-none opacity-0')} />
      <div className={clsx('fixed inset-x-0 top-14 z-[15] max-h-[calc(100dvh-3.5rem-4rem)] overflow-y-auto border-b border-ink-700 bg-ink-900/95 shadow-2xl shadow-black/60 transition-all duration-300 ease-out sm:max-h-[calc(100dvh-3.5rem)]',
        open ? 'translate-y-0 opacity-100' : 'pointer-events-none -translate-y-6 opacity-0')}>
        <div className="mx-auto max-w-6xl px-4 py-6">
          <div className="mb-5 flex items-center">
            <h2 className="text-lg font-semibold">{show === 'buscar' ? 'O que você procura?' : 'Serviços'}</h2>
            <button onClick={onClose} title="Fechar" className="ml-auto rounded-md p-1.5 text-slate-400 hover:bg-ink-800 hover:text-slate-200">
              <X className="size-5" />
            </button>
          </div>
          {show === 'buscar' ? <SearchBox key={String(open)} /> : <ServiceGrid onPick={onClose} />}
        </div>
      </div>
    </>
  )
}

function SearchBox() {
  const nav = useNavigate()
  const [text, setText] = useState('')
  const go = (q: string) => q.trim() && nav(`/buscar?q=${encodeURIComponent(q.trim())}`)
  return (
    <form onSubmit={(e) => { e.preventDefault(); go(text) }} className="space-y-4">
      <label className="flex items-center gap-3 rounded-2xl border border-ink-600 bg-ink-850 px-4 focus-within:border-brand-500">
        <Search className="size-5 text-slate-500" />
        <input autoFocus value={text} onChange={(e) => setText(e.target.value)} placeholder="Filme, série, álbum, livro…"
          className="w-full bg-transparent py-3.5 text-base outline-none" />
        <button type="submit" className="rounded-lg bg-brand-500 px-3 py-1.5 text-sm font-medium text-ink-950 hover:bg-brand-400">Buscar</button>
      </label>
      <p className="text-sm text-slate-500">Procura no que já está na biblioteca e no que dá para pedir.</p>
    </form>
  )
}
