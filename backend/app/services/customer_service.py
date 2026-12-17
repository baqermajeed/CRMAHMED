import uuid
from datetime import datetime
from pathlib import Path

import aiofiles
from bson import ObjectId
from fastapi import HTTPException, UploadFile, status
from motor.motor_asyncio import AsyncIOMotorDatabase

from app.config import get_settings
from app.models.collections import Collections
from app.schemas.customer import CustomerCreate, CustomerUpdate
from app.services.user_service import UserService
from app.utils.enums import (
    CustomerGender,
    CustomerStatus,
    HowKnewCenter,
    PatientActivityStatus,
    ReservationStatus,
)
from app.utils.helpers import oid, serialize_doc, serialize_docs, utcnow
from app.utils.sequences import next_patient_number

ALLOWED_CONTENT_TYPES = {
    "image/jpeg",
    "image/jpg",
    "image/png",
    "image/webp",
    "image/gif",
    "image/heic",
    "image/heif",
    "application/pdf",
    "application/octet-stream",
}

_EXT_CONTENT_TYPES = {
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".png": "image/png",
    ".webp": "image/webp",
    ".gif": "image/gif",
    ".heic": "image/heic",
    ".heif": "image/heif",
    ".pdf": "application/pdf",
}


class CustomerService:
    def __init__(self, db: AsyncIOMotorDatabase):
        self.db = db
        self.col = db[Collections.CUSTOMERS]
        self.sales_notes = db[Collections.CUSTOMER_SALES_NOTES]
        self.users = UserService(db)

    async def _enrich(self, docs: list[dict]) -> list[dict]:
        ids: set[str] = set()
        for d in docs:
            if d.get("sales_employee_id"):
                ids.add(d["sales_employee_id"])
            if d.get("call_center_id"):
                ids.add(d["call_center_id"])
        profiles = await self.users.profile_map(list(ids))
        missing_status_ids = [d.get("id") for d in docs if not d.get("status") and d.get("id")]
        inferred_status = await self._infer_status_map(missing_status_ids)
        for d in docs:
            sales = profiles.get(d.get("sales_employee_id") or "", {})
            call = profiles.get(d.get("call_center_id") or "", {})
            d["sales_employee_name"] = sales.get("full_name")
            d["sales_employee_avatar_url"] = sales.get("avatar_url")
            d["call_center_name"] = call.get("full_name")
            d["call_center_avatar_url"] = call.get("avatar_url")
            inferred = inferred_status.get(d.get("id") or "")
            # Deal ownership is definitive: any customer with a deal must be exposed as buyer.
            if inferred == CustomerStatus.BUYER.value:
                d["status"] = CustomerStatus.BUYER.value
            elif not d.get("status") and inferred:
                d["status"] = inferred
            d.setdefault("documents", [])
            self._normalize_patient_fields(d)
        return docs

    @staticmethod
    def _normalize_patient_fields(d: dict) -> None:
        if not d.get("patient_status"):
            d["patient_status"] = PatientActivityStatus.INACTIVE.value

        doctors = d.get("referred_doctors")
        if not isinstance(doctors, list):
            doctors = []

        cleaned: list[dict] = []
        for item in doctors:
            if not isinstance(item, dict):
                continue
            doc_id = str(item.get("id") or "").strip()
            name = str(item.get("name") or "").strip()
            if not doc_id or not name:
                continue
            cleaned.append(
                {
                    "id": doc_id,
                    "name": name,
                    "specialty": item.get("specialty"),
                    "avatar_url": item.get("avatar_url"),
                    "referred_at": item.get("referred_at"),
                }
            )

        if not cleaned and d.get("doctor_id") and d.get("doctor_name"):
            cleaned = [
                {
                    "id": str(d["doctor_id"]),
                    "name": str(d["doctor_name"]),
                    "specialty": None,
                    "avatar_url": None,
                    "referred_at": None,
                }
            ]

        d["referred_doctors"] = cleaned[:2]
        if cleaned:
            d["doctor_id"] = cleaned[0]["id"]
            d["doctor_name"] = cleaned[0]["name"]
        else:
            d.setdefault("doctor_id", None)
            d.setdefault("doctor_name", None)

    @staticmethod
    def _serialize_referred_doctors(
        raw: list | None,
        previous: list | None = None,
    ) -> list[dict]:
        if not raw:
            return []
        previous_dates = {
            str(p.get("id")): p.get("referred_at")
            for p in (previous or [])
            if isinstance(p, dict) and p.get("id")
        }
        now = utcnow()
        if len(raw) > 2:
            raise HTTPException(
                status_code=400,
                detail="لا يمكن تحويل المريض لأكثر من طبيبين",
            )
        out: list[dict] = []
        seen: set[str] = set()
        for item in raw:
            payload = item.model_dump() if hasattr(item, "model_dump") else dict(item)
            doc_id = str(payload.get("id") or "").strip()
            name = str(payload.get("name") or "").strip()
            if not doc_id or not name:
                continue
            if doc_id in seen:
                continue
            seen.add(doc_id)
            out.append(
                {
                    "id": doc_id,
                    "name": name,
                    "specialty": payload.get("specialty"),
                    "avatar_url": payload.get("avatar_url"),
                    "referred_at": previous_dates.get(doc_id) or now,
                }
            )
        if len(out) > 2:
            raise HTTPException(
                status_code=400,
                detail="لا يمكن تحويل المريض لأكثر من طبيبين",
            )
        return out

    async def _infer_status_map(self, customer_ids: list[str]) -> dict[str, str]:
        if not customer_ids:
            return {}
        customer_refs: list[str | ObjectId] = list(customer_ids)
        for cid in customer_ids:
            if ObjectId.is_valid(cid):
                customer_refs.append(oid(cid, "customer"))

        deals = self.db[Collections.DEALS]
        reservations = self.db[Collections.RESERVATIONS]
        visits = self.db[Collections.VISITS]

        deal_rows = await deals.aggregate(
            [
                {"$match": {"customer_id": {"$in": customer_refs}}},
                {"$group": {"_id": "$customer_id"}},
            ]
        ).to_list(None)
        deal_ids = {str(r["_id"]) for r in deal_rows if r.get("_id")}

        active_res_rows = await reservations.aggregate(
            [
                {
                    "$match": {
                        "customer_id": {"$in": customer_refs},
                        "status": ReservationStatus.ACTIVE.value,
                    }
                },
                {"$group": {"_id": "$customer_id"}},
            ]
        ).to_list(None)
        reservation_ids = {str(r["_id"]) for r in active_res_rows if r.get("_id")}

        visit_rows = await visits.aggregate(
            [
                {"$match": {"customer_id": {"$in": customer_refs}}},
                {"$group": {"_id": "$customer_id"}},
            ]
        ).to_list(None)
        visit_ids = {str(r["_id"]) for r in visit_rows if r.get("_id")}

        inferred: dict[str, str] = {}
        for cid in customer_ids:
            if cid in deal_ids:
                inferred[cid] = CustomerStatus.BUYER.value
            elif cid in reservation_ids:
                inferred[cid] = CustomerStatus.RESERVATION.value
            elif cid in visit_ids:
                inferred[cid] = CustomerStatus.INTERESTED.value
            else:
                inferred[cid] = CustomerStatus.POTENTIAL.value
        return inferred

    async def _backfill_missing_statuses(self) -> None:
        missing_query = {"$or": [{"status": {"$exists": False}}, {"status": None}]}
        missing_docs = await self.col.find(missing_query, {"_id": 1}).to_list(50000)
        if not missing_docs:
            return

        id_by_str: dict[str, ObjectId] = {}
        customer_ids: list[str] = []
        for doc in missing_docs:
            oid_value = doc.get("_id")
            if isinstance(oid_value, ObjectId):
                sid = str(oid_value)
                id_by_str[sid] = oid_value
                customer_ids.append(sid)
        if not customer_ids:
            return

        inferred = await self._infer_status_map(customer_ids)
        groups: dict[str, list[ObjectId]] = {}
        for sid, status_value in inferred.items():
            oid_value = id_by_str.get(sid)
            if oid_value is None:
                continue
            groups.setdefault(status_value, []).append(oid_value)

        if not groups:
            return

        now = utcnow()
        for status_value, id_list in groups.items():
            await self.col.update_many(
                {"_id": {"$in": id_list}, "$or": [{"status": {"$exists": False}}, {"status": None}]},
                {"$set": {"status": status_value, "updated_at": now}},
            )

    async def get(self, customer_id: str) -> dict:
        doc = await self.col.find_one({"_id": oid(customer_id, "customer")})
        if not doc:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Customer not found")
        out = serialize_doc(doc)
        return (await self._enrich([out]))[0]

    async def list_customers(
        self,
        *,
        sales_employee_id: str | None = None,
        search: str | None = None,
        status: str | None = None,
        from_date: str | None = None,
        to_date: str | None = None,
        sort_dir: str = "desc",
        page: int = 1,
        page_size: int = 50,
    ) -> tuple[list[dict], int]:
        # Ensure status filter works for legacy rows where status was not persisted.
        if status:
            await self._backfill_missing_statuses()

        query: dict = {}
        if sales_employee_id:
            query["sales_employee_id"] = sales_employee_id
        if search:
            query["$or"] = [
                {"name": {"$regex": search, "$options": "i"}},
                {"phone": {"$regex": search, "$options": "i"}},
            ]
        if status:
            query["status"] = status

        date_query: dict = {}
        if from_date:
            parsed = self._parse_iso_datetime(from_date)
            if parsed:
                date_query["$gte"] = parsed
        if to_date:
            parsed = self._parse_iso_datetime(to_date)
            if parsed:
                date_query["$lte"] = parsed
        if date_query:
            query["created_at"] = date_query

        total = await self.col.count_documents(query)
        skip = (page - 1) * page_size
        sort_value = -1 if sort_dir != "asc" else 1
        cursor = self.col.find(query).sort("created_at", sort_value).skip(skip).limit(page_size)
        docs = serialize_docs(await cursor.to_list(page_size))
        return await self._enrich(docs), total

    @staticmethod
    def _parse_iso_datetime(raw: str) -> datetime | None:
        try:
            return datetime.fromisoformat(raw.replace("Z", "+00:00"))
        except ValueError:
            return None

    async def get_by_phone(self, phone: str) -> dict | None:
        cleaned = phone.strip()
        doc = await self.col.find_one({"phone": cleaned})
        if not doc:
            return None
        out = serialize_doc(doc)
        return (await self._enrich([out]))[0]

    async def create(self, data: CustomerCreate) -> dict:
        if data.sales_employee_id:
            sales = await self.users.get_by_id(data.sales_employee_id)
            if not sales or sales["role"] != "sales":
                raise HTTPException(status_code=400, detail="Invalid sales employee")

        phone = data.phone.strip()
        existing = await self.col.find_one({"phone": phone})
        if existing:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="رقم الهاتف مستخدم لمريض آخر",
            )

        now = utcnow()
        gender = data.gender or CustomerGender.MALE
        status = data.status or CustomerStatus.POTENTIAL
        how_knew = data.how_knew.value if data.how_knew else None
        referred = self._serialize_referred_doctors(data.referred_doctors)
        if not referred and data.doctor_id and data.doctor_name:
            referred = [
                {
                    "id": data.doctor_id,
                    "name": data.doctor_name,
                    "specialty": None,
                    "avatar_url": None,
                    "referred_at": utcnow(),
                }
            ]
        patient_status = data.patient_status or PatientActivityStatus.INACTIVE
        patient_number = await next_patient_number(self.db)

        doc = {
            "patient_number": patient_number,
            "name": data.name.strip(),
            "phone": phone,
            "email": data.email.strip() if data.email else None,
            "profession": data.profession,
            "address": data.address,
            "governorate": data.governorate,
            "age": data.age,
            "gender": gender.value if isinstance(gender, CustomerGender) else gender,
            "doctor_id": referred[0]["id"] if referred else data.doctor_id,
            "doctor_name": referred[0]["name"] if referred else data.doctor_name,
            "referred_doctors": referred,
            "patient_status": (
                patient_status.value
                if isinstance(patient_status, PatientActivityStatus)
                else patient_status
            ),
            "how_knew": how_knew,
            "referral_buyer_name": data.referral_buyer_name,
            "sales_employee_id": data.sales_employee_id,
            "notes": data.notes,
            "status": status.value if isinstance(status, CustomerStatus) else status,
            "call_center_id": None,
            "booking_id": None,
            "documents": [],
            "created_at": now,
            "updated_at": None,
        }
        try:
            result = await self.col.insert_one(doc)
        except Exception as exc:
            if "duplicate key" in str(exc).lower() or "E11000" in str(exc):
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail="رقم الهاتف مستخدم لمريض آخر",
                ) from exc
            raise
        return await self.get(str(result.inserted_id))

    async def update(self, customer_id: str, data: CustomerUpdate) -> dict:
        current = await self.get(customer_id)
        updates = {k: v for k, v in data.model_dump(exclude_unset=True).items() if v is not None}

        if "phone" in updates:
            phone = str(updates["phone"]).strip()
            other = await self.col.find_one(
                {"phone": phone, "_id": {"$ne": oid(customer_id, "customer")}}
            )
            if other:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail="رقم الهاتف مستخدم لمريض آخر",
                )
            updates["phone"] = phone

        if "how_knew" in updates:
            value = updates["how_knew"]
            updates["how_knew"] = value.value if isinstance(value, HowKnewCenter) else value
            if updates["how_knew"] == HowKnewCenter.BUYER_REFERRAL.value and not updates.get(
                "referral_buyer_name"
            ):
                # allow existing referral name on partial updates
                pass

        if "gender" in updates:
            value = updates["gender"]
            updates["gender"] = value.value if isinstance(value, CustomerGender) else value

        if "status" in updates:
            value = updates["status"]
            updates["status"] = value.value if isinstance(value, CustomerStatus) else value

        if "patient_status" in updates:
            value = updates["patient_status"]
            updates["patient_status"] = (
                value.value if isinstance(value, PatientActivityStatus) else value
            )

        if "referred_doctors" in updates:
            referred = self._serialize_referred_doctors(
                updates["referred_doctors"],
                previous=current.get("referred_doctors"),
            )
            updates["referred_doctors"] = referred
            updates["doctor_id"] = referred[0]["id"] if referred else None
            updates["doctor_name"] = referred[0]["name"] if referred else None

        if "sales_employee_id" in updates:
            sales = await self.users.get_by_id(updates["sales_employee_id"])
            if not sales or sales["role"] != "sales":
                raise HTTPException(status_code=400, detail="Invalid sales employee")

        if updates:
            updates["updated_at"] = utcnow()
            await self.col.update_one({"_id": oid(customer_id, "customer")}, {"$set": updates})
        return await self.get(customer_id)

    async def upload_document(
        self,
        customer_id: str,
        file: UploadFile,
        uploader_id: str,
        notes: str | None = None,
    ) -> dict:
        await self.get(customer_id)

        settings = get_settings()
        upload_root = Path(settings.upload_dir) / "customers" / customer_id
        upload_root.mkdir(parents=True, exist_ok=True)

        ext = Path(file.filename or "file.bin").suffix.lower() or ".bin"
        raw_type = (file.content_type or "").split(";")[0].strip().lower()
        content_type = raw_type or _EXT_CONTENT_TYPES.get(ext, "")
        if content_type == "application/octet-stream":
            content_type = _EXT_CONTENT_TYPES.get(ext, content_type)
        if content_type == "image/jpg":
            content_type = "image/jpeg"

        allowed = content_type in ALLOWED_CONTENT_TYPES or ext in _EXT_CONTENT_TYPES
        if not allowed:
            raise HTTPException(
                status_code=400,
                detail=f"File type not allowed ({raw_type or ext})",
            )
        if not content_type or content_type == "application/octet-stream":
            content_type = _EXT_CONTENT_TYPES.get(ext, "application/octet-stream")

        stored_name = f"{uuid.uuid4().hex}{ext}"
        dest = upload_root / stored_name

        size = 0
        max_bytes = settings.max_upload_size_mb * 1024 * 1024
        async with aiofiles.open(dest, "wb") as out:
            while chunk := await file.read(1024 * 1024):
                size += len(chunk)
                if size > max_bytes:
                    await out.close()
                    dest.unlink(missing_ok=True)
                    raise HTTPException(status_code=400, detail="File too large")
                await out.write(chunk)

        clean_notes = (notes or "").strip() or None
        if clean_notes and len(clean_notes) > 300:
            clean_notes = clean_notes[:300]

        doc_meta = {
            "id": uuid.uuid4().hex,
            "filename": stored_name,
            "original_name": file.filename or stored_name,
            "content_type": content_type,
            "url": f"/uploads/customers/{customer_id}/{stored_name}",
            "uploaded_at": utcnow(),
            "uploaded_by": uploader_id,
            "notes": clean_notes,
        }
        await self.col.update_one(
            {"_id": oid(customer_id, "customer")},
            {"$push": {"documents": doc_meta}, "$set": {"updated_at": utcnow()}},
        )
        refreshed = await self.get(customer_id)
        return next(d for d in refreshed["documents"] if d["id"] == doc_meta["id"])

    async def delete_document(self, customer_id: str, document_id: str) -> dict:
        customer = await self.get(customer_id)
        target = next((d for d in customer.get("documents", []) if d["id"] == document_id), None)
        if not target:
            raise HTTPException(status_code=404, detail="Document not found")

        settings = get_settings()
        path = Path(settings.upload_dir) / "customers" / customer_id / target["filename"]
        path.unlink(missing_ok=True)

        await self.col.update_one(
            {"_id": oid(customer_id, "customer")},
            {"$pull": {"documents": {"id": document_id}}, "$set": {"updated_at": utcnow()}},
        )
        return await self.get(customer_id)

    async def list_sales_notes(self, customer_id: str, sales_user_id: str) -> list[dict]:
        customer = await self.get(customer_id)
        if str(customer.get("sales_employee_id") or "") != sales_user_id:
            raise HTTPException(status_code=403, detail="Not your customer")

        cursor = self.sales_notes.find(
            {"customer_id": customer_id, "sales_employee_id": sales_user_id}
        ).sort("created_at", -1)
        docs = serialize_docs(await cursor.to_list(1000))
        profile_map = await self.users.profile_map([sales_user_id])
        profile = profile_map.get(sales_user_id, {})
        for doc in docs:
            doc["sales_employee_name"] = profile.get("full_name")
            doc["sales_employee_avatar_url"] = profile.get("avatar_url")
        return docs

    async def add_sales_note(self, customer_id: str, sales_user_id: str, note: str) -> dict:
        customer = await self.get(customer_id)
        if str(customer.get("sales_employee_id") or "") != sales_user_id:
            raise HTTPException(status_code=403, detail="Not your customer")

        clean_note = note.strip()
        if not clean_note:
            raise HTTPException(status_code=400, detail="Note cannot be empty")
        if len(clean_note) > 1000:
            clean_note = clean_note[:1000]

        payload = {
            "customer_id": customer_id,
            "sales_employee_id": sales_user_id,
            "note": clean_note,
            "created_at": utcnow(),
        }
        result = await self.sales_notes.insert_one(payload)
        payload["_id"] = result.inserted_id
        out = serialize_doc(payload)
        profile_map = await self.users.profile_map([sales_user_id])
        profile = profile_map.get(sales_user_id, {})
        out["sales_employee_name"] = profile.get("full_name")
        out["sales_employee_avatar_url"] = profile.get("avatar_url")
        return out
