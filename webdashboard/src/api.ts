import type {
  Doctor,
  DoctorCreatePayload,
  DoctorUpdatePayload,
  LoginResponse,
  ManagerAnalytics,
  User,
  UserCreatePayload,
  UserRole,
  UserUpdatePayload,
} from './types'

const API_BASE = import.meta.env.VITE_API_BASE_URL ?? ''

function authHeaders(token?: string | null): HeadersInit {
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
  }
  if (token) headers.Authorization = `Bearer ${token}`
  return headers
}

async function parseError(res: Response): Promise<string> {
  try {
    const data = await res.json()
    if (typeof data?.detail === 'string') return data.detail
    if (Array.isArray(data?.detail)) {
      return data.detail.map((d: { msg?: string }) => d.msg ?? 'خطأ').join(' · ')
    }
  } catch {
    /* ignore */
  }
  return `خطأ ${res.status}`
}

export async function login(
  username: string,
  password: string,
): Promise<LoginResponse> {
  const res = await fetch(`${API_BASE}/api/auth/login`, {
    method: 'POST',
    headers: authHeaders(),
    body: JSON.stringify({ username, password }),
  })
  if (!res.ok) throw new Error(await parseError(res))
  return res.json()
}

export async function fetchMe(token: string): Promise<User> {
  const res = await fetch(`${API_BASE}/api/auth/me`, {
    headers: authHeaders(token),
  })
  if (!res.ok) throw new Error(await parseError(res))
  return res.json()
}

export async function fetchAnalytics(token: string): Promise<ManagerAnalytics> {
  const res = await fetch(`${API_BASE}/api/reports/analytics`, {
    headers: authHeaders(token),
  })
  if (!res.ok) throw new Error(await parseError(res))
  return res.json()
}

export async function fetchUsers(
  token: string,
  opts?: { role?: UserRole; search?: string; includeInactive?: boolean },
): Promise<User[]> {
  const q = new URLSearchParams()
  if (opts?.role) q.set('role', opts.role)
  if (opts?.search) q.set('search', opts.search)
  if (opts?.includeInactive) q.set('include_inactive', 'true')
  const qs = q.toString()
  const res = await fetch(`${API_BASE}/api/users${qs ? `?${qs}` : ''}`, {
    headers: authHeaders(token),
  })
  if (!res.ok) throw new Error(await parseError(res))
  return res.json()
}

export async function createUser(
  token: string,
  body: UserCreatePayload,
): Promise<User> {
  const res = await fetch(`${API_BASE}/api/users`, {
    method: 'POST',
    headers: authHeaders(token),
    body: JSON.stringify(body),
  })
  if (!res.ok) throw new Error(await parseError(res))
  return res.json()
}

export async function updateUser(
  token: string,
  userId: string,
  body: UserUpdatePayload,
): Promise<User> {
  const res = await fetch(`${API_BASE}/api/users/${userId}`, {
    method: 'PATCH',
    headers: authHeaders(token),
    body: JSON.stringify(body),
  })
  if (!res.ok) throw new Error(await parseError(res))
  return res.json()
}

export async function uploadUserAvatar(
  token: string,
  userId: string,
  file: File,
): Promise<User> {
  const body = new FormData()
  body.append('file', file)
  const res = await fetch(`${API_BASE}/api/users/${userId}/avatar`, {
    method: 'POST',
    headers: token ? { Authorization: `Bearer ${token}` } : undefined,
    body,
  })
  if (!res.ok) throw new Error(await parseError(res))
  return res.json()
}

export async function fetchDoctors(
  token: string,
  opts?: { search?: string; includeInactive?: boolean },
): Promise<Doctor[]> {
  const q = new URLSearchParams()
  if (opts?.search) q.set('search', opts.search)
  if (opts?.includeInactive) q.set('include_inactive', 'true')
  const qs = q.toString()
  const res = await fetch(`${API_BASE}/api/doctors${qs ? `?${qs}` : ''}`, {
    headers: authHeaders(token),
  })
  if (!res.ok) throw new Error(await parseError(res))
  return res.json()
}

export async function createDoctor(
  token: string,
  body: DoctorCreatePayload,
): Promise<Doctor> {
  const res = await fetch(`${API_BASE}/api/doctors`, {
    method: 'POST',
    headers: authHeaders(token),
    body: JSON.stringify(body),
  })
  if (!res.ok) throw new Error(await parseError(res))
  return res.json()
}

export async function updateDoctor(
  token: string,
  doctorId: string,
  body: DoctorUpdatePayload,
): Promise<Doctor> {
  const res = await fetch(`${API_BASE}/api/doctors/${doctorId}`, {
    method: 'PATCH',
    headers: authHeaders(token),
    body: JSON.stringify(body),
  })
  if (!res.ok) throw new Error(await parseError(res))
  return res.json()
}
