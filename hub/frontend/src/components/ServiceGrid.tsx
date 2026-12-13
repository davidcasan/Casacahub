import { useQuery } from '@tanstack/react-query'
import clsx from 'clsx'
import {
  BookOpen, ChevronDown, Clapperboard, Disc3, Download, Film, Gamepad2, Headphones, Library, type LucideIcon,
  Radar, Sparkles, Subtitles, Tv,
} from 'lucide-react'
import { useState } from 'react'
import { Link } from 'react-router-dom'
import { api, inHub, type Service } from '../api'

// Ícone e cor de cada serviço (cores de destaque só para o fundo do ícone).
const LOOK: Record<string, [LucideIcon, string]> = {
  jellyfin: [Clapperboard, 'from-violet-500 to-sky-500'],
  seerr: [Sparkles, 'from-indigo-500 to-fuchsia-500'],
  aurral: [Headphones, 'from-lime-500 to-emerald-600'],
  playarr: [Gamepad2, 'from-rose-500 to-orange-500'],
  novelarr: [BookOpen, 'from-amber-400 to-orange-600'],
  radarr: [Film, 'from-yellow-500 to-amber-600'],
  sonarr: [Tv, 'from-sky-500 to-cyan-600'],
  prowlarr: [Radar, 'from-orange-500 to-red-600'],
  bazarr: [Subtitles, 'from-teal-500 to-emerald-600'],
  qbit: [Download, 'from-blue-500 to-indigo-600'],
  mylar: [Library, 'from-pink-500 to-rose-600'],
  slskd: [Disc3, 'from-slate-400 to-slate-600'],
}

const GROUPS: [Service['group'], string][] = [
  ['media', 'Assistir e ouvir'],
  ['play', 'Jogos e leitura'],
  ['admin', 'Administração'],
]

function Tile({ s, onPick }: { s: Service; onPick?: () => void }) {
  const [Icon, color] = LOOK[s.id] ?? [Sparkles, 'from-slate-500 to-slate-700']
  return (
    <Link to={inHub(s.id)} onClick={onPick}
      className="group flex items-center gap-3 rounded-2xl border border-ink-700 bg-ink-850 p-3 transition hover:-translate-y-0.5 hover:border-brand-500/60 hover:bg-ink-800">
      <span className={clsx('grid size-11 shrink-0 place-items-center rounded-xl bg-gradient-to-br shadow-lg transition group-hover:scale-105', color)}>
        <Icon className="size-6 text-white" />
      </span>
      <span className="min-w-0 flex-1">
        <span className="flex items-center gap-1.5">
          <span className="truncate font-semibold">{s.name}</span>
          <span title={s.up ? 'No ar' : 'Fora do ar'} className={clsx('size-1.5 shrink-0 rounded-full', s.up ? 'bg-emerald-400' : 'bg-red-400')} />
        </span>
        <span className="block truncate text-xs text-slate-400">{s.desc}</span>
        {s.updateAvailable && <span className="block truncate text-[11px] text-amber-300">Atualização: {s.latest}</span>}
      </span>
    </Link>
  )
}

export function ServiceGrid({ onPick }: { onPick?: () => void }) {
  const q = useQuery({ queryKey: ['services'], queryFn: () => api<Service[]>('/services'), refetchInterval: 60_000 })
  const [adminOpen, setAdminOpen] = useState(() => localStorage.getItem('hub.adminOpen') === '1')
  const toggle = () => setAdminOpen((v) => (localStorage.setItem('hub.adminOpen', v ? '0' : '1'), !v))

  if (!q.data) return <div className="h-40 animate-pulse rounded-2xl bg-ink-800" />
  return (
    <div className="space-y-6">
      {GROUPS.map(([g, title]) => {
        const items = q.data.filter((s) => s.group === g)
        if (!items.length) return null
        const collapsible = g === 'admin'
        const shown = !collapsible || adminOpen
        const down = items.filter((s) => !s.up).length
        return (
          <section key={g}>
            {collapsible ? (
              <button onClick={toggle} className="mb-3 flex w-full items-center gap-2 text-left text-xs font-semibold uppercase tracking-wider text-slate-400 hover:text-slate-200">
                {title}
                <span className="rounded-full bg-ink-700 px-2 py-0.5 text-[10px] normal-case tracking-normal text-slate-400">
                  {items.length} serviços{down ? ` · ${down} fora do ar` : ''}
                </span>
                <ChevronDown className={clsx('ml-auto size-4 transition-transform', shown && 'rotate-180')} />
              </button>
            ) : (
              <h2 className="mb-3 text-xs font-semibold uppercase tracking-wider text-slate-400">{title}</h2>
            )}
            <div className={clsx('grid transition-all duration-300', shown ? 'grid-rows-[1fr] opacity-100' : 'grid-rows-[0fr] opacity-0')}>
              <div className="overflow-hidden">
                <div className="grid grid-cols-1 gap-2.5 min-[420px]:grid-cols-2 lg:grid-cols-3">
                  {items.map((s) => <Tile key={s.id} s={s} onPick={onPick} />)}
                </div>
              </div>
            </div>
          </section>
        )
      })}
    </div>
  )
}
