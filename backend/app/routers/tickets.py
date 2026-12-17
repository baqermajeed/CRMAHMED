from math import ceil
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query, status

from app.dependencies import Database, require_roles
from app.schemas.common import Paginated
from app.schemas.ticket import (
    DoctorCreate,
    DoctorOut,
    DoctorUpdate,
    TicketCreate,
    TicketOut,
    TicketUpdate,
)
from app.services.ticket_service import DoctorService, TicketService
from app.utils.enums import TicketStatus, UserRole

router = APIRouter(prefix="/tickets", tags=["Tickets"])

CallCenterDep = Annotated[dict, Depends(require_roles(UserRole.CALL_CENTER))]
StaffDep = Annotated[
    dict,
    Depends(
        require_roles(
            UserRole.CALL_CENTER,
            UserRole.RECEPTION,
            UserRole.MANAGER,
        )
    ),
]
ManagerDep = Annotated[dict, Depends(require_roles(UserRole.MANAGER))]


@router.post("", response_model=TicketOut, status_code=status.HTTP_201_CREATED)
async def create_ticket(body: TicketCreate, db: Database, current_user: CallCenterDep):
    return await TicketService(db).create(body, current_user)


@router.get("", response_model=Paginated[TicketOut])
async def list_tickets(
    db: Database,
    current_user: StaffDep,
    status_filter: TicketStatus | None = Query(default=None, alias="status"),
    search: str | None = Query(default=None),
    sort_dir: str = Query(default="desc", pattern="^(asc|desc)$"),
    page: int = Query(1, ge=1),
    page_size: int = Query(30, ge=1, le=100),
):
    scoped_call_center_id = None
    if current_user["role"] == UserRole.CALL_CENTER.value:
        scoped_call_center_id = current_user["id"]

    items, total = await TicketService(db).list_tickets(
        call_center_id=scoped_call_center_id,
        status_filter=status_filter.value if status_filter else None,
        search=search,
        sort_dir=sort_dir,
        page=page,
        page_size=page_size,
    )
    return Paginated(
        items=items,
        total=total,
        page=page,
        page_size=page_size,
        pages=ceil(total / page_size) if page_size else 0,
    )


@router.get("/{ticket_id}", response_model=TicketOut)
async def get_ticket(ticket_id: str, db: Database, _: StaffDep):
    return await TicketService(db).get(ticket_id)


@router.patch("/{ticket_id}", response_model=TicketOut)
async def update_ticket(
    ticket_id: str,
    body: TicketUpdate,
    db: Database,
    current_user: CallCenterDep,
):
    return await TicketService(db).update(ticket_id, body, current_user)


@router.post("/{ticket_id}/whatsapp-sent", response_model=TicketOut)
async def mark_whatsapp_sent(
    ticket_id: str,
    db: Database,
    current_user: CallCenterDep,
):
    return await TicketService(db).mark_whatsapp_sent(ticket_id, current_user)


doctors_router = APIRouter(prefix="/doctors", tags=["Doctors"])


@doctors_router.get("", response_model=list[DoctorOut])
async def list_doctors(
    db: Database,
    current_user: StaffDep,
    search: str | None = Query(default=None),
    include_inactive: bool = Query(default=False),
):
    active_only = True
    if include_inactive:
        if current_user["role"] != UserRole.MANAGER.value:
            raise HTTPException(status_code=403, detail="Managers only")
        active_only = False
    return await DoctorService(db).list_doctors(
        active_only=active_only,
        search=search,
    )


@doctors_router.post("", response_model=DoctorOut, status_code=status.HTTP_201_CREATED)
async def create_doctor(body: DoctorCreate, db: Database, _: ManagerDep):
    try:
        return await DoctorService(db).create(body)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@doctors_router.patch("/{doctor_id}", response_model=DoctorOut)
async def update_doctor(
    doctor_id: str,
    body: DoctorUpdate,
    db: Database,
    _: ManagerDep,
):
    try:
        return await DoctorService(db).update(doctor_id, body)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@doctors_router.get("/{doctor_id}", response_model=DoctorOut)
async def get_doctor(doctor_id: str, db: Database, _: StaffDep):
    doctor = await DoctorService(db).get(doctor_id)
    if not doctor:
        raise HTTPException(status_code=404, detail="Doctor not found")
    return doctor
