from datetime import datetime

from app.schemas.common import ORMModel


class AgeBucket(ORMModel):
    label: str
    count: int


class GovernorateStat(ORMModel):
    name: str
    total: int
    active: int
    inactive: int
    share: float


class PatientAnalytics(ORMModel):
    total: int
    active: int
    inactive: int
    active_rate: float
    male: int
    female: int
    new_this_month: int
    average_age: float | None = None
    unknown_age: int
    age_buckets: list[AgeBucket]
    governorates: list[GovernorateStat]


class MonthCount(ORMModel):
    month: str
    count: int


class MonthlyBookings(ORMModel):
    month: str
    total: int
    approved: int
    rejected: int


class BookingAnalytics(ORMModel):
    total: int
    approved: int
    rejected: int
    pending: int
    approval_rate: float
    this_month_total: int
    this_month_approved: int
    this_month_rejected: int
    today_created: int
    monthly: list[MonthlyBookings]


class DoctorStat(ORMModel):
    doctor_id: str
    name: str
    specialty: str | None = None
    total_referred: int
    active: int
    inactive: int
    activity_rate: float
    this_month: int
    monthly: list[MonthCount]


class CallCenterStat(ORMModel):
    employee_id: str
    full_name: str
    username: str | None = None
    phone: str | None = None
    avatar_url: str | None = None
    is_active: bool
    total: int
    approved: int
    rejected: int
    pending: int
    this_month_total: int
    this_month_approved: int
    this_month_rejected: int
    today_created: int
    approval_rate: float
    monthly: list[MonthlyBookings]


class ManagerAnalytics(ORMModel):
    generated_at: datetime
    current_month: str
    months: list[str]
    patients: PatientAnalytics
    bookings: BookingAnalytics
    doctors: list[DoctorStat]
    call_center: list[CallCenterStat]
