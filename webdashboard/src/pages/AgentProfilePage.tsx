import { useState, type FormEvent } from 'react'
import { createPortal } from 'react-dom'
import { Link, useParams } from 'react-router-dom'
import { useAnalytics } from '../analytics'
import { updateUser, uploadUserAvatar } from '../api'
import { useAuth } from '../auth'
import { AvatarPicker } from '../components/AvatarPicker'
import { MonthCompare, RateBar, Ring } from '../components/charts'
import {
  IconBack,
  IconBolt,
  IconCalendar,
  IconCheck,
  IconClock,
  IconEdit,
  IconTrophy,
  IconX,
} from '../components/icons'
import { Avatar, Kpi, Panel, Section, Skeleton, StateBox } from '../components/ui'
import { monthLong, num, rateVerdict } from '../format'

export function AgentProfilePage() {
  const { id } = useParams()
  const { token } = useAuth()
  const { data, loading, error, refresh } = useAnalytics()
  const [modalOpen, setModalOpen] = useState(false)
  const [fullName, setFullName] = useState('')
  const [username, setUsername] = useState('')
  const [phone, setPhone] = useState('')
  const [avatarFile, setAvatarFile] = useState<File | null>(null)
  const [clearAvatar, setClearAvatar] = useState(false)
  const [saving, setSaving] = useState(false)
  const [formError, setFormError] = useState<string | null>(null)

  if (loading) return <Skeleton />
  if (error) return <StateBox kind="error">{error}</StateBox>

  const agents = data?.call_center ?? []
  const agent = agents.find((a) => a.employee_id === id)
  if (!data || !agent) return <StateBox kind="empty">الموظف غير موجود</StateBox>

  const rank = agents.findIndex((a) => a.employee_id === agent.employee_id) + 1
  const decided = agent.approved + agent.rejected
  const monthDecided = agent.this_month_approved + agent.this_month_rejected
  const monthRate = monthDecided
    ? Math.round((agent.this_month_approved * 1000) / monthDecided) / 10
    : 0

  function openEdit() {
    setFullName(agent!.full_name)
    setUsername(agent!.username ?? '')
    setPhone(agent!.phone ?? '')
    setAvatarFile(null)
    setClearAvatar(false)
    setFormError(null)
    setModalOpen(true)
  }

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    if (!token || !agent) return
    setSaving(true)
    setFormError(null)
    try {
      await updateUser(token, agent.employee_id, {
        full_name: fullName.trim(),
        username: username.trim(),
        phone: phone.trim() || null,
        ...(clearAvatar && !avatarFile ? { clear_avatar: true } : {}),
      })
      if (avatarFile) {
        await uploadUserAvatar(token, agent.employee_id, avatarFile)
      }
      setModalOpen(false)
      await refresh()
    } catch (err) {
      setFormError(err instanceof Error ? err.message : 'تعذر حفظ التعديلات')
    } finally {
      setSaving(false)
    }
  }

  return (
    <div className="page">
      <div className="profile-nav">
        <Link to="/agents" className="back">
          <IconBack size={16} /> كل الموظفين
        </Link>
        <button className="btn btn--ghost btn--sm" onClick={openEdit}>
          <IconEdit size={15} /> تعديل
        </button>
      </div>

      <Panel className="profile">
        <div className="hero-glow" />
        <div className="profile-id">
          <button type="button" className="avatar-hit" onClick={openEdit} aria-label="تعديل الصورة">
            <Avatar name={agent.full_name} url={agent.avatar_url} size={64} />
            <span className="avatar-hit-edit">
              <IconEdit size={12} />
            </span>
          </button>
          <div>
            <strong>{agent.full_name}</strong>
            <span dir="ltr">
              @{agent.username}
              {agent.phone ? ` · ${agent.phone}` : ''}
            </span>
            <div className="hero-chips">
              <span className={`tag ${agent.is_active ? 'tag--on' : 'tag--off'}`}>
                {agent.is_active ? 'نشط' : 'معطّل'}
              </span>
              <span className="tag tag--gold">
                <IconTrophy size={12} /> المركز {rank} من {agents.length}
              </span>
            </div>
          </div>
        </div>
        <div className="profile-score">
          <Ring
            value={agent.approval_rate}
            size={128}
            stroke={12}
            caption={rateVerdict(agent.approval_rate)}
          />
        </div>
      </Panel>

      <Section title="الإجمالي الكلي">
        <div className="kpi-grid">
          <Kpi label="المواعيد الكلية" value={agent.total} tone="brand" icon={<IconCalendar size={18} />} />
          <Kpi label="المقبولة الكلية" value={agent.approved} tone="mint" icon={<IconCheck size={18} />} />
          <Kpi label="غير المقبولة الكلية" value={agent.rejected} tone="coral" icon={<IconX size={18} />} />
          <Kpi label="بانتظار الموعد" value={agent.pending} tone="amber" icon={<IconClock size={18} />} />
        </div>
      </Section>

      <Section title={monthLong(data.current_month)} hint="حسب تاريخ إدخال الحجز">
        <div className="kpi-grid kpi-grid--3">
          <Kpi label="مقبولة هذا الشهر" value={agent.this_month_approved} tone="mint" />
          <Kpi label="غير مقبولة هذا الشهر" value={agent.this_month_rejected} tone="coral" />
          <Kpi label="المدخلة اليوم" value={agent.today_created} tone="sky" icon={<IconBolt size={16} />} />
        </div>
      </Section>

      <Section title="تقييم قبول الحجوزات">
        <Panel>
          <RateBar
            value={agent.approval_rate}
            title="التقييم الكلي"
            detail={
              decided
                ? `${num(agent.approved)} مقبولة من ${num(decided)} حجز محسوم`
                : 'لا توجد حجوزات محسومة بعد'
            }
          />
          <div className="divider" />
          <RateBar
            value={monthRate}
            title="تقييم هذا الشهر"
            detail={
              monthDecided
                ? `${num(agent.this_month_approved)} مقبولة من ${num(monthDecided)} هذا الشهر`
                : 'لا توجد حجوزات محسومة هذا الشهر'
            }
          />
        </Panel>
      </Section>

      <Section title="مقارنة بالأشهر السابقة" hint="آخر 6 أشهر">
        <Panel>
          <MonthCompare monthly={agent.monthly} />
        </Panel>
      </Section>

      {modalOpen
        ? createPortal(
            <div className="sheet-backdrop" onClick={() => setModalOpen(false)}>
              <form className="sheet" onClick={(e) => e.stopPropagation()} onSubmit={onSubmit}>
                <span className="sheet-grip" />
                <h2>تعديل معلومات الموظف</h2>
                {formError ? <div className="alert">{formError}</div> : null}

                <AvatarPicker
                  name={fullName}
                  currentUrl={agent.avatar_url}
                  file={avatarFile}
                  clear={clearAvatar}
                  onFile={setAvatarFile}
                  onClear={setClearAvatar}
                />

                <label className="field">
                  <span>الاسم</span>
                  <input
                    value={fullName}
                    onChange={(e) => setFullName(e.target.value)}
                    required
                    minLength={2}
                  />
                </label>
                <label className="field">
                  <span>اسم الدخول (اليوزر)</span>
                  <input
                    value={username}
                    onChange={(e) => setUsername(e.target.value)}
                    required
                    minLength={3}
                    dir="ltr"
                  />
                </label>
                <label className="field">
                  <span>رقم الهاتف</span>
                  <input
                    value={phone}
                    onChange={(e) => setPhone(e.target.value)}
                    dir="ltr"
                    placeholder="07xxxxxxxxx"
                    inputMode="tel"
                  />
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
    </div>
  )
}
