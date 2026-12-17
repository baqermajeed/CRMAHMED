import { Navigate, NavLink, Route, Routes, useLocation } from 'react-router-dom'
import { AnalyticsProvider, useAnalytics } from './analytics'
import { useAuth } from './auth'
import {
  IconHeadset,
  IconHome,
  IconLogout,
  IconRefresh,
  IconStethoscope,
  IconUsers,
} from './components/icons'
import { StateBox } from './components/ui'
import { clock } from './format'
import { AgentProfilePage } from './pages/AgentProfilePage'
import { CallCenterPage } from './pages/CallCenterPage'
import { DoctorsPage } from './pages/DoctorsPage'
import { LoginPage } from './pages/LoginPage'
import { OverviewPage } from './pages/OverviewPage'
import { StaffPage } from './pages/StaffPage'

const TABS = [
  { to: '/', label: 'الرئيسية', icon: IconHome, end: true },
  { to: '/doctors', label: 'الأطباء', icon: IconStethoscope, end: false },
  { to: '/agents', label: 'الكول سنتر', icon: IconHeadset, end: false },
  { to: '/staff', label: 'الموظفين', icon: IconUsers, end: false },
]

function TopBar() {
  const { user, logout } = useAuth()
  const { data, refreshing, refresh } = useAnalytics()
  return (
    <header className="topbar">
      <div className="brand">
        <img src="/logo.png" alt="" className="brand-logo" />
        <div>
          <h1>عيادة الفيروز</h1>
          <p>
            {user?.full_name}
            {data ? <> · آخر تحديث {clock(data.generated_at)}</> : null}
          </p>
        </div>
      </div>
      <div className="topbar-actions">
        <button
          className={`icon-btn${refreshing ? ' is-spinning' : ''}`}
          onClick={() => void refresh()}
          aria-label="تحديث"
        >
          <IconRefresh size={19} />
        </button>
        <button className="icon-btn" onClick={logout} aria-label="خروج">
          <IconLogout size={19} />
        </button>
      </div>
    </header>
  )
}

function Shell() {
  const location = useLocation()
  return (
    <div className="app-shell">
      <div className="aurora" aria-hidden />
      <TopBar />
      <main className="content" key={location.pathname}>
        <Routes>
          <Route path="/" element={<OverviewPage />} />
          <Route path="/doctors" element={<DoctorsPage />} />
          <Route path="/agents" element={<CallCenterPage />} />
          <Route path="/agents/:id" element={<AgentProfilePage />} />
          <Route path="/staff" element={<StaffPage />} />
          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
      </main>
      <nav className="dock">
        {TABS.map(({ to, label, icon: Icon, end }) => (
          <NavLink key={to} to={to} end={end} className={({ isActive }) => `dock-item${isActive ? ' is-on' : ''}`}>
            <span className="dock-icon"><Icon size={21} /></span>
            <span className="dock-label">{label}</span>
          </NavLink>
        ))}
      </nav>
    </div>
  )
}

function ProtectedShell() {
  const { user, loading } = useAuth()
  if (loading) return <StateBox kind="loading">جاري التحقق...</StateBox>
  if (!user) return <Navigate to="/login" replace />
  return (
    <AnalyticsProvider>
      <Shell />
    </AnalyticsProvider>
  )
}

export default function App() {
  return (
    <Routes>
      <Route path="/login" element={<LoginPage />} />
      <Route path="/*" element={<ProtectedShell />} />
    </Routes>
  )
}
