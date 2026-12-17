import {
  createContext,
  useCallback,
  useContext,
  useEffect,
  useState,
  type ReactNode,
} from 'react'
import { fetchAnalytics } from './api'
import { useAuth } from './auth'
import type { ManagerAnalytics } from './types'

interface AnalyticsContextValue {
  data: ManagerAnalytics | null
  loading: boolean
  refreshing: boolean
  error: string | null
  refresh: () => Promise<void>
}

const AnalyticsContext = createContext<AnalyticsContextValue | null>(null)

export function AnalyticsProvider({ children }: { children: ReactNode }) {
  const { token } = useAuth()
  const [data, setData] = useState<ManagerAnalytics | null>(null)
  const [loading, setLoading] = useState(true)
  const [refreshing, setRefreshing] = useState(false)
  const [error, setError] = useState<string | null>(null)

  const load = useCallback(
    async (silent: boolean) => {
      if (!token) return
      if (silent) setRefreshing(true)
      else setLoading(true)
      setError(null)
      try {
        setData(await fetchAnalytics(token))
      } catch (err) {
        setError(err instanceof Error ? err.message : 'تعذر تحميل الإحصائيات')
      } finally {
        setLoading(false)
        setRefreshing(false)
      }
    },
    [token],
  )

  useEffect(() => {
    void load(false)
  }, [load])

  const refresh = useCallback(() => load(true), [load])

  return (
    <AnalyticsContext.Provider value={{ data, loading, refreshing, error, refresh }}>
      {children}
    </AnalyticsContext.Provider>
  )
}

export function useAnalytics() {
  const ctx = useContext(AnalyticsContext)
  if (!ctx) throw new Error('useAnalytics must be used within AnalyticsProvider')
  return ctx
}
