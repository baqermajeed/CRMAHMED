export type UserRole = 'call_center' | 'reception' | 'sales' | 'manager'

export interface User {
  id: string
  username: string
  full_name: string
  role: UserRole
  phone?: string | null
  avatar_url?: string | null
  is_active: boolean
  created_at: string
}

export interface StaffReport {
  employee_id: string
  employee_name: string
  role: string
  bookings_count: number
  customers_count: number
  visits_count: number
  deals_count: number
  deals_total_amount: number
  reservations_count: number
  reservations_amount: number
}

export interface ManagerDashboard {
  total_bookings: number
  pending_bookings: number
  approved_bookings: number
  total_customers: number
  total_visits: number
  total_deals: number
  total_deals_amount: number
  total_reservations: number
  total_reservations_amount: number
  active_reservations: number
  staff_reports: StaffReport[]
}

export interface AgeBucket {
  label: string
  count: number
}

export interface GovernorateStat {
  name: string
  total: number
  active: number
  inactive: number
  share: number
}

export interface PatientAnalytics {
  total: number
  active: number
  inactive: number
  active_rate: number
  male: number
  female: number
  new_this_month: number
  average_age: number | null
  unknown_age: number
  age_buckets: AgeBucket[]
  governorates: GovernorateStat[]
}

export interface MonthCount {
  month: string
  count: number
}

export interface MonthlyBookings {
  month: string
  total: number
  approved: number
  rejected: number
}

export interface BookingAnalytics {
  total: number
  approved: number
  rejected: number
  pending: number
  approval_rate: number
  this_month_total: number
  this_month_approved: number
  this_month_rejected: number
  today_created: number
  monthly: MonthlyBookings[]
}

export interface DoctorStat {
  doctor_id: string
  name: string
  specialty: string | null
  total_referred: number
  active: number
  inactive: number
  activity_rate: number
  this_month: number
  monthly: MonthCount[]
}

export interface CallCenterStat {
  employee_id: string
  full_name: string
  username: string | null
  phone: string | null
  avatar_url: string | null
  is_active: boolean
  total: number
  approved: number
  rejected: number
  pending: number
  this_month_total: number
  this_month_approved: number
  this_month_rejected: number
  today_created: number
  approval_rate: number
  monthly: MonthlyBookings[]
}

export interface ManagerAnalytics {
  generated_at: string
  current_month: string
  months: string[]
  patients: PatientAnalytics
  bookings: BookingAnalytics
  doctors: DoctorStat[]
  call_center: CallCenterStat[]
}

export interface LoginResponse {
  access_token: string
  token_type: string
  user: User
}

export interface UserCreatePayload {
  username: string
  password: string
  full_name: string
  role: UserRole
  phone?: string
  is_active?: boolean
}

export interface UserUpdatePayload {
  username?: string
  full_name?: string
  phone?: string | null
  role?: UserRole
  password?: string
  is_active?: boolean
  clear_avatar?: boolean
}

export interface Doctor {
  id: string
  name: string
  phone: string
  specialty?: string | null
  is_active: boolean
  created_at: string
  updated_at?: string | null
}

export interface DoctorCreatePayload {
  name: string
  phone: string
  specialty?: string | null
  is_active?: boolean
}

export interface DoctorUpdatePayload {
  name?: string
  phone?: string
  specialty?: string | null
  is_active?: boolean
}
