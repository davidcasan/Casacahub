import { useMutation, useQueryClient } from '@tanstack/react-query'
import { Server } from 'lucide-react'
import { useState } from 'react'
import { api, type Me } from '../api'

/** Minha conta: o que cada pessoa ajusta para si. */
export function Account({ me, onDone }: { me: Me; onDone: () => void }) {
  const qc = useQueryClient()
  const [url, setUrl] = useState(me.ownSeerr ?? '')
  const save = useMutation({
    mutationFn: (ownSeerr: string) => api<{ ownSeerr: string | null }>('/auth/prefs', { method: 'PUT', json: { ownSeerr } }),
    onSuccess: (d) => {
      qc.setQueryData<Me>(['me'], (m) => (m ? { ...m, ownSeerr: d.ownSeerr } : m))
      onDone()
    },
  })
  return (
    <form className="space-y-4" onSubmit={(e) => { e.preventDefault(); save.mutate(url) }}>
      <div>
        <h3 className="text-lg font-semibold">Minha conta</h3>
        <p className="text-sm text-slate-400">{me.name} · {me.isAdmin ? 'administrador' : 'usuário'} · {me.canRequest ? 'pode pedir filmes e séries aqui' : 'pedidos não liberados aqui'}</p>
      </div>
      <label className="block space-y-1">
        <span className="flex items-center gap-1.5 text-sm text-slate-300"><Server className="size-4" /> Meu servidor de pedidos (opcional)</span>
        <input value={url} onChange={(e) => setUrl(e.target.value)} placeholder="http://meuservidor:5055"
          className="w-full rounded-lg border border-ink-600 bg-ink-850 px-3 py-2 outline-none focus:border-brand-500" />
        <span className="block text-xs text-slate-500">
          Endereço do Seerr, Overseerr ou Jellyseerr da sua casa. {me.canRequest ? 'Fica guardado, mas você já pede por aqui.' : 'Na busca, o botão “Pedir no meu servidor” abre o título lá.'}
        </span>
      </label>
      {save.isError && <p className="text-sm text-red-300">{(save.error as Error).message}</p>}
      <div className="flex gap-2">
        <button disabled={save.isPending} className="flex-1 rounded-lg bg-brand-500 py-2 text-sm font-medium text-ink-950 hover:bg-brand-400 disabled:opacity-50">
          {save.isPending ? 'Salvando…' : 'Salvar'}
        </button>
        <button type="button" onClick={onDone} className="rounded-lg border border-ink-600 px-4 text-sm hover:bg-ink-700">Fechar</button>
      </div>
    </form>
  )
}
