import { useCallback, useEffect, useState, type FormEvent } from 'react'
import { createPortal } from 'react-dom'
import { useAnalytics } from '../analytics'
import { createDoctor, fetchDoctors, updateDoctor } from '../api'
import { useAuth } from '../auth'
import { HBarList, RateBar, Ring, useReveal } from '../components/charts'
import { IconPlus, IconSearch, IconStethoscope } from '../components/icons'
import { Avatar, Kpi, Panel, Section, Segmented, Skeleton, StateBox } from '../components/ui'
import { monthLong, monthShort, num } from '../format'
import type { Doctor, MonthCount } from '../types'

type PageTab = 'manage' | 'stats'
type FormMode = 'create' | 'edit'

interface FormState {
  name: string
  phone: string
  specialty: string
  is_active: boolean
}

const emptyForm = (): FormState => ({
  name: '',
  phone: '',
  specialty: '',
  is_active: true,
})

function MiniBars({ monthly }: { monthly: MonthCount[] }) {
  const ready = useReveal()
  const max = Math.max(1, ...monthly.map((m) => m.count))
  return (
    <div className="minibars">
      {monthly.map((m, i) => (
        <div className="minibar" key={m.month} title={`${monthShort(m.month)}: ${m.count}`}>
          <div
            className={`minibar-fill${i === monthly.length - 1 ? ' is-hot' : ''}`}
            style={{ height: ready ? `${Math.max(5, (m.count / max) * 62)}%` : 0 }}
          />
          <span>{monthShort(m.month)}</span>
        </div>
      ))}
    </div>
  )
}

function DoctorsStats() {
  const { data, loading, error } = useAnalytics()
  const [view, setView] = useState<'chart' | 'table'>('chart')

  if (loading) return <Skeleton />
  if (error) return <StateBox kind="error">{error}</StateBox>
  if (!data) return <StateBox kind="empty">لا توجد بيانات</StateBox>

  const doctors = data.doctors
  const monthTotal = doctors.reduce((s, d) => s + d.this_month, 0)
  const referred = doctors.reduce((s, d) => s + d.total_referred, 0)
  const active = doctors.reduce((s, d) => s + d.active, 0)
  const overallRate = referred ? Math.round((active * 1000) / referred) / 10 : 0
  const prevIndex = data.months.length - 2
  const byActivity = [...doctors].sort(
    (a, b) => b.activity_rate - a.activity_rate || b.total_referred - a.total_referred,
  )

  return (
    <>
      <Panel className="hero hero--compact">
        <div className="hero-glow" />
        <div className="hero-main">
          <span className="eyebrow">تحويلات {monthLong(data.current_month)}</span>
          <strong className="hero-number">{num(monthTotal)}</strong>
          <div className="hero-chips">
            <span className="chip">{num(doctors.length)} طبيب</span>
            <span className="chip">{num(referred)} تحويل كلي</span>
          </div>
        </div>
        <Ring value={overallRate} size={112} stroke={10} caption="نشاط المحولين" />
      </Panel>

      <Section
        title="التحويلات الشهرية لكل طبيب"
        hint="عدد المرضى المحولين لكل طبيب هذا الشهر"
        action={
          <Segmented
            value={view}
            onChange={setView}
            options={[
              { value: 'chart', label: 'رسم' },
              { value: 'table', label: 'جدول' },
            ]}
          />
        }
      >
        <Panel>
          {doctors.length === 0 ? (
            <StateBox kind="empty">لا يوجد أطباء بعد — أضفهم من تبويب الإدارة</StateBox>
          ) : view === 'chart' ? (
            <HBarList
              data={doctors.map((d) => ({
                key: d.doctor_id,
                label: d.name,
                value: d.this_month,
                meta: d.specialty ?? undefined,
              }))}
            />
          ) : (
            <div className="table-wrap">
              <table className="table">
                <thead>
                  <tr>
                    <th>الطبيب</th>
                    <th>هذا الشهر</th>
                    <th>{prevIndex >= 0 ? monthShort(data.months[prevIndex]) : 'السابق'}</th>
                    <th>الكلي</th>
                  </tr>
                </thead>
                <tbody>
                  {doctors.map((d) => {
                    const prev = prevIndex >= 0 ? d.monthly[prevIndex]?.count ?? 0 : 0
                    const up = d.this_month - prev
                    return (
                      <tr key={d.doctor_id}>
                        <td>
                          <b>{d.name}</b>
                          {d.specialty ? <small>{d.specialty}</small> : null}
                        </td>
                        <td className="t-hot">
                          {num(d.this_month)}
                          {up !== 0 ? (
                            <i className={up > 0 ? 'up' : 'down'}>{up > 0 ? '▲' : '▼'}</i>
                          ) : null}
                        </td>
                        <td>{num(prev)}</td>
                        <td>{num(d.total_referred)}</td>
                      </tr>
                    )
                  })}
                </tbody>
              </table>
            </div>
          )}
        </Panel>
      </Section>

      <Section title="نشاط المرضى لدى كل طبيب" hint="التقييم = المرضى النشطين ÷ كل المرضى المحولين">
        <div className="stack">
          {byActivity.length === 0 ? (
            <StateBox kind="empty">لا توجد إحصائيات بعد</StateBox>
          ) : (
            byActivity.map((d, i) => (
              <Panel className="doc-card" key={d.doctor_id}>
                <div className="doc-head">
                  <Avatar name={d.name} size={46} />
                  <div className="doc-id">
                    <strong>{d.name}</strong>
                    <span>{d.specialty ?? 'طبيب'}</span>
                  </div>
                  {i === 0 && d.total_referred > 0 ? (
                    <span className="crown">
                      <IconStethoscope size={14} /> الأعلى
                    </span>
                  ) : null}
                </div>
                <div className="kpi-grid kpi-grid--3 kpi-grid--tight">
                  <Kpi label="محولين" value={d.total_referred} tone="brand" />
                  <Kpi label="نشطين" value={d.active} tone="mint" />
                  <Kpi label="غير نشطين" value={d.inactive} tone="slate" />
                </div>
                <RateBar
                  value={d.activity_rate}
                  title="تقييم الطبيب"
                  detail={
                    d.total_referred
                      ? `${num(d.active)} نشطين من أصل ${num(d.total_referred)} مريض محول`
                      : 'لم يتم تحويل أي مريض بعد'
                  }
                />
                <MiniBars monthly={d.monthly} />
              </Panel>
            ))
          )}
        </div>
      </Section>
    </>
  )
}

