from __future__ import annotations

import uuid
from datetime import datetime
from enum import StrEnum
from typing import Any

from sqlalchemy import CheckConstraint, ForeignKey, String, Text
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import Mapped, mapped_column

from obravision.database.base import Base, CreatedAtMixin, IdMixin, UpdatedAtMixin, enum_column


class ReportStatus(StrEnum):
    DRAFT = "DRAFT"
    APPROVED = "APPROVED"


class ItemSource(StrEnum):
    AI = "AI"
    HUMAN = "HUMAN"


class Severity(StrEnum):
    """Set only by the supervisor."""

    CRITICAL = "CRITICAL"
    WARNING = "WARNING"


class Report(IdMixin, CreatedAtMixin, UpdatedAtMixin, Base):
    __tablename__ = "report"

    inspection_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("inspection.id", ondelete="CASCADE"), unique=True
    )
    title: Mapped[str] = mapped_column(String(200))
    summary: Mapped[str] = mapped_column(Text)
    supervisor_notes: Mapped[str | None] = mapped_column(Text)
    status: Mapped[ReportStatus] = mapped_column(
        enum_column(ReportStatus, "status"), default=ReportStatus.DRAFT
    )
    version: Mapped[int] = mapped_column()
    ai_draft: Mapped[dict[str, Any] | None] = mapped_column(JSONB)
    ai_provider: Mapped[str | None] = mapped_column(String(64))
    prompt_version: Mapped[str | None] = mapped_column(String(32))
    approved_at: Mapped[datetime | None]

    # Rejects concurrent edits made on an outdated version.
    __mapper_args__ = {"version_id_col": version}
    __table_args__ = (
        CheckConstraint("(status = 'APPROVED') = (approved_at IS NOT NULL)", name="approved_at_set"),
    )


class ReportItem(IdMixin, CreatedAtMixin, UpdatedAtMixin, Base):
    __tablename__ = "report_item"

    report_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("report.id", ondelete="CASCADE"), index=True)
    incident_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("incident.id", ondelete="SET NULL"), index=True
    )
    position: Mapped[int]
    description: Mapped[str] = mapped_column(Text)
    recommendation: Mapped[str | None] = mapped_column(Text)
    severity: Mapped[Severity | None] = mapped_column(enum_column(Severity, "severity"))
    source: Mapped[ItemSource] = mapped_column(enum_column(ItemSource, "source"))
