import clsx from 'clsx'
import type { ReactNode } from 'react'

export function Section({ title, action, children, className }: {
  title: string; action?: ReactNode; children: ReactNode; className?: string
}) {
  return (
    <section className={clsx('space-y-3', className)}>
      <div className="flex items-center justify-between">
        <h2 className="text-sm font-semibold uppercase tracking-wide text-slate-400">{title}</h2>
        {action}
      </div>
      {children}
    </section>
  )
}

export function Card({ children, className }: { children: ReactNode; className?: string }) {
  return <div className={clsx('rounded-xl border border-ink-700 bg-ink-800', className)}>{children}</div>
}

export function Empty({ children }: { children: ReactNode }) {
  return <p className="rounded-xl border border-dashed border-ink-700 px-4 py-6 text-center text-sm text-slate-500">{children}</p>
}

export function Bar({ value, className }: { value: number; className?: string }) {
  return (
    <div className={clsx('h-1.5 overflow-hidden rounded-full bg-ink-600', className)}>
      <div className="h-full rounded-full bg-brand-500" style={{ width: `${Math.min(100, Math.max(0, value))}%` }} />
    </div>
  )
}

const tone: Record<string, string> = {
  pendente: 'bg-amber-500/15 text-amber-300',
  aprovado: 'bg-sky-500/15 text-sky-300',
  recusado: 'bg-red-500/15 text-red-300',
  falhou: 'bg-red-500/15 text-red-300',
  concluído: 'bg-emerald-500/15 text-emerald-300',
  disponível: 'bg-emerald-500/15 text-emerald-300',
  parcial: 'bg-emerald-500/10 text-emerald-300',
  baixando: 'bg-sky-500/15 text-sky-300',
  pedido: 'bg-amber-500/15 text-amber-300',
}

export function Pill({ children }: { children: string }) {
  if (!children) return null
  return <span className={clsx('rounded-full px-2 py-0.5 text-[11px] font-medium', tone[children] ?? 'bg-ink-600 text-slate-300')}>{children}</span>
}

export function Poster({ src, alt, className }: { src: string | null; alt: string; className?: string }) {
  return src ? (
    <img src={src} alt={alt} loading="lazy" className={clsx('aspect-[2/3] w-full rounded-lg bg-ink-700 object-cover', className)} />
  ) : (
    <div className={clsx('grid aspect-[2/3] w-full place-items-center rounded-lg bg-ink-700 p-2 text-center text-xs text-slate-500', className)}>{alt}</div>
  )
}
