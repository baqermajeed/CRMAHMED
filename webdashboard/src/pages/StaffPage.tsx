import { useCallback, useEffect, useState, type FormEvent } from 'react'
import { createPortal } from 'react-dom'
import { createUser, fetchUsers, updateUser, uploadUserAvatar } from '../api'
import { useAnalytics } from '../analytics'
import { useAuth } from '../auth'
import { AvatarPicker } from '../components/AvatarPicker'
import { IconPlus, IconSearch } from '../components/icons'
import { Avatar, Section, Segmented, StateBox } from '../components/ui'
import { ROLE_LABELS, STAFF_ROLES, roleLabel } from '../roles'
import type { User, UserRole } from '../types'

type FormMode = 'create' | 'edit'
type RoleFilter = UserRole | 'all'

interface FormState {
  username: string
  password: string
  full_name: string
  role: UserRole
  phone: string
  is_active: boolean
}

const emptyForm = (): FormState => ({
  username: '',
  password: '',
  full_name: '',
  role: 'call_center',
  phone: '',
  is_active: true,
})

export function StaffPage() {
  const { token } = useAuth()
  const { refresh } = useAnalytics()
  const [users, setUsers] = useState<User[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [search, setSearch] = useState('')
  const [roleFilter, setRoleFilter] = useState<RoleFilter>('all')
  const [modalOpen, setModalOpen] = useState(false)
  const [mode, setMode] = useState<FormMode>('create')
  const [editing, setEditing] = useState<User | null>(null)
  const [form, setForm] = useState<FormState>(emptyForm)
  const [saving, setSaving] = useState(false)
  const [formError, setFormError] = useState<string | null>(null)
  const [avatarFile, setAvatarFile] = useState<File | null>(null)
  const [clearAvatar, setClearAvatar] = useState(false)

  const load = useCallback(async () => {
    if (!token) return
    setLoading(true)
    setError(null)
    try {
      const list = await fetchUsers(token, {
        role: roleFilter === 'all' ? undefined : roleFilter,
        search: search.trim() || undefined,
        includeInactive: true,
      })
      setUsers(list.filter((u) => STAFF_ROLES.includes(u.role)))
    } catch (err) {
      setError(err instanceof Error ? err.message : 'تعذر تحميل الموظفين')
    } finally {
      setLoading(false)
    }
  }, [token, roleFilter, search])

  useEffect(() => {
    const t = window.setTimeout(() => void load(), 250)
    return () => window.clearTimeout(t)
  }, [load])

  function openCreate() {
    setMode('create')
    setEditing(null)
    setForm(emptyForm())
    setAvatarFile(null)
    setClearAvatar(false)
    setFormError(null)
    setModalOpen(true)
  }

  function openEdit(user: User) {
    setMode('edit')
    setEditing(user)
    setForm({
      username: user.username,
      password: '',
      full_name: user.full_name,
      role: user.role,
      phone: user.phone ?? '',
      is_active: user.is_active,
    })
    setAvatarFile(null)
    setClearAvatar(false)
    setFormError(null)
    setModalOpen(true)
  }

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    if (!token) return
    setSaving(true)
    setFormError(null)
    try {
      let userId = editing?.id
      if (mode === 'create') {
        const created = await createUser(token, {
          username: form.username.trim(),
          password: form.password,
          full_name: form.full_name.trim(),
          role: form.role,
          phone: form.phone.trim() || undefined,
          is_active: form.is_active,
        })
        userId = created.id
      } else if (editing) {
        await updateUser(token, editing.id, {
          username: form.username.trim(),
          full_name: form.full_name.trim(),
          role: form.role,
          phone: form.phone.trim() || null,
          is_active: form.is_active,
          ...(form.password ? { password: form.password } : {}),
          ...(clearAvatar && !avatarFile ? { clear_avatar: true } : {}),
        })
      }
      if (userId && avatarFile) {
        await uploadUserAvatar(token, userId, avatarFile)
      }
      setModalOpen(false)
      await Promise.all([load(), refresh()])
    } catch (err) {
      setFormError(err instanceof Error ? err.message : 'تعذر الحفظ')
    } finally {
      setSaving(false)
    }
  }

  async function toggleActive(user: User) {
    if (!token) return
    try {
      await updateUser(token, user.id, { is_active: !user.is_active })
      await Promise.all([load(), refresh()])
    } catch (err) {
      setError(err instanceof Error ? err.message : 'تعذر تحديث الحالة')
    }
  }

  const activeCount = users.filter((u) => u.is_active).length

  return (
    <div className="page">
      <Section
        title="حسابات الموظفين"
        hint={`${users.length} حساب · ${activeCount} نشط`}
        action={
          <button className="btn btn--primary btn--sm" onClick={openCreate}>
            <IconPlus size={16} /> حساب جديد
          </button>
        }
      >
        <label className="search">
          <IconSearch size={18} />
          <input
            placeholder="بحث بالاسم أو اسم الدخول"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
          />
        </label>
        <Segmented<RoleFilter>
          value={roleFilter}
          onChange={setRoleFilter}
          options={[
            { value: 'all', label: 'الكل' },
            ...STAFF_ROLES.map((r) => ({ value: r, label: ROLE_LABELS[r] })),
          ]}
        />

        {error ? <div className="alert">{error}</div> : null}
        {loading && users.length === 0 ? <StateBox kind="loading">جاري التحميل...</StateBox> : null}
        {!loading && users.length === 0 ? <StateBox kind="empty">لا يوجد موظفون مطابقون</StateBox> : null}

        <div className="stack">
          {users.map((u) => (
            <div className={`staff-card${u.is_active ? '' : ' is-off'}`} key={u.id}>
              <div className="staff-head">
                <Avatar name={u.full_name} url={u.avatar_url} size={46} />
                <div className="staff-id">
                  <strong>{u.full_name}</strong>
                  <span dir="ltr">@{u.username}{u.phone ? ` · ${u.phone}` : ''}</span>
                </div>
                <span className={`tag tag--role-${u.role}`}>{roleLabel(u.role)}</span>
              </div>
              <div className="staff-actions">
                <span className={`status-dot${u.is_active ? ' is-on' : ''}`}>
                  {u.is_active ? 'نشط' : 'معطّل'}
                </span>
                <button className="btn btn--ghost btn--sm" onClick={() => openEdit(u)}>
                  تعديل
                </button>
                <button
                  className={`btn btn--sm ${u.is_active ? 'btn--danger' : 'btn--primary'}`}
                  onClick={() => void toggleActive(u)}
                >
                  {u.is_active ? 'تعطيل' : 'تفعيل'}
                </button>
              </div>
            </div>
          ))}
        </div>
      </Section>

      {modalOpen ? createPortal(
        <div className="sheet-backdrop" onClick={() => setModalOpen(false)}>
          <form className="sheet" onClick={(e) => e.stopPropagation()} onSubmit={onSubmit}>
            <span className="sheet-grip" />
            <h2>{mode === 'create' ? 'إنشاء حساب موظف' : 'تعديل حساب موظف'}</h2>
            {formError ? <div className="alert">{formError}</div> : null}

            <AvatarPicker
              name={form.full_name}
              currentUrl={editing?.avatar_url}
              file={avatarFile}
              clear={clearAvatar}
              onFile={setAvatarFile}
              onClear={setClearAvatar}
            />

            <label className="field">
              <span>الاسم الكامل</span>
              <input
                value={form.full_name}
                onChange={(e) => setForm((f) => ({ ...f, full_name: e.target.value }))}
                required
              />
            </label>
            <label className="field">
              <span>اسم الدخول</span>
              <input
                value={form.username}
                onChange={(e) => setForm((f) => ({ ...f, username: e.target.value }))}
                required
                dir="ltr"
              />
            </label>
            <label className="field">
              <span>كلمة المرور{mode === 'edit' ? ' (اتركها فارغة للإبقاء)' : ''}</span>
              <input
                type="password"
                value={form.password}
                onChange={(e) => setForm((f) => ({ ...f, password: e.target.value }))}
                required={mode === 'create'}
                dir="ltr"
              />
            </label>
            <div className="field">
              <span>الدور</span>
              <Segmented<UserRole>
                value={form.role}
                onChange={(role) => setForm((f) => ({ ...f, role }))}
                options={STAFF_ROLES.map((r) => ({ value: r, label: ROLE_LABELS[r] }))}
              />
            </div>
            <label className="field">
              <span>رقم الهاتف (اختياري)</span>
              <input
                value={form.phone}
                onChange={(e) => setForm((f) => ({ ...f, phone: e.target.value }))}
                dir="ltr"
                placeholder="07xxxxxxxxx"
              />
            </label>
            <label className="switch">
              <input
                type="checkbox"
                checked={form.is_active}
                onChange={(e) => setForm((f) => ({ ...f, is_active: e.target.checked }))}
              />
              <span className="switch-track"><i /></span>
              الحساب نشط
            </label>

            <div className="sheet-actions">
              <button type="button" className="btn btn--ghost" onClick={() => setModalOpen(false)}>
                إلغاء
              </button>
              <button className="btn btn--primary" disabled={saving}>
                {saving ? 'جاري الحفظ...' : 'حفظ'}
              </button>
            </div>
          </form>
        </div>,
        document.body,
      ) : null}
    </div>
  )
}