function DoctorsManage() {
  const { token } = useAuth()
  const { refresh } = useAnalytics()
  const [doctors, setDoctors] = useState<Doctor[]>([])
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [search, setSearch] = useState('')
  const [modalOpen, setModalOpen] = useState(false)
  const [mode, setMode] = useState<FormMode>('create')
  const [editing, setEditing] = useState<Doctor | null>(null)
  const [form, setForm] = useState<FormState>(emptyForm)
  const [saving, setSaving] = useState(false)
  const [formError, setFormError] = useState<string | null>(null)

  const load = useCallback(async () => {
    if (!token) return
    setLoading(true)
    setError(null)
    try {
      const list = await fetchDoctors(token, {
        search: search.trim() || undefined,
        includeInactive: true,
      })
      setDoctors(list)
    } catch (err) {
      setError(err instanceof Error ? err.message : 'تعذر تحميل الأطباء')
    } finally {
      setLoading(false)
    }
  }, [token, search])

  useEffect(() => {
    const t = window.setTimeout(() => void load(), 250)
    return () => window.clearTimeout(t)
  }, [load])

  function openCreate() {
    setMode('create')
    setEditing(null)
    setForm(emptyForm())
    setFormError(null)
    setModalOpen(true)
  }

  function openEdit(doctor: Doctor) {
    setMode('edit')
    setEditing(doctor)
    setForm({
      name: doctor.name,
      phone: doctor.phone,
      specialty: doctor.specialty ?? '',
      is_active: doctor.is_active,
    })
    setFormError(null)
    setModalOpen(true)
  }

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    if (!token) return
    setSaving(true)
    setFormError(null)
    try {
      const payload = {
        name: form.name.trim(),
        phone: form.phone.trim(),
        specialty: form.specialty.trim() || null,
        is_active: form.is_active,
      }
      if (mode === 'create') {
        await createDoctor(token, payload)
      } else if (editing) {
        await updateDoctor(token, editing.id, payload)
      }
      setModalOpen(false)
      await Promise.all([load(), refresh()])
    } catch (err) {
      setFormError(err instanceof Error ? err.message : 'تعذر الحفظ')
    } finally {
      setSaving(false)
    }
  }

  async function toggleActive(doctor: Doctor) {
    if (!token) return
    try {
      await updateDoctor(token, doctor.id, { is_active: !doctor.is_active })
      await Promise.all([load(), refresh()])
    } catch (err) {
      setError(err instanceof Error ? err.message : 'تعذر تحديث الحالة')
    }
  }

  const activeCount = doctors.filter((d) => d.is_active).length

  return (
    <>
      <Section
        title="إدارة الأطباء"
        hint={`${doctors.length} طبيب · ${activeCount} نشط · يظهرون في التطبيق للتحويل`}
        action={
          <button className="btn btn--primary btn--sm" onClick={openCreate}>
            <IconPlus size={16} /> طبيب جديد
          </button>
        }
      >
        <label className="search">
          <IconSearch size={18} />
          <input
            placeholder="بحث بالاسم أو الهاتف أو التخصص"
            value={search}
            onChange={(e) => setSearch(e.target.value)}
          />
        </label>

        {error ? <div className="alert">{error}</div> : null}
        {loading && doctors.length === 0 ? (
          <StateBox kind="loading">جاري التحميل...</StateBox>
        ) : null}
        {!loading && doctors.length === 0 ? (
          <StateBox kind="empty">لا يوجد أطباء — أضف أول طبيب ليظهر في التطبيق</StateBox>
        ) : null}

        <div className="stack">
          {doctors.map((d) => (
            <div className={`staff-card${d.is_active ? '' : ' is-off'}`} key={d.id}>
              <div className="staff-head">
                <Avatar name={d.name} size={46} />
                <div className="staff-id">
                  <strong>{d.name}</strong>
                  <span dir="ltr">
                    {d.phone}
                    {d.specialty ? ` · ${d.specialty}` : ''}
                  </span>
                </div>
                <span className="tag tag--role-reception">{d.specialty || 'طبيب'}</span>
              </div>
              <div className="staff-actions">
                <span className={`status-dot${d.is_active ? ' is-on' : ''}`}>
                  {d.is_active ? 'نشط' : 'معطّل'}
                </span>
                <button className="btn btn--ghost btn--sm" onClick={() => openEdit(d)}>
                  تعديل
                </button>
                <button
                  className={`btn btn--sm ${d.is_active ? 'btn--danger' : 'btn--primary'}`}
                  onClick={() => void toggleActive(d)}
                >
                  {d.is_active ? 'تعطيل' : 'تفعيل'}
                </button>
              </div>
            </div>
          ))}
        </div>
      </Section>

      {modalOpen
        ? createPortal(
            <div className="sheet-backdrop" onClick={() => setModalOpen(false)}>
              <form className="sheet" onClick={(e) => e.stopPropagation()} onSubmit={onSubmit}>
                <span className="sheet-grip" />
                <h2>{mode === 'create' ? 'إضافة طبيب' : 'تعديل معلومات الطبيب'}</h2>
                {formError ? <div className="alert">{formError}</div> : null}

                <label className="field">
                  <span>اسم الطبيب</span>
                  <input
                    value={form.name}
                    onChange={(e) => setForm((f) => ({ ...f, name: e.target.value }))}
                    required
                    minLength={2}
                  />
                </label>
                <label className="field">
                  <span>رقم الهاتف</span>
                  <input
                    value={form.phone}
                    onChange={(e) => setForm((f) => ({ ...f, phone: e.target.value }))}
                    required
                    dir="ltr"
                    placeholder="07xxxxxxxxx"
                    inputMode="tel"
                    pattern="07[0-9]{9}"
                    title="رقم عراقي يبدأ بـ 07 ويتكون من 11 رقم"
                  />
                </label>
                <label className="field">
                  <span>التخصص (اختياري)</span>
                  <input
                    value={form.specialty}
                    onChange={(e) => setForm((f) => ({ ...f, specialty: e.target.value }))}
                    placeholder="مثل: تقويم، جراحة، طب أسنان عام"
                  />
                </label>
                <label className="switch">
                  <input
                    type="checkbox"
                    checked={form.is_active}
                    onChange={(e) => setForm((f) => ({ ...f, is_active: e.target.checked }))}
                  />
                  <span className="switch-track">
                    <i />
                  </span>
                  يظهر في التطبيق للتحويل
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
          )
        : null}
    </>
  )
}

export function DoctorsPage() {
  const [tab, setTab] = useState<PageTab>('manage')

  return (
    <div className="page">
      <Segmented<PageTab>
        value={tab}
        onChange={setTab}
        options={[
          { value: 'manage', label: 'إدارة' },
          { value: 'stats', label: 'إحصائيات' },
        ]}
      />
      {tab === 'manage' ? <DoctorsManage /> : <DoctorsStats />}
    </div>
  )
}
