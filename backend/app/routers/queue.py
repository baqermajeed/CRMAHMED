from math import ceil
from typing import Annotated

from fastapi import APIRouter, Depends, Query, status

from app.dependencies import Database, require_roles
from app.schemas.common import Paginated
from app.schemas.queue import QueueBackupCreate, QueueBackupOut, QueueBackupSummary
from app.services.queue_service import QueueService
from app.utils.enums import UserRole

router = APIRouter(prefix="/queue", tags=["Queue"])

ReceptionDep = Annotated[
    dict,
    Depends(require_roles(UserRole.RECEPTION, UserRole.MANAGER)),
]


@router.post("/backups", response_model=QueueBackupOut, status_code=status.HTTP_201_CREATED)
async def save_queue_backup(
    body: QueueBackupCreate,
    db: Database,
    current_user: ReceptionDep,
):
    return await QueueService(db).save_backup(body, current_user)


@router.get("/backups", response_model=Paginated[QueueBackupSummary])
async def list_queue_backups(
    db: Database,
    _: ReceptionDep,
    queue_date: str | None = Query(default=None, min_length=10, max_length=10),
    page: int = Query(1, ge=1),
    page_size: int = Query(30, ge=1, le=100),
):
    items, total = await QueueService(db).list_backups(
        queue_date=queue_date,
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


@router.get("/backups/latest", response_model=QueueBackupOut | None)
async def latest_queue_backup(
    db: Database,
    _: ReceptionDep,
    queue_date: str | None = Query(default=None, min_length=10, max_length=10),
):
    return await QueueService(db).latest_backup(queue_date)


@router.get("/backups/{backup_id}", response_model=QueueBackupOut)
async def get_queue_backup(
    backup_id: str,
    db: Database,
    _: ReceptionDep,
):
    return await QueueService(db).get_backup(backup_id)
