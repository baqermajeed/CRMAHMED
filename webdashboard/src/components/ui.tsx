import type { ReactNode } from 'react'
import { initials, num } from '../format'

export function Section({ title, hint, action, children }: {
  title: string
  hint?: ReactNode
  action?: ReactNode
  children: ReactNode
}) {
  return (
    <section className="section">
      <header className="section-head">
        <div>
          <h2>{title}</h2>
          {hint ? <p>{hint}</p> : null}
        </div>
        {action}
      </header>
      {children}
    </section>
  )
}

export function Panel({ children, className = '' }: { children: ReactNode; className?: string }) {
  return <div className={`panel ${className}`}>{children}</div>
}

export function Kpi({ label, value, icon, tone = 'brand', foot }: {
  label: string
  value: number | string
  icon?: ReactNode
  tone?: 'brand' | 'mint' | 'coral' | 'amber' | 'sky' | 'violet' | 'slate'
  foot?: ReactNode
}) {
  return (
    <div className={`kpi kpi--${tone}`}>
      <div className="kpi-top">
        <span className="kpi-label">{label}</span>
        {icon ? <span className="kpi-icon">{icon}</span> : null}
      </div>
      <strong className="kpi-value">{typeof value === 'number' ? num(value) : value}</strong>
      {foot ? <span className="kpi-foot">{foot}</span> : null}
    </div>
  )
}

export function Avatar({ name, url, size = 48 }: { name: string; url?: string | null; size?: number }) {
  return (
    <span className="avatar" style={{ width: size, height: size, fontSize: size * 0.34 }}>
      {url ? <img src={url} alt={name} /> : initials(name)}
    </span>
  )
}

export function Segmented<T extends string>({ value, options, onChange }: {
  value: T
  options: { value: T; label: string }[]
  onChange: (v: T) => void
}) {
  const index = Math.max(0, options.findIndex((o) => o.value === value))
  return (
    <div className="segmented" style={{ ['--seg-count' as string]: options.length, ['--seg-index' as string]: index }}>
      <span className="segmented-thumb" />
      {options.map((o) => (
        <button
          key={o.value}
          type="button"
          className={o.value === value ? 'is-on' : ''}
          onClick={() => onChange(o.value)}
        >
          {o.label}
        </button>
      ))}
    </div>
  )
}

export function StateBox({ kind, children }: { kind: 'loading' | 'error' | 'empty'; children: ReactNode }) {
  return (
    <div className={`state state--${kind}`}>
      {kind === 'loading' ? <span className="spinner" /> : null}
      <span>{children}</span>
    </div>
  )
}

export function Skeleton() {
  return (
    <div className="skeleton-wrap">
      <div className="sk sk--hero" />
      <div className="sk-grid">
        <div className="sk" />
        <div className="sk" />
        <div className="sk" />
        <div className="sk" />
      </div>
      <div className="sk sk--tall" />
    </div>
  )
}
