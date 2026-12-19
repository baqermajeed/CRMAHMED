from datetime import datetime
from typing import Any, Generic, TypeVar

from pydantic import BaseModel, ConfigDict, Field, model_serializer

from app.utils.helpers import ensure_utc_json


class ORMModel(BaseModel):
    model_config = ConfigDict(from_attributes=True, populate_by_name=True)

    @model_serializer(mode="wrap", when_used="json")
    def _serialize_utc_datetimes(self, handler) -> dict[str, Any]:
        return ensure_utc_json(handler(self))


T = TypeVar("T")


class MessageOut(ORMModel):
    message: str


class Paginated(ORMModel, Generic[T]):
    items: list[T]
    total: int
    page: int = Field(ge=1)
    page_size: int = Field(ge=1, le=100)
    pages: int


class TimestampMixin(ORMModel):
    created_at: datetime
    updated_at: datetime | None = None
