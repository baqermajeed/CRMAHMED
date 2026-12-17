from motor.motor_asyncio import AsyncIOMotorDatabase
from pymongo import ReturnDocument

from app.models.collections import Collections


async def next_sequence(db: AsyncIOMotorDatabase, name: str) -> int:
    doc = await db[Collections.COUNTERS].find_one_and_update(
        {"_id": name},
        {"$inc": {"seq": 1}},
        upsert=True,
        return_document=ReturnDocument.AFTER,
    )
    return int(doc["seq"])


async def next_patient_number(db: AsyncIOMotorDatabase) -> int:
    return await next_sequence(db, "patient_number")


async def ensure_patient_numbers(db: AsyncIOMotorDatabase) -> None:
    """Backfill sequential patient_number for existing patients and sync counter."""
    customers = db[Collections.CUSTOMERS]
    counters = db[Collections.COUNTERS]

    missing = (
        await customers.find(
            {"$or": [{"patient_number": {"$exists": False}}, {"patient_number": None}]}
        )
        .sort([("created_at", 1), ("_id", 1)])
        .to_list(length=None)
    )

    if missing:
        top = (
            await customers.find({"patient_number": {"$type": ["int", "long"]}})
            .sort("patient_number", -1)
            .limit(1)
            .to_list(length=1)
        )
        next_n = int(top[0]["patient_number"]) + 1 if top else 1
        for doc in missing:
            await customers.update_one(
                {"_id": doc["_id"]},
                {"$set": {"patient_number": next_n}},
            )
            next_n += 1

    top = (
        await customers.find({"patient_number": {"$type": ["int", "long"]}})
        .sort("patient_number", -1)
        .limit(1)
        .to_list(length=1)
    )
    current_max = int(top[0]["patient_number"]) if top else 0
    await counters.update_one(
        {"_id": "patient_number"},
        {"$set": {"seq": current_max}},
        upsert=True,
    )
