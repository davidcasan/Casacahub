import { useQuery } from '@tanstack/react-query'
import clsx from 'clsx'
import { ArrowLeft, ExternalLink, Maximize } from 'lucide-react'
import { useRef } from 'react'
import { Link, useParams, useSearchParams } from 'react-router-dom'
import { api, embedUrl, inHub, serviceUrl, type Service } from '../api'
import { Card, Section } from '../components/ui'

const GROUPS: [Service['group'], string][] = [
  ['media', 'Assistir e ouvir'],
  ['play', 'Jogos e leitura'],
  ['admin', 'Administração'],
]

export default function Services() {
  const { id } = useParams()
  const q = useQuery({ queryKey: ['services'], queryFn: () => api<Service[]>('/services'), refetchInterval: 60_000 })
  const open = id ? q.data?.find((s) => s.id === id) : undefined

  if (open) return <Embedded s={open} />

  return (
    <div className="space-y-8">
      {GROUPS.map(([g, title]) => {
        const items = q.data?.filter((s) => s.group === g) ?? []
        if (!items.length) return null
        return (
          <Section key={g} title={title}>
            <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-4">
              {items.map((s) => {
                const body = (
                  <Card className="h-full p-4 transition hover:border-brand-500">
                    <div className="flex items-center gap-2">
                      <span className={clsx('size-2 rounded-full', s.up ? 'bg-emerald-400' : 'bg-red-400')} />
                      <span className="font-medium">{s.name}</span>
                    </div>
                    <p className="mt-1 text-xs text-slate-500">{s.desc}</p>
                    {s.updateAvailable && <p className="mt-2 text-xs text-amber-300">Atualização: {s.latest}</p>}
                  </Card>
                )
                return <Link key={s.id} to={inHub(s.id)}>{body}</Link>
              })}
            </div>
          </Section>
        )
      })}
    </div>
  )
}

// Todo serviço abre dentro do hub, abaixo do menu fixo. Tela cheia só quando pedida
// (botão aqui, ou o próprio player do serviço, que tem permissão de fullscreen).
function Embedded({ s }: { s: Service }) {
  const [params] = useSearchParams()
  const box = useRef<HTMLDivElement>(null)
  const base = embedUrl(s)
  const want = params.get('url')
  let src = base
  if (want) {
    try {
      const u = new URL(want, location.href)
      if (u.hostname === location.hostname) src = u.href
    } catch { /* ignora url inválida */ }
  }
  return (
    <div ref={box} className="fixed inset-x-0 top-14 bottom-16 flex flex-col bg-ink-900 sm:bottom-0">
      <div className="flex items-center gap-3 border-b border-ink-700 px-4 py-2 text-sm">
        <Link to="/servicos" className="flex items-center gap-1 text-slate-400 hover:text-slate-200"><ArrowLeft className="size-4" /> Serviços</Link>
        <span className="font-medium">{s.name}</span>
        <button onClick={() => box.current?.requestFullscreen?.()} title="Tela cheia"
          className="ml-auto flex items-center gap-1 text-slate-400 hover:text-slate-200">
          <Maximize className="size-3.5" /> <span className="hidden sm:inline">Tela cheia</span>
        </button>
        <a href={want ? src : serviceUrl(s)} target="_blank" rel="noreferrer" className="flex items-center gap-1 text-slate-400 hover:text-slate-200">
          <span className="hidden sm:inline">Nova aba</span> <ExternalLink className="size-3.5" />
        </a>
      </div>
      <iframe key={src} src={src} title={s.name} allow="fullscreen; autoplay; encrypted-media; picture-in-picture"
        allowFullScreen className="w-full flex-1 border-0 bg-white" />
    </div>
  )
}
