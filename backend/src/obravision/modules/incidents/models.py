from __future__ import annotations

import uuid
from datetime import datetime
from enum import StrEnum

from sqlalchemy import CheckConstraint, ForeignKey, String
from sqlalchemy.orm import Mapped, mapped_column

from obravision.database.base import Base, CreatedAtMixin, IdMixin, UpdatedAtMixin, enum_column


class ReviewStatus(StrEnum):
    PENDING = "PENDING"
    CONFIRMED = "CONFIRMED"
    DISMISSED = "DISMISSED"


class IncidentType(CreatedAtMixin, Base):
    __tablename__ = "incident_type"

    code: Mapped[str] = mapped_column(String(64), primary_key=True)
    name: Mapped[str] = mapped_column(String(120))
    category: Mapped[str] = mapped_column(String(32))


class Incident(IdMixin, CreatedAtMixin, UpdatedAtMixin, Base):
    __tablename__ = "incident"

    inspection_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("inspection.id", ondelete="CASCADE"), index=True
    )
    type_code: Mapped[str] = mapped_column(ForeignKey("incident_type.code"), index=True)
    event_id: Mapped[str] = mapped_column(String(64), unique=True)
    track_id: Mapped[int | None]
    started_ms: Mapped[int]
    ended_ms: Mapped[int | None]
    confidence: Mapped[float]
    review_status: Mapped[ReviewStatus] = mapped_column(
        enum_column(ReviewStatus, "review_status"), default=ReviewStatus.PENDING
    )
    reviewed_at: Mapped[datetime | None]

    __table_args__ = (
        CheckConstraint("started_ms >= 0 AND ended_ms >= started_ms", name="valid_period"),
        CheckConstraint("confidence BETWEEN 0 AND 1", name="confidence_range"),
        CheckConstraint("(review_status = 'PENDING') = (reviewed_at IS NULL)", name="reviewed_at_set"),
    )


class IncidentMedia(CreatedAtMixin, Base):
    __tablename__ = "incident_media"

    incident_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("incident.id", ondelete="CASCADE"), primary_key=True
    )
    media_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("media.id", ondelete="CASCADE"), primary_key=True, index=True
    )
