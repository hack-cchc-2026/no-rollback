from __future__ import annotations

import uuid
from enum import StrEnum

from sqlalchemy import BigInteger, CheckConstraint, ForeignKey, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from obravision.database.base import Base, CreatedAtMixin, IdMixin, UpdatedAtMixin, enum_column


class MediaType(StrEnum):
    PHOTO = "PHOTO"
    VIDEO = "VIDEO"
    AUDIO = "AUDIO"


class MediaSource(StrEnum):
    VISION = "VISION"
    APP = "APP"


class MediaStatus(StrEnum):
    PENDING = "PENDING"
    READY = "READY"
    FAILED = "FAILED"


class Media(IdMixin, CreatedAtMixin, UpdatedAtMixin, Base):
    __tablename__ = "media"

    inspection_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("inspection.id", ondelete="CASCADE"), index=True
    )
    type: Mapped[MediaType] = mapped_column(enum_column(MediaType, "type"))
    source: Mapped[MediaSource] = mapped_column(enum_column(MediaSource, "source"))
    status: Mapped[MediaStatus] = mapped_column(
        enum_column(MediaStatus, "status"), default=MediaStatus.PENDING
    )
    storage_key: Mapped[str] = mapped_column(String(255), unique=True)
    content_type: Mapped[str] = mapped_column(String(100))
    size_bytes: Mapped[int | None] = mapped_column(BigInteger)
    captured_ms: Mapped[int | None]
    duration_ms: Mapped[int | None]

    __table_args__ = (
        CheckConstraint("size_bytes >= 0 AND captured_ms >= 0 AND duration_ms >= 0", name="non_negative"),
    )


class Transcription(IdMixin, CreatedAtMixin, Base):
    """Original machine output. Supervisor edits belong to the observation."""

    __tablename__ = "transcription"

    media_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("media.id", ondelete="CASCADE"), unique=True)
    text: Mapped[str] = mapped_column(Text)
    language: Mapped[str] = mapped_column(String(16))
    provider: Mapped[str] = mapped_column(String(64))
