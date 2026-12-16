import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import { ArrowUpCircle, Check, Download, Globe, Play, Subtitles, X } from 'lucide-react'
import { useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import {
  api, inHub, isAndroid, jellyfinAppUrl, jellyfinItemUrl, tmdbImg,
  type Book, type Game, type JfItem, type Me, type QueueItem, type Req, type Service, type Update,
} from '../api'
import { Sheet } from '../components/Sheet'
import { Bar, Card, Empty, Pill, Poster, Section } from '../components/ui'

export default function Home({ me }: { me: Me }) {
  return (
    <div className="space-y-10">
      <Featured />
      <MediaRows />
      <MusicRows />
      <BooksRows />
      <GamesRow />
      <div className="grid grid-cols-1 gap-10 lg:grid-cols-2">
        <Requests me={me} />
        {me.isAdmin ? <Queue /> : <QuickLinks />}
      </div>
      {me.isAdmin && (
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-3">
          <SubtitlesCard />
          <UpdatesCard />
          <ServicesCard />
        </div>
      )}
    </div>
  )
}

const jfHub = (id: string) => inHub('jellyfin', jellyfinItemUrl(id))

function Row({ items, square }: { items: JfItem[]; square?: boolean }) {
  const [open, setOpen] = useState<JfItem | null>(null)
  const nav = useNavigate()
  // No Android, oferece o app oficial (toca melhor: formatos, legendas, segundo plano).
  const pick = (i: JfItem) => (isAndroid() ? setOpen(i) : nav(jfHub(i.id)))
  return (
    <>
      <div className="no-scrollbar -mx-4 flex gap-3 overflow-x-auto px-4 pb-1">
        {items.map((i) => (
          <button key={i.id} onClick={() => pick(i)} className="w-28 shrink-0 text-left sm:w-32">
            <Poster src={i.image + '?w=300'} alt={i.name} className={square ? '!aspect-square' : undefined} />
            {i.progress ? <Bar value={i.progress} className="mt-1" /> : null}
            <p className="mt-1.5 truncate text-sm">{i.series ?? i.name}</p>
            <p className="truncate text-xs text-slate-500">{i.series ? i.name : i.year}</p>
          </button>
        ))}
      </div>
      <Sheet open={!!open} onClose={() => setOpen(null)}>
        {open && (
          <div className="flex gap-4">
            <Poster src={open.image + '?w=300'} alt={open.name} className="!w-24 shrink-0" />
            <div className="min-w-0 flex-1 space-y-3">
              <div>
                <p className="font-semibold">{open.series ?? open.name}</p>
                <p className="text-sm text-slate-400">{open.series ? open.name : open.year}</p>
              </div>
              <a href={jellyfinAppUrl(open.id)}
                className="flex items-center justify-center gap-2 rounded-lg bg-brand-500 py-2 text-sm font-medium text-ink-950 hover:bg-brand-400">
                <Play className="size-4" /> Abrir no app Jellyfin
              </a>
              <Link to={jfHub(open.id)}
                className="flex items-center justify-center gap-2 rounded-lg border border-ink-600 py-2 text-sm hover:bg-ink-700">
                <Globe className="size-4" /> Abrir aqui no hub
              </Link>
              <p className="text-xs text-slate-500">O app abre na tela inicial do Jellyfin; ele não aceita abrir direto neste item.</p>
            </div>
          </div>
        )}
      </Sheet>
    </>
  )
}

function CoverRow({ items }: { items: { key: string; title: string; sub?: string | null; cover: string | null; href: string }[] }) {
  return (
    <div className="no-scrollbar -mx-4 flex gap-3 overflow-x-auto px-4 pb-1">
      {items.map((i) => (
        <Link key={i.key} to={i.href} className="w-28 shrink-0 sm:w-32">
          <Poster src={i.cover} alt={i.title} />
          <p className="mt-1.5 truncate text-sm">{i.title}</p>
          <p className="truncate text-xs text-slate-500">{i.sub}</p>
        </Link>
      ))}
    </div>
  )
}

function GamesRow() {
  const q = useQuery({ queryKey: ['games'], queryFn: () => api<Game[]>('/games/recent') })
  if (q.isError || (q.data && !q.data.length)) return null
  return (
    <Section title="Jogos" action={<Link to={inHub('playarr')} className="text-sm text-brand-400 hover:text-brand-300">Playarr</Link>}>
      {q.data ? (
        <CoverRow items={q.data.map((g) => ({ key: String(g.id), title: g.name, sub: g.year, cover: g.cover, href: inHub('playarr') }))} />
      ) : <div className="h-52 animate-pulse rounded-xl bg-ink-800" />}
    </Section>
  )
}

function BooksRows() {
  const q = useQuery({ queryKey: ['books'], queryFn: () => api<Book[]>('/books/recent') })
  if (q.isError || (q.data && !q.data.length)) return null
  const link = <Link to={inHub('novelarr')} className="text-sm text-brand-400 hover:text-brand-300">Novelarr</Link>
  if (!q.data) return <div className="h-52 animate-pulse rounded-xl bg-ink-800" />
  const row = (kind: Book['kind']) =>
    q.data.filter((b) => b.kind === kind).map((b, n) => ({ key: `${kind}${n}`, title: b.title, sub: b.author, cover: b.cover, href: inHub('novelarr', b.href) }))
  const livros = row('livro'), hqs = row('HQ')
  return (
    <>
      {livros.length > 0 && <Section title="Livros" action={link}><CoverRow items={livros} /></Section>}
      {hqs.length > 0 && <Section title="HQ" action={link}><CoverRow items={hqs} /></Section>}
    </>
  )
}

type Music = { albums: JfItem[]; playlists: JfItem[] }

function MusicRows() {
  const q = useQuery({ queryKey: ['music'], queryFn: () => api<Music>('/jellyfin/music') })
  if (q.isError || !q.data) return null
  const link = <Link to={inHub('aurral')} className="text-sm text-brand-400 hover:text-brand-300">Aurral</Link>
  return (
    <>
      {q.data.playlists.length > 0 && <Section title="Playlists" action={link}><Row items={q.data.playlists} square /></Section>}
      {q.data.albums.length > 0 && <Section title="Música adicionada" action={link}><Row items={q.data.albums} square /></Section>}
    </>
  )
}

// Um destaque de cada tipo: o filme/série mais recente, o último álbum, a última playlist, o último livro e a última HQ.
function Featured() {
  const recent = useQuery({ queryKey: ['recent'], queryFn: () => api<{ latest: JfItem[]; resume: JfItem[] }>('/jellyfin/recent') })
  const music = useQuery({ queryKey: ['music'], queryFn: () => api<Music>('/jellyfin/music') })
  const books = useQuery({ queryKey: ['books'], queryFn: () => api<Book[]>('/books/recent') })
  const video = recent.data?.latest[0]
  const album = music.data?.albums[0]
  const pl = music.data?.playlists[0]
  const livro = books.data?.find((b) => b.kind === 'livro')
  const hq = books.data?.find((b) => b.kind === 'HQ')
  const tiles = [
    video && { label: video.type === 'Movie' ? 'Filme' : 'Série', title: video.series ?? video.name, img: video.image + '?w=500', to: jfHub(video.id) },
    album && { label: 'Álbum', title: album.name, img: album.image + '?w=500', to: jfHub(album.id) },
    pl && { label: 'Playlist', title: pl.name, img: pl.image + '?w=500', to: jfHub(pl.id) },
    livro && { label: 'Livro', title: livro.title, img: livro.cover, to: inHub('novelarr', livro.href) },
    hq && { label: 'HQ', title: hq.title, img: hq.cover, to: inHub('novelarr', hq.href) },
  ].filter(Boolean) as { label: string; title: string; img: string | null; to: string }[]
  if (!tiles.length) return null
  return (
    <Section title="Em destaque">
      <div className="no-scrollbar -mx-4 flex gap-3 overflow-x-auto px-4 pb-1 sm:grid sm:grid-cols-5 sm:overflow-visible">
        {tiles.map((t) => (
          <Link key={t.label} to={t.to} className="group relative w-40 shrink-0 overflow-hidden rounded-xl bg-ink-800 sm:w-auto">
            {t.img
              ? <img src={t.img} alt={t.title} className="aspect-square w-full object-cover transition group-hover:scale-105" />
              : <div className="aspect-square w-full" />}
            <div className="absolute inset-x-0 bottom-0 bg-gradient-to-t from-black/90 to-transparent p-3 pt-10">
              <span className="rounded bg-brand-500 px-1.5 py-0.5 text-[10px] font-semibold uppercase text-ink-950">{t.label}</span>
              <p className="mt-1 truncate text-sm font-medium">{t.title}</p>
            </div>
          </Link>
        ))}
      </div>
    </Section>
  )
}

function MediaRows() {
  const q = useQuery({ queryKey: ['recent'], queryFn: () => api<{ latest: JfItem[]; resume: JfItem[] }>('/jellyfin/recent') })
  if (q.isError) return <Empty>Não consegui falar com o Jellyfin agora.</Empty>
  if (!q.data) return <div className="h-56 animate-pulse rounded-xl bg-ink-800" />
  return (
    <div className="space-y-8">
      {q.data.resume.length > 0 && <Section title="Continuar assistindo"><Row items={q.data.resume} /></Section>}
      <Section title="Adicionados recentemente">
        {q.data.latest.length ? <Row items={q.data.latest} /> : <Empty>Nada novo por aqui.</Empty>}
      </Section>
    </div>
  )
}

function Requests({ me }: { me: Me }) {
  const qc = useQueryClient()
  const q = useQuery({ queryKey: ['requests'], queryFn: () => api<Req[]>('/requests'), refetchInterval: 60_000 })
  const act = useMutation({
    mutationFn: ({ id, action }: { id: number; action: 'approve' | 'decline' }) =>
      api(`/requests/${id}/${action}`, { method: 'POST' }),
    onSettled: () => qc.invalidateQueries({ queryKey: ['requests'] }),
  })
  return (
    <Section title={me.isAdmin ? 'Pedidos' : 'Meus pedidos'}
      action={<Link to="/buscar" className="text-sm text-brand-400 hover:text-brand-300">Pedir algo</Link>}>
      {q.isError && <Empty>Seerr indisponível.</Empty>}
      {q.data && !q.data.length && <Empty>Nenhum pedido ainda.</Empty>}
      <div className="space-y-2">
        {q.data?.slice(0, 8).map((r) => (
          <Card key={r.id} className="flex items-center gap-3 p-2.5">
            <Poster src={tmdbImg(r.poster, 92)} alt={r.title} className="!w-10 shrink-0" />
            <div className="min-w-0 flex-1">
              <p className="truncate text-sm font-medium">{r.title} <span className="text-slate-500">{r.year}</span></p>
              <div className="mt-1 flex flex-wrap items-center gap-1.5 text-xs text-slate-500">
                <Pill>{r.mediaStatus === 'disponível' ? 'disponível' : r.status}</Pill>
                {me.isAdmin && r.by && <span>por {r.by}</span>}
              </div>
            </div>
            {me.isAdmin && r.status === 'pendente' && (
              <div className="flex gap-1">
                <button title="Aprovar" onClick={() => act.mutate({ id: r.id, action: 'approve' })}
                  className="rounded-md bg-emerald-500/15 p-1.5 text-emerald-300 hover:bg-emerald-500/25"><Check className="size-4" /></button>
                <button title="Recusar" onClick={() => act.mutate({ id: r.id, action: 'decline' })}
                  className="rounded-md bg-red-500/15 p-1.5 text-red-300 hover:bg-red-500/25"><X className="size-4" /></button>
              </div>
            )}
          </Card>
        ))}
      </div>
    </Section>
  )
}

function fmtSpeed(b?: number) {
  if (!b) return ''
  return b > 1e6 ? `${(b / 1e6).toFixed(1)} MB/s` : `${Math.round(b / 1e3)} kB/s`
}

function Queue() {
  const q = useQuery({ queryKey: ['queue'], queryFn: () => api<{ arr: QueueItem[]; torrents: QueueItem[] }>('/queue'), refetchInterval: 10_000 })
  const arrTitles = new Set(q.data?.arr.map((a) => a.title))
  const items = [...(q.data?.arr ?? []), ...(q.data?.torrents ?? []).filter((t) => !arrTitles.has(t.title))]
  return (
    <Section title="Baixando agora" action={<Download className="size-4 text-slate-500" />}>
      {q.isError && <Empty>Fila indisponível.</Empty>}
      {q.data && !items.length && <Empty>Nada baixando.</Empty>}
      <div className="space-y-2">
        {items.slice(0, 10).map((i, n) => (
          <Card key={n} className="space-y-1.5 p-3">
            <div className="flex items-baseline gap-2">
              <p className="min-w-0 flex-1 truncate text-sm">{i.title}</p>
              <span className="shrink-0 text-xs text-slate-500">{i.source}</span>
            </div>
            <Bar value={i.progress} />
            <div className="flex justify-between text-xs text-slate-500">
              <span className={i.warning ? 'text-amber-300' : ''}>{i.status}</span>
              <span>{i.progress}% {fmtSpeed(i.speed)} {i.timeleft ?? ''}</span>
            </div>
          </Card>
        ))}
      </div>
    </Section>
  )
}

function QuickLinks() {
  const q = useQuery({ queryKey: ['services'], queryFn: () => api<Service[]>('/services') })
  return (
    <Section title="Abrir">
      <div className="grid grid-cols-2 gap-2">
        {q.data?.filter((s) => s.group !== 'admin').map((s) => (
          <Link key={s.id} to={inHub(s.id)}>
            <Card className="p-3 hover:border-brand-500">
              <p className="font-medium">{s.name}</p>
              <p className="text-xs text-slate-500">{s.desc}</p>
            </Card>
          </Link>
        ))}
      </div>
    </Section>
  )
}

function SubtitlesCard() {
  const q = useQuery({ queryKey: ['subs'], queryFn: () => api<{ movies: number | null; episodes: number | null }>('/subtitles') })
  return (
    <Link to="/servicos/bazarr">
      <Card className="h-full p-4 hover:border-brand-500">
        <div className="flex items-center gap-2 text-sm text-slate-400"><Subtitles className="size-4" /> Legendas faltando</div>
        <p className="mt-2 text-2xl font-semibold">{q.data ? (q.data.movies ?? 0) + (q.data.episodes ?? 0) : '–'}</p>
        <p className="text-xs text-slate-500">{q.data ? `${q.data.movies ?? 0} filmes · ${q.data.episodes ?? 0} episódios` : ''}</p>
      </Card>
    </Link>
  )
}

function UpdatesCard() {
  const q = useQuery({ queryKey: ['updates'], queryFn: () => api<Update[]>('/updates') })
  const pending = q.data?.filter((u) => u.updateAvailable) ?? []
  return (
    <Card className="h-full p-4">
      <div className="flex items-center gap-2 text-sm text-slate-400"><ArrowUpCircle className="size-4" /> Atualizações</div>
      <p className="mt-2 text-2xl font-semibold">{q.data ? pending.length : '–'}</p>
      <p className="truncate text-xs text-slate-500">
        {pending.length ? pending.map((u) => `${u.name} ${u.latest}`).join(' · ') : 'Tudo em dia (checado diariamente às 9h)'}
      </p>
    </Card>
  )
}

function ServicesCard() {
  const q = useQuery({ queryKey: ['services'], queryFn: () => api<Service[]>('/services'), refetchInterval: 60_000 })
  const down = q.data?.filter((s) => !s.up) ?? []
  return (
    <Link to="/servicos">
      <Card className="h-full p-4 hover:border-brand-500">
        <div className="text-sm text-slate-400">Serviços</div>
        <p className="mt-2 text-2xl font-semibold">{q.data ? `${q.data.length - down.length}/${q.data.length}` : '–'}</p>
        <p className="truncate text-xs text-slate-500">{down.length ? `Fora do ar: ${down.map((s) => s.name).join(', ')}` : 'Todos no ar'}</p>
      </Card>
    </Link>
  )
}
