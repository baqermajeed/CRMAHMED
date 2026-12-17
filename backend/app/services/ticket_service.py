from fastapi import HTTPException, status
from motor.motor_asyncio import AsyncIOMotorDatabase
from pymongo import ReturnDocument

from app.models.collections import Collections
from app.schemas.ticket import DoctorCreate, DoctorUpdate, TicketCreate, TicketUpdate
from app.services.user_service import UserService
from app.utils.enums import TicketStatus, UserRole
from app.utils.helpers import oid, serialize_doc, serialize_docs, utcnow


class TicketService:
    def __init__(self, db: AsyncIOMotorDatabase):
        self.db = db
        self.col = db[Collections.TICKETS]
        self.doctors = db[Collections.DOCTORS]
        self.users = UserService(db)

    async def _enrich(self, docs: list[dict]) -> list[dict]:
        ids = list({d.get("call_center_id") for d in docs if d.get("call_center_id")})
        profiles = await self.users.profile_map(ids)
        out = []
        for d in docs:
            item = serialize_doc(d)
            if not item:
                continue
            profile = profiles.get(item.get("call_center_id") or "")
            if profile:
                item["call_center_name"] = profile.get("full_name")
            out.append(item)
        return out

    async def create(self, body: TicketCreate, actor: dict) -> dict:
        now = utcnow()
        doc = {
            "customer_name": body.customer_name,
            "problem": body.problem.strip(),
            "doctor_id": body.doctor_id,
            "doctor_name": body.doctor_name,
            "doctor_phone": body.doctor_phone,
            "appointment_date": body.appointment_date,
            "status": TicketStatus.INCOMPLETE.value,
            "call_center_id": actor["id"],
            "whatsapp_sent_at": None,
            "created_at": now,
            "updated_at": None,
        }
        result = await self.col.insert_one(doc)
        created = await self.col.find_one({"_id": result.inserted_id})
        enriched = await self._enrich([created])
        return enriched[0]

    async def list_tickets(
        self,
        *,
        call_center_id: str | None = None,
        status_filter: str | None = None,
        search: str | None = None,
        sort_dir: str = "desc",
        page: int = 1,
        page_size: int = 30,
    ) -> tuple[list[dict], int]:
        query: dict = {}
        if call_center_id:
            query["call_center_id"] = call_center_id
        if status_filter:
            query["status"] = status_filter
        if search:
            term = search.strip()
            if term:
                query["$or"] = [
                    {"customer_name": {"$regex": term, "$options": "i"}},
                    {"problem": {"$regex": term, "$options": "i"}},
                    {"doctor_name": {"$regex": term, "$options": "i"}},
                    {"doctor_phone": {"$regex": term, "$options": "i"}},
                ]

        total = await self.col.count_documents(query)
        cursor = (
            self.col.find(query)
            .sort("created_at", -1 if sort_dir == "desc" else 1)
            .skip((page - 1) * page_size)
            .limit(page_size)
        )
        docs = await cursor.to_list(length=page_size)
        return await self._enrich(docs), total

    async def get(self, ticket_id: str) -> dict:
        doc = await self.col.find_one({"_id": oid(ticket_id)})
        if not doc:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="التذكرة غير موجودة")
        enriched = await self._enrich([doc])
        return enriched[0]

    async def update(self, ticket_id: str, body: TicketUpdate, actor: dict) -> dict:
        doc = await self.col.find_one({"_id": oid(ticket_id)})
        if not doc:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="التذكرة غير موجودة")

        if actor["role"] == UserRole.CALL_CENTER.value and doc.get("call_center_id") != actor["id"]:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="غير مصرح")

        patch = body.model_dump(exclude_unset=True)
        if "status" in patch and patch["status"] is not None:
            patch["status"] = patch["status"].value if hasattr(patch["status"], "value") else patch["status"]
        if not patch:
            enriched = await self._enrich([doc])
            return enriched[0]

        patch["updated_at"] = utcnow()
        await self.col.update_one({"_id": doc["_id"]}, {"$set": patch})
        updated = await self.col.find_one({"_id": doc["_id"]})
        enriched = await self._enrich([updated])
        return enriched[0]

    async def mark_whatsapp_sent(self, ticket_id: str, actor: dict) -> dict:
        doc = await self.col.find_one({"_id": oid(ticket_id)})
        if not doc:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="التذكرة غير موجودة")
        if actor["role"] == UserRole.CALL_CENTER.value and doc.get("call_center_id") != actor["id"]:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="غير مصرح")
        now = utcnow()
        await self.col.update_one(
            {"_id": doc["_id"]},
            {"$set": {"whatsapp_sent_at": now, "updated_at": now}},
        )
        updated = await self.col.find_one({"_id": doc["_id"]})
        enriched = await self._enrich([updated])
        return enriched[0]


class DoctorService:
    def __init__(self, db: AsyncIOMotorDatabase):
        self.col = db[Collections.DOCTORS]

    async def list_doctors(
        self,
        *,
        active_only: bool = True,
        search: str | None = None,
    ) -> list[dict]:
        query: dict = {}
        if active_only:
            query["is_active"] = True
        if search:
            query["$or"] = [
                {"name": {"$regex": search, "$options": "i"}},
                {"phone": {"$regex": search, "$options": "i"}},
                {"specialty": {"$regex": search, "$options": "i"}},
            ]
        docs = await self.col.find(query).sort("name", 1).to_list(length=500)
        return serialize_docs(docs)

    async def list_active(self) -> list[dict]:
        return await self.list_doctors(active_only=True)

    async def get(self, doctor_id: str) -> dict | None:
        doc = await self.col.find_one({"_id": oid(doctor_id, "doctor")})
        return serialize_doc(doc)

    async def create(self, data: DoctorCreate) -> dict:
        existing = await self.col.find_one({"phone": data.phone})
        if existing:
            raise ValueError("رقم هاتف الطبيب مستخدم مسبقاً")
        now = utcnow()
        doc = {
            "name": data.name,
            "phone": data.phone,
            "specialty": data.specialty,
            "is_active": data.is_active,
            "created_at": now,
            "updated_at": None,
        }
        result = await self.col.insert_one(doc)
        doc["_id"] = result.inserted_id
        return serialize_doc(doc)

    async def update(self, doctor_id: str, data: DoctorUpdate) -> dict:
        updates = data.model_dump(exclude_unset=True)
        if not updates:
            doctor = await self.get(doctor_id)
            if not doctor:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Doctor not found")
            return doctor

        if "phone" in updates:
            clash = await self.col.find_one(
                {
                    "phone": updates["phone"],
                    "_id": {"$ne": oid(doctor_id, "doctor")},
                }
            )
            if clash:
                raise ValueError("رقم هاتف الطبيب مستخدم مسبقاً")

        updates["updated_at"] = utcnow()
        result = await self.col.find_one_and_update(
            {"_id": oid(doctor_id, "doctor")},
            {"$set": updates},
            return_document=ReturnDocument.AFTER,
        )
        if not result:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Doctor not found")
        return serialize_doc(result)
