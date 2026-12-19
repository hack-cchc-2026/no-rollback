from __future__ import annotations

import uuid
from datetime import datetime
from enum import StrEnum

from sqlalchemy import ForeignKey, String
from sqlalchemy.orm import Mapped, mapped_column

from obravision.database.base import Base, CreatedAtMixin, IdMixin, UpdatedAtMixin, enum_column


class DeviceType(StrEnum):
    CAMERA = "CAMERA"
    SENSORS = "SENSORS"


class HardwareKit(IdMixin, CreatedAtMixin, Base):
    __tablename__ = "hardware_kit"

    code: Mapped[str] = mapped_column(String(64), unique=True)
    name: Mapped[str] = mapped_column(String(120))


class Device(IdMixin, CreatedAtMixin, UpdatedAtMixin, Base):
    __tablename__ = "device"

    kit_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("hardware_kit.id"), index=True)
    code: Mapped[str] = mapped_column(String(64), unique=True)
    type: Mapped[DeviceType] = mapped_column(enum_column(DeviceType, "type"))
    endpoint: Mapped[str | None] = mapped_column(String(255))
    last_seen_at: Mapped[datetime | None]
