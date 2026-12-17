import { useEffect, useId, useState, type ReactNode } from 'react'
import { delta, monthShort, num, pct, rateTone, rateVerdict } from '../format'
import type { MonthlyBookings } from '../types'

/** Flips to true on the next frame so CSS transitions animate from zero. */
export function useReveal(): boolean {
  const [ready, setReady] = useState(false)
  useEffect(() => {
    const id = requestAnimationFrame(() => setReady(true))
    return () => cancelAnimationFrame(id)
  }, [])
  return ready
}

interface RingProps {
  value: number
  size?: number
  stroke?: number
  label?: ReactNode
  caption?: ReactNode
  tone?: 'good' | 'mid' | 'low' | 'brand'
}

export function Ring({ value, size = 132, stroke = 12, label, caption, tone }: RingProps) {
  const ready = useReveal()
  const gid = useId()
  const r = (size - stroke) / 2
  const c = 2 * Math.PI * r
  const clamped = Math.max(0, Math.min(100, value))
  const offset = ready ? c * (1 - clamped / 100) : c
  const resolved = tone ?? rateTone(clamped)

  return (
    <div className={`ring ring--${resolved}`} style={{ width: size, height: size }}>
      <svg width={size} height={size} viewBox={`0 0 ${size} ${size}`}>
        <defs>
          <linearGradient id={gid} x1="0" y1="0" x2="1" y2="1">
            <stop offset="0%" className="ring-stop-a" />
            <stop offset="100%" className="ring-stop-b" />
          </linearGradient>
        </defs>
        <circle
          cx={size / 2}
          cy={size / 2}
          r={r}
          className="ring-track"
          strokeWidth={stroke}
          fill="none"
        />
        <circle
          cx={size / 2}
          cy={size / 2}
          r={r}
          stroke={`url(#${gid})`}
          strokeWidth={stroke}
          strokeLinecap="round"
          fill="none"
          strokeDasharray={c}
          strokeDashoffset={offset}
          transform={`rotate(-90 ${size / 2} ${size / 2})`}
          className="ring-value"
        />
      </svg>
      <div className="ring-center">
        <strong>{label ?? pct(clamped)}</strong>
        {caption ? <span>{caption}</span> : null}
      </div>
    </div>
  )
}

interface RateBarProps {
  value: number
  title?: string
  detail?: string
}

export function RateBar({ value, title, detail }: RateBarProps) {
  const ready = useReveal()
  const tone = rateTone(value)
  return (
    <div className={`ratebar ratebar--${tone}`}>
      <div className="ratebar-head">
        <span className="ratebar-title">{title ?? 'التقييم'}</span>
        <span className="ratebar-value">
          {pct(value)}
          <em>{rateVerdict(value)}</em>
        </span>
      </div>
      <div className="ratebar-track">
        <div className="ratebar-fill" style={{ width: ready ? `${value}%` : 0 }} />
        <div className="ratebar-ticks">
          <i />
          <i />
          <i />
        </div>
      </div>
      {detail ? <div className="ratebar-detail">{detail}</div> : null}
    </div>
  )
}

interface ColumnDatum {
  label: string
  value: number
  highlight?: boolean
}

export function ColumnChart({ data, height = 150 }: { data: ColumnDatum[]; height?: number }) {
  const ready = useReveal()
  const max = Math.max(1, ...data.map((d) => d.value))
  return (
    <div className="columns" style={{ height: height + 44 }}>
      {data.map((d, i) => (
        <div className={`col${d.highlight ? ' col--hot' : ''}`} key={d.label}>
          <span className="col-value">{num(d.value)}</span>
          <div className="col-track" style={{ height }}>
            <div
              className="col-bar"
              style={{
                height: ready ? `${(d.value / max) * 100}%` : 0,
                transitionDelay: `${i * 55}ms`,
              }}
            />
          </div>
          <span className="col-label">{d.label}</span>
        </div>
      ))}
    </div>
  )
}

interface HBarDatum {
  key: string
  label: string
  value: number
  part?: number
  meta?: ReactNode
}

/** Horizontal bars; when `part` is given it is drawn as the bright segment. */
export function HBarList({ data, partLabel, restLabel }: {
  data: HBarDatum[]
  partLabel?: string
  restLabel?: string
}) {
  const ready = useReveal()
  const max = Math.max(1, ...data.map((d) => d.value))
  return (
    <div className="hbars">
      {partLabel ? (
        <div className="legend">
          <span><i className="dot dot--brand" />{partLabel}</span>
          <span><i className="dot dot--muted" />{restLabel}</span>
        </div>
      ) : null}
      {data.map((d, i) => {
        const width = (d.value / max) * 100
        const partWidth = d.part === undefined || d.value === 0 ? 100 : (d.part / d.value) * 100
        return (
          <div className="hbar" key={d.key}>
            <div className="hbar-head">
              <span className="hbar-label">
                <b className="hbar-rank">{i + 1}</b>
                {d.label}
              </span>
              <span className="hbar-value">
                {num(d.value)}
                {d.meta ? <small>{d.meta}</small> : null}
              </span>
            </div>
            <div className="hbar-track">
              <div
                className="hbar-bar"
                style={{ width: ready ? `${width}%` : 0, transitionDelay: `${i * 60}ms` }}
              >
                <div className="hbar-part" style={{ width: `${partWidth}%` }} />
              </div>
            </div>
          </div>
        )
      })}
    </div>
  )
}

