import { useState, type FormEvent } from 'react'
import { Navigate } from 'react-router-dom'
import { useAuth } from '../auth'

export function LoginPage() {
  const { login, user, loading } = useAuth()
  const [username, setUsername] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState<string | null>(null)
  const [submitting, setSubmitting] = useState(false)

  if (!loading && user) return <Navigate to="/" replace />

  async function onSubmit(e: FormEvent) {
    e.preventDefault()
    setError(null)
    setSubmitting(true)
    try {
      await login(username.trim(), password)
    } catch (err) {
      setError(err instanceof Error ? err.message : 'فشل تسجيل الدخول')
    } finally {
      setSubmitting(false)
    }
  }

  return (
    <div className="login">
      <div className="aurora" aria-hidden />
      <form className="login-card" onSubmit={onSubmit}>
        <div className="login-logo">
          <img src="/logo.png" alt="عيادة الفيروز" />
        </div>
        <h1>عيادة الفيروز</h1>
        <p>لوحة المدير · إحصائيات وإدارة الفريق</p>
        {error ? <div className="alert">{error}</div> : null}
        <label className="field">
          <span>اسم المستخدم</span>
          <input
            value={username}
            onChange={(e) => setUsername(e.target.value)}
            autoComplete="username"
            dir="ltr"
            required
          />
        </label>
        <label className="field">
          <span>كلمة المرور</span>
          <input
            type="password"
            value={password}
            onChange={(e) => setPassword(e.target.value)}
            autoComplete="current-password"
            dir="ltr"
            required
          />
        </label>
        <button className="btn btn--primary btn--block" disabled={submitting}>
          {submitting ? 'جاري الدخول...' : 'دخول'}
        </button>
      </form>
    </div>
  )
}
