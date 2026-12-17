import { Link } from 'react-router-dom'
import { useAnalytics } from '../analytics'
import { AreaTrend, ColumnChart, HBarList, RateBar, Ring, SplitBar } from '../components/charts'
import {
  IconCalendar,
  IconCheck,
  IconChevron,
  IconClock,
  IconHeadset,
  IconPulse,
  IconStethoscope,
  IconUsers,
  IconX,
} from '../components/icons'
import { Kpi, Panel, Section, Skeleton, StateBox } from '../components/ui'
import { monthLong, monthShort, num, pct } from '../format'

export function OverviewPage() {
  const { data, loading, error } = useAnalytics()

  if (loading) return <Skeleton />
  if (error) return <StateBox kind="error">{error}</StateBox>
  if (!data) return <StateBox kind="empty">لا توجد بيانات</StateBox>

  const { patients, bookings, doctors, call_center } = data
  const maxAge = Math.max(...patients.age_buckets.map((b) => b.count))
  const topDoctor = doctors.find((d) => d.this_month > 0)
  const topAgent = call_center.find((c) => c.is_active && c.total > 0)

  return (
    <div className="page">
      <Panel className="hero">
        <div className="hero-glow" />
        <div className="hero-main">
          <span className="eyebrow">إجمالي المرضى في النظام</span>
          <strong className="hero-number">{num(patients.total)}</strong>
          <div className="hero-chips">
            <span className="chip chip--glow">
              <IconPulse size={14} /> +{num(patients.new_this_month)} هذا الشهر
            </span>
            {patients.average_age ? (
              <span className="chip">متوسط العمر {patients.average_age}</span>
            ) : null}
          </div>
        </div>
        <Ring value={patients.active_rate} size={120} stroke={11} caption="نسبة النشطين" tone="brand" />
      </Panel>

      <div className="kpi-grid">
        <Kpi label="مرضى نشطين" value={patients.active} tone="mint" icon={<IconCheck size={18} />}
          foot={pct(patients.active_rate)} />
        <Kpi label="غير نشطين" value={patients.inactive} tone="slate" icon={<IconClock size={18} />}
          foot={pct(Math.round((100 - patients.active_rate) * 10) / 10)} />
        <Kpi label="ذكور" value={patients.male} tone="sky" icon={<IconUsers size={18} />} />
        <Kpi label="إناث" value={patients.female} tone="violet" icon={<IconUsers size={18} />} />
      </div>

      <Section
        title="حجوزات الكول سنتر"
        hint={`اليوم ${num(bookings.today_created)} حجز جديد · ${monthLong(data.current_month)}`}
      >
        <div className="kpi-grid kpi-grid--3">
          <Kpi label="الكلية" value={bookings.total} tone="brand" icon={<IconCalendar size={18} />} />
          <Kpi label="المقبولة" value={bookings.approved} tone="mint" icon={<IconCheck size={18} />} />
          <Kpi label="غير المقبولة" value={bookings.rejected} tone="coral" icon={<IconX size={18} />} />
        </div>
        <Panel>
          <RateBar
            value={bookings.approval_rate}
            title="نسبة قبول الحجوزات"
            detail={`${num(bookings.approved)} مقبولة من ${num(bookings.approved + bookings.rejected)} محسومة · ${num(bookings.pending)} بانتظار الموعد`}
          />
          <div className="divider" />
          <div className="mini-head">
            <span>الحجوزات المدخلة شهرياً</span>
            <b>{num(bookings.this_month_total)} هذا الشهر</b>
          </div>
          <AreaTrend
            values={bookings.monthly.map((m) => m.total)}
            labels={bookings.monthly.map((m) => monthShort(m.month))}
          />
        </Panel>
      </Section>

      <Section title="توزيع الجنس">
        <Panel>
          <SplitBar
            items={[
              { label: 'ذكور', value: patients.male, tone: 'sky' },
              { label: 'إناث', value: patients.female, tone: 'violet' },
            ]}
          />
        </Panel>
      </Section>

      <Section
        title="الفئات العمرية"
        hint={patients.unknown_age ? `${num(patients.unknown_age)} مريض بدون عمر مسجل` : 'توزيع أعمار المرضى'}
      >
        <Panel>
          <ColumnChart
            data={patients.age_buckets.map((b) => ({
              label: b.label,
              value: b.count,
              highlight: maxAge > 0 && b.count === maxAge,
            }))}
          />
        </Panel>
      </Section>

      <Section title="المرضى حسب المحافظة" hint={`${num(patients.governorates.length)} محافظة`}>
        <Panel>
          {patients.governorates.length === 0 ? (
            <StateBox kind="empty">لا توجد بيانات محافظات</StateBox>
          ) : (
            <HBarList
              partLabel="نشطين"
              restLabel="غير نشطين"
              data={patients.governorates.map((g) => ({
                key: g.name,
                label: g.name,
                value: g.total,
                part: g.active,
                meta: pct(g.share),
              }))}
            />
          )}
        </Panel>
      </Section>

      <Section title="أبرز هذا الشهر">
        <div className="spot-grid">
          <Link to="/doctors" className="spot">
            <span className="spot-icon"><IconStethoscope size={20} /></span>
            <span className="spot-label">الأعلى تحويلاً</span>
            <strong>{topDoctor ? topDoctor.name : '—'}</strong>
            <em>{topDoctor ? `${num(topDoctor.this_month)} تحويل` : 'لا تحويلات بعد'}</em>
            <IconChevron size={16} className="spot-go" />
          </Link>
          <Link to={topAgent ? `/agents/${topAgent.employee_id}` : '/agents'} className="spot">
            <span className="spot-icon"><IconHeadset size={20} /></span>
            <span className="spot-label">أفضل موظف كول سنتر</span>
            <strong>{topAgent ? topAgent.full_name : '—'}</strong>
            <em>{topAgent ? `قبول ${pct(topAgent.approval_rate)}` : 'لا بيانات بعد'}</em>
            <IconChevron size={16} className="spot-go" />
          </Link>
        </div>
      </Section>
    </div>
  )
}
