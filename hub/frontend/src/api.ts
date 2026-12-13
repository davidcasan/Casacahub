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

export type Me = { name: string; isAdmin: boolean; userId: string }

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
