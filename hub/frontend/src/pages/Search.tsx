import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Search as SearchIcon } from 'lucide-react'
import { useEffect, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { api, inHub, jellyfinItemUrl, type Me, tmdbImg, type JfItem, type SearchHit, type Season } from '../api'
import { Sheet } from '../components/Sheet'
import { Empty, Pill, Poster, Section } from '../components/ui'

function useDebounced<T>(v: T, ms = 350) {
  const [d, setD] = useState(v)
  useEffect(() => {
    const t = setTimeout(() => setD(v), ms)
    return () => clearTimeout(t)
  }, [v, ms])
  return d
}

export default function SearchPage() {
  const [params, setParams] = useSearchParams()
  const [text, setText] = useState(() => params.get('q') ?? '')
  useEffect(() => setText(params.get('q') ?? ''), [params])
  const q = useDebounced(text.trim())
  const lib = useQuery({ queryKey: ['jfsearch', q], queryFn: () => api<JfItem[]>(`/jellyfin/search?q=${encodeURIComponent(q)}`), enabled: q.length > 1 })
  const tmdb = useQuery({ queryKey: ['search', q], queryFn: () => api<SearchHit[]>(`/search?q=${encodeURIComponent(q)}`), enabled: q.length > 1 })

  return (
    <div className="space-y-8">
      <label className="flex items-center gap-3 rounded-xl border border-ink-600 bg-ink-850 px-4 focus-within:border-brand-500">
        <SearchIcon className="size-5 text-slate-500" />
        <input autoFocus value={text} onChange={(e) => { setText(e.target.value); setParams({ q: e.target.value }, { replace: true }) }} placeholder="Filme, série, álbum, livro…"
          className="w-full bg-transparent py-3 outline-none" />
      </label>

      {q.length > 1 && (
        <>
          <Section title="Já na biblioteca">
            {lib.data && !lib.data.length && <Empty>Nada na biblioteca com esse nome.</Empty>}
            <div className="grid grid-cols-3 gap-3 sm:grid-cols-5 lg:grid-cols-7">
              {lib.data?.map((i) => (
                <Link key={i.id} to={inHub('jellyfin', jellyfinItemUrl(i.id))}>
                  <Poster src={i.image + '?w=300'} alt={i.name} />
                  <p className="mt-1 truncate text-sm">{i.name}</p>
                  <p className="text-xs text-slate-500">{i.year}</p>
                </Link>
              ))}
            </div>
          </Section>
          <Section title="Pedir">
            {tmdb.isError && <Empty>Seerr indisponível.</Empty>}
            {tmdb.data && !tmdb.data.length && <Empty>Nada encontrado.</Empty>}
            <div className="grid grid-cols-2 gap-3 sm:grid-cols-4 lg:grid-cols-6">
              {tmdb.data?.map((h) => <Hit key={`${h.type}${h.tmdbId}`} h={h} />)}
            </div>
          </Section>
        </>
      )}
    </div>
  )
}

function Hit({ h }: { h: SearchHit }) {
  const qc = useQueryClient()
  const me = qc.getQueryData<Me>(['me'])
  const [done, setDone] = useState(false)
  const [picking, setPicking] = useState(false)
  const req = useMutation({
    mutationFn: (seasons?: number[]) => api('/request', { method: 'POST', json: { type: h.type, tmdbId: h.tmdbId, seasons } }),
    onSuccess: () => {
      setDone(true)
      setPicking(false)
      qc.invalidateQueries({ queryKey: ['requests'] })
    },
  })
  const status = done ? 'pedido' : h.status
  // série parcial ainda pode ter temporadas a pedir
  const can = !status || status === 'desconhecido' || status === 'excluído' || (h.type === 'tv' && status === 'parcial')
  return (
    <div className="flex flex-col">
      <Poster src={tmdbImg(h.poster)} alt={h.title} />
      <p className="mt-1.5 truncate text-sm font-medium" title={h.title}>{h.title}</p>
      <p className="text-xs text-slate-500">{h.type === 'movie' ? 'Filme' : 'Série'} {h.year && `· ${h.year}`}</p>
      <div className="mt-2">
        {can && me && !me.canRequest ? (
          me.ownSeerr ? (
            <a href={`${me.ownSeerr}/${h.type}/${h.tmdbId}`} target="_blank" rel="noreferrer"
              className="block w-full rounded-lg border border-brand-500/60 py-1.5 text-center text-sm font-medium text-brand-300 hover:bg-brand-500/10">
              Pedir no meu servidor
            </a>
          ) : (
            <p className="text-xs text-slate-500">Pedidos não liberados para você. Tem servidor em casa? Ligue em <b>Minha conta</b>.</p>
          )
        ) : can ? (
          <button onClick={() => (h.type === 'tv' ? setPicking(true) : req.mutate(undefined))} disabled={req.isPending}
            className="w-full rounded-lg bg-brand-500 py-1.5 text-sm font-medium text-ink-950 hover:bg-brand-400 disabled:opacity-50">
            {req.isPending ? 'Pedindo…' : h.type === 'tv' ? 'Pedir temporadas' : 'Pedir'}
          </button>
        ) : (
          <Pill>{status}</Pill>
        )}
        {req.isError && !picking && <p className="mt-1 text-xs text-red-400">{(req.error as Error).message}</p>}
      </div>
      {h.type === 'tv' && (
        <Sheet open={picking} onClose={() => setPicking(false)}>
          <SeasonPicker h={h} busy={req.isPending} error={req.isError ? (req.error as Error).message : ''}
            onSubmit={(s) => req.mutate(s)} />
        </Sheet>
      )}
    </div>
  )
}

function SeasonPicker({ h, busy, error, onSubmit }: {
  h: SearchHit; busy: boolean; error: string; onSubmit: (seasons: number[]) => void
}) {
  const q = useQuery({ queryKey: ['tv', h.tmdbId], queryFn: () => api<Season[]>(`/tv/${h.tmdbId}`) })
  const free = q.data?.filter((s) => !s.status || s.status === 'desconhecido' || s.status === 'excluído') ?? []
  const [sel, setSel] = useState<Set<number> | null>(null)
  const chosen = sel ?? new Set(free.map((s) => s.number))
  const toggle = (n: number) => {
    const x = new Set(chosen)
    if (x.has(n)) x.delete(n)
    else x.add(n)
    setSel(x)
  }
  return (
    <div className="space-y-4">
      <div>
        <p className="font-semibold">{h.title}</p>
        <p className="text-sm text-slate-400">Escolha as temporadas</p>
      </div>
      {q.isPending && <p className="text-sm text-slate-500">Carregando…</p>}
      {q.data && (
        <>
          <div className="flex gap-2 text-sm">
            <button onClick={() => setSel(new Set(free.map((s) => s.number)))} className="text-brand-400 hover:text-brand-300">Todas</button>
            <span className="text-slate-600">·</span>
            <button onClick={() => setSel(new Set())} className="text-brand-400 hover:text-brand-300">Nenhuma</button>
          </div>
          <div className="space-y-1">
            {q.data.map((s) => {
              const locked = !free.includes(s)
              return (
                <label key={s.number}
                  className={`flex items-center gap-3 rounded-lg px-2 py-2 ${locked ? 'opacity-60' : 'cursor-pointer hover:bg-ink-700'}`}>
                  <input type="checkbox" disabled={locked} checked={locked || chosen.has(s.number)}
                    onChange={() => toggle(s.number)} className="size-4 accent-brand-500" />
                  <span className="flex-1 text-sm">{s.name}</span>
                  {s.episodes ? <span className="text-xs text-slate-500">{s.episodes} ep.</span> : null}
                  {s.status && <Pill>{s.status}</Pill>}
                </label>
              )
            })}
          </div>
          {error && <p className="text-sm text-red-400">{error}</p>}
          <button disabled={busy || !chosen.size} onClick={() => onSubmit([...chosen].sort((a, b) => a - b))}
            className="w-full rounded-lg bg-brand-500 py-2 text-sm font-medium text-ink-950 hover:bg-brand-400 disabled:opacity-50">
            {busy ? 'Pedindo…' : `Pedir ${chosen.size} temporada${chosen.size === 1 ? '' : 's'}`}
          </button>
        </>
      )}
    </div>
  )
}
