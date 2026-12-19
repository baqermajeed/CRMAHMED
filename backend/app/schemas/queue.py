from datetime import datetime
from typing import Any

from pydantic import Field, field_validator

from app.schemas.common import ORMModel


class QueueItemIn(ORMModel):
    patient_id: str = Field(min_length=1, max_length=64)
    name: str = Field(min_length=1, max_length=120)
    phone: str = Field(default="", max_length=32)
    gender: str | None = Field(default=None, max_length=16)
    age: int | None = Field(default=None, ge=0, le=150)
    doctor_name: str | None = Field(default=None, max_length=120)
    patient_number: int | None = None
    governorate: str | None = Field(default=None, max_length=80)
    created_at: datetime | None = None
    added_at: datetime
    source: str = Field(default="manual", max_length=40)
    note: str | None = Field(default=None, max_length=500)
    called_at: datetime | None = None
    walk_in: bool = False

    @field_validator("name", "phone", "source")
    @classmethod
    def _strip(cls, v: str) -> str:
        return v.strip()


class QueueColumnIn(ORMModel):
    id: str = Field(min_length=1, max_length=64)
    title: str = Field(min_length=1, max_length=80)
    kind: str = Field(default="custom", max_length=20)
    color: str | None = Field(default=None, max_length=16)
    items: list[QueueItemIn] = Field(default_factory=list)


class QueueEventIn(ORMModel):
    at: datetime
    action: str = Field(min_length=1, max_length=40)
    patient_id: str | None = Field(default=None, max_length=64)
    patient_name: str | None = Field(default=None, max_length=120)
    from_column: str | None = Field(default=None, max_length=64)
    to_column: str | None = Field(default=None, max_length=64)
    detail: str | None = Field(default=None, max_length=300)


class QueueBackupCreate(ORMModel):
    queue_date: str = Field(min_length=10, max_length=10)
    schema_version: int = Field(default=1, ge=1, le=20)
    reason: str = Field(default="hourly", max_length=40)
    columns: list[QueueColumnIn]
    auto_added_ids: list[str] = Field(default_factory=list)
    events: list[QueueEventIn] = Field(default_factory=list)
    catalog: list[dict[str, Any]] = Field(default_factory=list)
    stats: dict[str, Any] = Field(default_factory=dict)
    client_saved_at: datetime
    checksum: str | None = Field(default=None, max_length=128)
    timezone_offset_minutes: int | None = None

    @field_validator("queue_date")
    @classmethod
    def _date(cls, v: str) -> str:
        value = v.strip()
        datetime.strptime(value, "%Y-%m-%d")
        return value

    @field_validator("reason")
    @classmethod
    def _reason(cls, v: str) -> str:
        return v.strip() or "hourly"


class QueueBackupSummary(ORMModel):
    id: str
    queue_date: str
    taken_at: datetime
    taken_by: str | None = None
    taken_by_name: str | None = None
    reason: str
    schema_version: int
    patient_count: int
    column_count: int
    checksum: str | None = None
    client_saved_at: datetime | None = None


class QueueBackupOut(QueueBackupSummary):
    columns: list[dict[str, Any]]
    auto_added_ids: list[str] = Field(default_factory=list)
    events: list[dict[str, Any]] = Field(default_factory=list)
    catalog: list[dict[str, Any]] = Field(default_factory=list)
    stats: dict[str, Any] = Field(default_factory=dict)
    timezone_offset_minutes: int | None = None
