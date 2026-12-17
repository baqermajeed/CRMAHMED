from collections import defaultdict
from datetime import UTC, datetime, timedelta, timezone

from motor.motor_asyncio import AsyncIOMotorDatabase

from app.models.collections import Collections
from app.schemas.analytics import (
    AgeBucket,
    BookingAnalytics,
    CallCenterStat,
    DoctorStat,
    GovernorateStat,
    ManagerAnalytics,
    MonthCount,
    MonthlyBookings,
    PatientAnalytics,
)
from app.services.booking_service import BookingService
from app.utils.enums import BookingStatus, CustomerGender, PatientActivityStatus, UserRole

BAGHDAD_TZ = timezone(timedelta(hours=3))
MONTHS_BACK = 6
REJECTED_STATUSES = {BookingStatus.CANCELLED.value, BookingStatus.NO_SHOW.value}

AGE_BUCKETS: list[tuple[str, int, int]] = [
    ("أقل من 13", 0, 12),
    ("13 - 17", 13, 17),
    ("18 - 25", 18, 25),
    ("26 - 35", 26, 35),
    ("36 - 45", 36, 45),
    ("46 - 55", 46, 55),
    ("56 - 65", 56, 65),
    ("66+", 66, 200),
]


def _to_local(value: datetime | None) -> datetime | None:
    if not isinstance(value, datetime):
        return None
    # Motor returns naive datetimes that are already UTC.
    if value.tzinfo is None:
        value = value.replace(tzinfo=UTC)
    return value.astimezone(BAGHDAD_TZ)


def _month_key(value: datetime) -> str:
    return f"{value.year:04d}-{value.month:02d}"


def _last_months(now_local: datetime, count: int) -> list[str]:
    keys: list[str] = []
    year, month = now_local.year, now_local.month
    for _ in range(count):
        keys.append(f"{year:04d}-{month:02d}")
        month -= 1
        if month == 0:
            month = 12
            year -= 1
    return list(reversed(keys))


def _rate(part: int, whole: int) -> float:
    if whole <= 0:
        return 0.0
    return round(part * 100 / whole, 1)


