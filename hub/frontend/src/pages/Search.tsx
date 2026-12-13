import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { Search as SearchIcon } from 'lucide-react'
import { useEffect, useState } from 'react'
import { api, jellyfinItemUrl, tmdbImg, type JfItem, type SearchHit } from '../api'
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
  const [text, setText] = useState('')
  const q = useDebounced(text.trim())
  const lib = useQuery({ queryKey: ['jfsearch', q], queryFn: () => api<JfItem[]>(`/jellyfin/search?q=${encodeURIComponent(q)}`), enabled: q.length > 1 })
  const tmdb = useQuery({ queryKey: ['search', q], queryFn: () => api<SearchHit[]>(`/search?q=${encodeURIComponent(q)}`), enabled: q.length > 1 })

  return (
    <div className="space-y-8">
      <label className="flex items-center gap-3 rounded-xl border border-ink-600 bg-ink-850 px-4 focus-within:border-brand-500">
        <SearchIcon className="size-5 text-slate-500" />
        <input autoFocus value={text} onChange={(e) => setText(e.target.value)} placeholder="Filme, série, álbum, livro…"
          className="w-full bg-transparent py-3 outline-none" />
      </label>

      {q.length > 1 && (
        <>
          <Section title="Já na biblioteca">
            {lib.data && !lib.data.length && <Empty>Nada na biblioteca com esse nome.</Empty>}
            <div className="grid grid-cols-3 gap-3 sm:grid-cols-5 lg:grid-cols-7">
              {lib.data?.map((i) => (
                <a key={i.id} href={jellyfinItemUrl(i.id)} target="_blank" rel="noreferrer">
                  <Poster src={i.image + '?w=300'} alt={i.name} />
                  <p className="mt-1 truncate text-sm">{i.name}</p>
                  <p className="text-xs text-slate-500">{i.year}</p>
                </a>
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
  const [done, setDone] = useState(false)
  const req = useMutation({
    mutationFn: () => api('/request', { method: 'POST', json: { type: h.type, tmdbId: h.tmdbId } }),
    onSuccess: () => {
      setDone(true)
      qc.invalidateQueries({ queryKey: ['requests'] })
    },
  })
  const status = done ? 'pedido' : h.status
  const can = !status || status === 'desconhecido' || status === 'excluído'
  return (
    <div className="flex flex-col">
      <Poster src={tmdbImg(h.poster)} alt={h.title} />
      <p className="mt-1.5 truncate text-sm font-medium" title={h.title}>{h.title}</p>
      <p className="text-xs text-slate-500">{h.type === 'movie' ? 'Filme' : 'Série'} {h.year && `· ${h.year}`}</p>
      <div className="mt-2">
        {can ? (
          <button onClick={() => req.mutate()} disabled={req.isPending}
            className="w-full rounded-lg bg-brand-500 py-1.5 text-sm font-medium text-ink-950 hover:bg-brand-400 disabled:opacity-50">
            {req.isPending ? 'Pedindo…' : 'Pedir'}
          </button>
        ) : (
          <Pill>{status}</Pill>
        )}
        {req.isError && <p className="mt-1 text-xs text-red-400">{(req.error as Error).message}</p>}
      </div>
    </div>
  )
}
