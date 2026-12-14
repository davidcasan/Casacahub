export class ApiError extends Error {
  status: number
  constructor(status: number, message: string) {
    super(message)
    this.status = status
  }
}

export async function api<T>(path: string, init?: RequestInit & { json?: unknown }): Promise<T> {
  const { json, ...rest } = init ?? {}
  const res = await fetch(`/api${path}`, {
    credentials: 'same-origin',
    ...rest,
    headers: { ...(json !== undefined ? { 'Content-Type': 'application/json' } : {}), ...rest.headers },
    body: json !== undefined ? JSON.stringify(json) : rest.body,
  })
  if (!res.ok) {
    let msg = res.statusText
    try {
      msg = (await res.json()).detail ?? msg
    } catch {
      /* sem corpo */
    }
    throw new ApiError(res.status, msg)
  }
  return res.json() as Promise<T>
}

export type Me = { name: string; isAdmin: boolean; userId: string; canRequest: boolean; ownSeerr: string | null }

export type Service = {
  id: string
  name: string
  desc: string
  group: 'media' | 'play' | 'admin'
  up: boolean
  path: string | null
  port: number
  latest: string | null
  updateAvailable: boolean
}

export type JfItem = {
  id: string
  name: string
  type: string
  series: string | null
  year: number | null
  progress: number | null
  image: string
}

export type Req = {
  id: number
  type: 'movie' | 'tv'
  title: string
  poster: string | null
  year: string
  status: string
  mediaStatus: string
  by: string | null
  createdAt: string
}

export type SearchHit = {
  tmdbId: number
  type: 'movie' | 'tv'
  title: string
  year: string
  poster: string | null
  overview: string
  status: string
}

export type QueueItem = {
  source: string
  title: string
  progress: number
  status: string
  timeleft?: string
  eta?: number
  speed?: number
  warning?: boolean
}

export type Update = { name: string; latest: string; checked: string; updateAvailable: boolean }

/** Endereço de um serviço: pelo proxy (mesma origem) ou pela porta própria. */
export function serviceUrl(s: Pick<Service, 'path' | 'port'>): string {
  return s.path ?? `${location.protocol}//${location.hostname}:${s.port}/`
}

export function jellyfinItemUrl(id: string): string {
  return `${location.protocol}//${location.hostname}:8096/web/#/details?id=${id}`
}

export const tmdbImg = (path: string | null, w = 300) => (path ? `https://image.tmdb.org/t/p/w${w}${path}` : null)

export type Game = { id: number; name: string; cover: string | null; year: string; status: string | null }
export type Book = { kind: 'livro' | 'HQ'; title: string; author: string | null; cover: string | null; href?: string }
export type Season = { number: number; name: string; episodes: number | null; status: string }

export const isAndroid = () => /Android/i.test(navigator.userAgent)

/**
 * Abre o app oficial do Jellyfin no Android (se não estiver instalado, cai no site).
 * O app não aceita link direto para um item: ele abre na tela inicial do servidor.
 */
export function jellyfinAppUrl(itemId: string): string {
  const fallback = encodeURIComponent(jellyfinItemUrl(itemId))
  return `intent://#Intent;package=org.jellyfin.mobile;S.browser_fallback_url=${fallback};end`
}

export const portUrl = (port: number) => `${location.protocol}//${location.hostname}:${port}/`

// Serviços que mandam X-Frame-Options: o Caddy os serve sem esse cabeçalho em outra porta.
const FRAME_PORT: Record<number, number> = { 3001: 13001, 8096: 18096 }

export function embedUrl(s: Pick<Service, 'path' | 'port'>): string {
  if (s.path) return s.path
  return portUrl(FRAME_PORT[s.port] ?? s.port)
}

/** Rota do hub que abre um serviço embutido (menu fixo), opcionalmente numa página específica. */
export function inHub(id: string, url?: string): string {
  return `/servicos/${id}` + (url ? `?url=${encodeURIComponent(url)}` : '')
}

// Serviços com login automático (mesmo usuário e senha do hub).
const SSO_COOKIE = new Set(['seerr', 'playarr', 'novelarr'])   // o hub entrega o cookie e redireciona
const SSO_STORAGE = new Set(['jellyfin', 'aurral'])            // a página do hub roda na porta do serviço

/** Endereço que abre o serviço já logado, na página `next` (caminho local do serviço). */
export function ssoUrl(s: Pick<Service, 'id' | 'path' | 'port'>, next = '/'): string {
  const q = `?next=${encodeURIComponent(next)}`
  if (SSO_COOKIE.has(s.id)) return `/__hub/sso/${s.id}${q}`
  if (SSO_STORAGE.has(s.id)) return `${location.protocol}//${location.hostname}:${FRAME_PORT[s.port] ?? s.port}/__hub/sso/${s.id}${q}`
  const base = embedUrl(s)
  return next === '/' ? base : base.replace(/\/$/, '') + next
}