class AnalyticsService:
    def __init__(self, db: AsyncIOMotorDatabase):
        self.db = db

    async def manager_analytics(self) -> ManagerAnalytics:
        await BookingService(self.db).expire_no_shows()

        now_local = datetime.now(BAGHDAD_TZ)
        this_month = _month_key(now_local)
        today = now_local.date()
        months = _last_months(now_local, MONTHS_BACK)

        patients, doctors = await self._patients_and_doctors(this_month, months)
        bookings, call_center = await self._bookings_and_call_center(
            this_month, today, months
        )

        return ManagerAnalytics(
            generated_at=now_local,
            current_month=this_month,
            months=months,
            patients=patients,
            bookings=bookings,
            doctors=doctors,
            call_center=call_center,
        )

    async def _patients_and_doctors(
        self,
        this_month: str,
        months: list[str],
    ) -> tuple[PatientAnalytics, list[DoctorStat]]:
        cursor = self.db[Collections.CUSTOMERS].find(
            {},
            {
                "patient_status": 1,
                "gender": 1,
                "age": 1,
                "governorate": 1,
                "referred_doctors": 1,
                "doctor_id": 1,
                "doctor_name": 1,
                "created_at": 1,
            },
        )
        rows = await cursor.to_list(None)

        total = len(rows)
        active = male = female = new_this_month = 0
        age_counts = [0] * len(AGE_BUCKETS)
        unknown_age = 0
        ages: list[int] = []
        gov: dict[str, dict[str, int]] = defaultdict(lambda: {"total": 0, "active": 0})

        doctor_meta: dict[str, dict] = {}
        doc_total: dict[str, int] = defaultdict(int)
        doc_active: dict[str, int] = defaultdict(int)
        doc_months: dict[str, dict[str, int]] = defaultdict(lambda: defaultdict(int))

        for row in rows:
            is_active = row.get("patient_status") == PatientActivityStatus.ACTIVE.value
            if is_active:
                active += 1

            gender = row.get("gender")
            if gender == CustomerGender.FEMALE.value:
                female += 1
            else:
                male += 1

            created_local = _to_local(row.get("created_at"))
            if created_local and _month_key(created_local) == this_month:
                new_this_month += 1

            age = row.get("age")
            if isinstance(age, int) and age > 0:
                ages.append(age)
                for i, (_, low, high) in enumerate(AGE_BUCKETS):
                    if low <= age <= high:
                        age_counts[i] += 1
                        break
            else:
                unknown_age += 1

            gov_name = (row.get("governorate") or "").strip() or "غير محدد"
            gov[gov_name]["total"] += 1
            if is_active:
                gov[gov_name]["active"] += 1

            referred = row.get("referred_doctors") or []
            if not referred and row.get("doctor_id") and row.get("doctor_name"):
                referred = [{"id": row["doctor_id"], "name": row["doctor_name"]}]
            seen: set[str] = set()
            for item in referred[:2]:
                if not isinstance(item, dict):
                    continue
                doc_id = str(item.get("id") or "").strip()
                if not doc_id or doc_id in seen:
                    continue
                seen.add(doc_id)
                doctor_meta.setdefault(
                    doc_id,
                    {"name": item.get("name") or "—", "specialty": item.get("specialty")},
                )
                doc_total[doc_id] += 1
                if is_active:
                    doc_active[doc_id] += 1
                referred_local = _to_local(item.get("referred_at")) or created_local
                if referred_local:
                    doc_months[doc_id][_month_key(referred_local)] += 1

        doctor_rows = await self.db[Collections.DOCTORS].find(
            {}, {"name": 1, "specialty": 1, "is_active": 1}
        ).to_list(None)
        for d in doctor_rows:
            doc_id = str(d["_id"])
            meta = doctor_meta.setdefault(doc_id, {})
            meta["name"] = d.get("name") or meta.get("name") or "—"
            meta["specialty"] = d.get("specialty") or meta.get("specialty")

        doctors: list[DoctorStat] = []
        for doc_id, meta in doctor_meta.items():
            referred_total = doc_total.get(doc_id, 0)
            referred_active = doc_active.get(doc_id, 0)
            per_month = doc_months.get(doc_id, {})
            doctors.append(
                DoctorStat(
                    doctor_id=doc_id,
                    name=meta.get("name") or "—",
                    specialty=meta.get("specialty"),
                    total_referred=referred_total,
                    active=referred_active,
                    inactive=referred_total - referred_active,
                    activity_rate=_rate(referred_active, referred_total),
                    this_month=per_month.get(this_month, 0),
                    monthly=[MonthCount(month=m, count=per_month.get(m, 0)) for m in months],
                )
            )
        doctors.sort(key=lambda d: (-d.this_month, -d.total_referred, d.name))

        governorates = [
            GovernorateStat(
                name=name,
                total=v["total"],
                active=v["active"],
                inactive=v["total"] - v["active"],
                share=_rate(v["total"], total),
            )
            for name, v in gov.items()
        ]
        governorates.sort(key=lambda g: -g.total)

        age_buckets = [
            AgeBucket(label=label, count=age_counts[i])
            for i, (label, _, _) in enumerate(AGE_BUCKETS)
        ]

        patients = PatientAnalytics(
            total=total,
            active=active,
            inactive=total - active,
            active_rate=_rate(active, total),
            male=male,
            female=female,
            new_this_month=new_this_month,
            average_age=round(sum(ages) / len(ages), 1) if ages else None,
            unknown_age=unknown_age,
            age_buckets=age_buckets,
            governorates=governorates,
        )
        return patients, doctors

    async def _bookings_and_call_center(
        self,
        this_month: str,
        today,
        months: list[str],
    ) -> tuple[BookingAnalytics, list[CallCenterStat]]:
        rows = await self.db[Collections.BOOKINGS].find(
            {}, {"status": 1, "call_center_id": 1, "created_at": 1}
        ).to_list(None)

        def empty() -> dict:
            return {
                "total": 0,
                "approved": 0,
                "rejected": 0,
                "pending": 0,
                "month_total": 0,
                "month_approved": 0,
                "month_rejected": 0,
                "today": 0,
                "monthly": defaultdict(lambda: {"total": 0, "approved": 0, "rejected": 0}),
            }

        overall = empty()
        per_agent: dict[str, dict] = defaultdict(empty)

        for row in rows:
            status_value = row.get("status")
            created_local = _to_local(row.get("created_at"))
            month = _month_key(created_local) if created_local else None
            targets = [overall]
            agent_id = row.get("call_center_id")
            if agent_id:
                targets.append(per_agent[str(agent_id)])

            for bucket in targets:
                bucket["total"] += 1
                if status_value == BookingStatus.APPROVED.value:
                    bucket["approved"] += 1
                elif status_value in REJECTED_STATUSES:
                    bucket["rejected"] += 1
                else:
                    bucket["pending"] += 1

                if created_local and created_local.date() == today:
                    bucket["today"] += 1
                if month:
                    m = bucket["monthly"][month]
                    m["total"] += 1
                    if status_value == BookingStatus.APPROVED.value:
                        m["approved"] += 1
                    elif status_value in REJECTED_STATUSES:
                        m["rejected"] += 1
                    if month == this_month:
                        bucket["month_total"] += 1
                        if status_value == BookingStatus.APPROVED.value:
                            bucket["month_approved"] += 1
                        elif status_value in REJECTED_STATUSES:
                            bucket["month_rejected"] += 1

        def monthly_series(bucket: dict) -> list[MonthlyBookings]:
            return [
                MonthlyBookings(
                    month=m,
                    total=bucket["monthly"].get(m, {}).get("total", 0),
                    approved=bucket["monthly"].get(m, {}).get("approved", 0),
                    rejected=bucket["monthly"].get(m, {}).get("rejected", 0),
                )
                for m in months
            ]

        bookings = BookingAnalytics(
            total=overall["total"],
            approved=overall["approved"],
            rejected=overall["rejected"],
            pending=overall["pending"],
            approval_rate=_rate(overall["approved"], overall["approved"] + overall["rejected"]),
            this_month_total=overall["month_total"],
            this_month_approved=overall["month_approved"],
            this_month_rejected=overall["month_rejected"],
            today_created=overall["today"],
            monthly=monthly_series(overall),
        )

        agents = await self.db[Collections.USERS].find(
            {"role": UserRole.CALL_CENTER.value},
            {"full_name": 1, "username": 1, "avatar_url": 1, "is_active": 1, "phone": 1},
        ).to_list(None)

        call_center: list[CallCenterStat] = []
        for agent in agents:
            agent_id = str(agent["_id"])
            b = per_agent.get(agent_id) or empty()
            decided = b["approved"] + b["rejected"]
            call_center.append(
                CallCenterStat(
                    employee_id=agent_id,
                    full_name=agent.get("full_name") or agent.get("username") or "—",
                    username=agent.get("username"),
                    phone=agent.get("phone"),
                    avatar_url=agent.get("avatar_url"),
                    is_active=agent.get("is_active", True),
                    total=b["total"],
                    approved=b["approved"],
                    rejected=b["rejected"],
                    pending=b["pending"],
                    this_month_total=b["month_total"],
                    this_month_approved=b["month_approved"],
                    this_month_rejected=b["month_rejected"],
                    today_created=b["today"],
                    approval_rate=_rate(b["approved"], decided),
                    monthly=monthly_series(b),
                )
            )
        call_center.sort(key=lambda c: (not c.is_active, -c.approval_rate, -c.total))
        return bookings, call_center
