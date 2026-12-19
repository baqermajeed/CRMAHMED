from datetime import datetime, timedelta, timezone

from fastapi import HTTPException, status
from motor.motor_asyncio import AsyncIOMotorDatabase

from app.models.collections import Collections
from app.schemas.queue import QueueBackupCreate
from app.utils.helpers import oid, serialize_doc, utcnow

_RETENTION_DAYS = 45
_MAX_EVENTS = 2000
_MAX_CATALOG = 5000


def _jsonable(value):
    if isinstance(value, datetime):
        if value.tzinfo is None:
            value = value.replace(tzinfo=timezone.utc)
        return value.isoformat()
    if isinstance(value, list):
        return [_jsonable(v) for v in value]
    if isinstance(value, dict):
        return {k: _jsonable(v) for k, v in value.items()}
    return value


class QueueService:
    def __init__(self, db: AsyncIOMotorDatabase):
        self.db = db
        self.col = db[Collections.QUEUE_BACKUPS]
        self.latest = db[Collections.QUEUE_LATEST]

    def _public(self, doc: dict | None, *, full: bool) -> dict | None:
        if doc is None:
            return None
        data = serialize_doc(doc) or {}
        data = _jsonable(data)
        if not full:
            data.pop("columns", None)
            data.pop("auto_added_ids", None)
            data.pop("events", None)
            data.pop("catalog", None)
            data.pop("stats", None)
            data.pop("timezone_offset_minutes", None)
            data.pop("backup_id", None)
        return data

    async def save_backup(self, body: QueueBackupCreate, user: dict) -> dict:
        now = utcnow()
        columns = [col.model_dump(mode="python") for col in body.columns]
        events = [ev.model_dump(mode="python") for ev in body.events][-_MAX_EVENTS:]
        catalog = body.catalog[:_MAX_CATALOG]
        patient_count = sum(len(col.get("items") or []) for col in columns)
        stats = {
            **(body.stats or {}),
            "patient_count": patient_count,
            "column_count": len(columns),
            "event_count": len(events),
            "catalog_count": len(catalog),
        }
        doc = {
            "queue_date": body.queue_date,
            "schema_version": body.schema_version,
            "reason": body.reason,
            "columns": columns,
            "auto_added_ids": list(dict.fromkeys(body.auto_added_ids)),
            "events": events,
            "catalog": catalog,
            "stats": stats,
            "checksum": body.checksum,
            "client_saved_at": body.client_saved_at,
            "timezone_offset_minutes": body.timezone_offset_minutes,
            "taken_at": now,
            "taken_by": user.get("id"),
            "taken_by_name": user.get("full_name") or user.get("username"),
            "patient_count": patient_count,
            "column_count": len(columns),
            "created_at": now,
        }
        result = await self.col.insert_one(doc)
        stored = await self.col.find_one({"_id": result.inserted_id})
        latest_doc = {**doc, "backup_id": str(result.inserted_id), "updated_at": now}
        latest_doc.pop("_id", None)
        await self.latest.update_one(
            {"queue_date": body.queue_date},
            {"$set": latest_doc},
            upsert=True,
        )
        await self._purge_old(now)
        public = self._public(stored, full=True)
        if public is None:
            raise HTTPException(status_code=500, detail="تعذر حفظ نسخة الطابور")
        return public

    async def list_backups(
        self,
        *,
        queue_date: str | None,
        page: int,
        page_size: int,
    ) -> tuple[list[dict], int]:
        query: dict = {}
        if queue_date:
            query["queue_date"] = queue_date
        total = await self.col.count_documents(query)
        cursor = (
            self.col.find(query)
            .sort("taken_at", -1)
            .skip((page - 1) * page_size)
            .limit(page_size)
        )
        items = []
        async for doc in cursor:
            public = self._public(doc, full=False)
            if public:
                items.append(public)
        return items, total

    async def get_backup(self, backup_id: str) -> dict:
        doc = await self.col.find_one({"_id": oid(backup_id, "backup")})
        if not doc:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="نسخة الطابور غير موجودة",
            )
        public = self._public(doc, full=True)
        if public is None:
            raise HTTPException(status_code=404, detail="نسخة الطابور غير موجودة")
        return public

    async def latest_backup(self, queue_date: str | None) -> dict | None:
        if queue_date:
            pointer = await self.latest.find_one({"queue_date": queue_date})
            if pointer and pointer.get("backup_id"):
                try:
                    return await self.get_backup(pointer["backup_id"])
                except HTTPException:
                    pass
            doc = await self.col.find_one(
                {"queue_date": queue_date},
                sort=[("taken_at", -1)],
            )
            return self._public(doc, full=True)

        doc = await self.col.find_one(sort=[("taken_at", -1)])
        return self._public(doc, full=True)

    async def _purge_old(self, now: datetime) -> None:
        cutoff = now - timedelta(days=_RETENTION_DAYS)
        await self.col.delete_many({"taken_at": {"$lt": cutoff}})
        await self.latest.delete_many({"taken_at": {"$lt": cutoff}})
