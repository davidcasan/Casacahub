import { useQuery, useQueryClient } from '@tanstack/react-query'
import clsx from 'clsx'
import { Grid2x2, House, LogOut, Search } from 'lucide-react'
import { NavLink, Navigate, Route, Routes } from 'react-router-dom'
import { ApiError, api, type Me } from './api'
import Home from './pages/Home'
import Login from './pages/Login'
import SearchPage from './pages/Search'
import Services from './pages/Services'

export default function App() {
  const qc = useQueryClient()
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

  const tab = ({ isActive }: { isActive: boolean }) =>
    clsx(
      'flex flex-col items-center gap-0.5 rounded-lg px-3 py-1.5 text-[11px] font-medium sm:flex-row sm:gap-2 sm:text-sm',
      isActive ? 'text-brand-400' : 'text-slate-400 hover:text-slate-200',
    )

  return (
    <div className="min-h-screen pb-20 sm:pb-0">
      <header className="sticky top-0 z-20 border-b border-ink-700 bg-ink-900">
        <div className="mx-auto flex h-14 max-w-6xl items-center gap-4 px-4">
          <img src="/icon.svg" className="size-7" alt="" />
          <span className="font-semibold">CasacaHub</span>
          <nav className="fixed inset-x-0 bottom-0 flex justify-around border-t border-ink-700 bg-ink-900 py-1 sm:static sm:ml-4 sm:justify-start sm:gap-1 sm:border-0 sm:bg-transparent sm:py-0">
            <NavLink to="/" end className={tab}>
              <House className="size-5 sm:size-4" /> Início
            </NavLink>
            <NavLink to="/buscar" className={tab}>
              <Search className="size-5 sm:size-4" /> Buscar
            </NavLink>
            <NavLink to="/servicos" className={tab}>
              <Grid2x2 className="size-5 sm:size-4" /> Serviços
            </NavLink>
          </nav>
          <div className="ml-auto flex items-center gap-3 text-sm text-slate-400">
            <span className="hidden sm:inline">{me.data.name}</span>
            <button onClick={logout} title="Sair" className="rounded-md p-1.5 hover:bg-ink-800 hover:text-slate-200">
              <LogOut className="size-4" />
            </button>
          </div>
        </div>
      </header>
      <main className="mx-auto max-w-6xl px-4 py-6">
        <Routes>
          <Route path="/" element={<Home me={me.data} />} />
          <Route path="/buscar" element={<SearchPage />} />
          <Route path="/servicos" element={<Services />} />
          <Route path="/servicos/:id" element={<Services />} />
          <Route path="*" element={<Navigate to="/" />} />
        </Routes>
      </main>
    </div>
  )
}
