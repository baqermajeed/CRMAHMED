const numberFmt = new Intl.NumberFormat('en-US')
const monthFmt = new Intl.DateTimeFormat('ar-IQ-u-nu-latn', { month: 'short' })
const longMonthFmt = new Intl.DateTimeFormat('ar-IQ-u-nu-latn', {
  month: 'long',
  year: 'numeric',
})
const timeFmt = new Intl.DateTimeFormat('ar-IQ-u-nu-latn', {
  hour: 'numeric',
  minute: '2-digit',
})

export function num(value: number): string {
  return numberFmt.format(value)
}

export function pct(value: number): string {
  return `${Number.isInteger(value) ? value : value.toFixed(1)}%`
}

function monthDate(key: string): Date {
  const [y, m] = key.split('-').map(Number)
  return new Date(y, m - 1, 1)
}

export function monthShort(key: string): string {
  return monthFmt.format(monthDate(key))
}

export function monthLong(key: string): string {
  return longMonthFmt.format(monthDate(key))
}

export function clock(iso: string): string {
  return timeFmt.format(new Date(iso))
}

export type Tone = 'good' | 'mid' | 'low'

export function rateTone(rate: number): Tone {
  if (rate >= 70) return 'good'
  if (rate >= 40) return 'mid'
  return 'low'
}

export function rateVerdict(rate: number): string {
  if (rate >= 85) return 'ممتاز'
  if (rate >= 70) return 'جيد جداً'
  if (rate >= 50) return 'جيد'
  if (rate >= 30) return 'يحتاج متابعة'
  return 'ضعيف'
}

/** Percent change vs previous value; null when there is no baseline. */
export function delta(current: number, previous: number): number | null {
  if (previous === 0) return current === 0 ? 0 : null
  return Math.round(((current - previous) / previous) * 100)
}

export function initials(name: string): string {
  const parts = name.trim().split(/\s+/).filter(Boolean)
  return parts.slice(0, 2).map((p) => p[0]).join(' ')
}
