import { Link } from 'react-router-dom'
import { useAnalytics } from '../analytics'
import { Ring } from '../components/charts'
import { IconChevron, IconTrophy } from '../components/icons'
import { Avatar, Panel, Section, Skeleton, StateBox } from '../components/ui'
import { num, pct } from '../format'

export function CallCenterPage() {
  const { data, loading, error } = useAnalytics()

  if (loading) return <Skeleton />
  if (error) return <StateBox kind="error">{error}</StateBox>
  if (!data) return <StateBox kind="empty">لا توجد بيانات</StateBox>

  const agents = data.call_center
  const team = data.bookings

  return (
    <div className="page">
      <Panel className="hero hero--compact">
        <div className="hero-glow" />
        <div className="hero-main">
          <span className="eyebrow">أداء فريق الكول سنتر</span>
          <strong className="hero-number">{num(agents.filter((a) => a.is_active).length)}</strong>
          <div className="hero-chips">
            <span className="chip">موظف نشط</span>
            <span className="chip chip--glow">{num(team.today_created)} حجز اليوم</span>
          </div>
        </div>
        <Ring value={team.approval_rate} size={112} stroke={10} caption="قبول الفريق" />
      </Panel>

      <Section title="ترتيب الموظفين" hint="حسب نسبة قبول الحجوزات · اضغط لفتح البروفايل">
        {agents.length === 0 ? (
          <StateBox kind="empty">لا يوجد موظفو كول سنتر</StateBox>
        ) : (
          <div className="stack">
            {agents.map((a, i) => (
              <Link to={`/agents/${a.employee_id}`} className="agent-row" key={a.employee_id}>
                <span className={`rank rank--${i < 3 ? i + 1 : 'n'}`}>
                  {i === 0 && a.total > 0 ? <IconTrophy size={14} /> : i + 1}
                </span>
                <Avatar name={a.full_name} url={a.avatar_url} size={46} />
                <div className="agent-id">
                  <strong>
                    {a.full_name}
                    {!a.is_active ? <em className="tag tag--off">معطّل</em> : null}
                  </strong>
                  <div className="agent-chips">
                    <span>{num(a.total)} حجز</span>
                    <span className="ok">{num(a.approved)} مقبول</span>
                    <span className="bad">{num(a.rejected)} غير مقبول</span>
                  </div>
                </div>
                <Ring value={a.approval_rate} size={56} stroke={6} label={pct(Math.round(a.approval_rate))} />
                <IconChevron size={16} className="agent-go" />
              </Link>
            ))}
          </div>
        )}
      </Section>
    </div>
  )
}
