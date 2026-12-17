import type { UserRole } from './types'

export const ROLE_LABELS: Record<UserRole, string> = {
  call_center: 'كول سنتر',
  reception: 'استقبال',
  sales: 'مبيعات',
  manager: 'مدير',
}

/** الأدوار التي يديرها المدير من لوحة الويب (بدون مبيعات) */
export const STAFF_ROLES: UserRole[] = [
  'call_center',
  'reception',
]

export function roleLabel(role: string): string {
  return ROLE_LABELS[role as UserRole] ?? role
}

export function formatMoney(value: number): string {
  return new Intl.NumberFormat('ar-IQ', {
    maximumFractionDigits: 0,
  }).format(value)
}
