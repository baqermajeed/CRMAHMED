from datetime import datetime

from pydantic import Field, field_validator

from app.schemas.common import ORMModel
from app.utils.enums import TicketStatus
from app.utils.validators import (
    validate_iraq_phone,
    validate_optional_iraq_phone,
    validate_optional_person_name,
    validate_person_name,
)


class TicketCreate(ORMModel):
    customer_name: str = Field(min_length=2, max_length=120)
    problem: str = Field(min_length=2, max_length=2000)
    doctor_id: str | None = None
    doctor_name: str = Field(min_length=2, max_length=120)
    doctor_phone: str = Field(min_length=11, max_length=11)
    appointment_date: datetime

    @field_validator("customer_name", "doctor_name")
    @classmethod
    def _names(cls, v: str) -> str:
        return validate_person_name(v)

    @field_validator("doctor_phone")
    @classmethod
    def _phone(cls, v: str) -> str:
        return validate_iraq_phone(v)


class TicketUpdate(ORMModel):
    customer_name: str | None = Field(default=None, min_length=2, max_length=120)
    problem: str | None = Field(default=None, min_length=2, max_length=2000)
    doctor_id: str | None = None
    doctor_name: str | None = Field(default=None, min_length=2, max_length=120)
    doctor_phone: str | None = Field(default=None, min_length=11, max_length=11)
    appointment_date: datetime | None = None
    status: TicketStatus | None = None

    @field_validator("customer_name", "doctor_name")
    @classmethod
    def _names(cls, v: str | None) -> str | None:
        return validate_optional_person_name(v)

    @field_validator("doctor_phone")
    @classmethod
    def _phone(cls, v: str | None) -> str | None:
        return validate_optional_iraq_phone(v)


class TicketOut(ORMModel):
    id: str
    customer_name: str
    problem: str
    doctor_id: str | None = None
    doctor_name: str
    doctor_phone: str
    appointment_date: datetime
    status: TicketStatus
    call_center_id: str
    call_center_name: str | None = None
    whatsapp_sent_at: datetime | None = None
    created_at: datetime
    updated_at: datetime | None = None


class DoctorCreate(ORMModel):
    name: str = Field(min_length=2, max_length=120)
    phone: str = Field(min_length=11, max_length=11)
    specialty: str | None = Field(default=None, max_length=120)
    is_active: bool = True

    @field_validator("name")
    @classmethod
    def _name(cls, v: str) -> str:
        return validate_person_name(v)

    @field_validator("phone")
    @classmethod
    def _phone(cls, v: str) -> str:
        return validate_iraq_phone(v)

    @field_validator("specialty")
    @classmethod
    def _specialty(cls, v: str | None) -> str | None:
        if v is None:
            return None
        cleaned = v.strip()
        return cleaned or None


class DoctorUpdate(ORMModel):
    name: str | None = Field(default=None, min_length=2, max_length=120)
    phone: str | None = Field(default=None, min_length=11, max_length=11)
    specialty: str | None = Field(default=None, max_length=120)
    is_active: bool | None = None

    @field_validator("name")
    @classmethod
    def _name(cls, v: str | None) -> str | None:
        if v is None:
            return None
        return validate_person_name(v)

    @field_validator("phone")
    @classmethod
    def _phone(cls, v: str | None) -> str | None:
        if v is None:
            return None
        return validate_iraq_phone(v)

    @field_validator("specialty")
    @classmethod
    def _specialty(cls, v: str | None) -> str | None:
        if v is None:
            return None
        cleaned = v.strip()
        return cleaned or None


class DoctorOut(ORMModel):
    id: str
    name: str
    phone: str
    specialty: str | None = None
    is_active: bool = True
    created_at: datetime
    updated_at: datetime | None = None
