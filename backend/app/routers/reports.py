from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query

from app.dependencies import Database, require_roles
from app.schemas.analytics import ManagerAnalytics
from app.schemas.report import LiveSummary, ManagerDashboard, StaffReport
from app.services.analytics_service import AnalyticsService
from app.services.report_service import ReportService
from app.utils.enums import UserRole

router = APIRouter(prefix="/reports", tags=["Reports"])

ManagerDep = Annotated[dict, Depends(require_roles(UserRole.MANAGER))]
StaffDep = Annotated[
    dict,
    Depends(
        require_roles(
            UserRole.MANAGER,
            UserRole.RECEPTION,
            UserRole.CALL_CENTER,
            UserRole.SALES,
        )
    ),
]


@router.get("/dashboard", response_model=ManagerDashboard)
async def manager_dashboard(db: Database, _: ManagerDep):
    return await ReportService(db).dashboard()


@router.get("/analytics", response_model=ManagerAnalytics)
async def manager_analytics(db: Database, _: ManagerDep):
    return await AnalyticsService(db).manager_analytics()


@router.get("/staff/{employee_id}", response_model=StaffReport)
async def staff_report(employee_id: str, db: Database, _: ManagerDep):
    try:
        return await ReportService(db).staff_report(employee_id)
    except ValueError as exc:
        raise HTTPException(status_code=404, detail=str(exc)) from exc


@router.get("/live-summary", response_model=LiveSummary)
async def live_summary(
    db: Database,
    current_user: StaffDep,
    from_date: str | None = Query(default=None),
    to_date: str | None = Query(default=None),
):
    return await ReportService(db).live_summary(
        current_user,
        from_date=from_date,
        to_date=to_date,
    )
