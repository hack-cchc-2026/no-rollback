from __future__ import annotations

import uuid
from datetime import datetime
from enum import StrEnum

from sqlalchemy import BigInteger, CheckConstraint, ForeignKey, Index, String, func, text
from sqlalchemy.orm import Mapped, mapped_column

from obravision.database.base import Base, CreatedAtMixin, IdMixin, UpdatedAtMixin, enum_column


class InspectionStatus(StrEnum):
    CREATED = "CREATED"
    STARTING = "STARTING"
    ACTIVE = "ACTIVE"
    DEGRADED = "DEGRADED"
    FINALIZING = "FINALIZING"
    FINISHED = "FINISHED"
    PARTIAL = "PARTIAL"
    FAILED = "FAILED"


class PpeType(StrEnum):
    HELMET = "HELMET"
    VEST = "VEST"


class Project(IdMixin, CreatedAtMixin, Base):
    __tablename__ = "project"

    name: Mapped[str] = mapped_column(String(160))

    __table_args__ = (Index("uq_project_name", func.lower(text("name")), unique=True),)


class Sector(IdMixin, CreatedAtMixin, Base):
    __tablename__ = "sector"

    project_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("project.id"))
    name: Mapped[str] = mapped_column(String(160))

    __table_args__ = (Index("uq_sector_project_name", "project_id", func.lower(text("name")), unique=True),)


class Supervisor(IdMixin, CreatedAtMixin, Base):
    __tablename__ = "supervisor"

    full_name: Mapped[str] = mapped_column(String(160))


class Inspection(IdMixin, CreatedAtMixin, UpdatedAtMixin, Base):
    __tablename__ = "inspection"

    kit_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("hardware_kit.id"), index=True)
    sector_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("sector.id"), index=True)
    supervisor_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("supervisor.id"), index=True)
    status: Mapped[InspectionStatus] = mapped_column(
        enum_column(InspectionStatus, "status"), default=InspectionStatus.CREATED
    )
    started_at: Mapped[datetime | None] = mapped_column(index=True)
    ended_at: Mapped[datetime | None]

    __table_args__ = (
        CheckConstraint("ended_at >= started_at", name="ended_after_start"),
        Index(
            "uq_inspection_active_kit",
            "kit_id",
            unique=True,
            postgresql_where=text("status IN ('STARTING', 'ACTIVE', 'DEGRADED', 'FINALIZING')"),
        ),
    )


class InspectionPpeMetric(CreatedAtMixin, Base):
    """Observed person-time per PPE item, the denominator for compliance rates."""

    __tablename__ = "inspection_ppe_metric"

    inspection_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("inspection.id", ondelete="CASCADE"), primary_key=True
    )
    ppe_type: Mapped[PpeType] = mapped_column(enum_column(PpeType, "ppe_type"), primary_key=True)
    present_ms: Mapped[int] = mapped_column(BigInteger)
    absent_ms: Mapped[int] = mapped_column(BigInteger)
    unknown_ms: Mapped[int] = mapped_column(BigInteger)

    __table_args__ = (
        CheckConstraint("present_ms >= 0 AND absent_ms >= 0 AND unknown_ms >= 0", name="non_negative"),
    )
