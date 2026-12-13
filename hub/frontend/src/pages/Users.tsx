import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query'
import clsx from 'clsx'
import { Check, KeyRound, Minus, UserPlus } from 'lucide-react'
import { useState } from 'react'
import { ApiError, api } from '../api'
import { Sheet } from '../components/Sheet'
import { Card, Empty, Section } from '../components/ui'

const SERVICES = [
  ['jellyfin', 'Jellyfin'],
  ['seerr', 'Seerr'],
  ['aurral', 'Aurral'],
  ['playarr', 'Playarr'],
  ['novelarr', 'Novelarr'],
] as const

type Person = {
  name: string
  isAdmin: boolean
  canRequest: boolean
  services: Record<(typeof SERVICES)[number][0], boolean>
}

export default function Users() {
  const q = useQuery({ queryKey: ['admin-users'], queryFn: () => api<Person[]>('/admin/users') })
  const [form, setForm] = useState<{ name: string; canRequest: boolean; existing: boolean } | null>(null)

  return (
    <div className="space-y-8">
      <Section title="Usuários"
        action={
          <button onClick={() => setForm({ name: '', canRequest: true, existing: false })}
            className="flex items-center gap-1.5 rounded-lg bg-brand-500 px-3 py-1.5 text-sm font-medium text-ink-950 hover:bg-brand-400">
            <UserPlus className="size-4" /> Novo usuário
          </button>
        }>
        <p className="mb-4 text-sm text-slate-400">
          Cada pessoa tem o mesmo nome e senha no Jellyfin, Seerr, Aurral, Playarr e Novelarr, sempre como usuário comum.
          Quem já tem conta num serviço continua com ela.
        </p>
        {q.isError && <Empty>{(q.error as Error).message}</Empty>}
        {!q.data && !q.isError && <div className="h-40 animate-pulse rounded-xl bg-ink-800" />}
        <div className="space-y-2">
          {q.data?.map((p) => (
            <Card key={p.name} className="flex flex-wrap items-center gap-x-4 gap-y-2 p-3">
              <div className="min-w-32">
                <p className="font-medium">{p.name}</p>
                <p className="text-xs text-slate-500">
                  {p.isAdmin ? 'Administrador' : p.canRequest ? 'Pode pedir filmes e séries' : 'Não pode pedir filmes e séries'}
                </p>
              </div>
              <div className="flex flex-1 flex-wrap gap-1.5">
                {SERVICES.map(([id, label]) => (
                  <span key={id} className={clsx('flex items-center gap-1 rounded-full px-2 py-0.5 text-xs',
                    p.services[id] ? 'bg-emerald-500/15 text-emerald-300' : 'bg-ink-700 text-slate-500')}>
                    {p.services[id] ? <Check className="size-3" /> : <Minus className="size-3" />} {label}
                  </span>
                ))}
              </div>
              {!p.isAdmin && (
                <button onClick={() => setForm({ name: p.name, canRequest: p.canRequest, existing: true })}
                  className="flex items-center gap-1.5 rounded-lg border border-ink-600 px-3 py-1.5 text-sm hover:bg-ink-700">
                  <KeyRound className="size-4" /> Senha e contas
                </button>
              )}
            </Card>
          ))}
        </div>
      </Section>
      <Sheet open={!!form} onClose={() => setForm(null)}>
        {form && <UserForm init={form} onDone={() => setForm(null)} />}
      </Sheet>
    </div>
  )
}

function UserForm({ init, onDone }: { init: { name: string; canRequest: boolean; existing: boolean }; onDone: () => void }) {
  const qc = useQueryClient()
  const [name, setName] = useState(init.name)
  const [pw, setPw] = useState('')
  const [canRequest, setCanRequest] = useState(init.canRequest)
  const save = useMutation({
    mutationFn: () => api<Record<string, string>>('/admin/users', { method: 'POST', json: { name, password: pw, canRequest } }),
    onSettled: () => qc.invalidateQueries({ queryKey: ['admin-users'] }),
  })

  return (
    <form className="space-y-4" onSubmit={(e) => { e.preventDefault(); save.mutate() }}>
      <h3 className="text-lg font-semibold">{init.existing ? `Senha e contas de ${init.name}` : 'Novo usuário'}</h3>
      <label className="block space-y-1">
        <span className="text-sm text-slate-400">Nome</span>
        <input value={name} onChange={(e) => setName(e.target.value)} disabled={init.existing} autoFocus={!init.existing}
          className="w-full rounded-lg border border-ink-600 bg-ink-850 px-3 py-2 outline-none focus:border-brand-500 disabled:opacity-60" />
      </label>
      <label className="block space-y-1">
        <span className="text-sm text-slate-400">Senha (a mesma em todos os serviços, mínimo 8 caracteres)</span>
        <input value={pw} onChange={(e) => setPw(e.target.value)} type="text" autoComplete="off" autoFocus={init.existing}
          className="w-full rounded-lg border border-ink-600 bg-ink-850 px-3 py-2 outline-none focus:border-brand-500" />
      </label>
      <label className="flex items-center gap-2 text-sm">
        <input type="checkbox" checked={canRequest} onChange={(e) => setCanRequest(e.target.checked)} className="size-4 accent-brand-500" />
        Pode pedir filmes e séries no Seerr
      </label>
      {save.data && (
        <div className="space-y-1 rounded-lg bg-ink-800 p-3 text-sm">
          {Object.entries(save.data).map(([svc, msg]) => (
            <p key={svc}><span className="capitalize text-slate-400">{svc}:</span>{' '}
              <span className={msg.startsWith('erro') ? 'text-red-300' : 'text-emerald-300'}>{msg}</span></p>
          ))}
        </div>
      )}
      {save.isError && <p className="text-sm text-red-300">{save.error instanceof ApiError ? save.error.message : 'Falhou'}</p>}
      <div className="flex gap-2">
        <button disabled={save.isPending || !name.trim() || pw.length < 8}
          className="flex-1 rounded-lg bg-brand-500 py-2 text-sm font-medium text-ink-950 hover:bg-brand-400 disabled:opacity-50">
          {save.isPending ? 'Aplicando…' : init.existing ? 'Aplicar em todos os serviços' : 'Criar em todos os serviços'}
        </button>
        <button type="button" onClick={onDone} className="rounded-lg border border-ink-600 px-4 text-sm hover:bg-ink-700">Fechar</button>
      </div>
    </form>
  )
}