export function SplitBar({ items }: {
  items: { label: string; value: number; tone: string }[]
}) {
  const ready = useReveal()
  const total = items.reduce((s, i) => s + i.value, 0)
  return (
    <div className="split">
      <div className="split-track">
        {items.map((it) => (
          <div
            key={it.label}
            className={`split-seg split-seg--${it.tone}`}
            style={{ width: ready ? `${total ? (it.value / total) * 100 : 100 / items.length}%` : 0 }}
          />
        ))}
      </div>
      <div className="split-legend">
        {items.map((it) => (
          <div key={it.label} className="split-item">
            <i className={`dot dot--${it.tone}`} />
            <span>{it.label}</span>
            <b>{num(it.value)}</b>
            <em>{total ? pct(Math.round((it.value / total) * 1000) / 10) : '0%'}</em>
          </div>
        ))}
      </div>
    </div>
  )
}

/** Smooth area trend; points run right-to-left so the newest month sits on the left. */
export function AreaTrend({ values, labels, height = 120 }: {
  values: number[]
  labels: string[]
  height?: number
}) {
  const gid = useId()
  const ready = useReveal()
  const width = 320
  const pad = 14
  const max = Math.max(1, ...values)
  const step = values.length > 1 ? (width - pad * 2) / (values.length - 1) : 0
  const pts = values.map((v, i) => [
    width - pad - i * step,
    height - pad - (v / max) * (height - pad * 2),
  ])
  const line = pts
    .map(([x, y], i) => {
      if (i === 0) return `M${x},${y}`
      const [px, py] = pts[i - 1]
      const cx = (px + x) / 2
      return `C${cx},${py} ${cx},${y} ${x},${y}`
    })
    .join(' ')
  const area = `${line} L${pts[pts.length - 1][0]},${height} L${pts[0][0]},${height} Z`

  return (
    <div className="area">
      <svg viewBox={`0 0 ${width} ${height}`} preserveAspectRatio="none">
        <defs>
          <linearGradient id={gid} x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor="var(--brand)" stopOpacity="0.45" />
            <stop offset="100%" stopColor="var(--brand)" stopOpacity="0" />
          </linearGradient>
        </defs>
        <path d={area} fill={`url(#${gid})`} className={`area-fill${ready ? ' is-in' : ''}`} />
        <path d={line} className={`area-line${ready ? ' is-in' : ''}`} pathLength={1} />
        {pts.map(([x, y], i) => (
          <circle
            key={labels[i]}
            cx={x}
            cy={y}
            r={i === pts.length - 1 ? 4.5 : 3}
            className={i === pts.length - 1 ? 'area-dot area-dot--hot' : 'area-dot'}
          />
        ))}
      </svg>
      <div className="area-labels">
        {labels.map((l) => (
          <span key={l}>{l}</span>
        ))}
      </div>
    </div>
  )
}

/** Approved vs rejected per month, newest month highlighted with its delta. */
export function MonthCompare({ monthly, height = 140 }: {
  monthly: MonthlyBookings[]
  height?: number
}) {
  const ready = useReveal()
  const max = Math.max(1, ...monthly.map((m) => Math.max(m.approved, m.rejected, m.total)))
  const last = monthly[monthly.length - 1]
  const prev = monthly[monthly.length - 2]
  const change = last && prev ? delta(last.total, prev.total) : null

  return (
    <div className="compare">
      <div className="compare-head">
        <div className="legend">
          <span><i className="dot dot--brand" />مقبولة</span>
          <span><i className="dot dot--coral" />غير مقبولة</span>
          <span><i className="dot dot--ghost" />الكل</span>
        </div>
        {change !== null ? (
          <span className={`delta ${change >= 0 ? 'delta--up' : 'delta--down'}`}>
            {change >= 0 ? '▲' : '▼'} {Math.abs(change)}% عن الشهر السابق
          </span>
        ) : (
          <span className="delta delta--new">شهر أول</span>
        )}
      </div>
      <div className="compare-cols" style={{ height: height + 40 }}>
        {monthly.map((m, i) => {
          const hot = i === monthly.length - 1
          return (
            <div className={`ccol${hot ? ' ccol--hot' : ''}`} key={m.month}>
              <span className="ccol-total">{num(m.total)}</span>
              <div className="ccol-bars" style={{ height }}>
                <div
                  className="ccol-ghost"
                  style={{ height: ready ? `${(m.total / max) * 100}%` : 0 }}
                />
                <div
                  className="ccol-bar ccol-bar--ok"
                  style={{
                    height: ready ? `${(m.approved / max) * 100}%` : 0,
                    transitionDelay: `${i * 60}ms`,
                  }}
                />
                <div
                  className="ccol-bar ccol-bar--bad"
                  style={{
                    height: ready ? `${(m.rejected / max) * 100}%` : 0,
                    transitionDelay: `${i * 60 + 30}ms`,
                  }}
                />
              </div>
              <span className="ccol-label">{monthShort(m.month)}</span>
            </div>
          )
        })}
      </div>
    </div>
  )
}
