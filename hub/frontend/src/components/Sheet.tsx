import { X } from 'lucide-react'
import { useEffect, type ReactNode } from 'react'

/** Painel que sobe de baixo no celular e vira janela central no computador. */
export function Sheet({ open, onClose, children }: { open: boolean; onClose: () => void; children: ReactNode }) {
  useEffect(() => {
    if (!open) return
    const esc = (e: KeyboardEvent) => e.key === 'Escape' && onClose()
    addEventListener('keydown', esc)
    return () => removeEventListener('keydown', esc)
  }, [open, onClose])
  if (!open) return null
  return (
    <div className="fixed inset-0 z-50 flex items-end justify-center bg-black/60 sm:items-center" onClick={onClose}>
      <div onClick={(e) => e.stopPropagation()}
        className="relative max-h-[85vh] w-full overflow-y-auto rounded-t-2xl border border-ink-700 bg-ink-800 p-5 sm:max-w-md sm:rounded-2xl">
        <button onClick={onClose} className="absolute top-3 right-3 rounded-md p-1 text-slate-400 hover:bg-ink-700 hover:text-slate-200">
          <X className="size-4" />
        </button>
        {children}
      </div>
    </div>
  )
}
