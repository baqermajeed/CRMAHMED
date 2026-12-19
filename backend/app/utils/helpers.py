from datetime import datetime, timezone
import re

from bson import ObjectId
from fastapi import HTTPException, status

_ISO_NAIVE_RE = re.compile(
    r"^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}(?:\.\d+)?$"
)


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


def as_utc(value: datetime) -> datetime:
    """Treat naive Mongo datetimes as UTC and normalize aware values to UTC."""
    if value.tzinfo is None:
        return value.replace(tzinfo=timezone.utc)
    return value.astimezone(timezone.utc)


def ensure_utc_json(value):
    """Make datetime JSON values timezone-aware so clients convert them correctly."""
    if isinstance(value, datetime):
        return as_utc(value).isoformat().replace("+00:00", "Z")
    if isinstance(value, str) and _ISO_NAIVE_RE.match(value):
        return value.replace(" ", "T") + "Z"
    if isinstance(value, list):
        return [ensure_utc_json(item) for item in value]
    if isinstance(value, dict):
        return {key: ensure_utc_json(item) for key, item in value.items()}
    return value


def oid(value: str, field: str = "id") -> ObjectId:
    if not ObjectId.is_valid(value):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid {field}",
        )
    return ObjectId(value)


def _serialize_value(value):
    if isinstance(value, ObjectId):
        return str(value)
    if isinstance(value, datetime):
        return as_utc(value)
    if isinstance(value, list):
        return [_serialize_value(item) for item in value]
    if isinstance(value, dict):
        return serialize_doc(value)
    return value


def serialize_doc(doc: dict | None) -> dict | None:
    if doc is None:
        return None
    result = {**doc}
    if "_id" in result:
        result["id"] = str(result.pop("_id"))
    for key, value in list(result.items()):
        result[key] = _serialize_value(value)
    return result


def serialize_docs(docs: list[dict]) -> list[dict]:
    return [serialize_doc(doc) for doc in docs if doc is not None]
