import { useQuery } from '@tanstack/react-query'
import { ArrowLeft, ExternalLink, Maximize, Minimize } from 'lucide-react'
import { useEffect, useRef, useState } from 'react'
import { Link, useParams, useSearchParams } from 'react-router-dom'
import { api, ssoUrl, type Service } from '../api'
import { ServiceGrid } from '../components/ServiceGrid'

export default function Services() {
  const { id } = useParams()
  const q = useQuery({ queryKey: ['services'], queryFn: () => api<Service[]>('/services'), refetchInterval: 60_000 })
  const open = id ? q.data?.find((s) => s.id === id) : undefined

  if (open) return <Embedded s={open} />

  return <ServiceGrid />
}

// Todo serviço abre dentro do hub, abaixo do menu fixo. Tela cheia só quando pedida
// (botão aqui, ou o próprio player do serviço, que tem permissão de fullscreen).
function Embedded({ s }: { s: Service }) {
  const [params] = useSearchParams()
  const box = useRef<HTMLDivElement>(null)
  // ?url= aponta uma página do serviço; só o caminho é usado (o endereço vem do próprio hub).
  let next = '/'
  const want = params.get('url')
  if (want) {
    try {
      const u = new URL(want, location.href)
      if (u.hostname === location.hostname) next = u.pathname + u.search + u.hash
    } catch { /* ignora url inválida */ }
  }
  const src = ssoUrl(s, next)
  const [full, setFull] = useState(false)
  useEffect(() => {
    const on = () => setFull(document.fullscreenElement != null)
    document.addEventListener('fullscreenchange', on)
    return () => document.removeEventListener('fullscreenchange', on)
  }, [])
  const toggleFull = () => (document.fullscreenElement ? document.exitFullscreen?.() : box.current?.requestFullscreen?.())
  return (
    <div ref={box} className="fixed inset-x-0 top-14 bottom-16 flex flex-col bg-ink-900 sm:bottom-0">
      <div className="flex items-center gap-3 border-b border-ink-700 px-4 py-2 text-sm">
        <Link to="/servicos" className="flex items-center gap-1 text-slate-400 hover:text-slate-200"><ArrowLeft className="size-4" /> Serviços</Link>
        <span className="font-medium">{s.name}</span>
        <button onClick={() => void toggleFull()} title={full ? 'Sair da tela cheia' : 'Tela cheia'}
          className="ml-auto flex items-center gap-1 text-slate-400 hover:text-slate-200">
          {full ? <Minimize className="size-3.5" /> : <Maximize className="size-3.5" />} <span className="hidden sm:inline">{full ? 'Sair da tela cheia' : 'Tela cheia'}</span>
        </button>
        <a href={src} target="_blank" rel="noreferrer" className="flex items-center gap-1 text-slate-400 hover:text-slate-200">
          <span className="hidden sm:inline">Nova aba</span> <ExternalLink className="size-3.5" />
        </a>
      </div>
      <iframe key={src} src={src} title={s.name} allow="fullscreen *; autoplay *; encrypted-media *; picture-in-picture *; clipboard-write *"
        allowFullScreen className="w-full flex-1 border-0 bg-white" />
    </div>
  )
}
