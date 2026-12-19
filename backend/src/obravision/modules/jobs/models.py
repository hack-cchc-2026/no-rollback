from __future__ import annotations

import uuid
from datetime import datetime
from enum import StrEnum

from sqlalchemy import CheckConstraint, ForeignKey, Index, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from obravision.database.base import Base, CreatedAtMixin, IdMixin, UpdatedAtMixin, enum_column


class JobType(StrEnum):
    TRANSCRIBE_AUDIO = "TRANSCRIBE_AUDIO"
    GENERATE_REPORT = "GENERATE_REPORT"


class JobStatus(StrEnum):
    PENDING = "PENDING"
    RUNNING = "RUNNING"
    DONE = "DONE"
    FAILED = "FAILED"


class Job(IdMixin, CreatedAtMixin, UpdatedAtMixin, Base):
    __tablename__ = "job"

    type: Mapped[JobType] = mapped_column(enum_column(JobType, "type"))
    status: Mapped[JobStatus] = mapped_column(enum_column(JobStatus, "status"), default=JobStatus.PENDING)
    inspection_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("inspection.id", ondelete="CASCADE"), index=True
    )
    media_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("media.id", ondelete="CASCADE"), index=True
    )
    idempotency_key: Mapped[str] = mapped_column(String(128), unique=True)
    attempts: Mapped[int] = mapped_column(default=0)
    error: Mapped[str | None] = mapped_column(Text)
    started_at: Mapped[datetime | None]
    finished_at: Mapped[datetime | None]

    __table_args__ = (
        CheckConstraint(
            "(type = 'TRANSCRIBE_AUDIO' AND media_id IS NOT NULL AND inspection_id IS NULL)"
            " OR (type = 'GENERATE_REPORT' AND inspection_id IS NOT NULL AND media_id IS NULL)",
            name="single_target",
        ),
        Index("ix_job_status_created_at", "status", "created_at"),
    )
