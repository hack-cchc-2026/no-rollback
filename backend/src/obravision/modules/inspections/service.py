from __future__ import annotations

import logging
import uuid
from collections.abc import Sequence
from datetime import datetime, timezone

from sqlalchemy import Row, Select, func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from obravision.integrations.storage.local import LocalStorage
from obravision.integrations.vision_client.client import VisionClient, VisionError, VisionOffline
from obravision.modules.devices.models import HardwareKit
from obravision.modules.inspections.models import (
    Inspection,
    InspectionStatus,
    Project,
    Sector,
    Supervisor,
)
from obravision.modules.inspections.schemas import InspectionCreate
from obravision.modules.media.models import Media
from obravision.modules.media.service import READY_RECORDING, register_recording

log = logging.getLogger(__name__)

RUNNING = (InspectionStatus.ACTIVE, InspectionStatus.DEGRADED)
CLOSED = (InspectionStatus.FINISHED, InspectionStatus.PARTIAL)
STARTABLE = (InspectionStatus.CREATED, InspectionStatus.FAILED)


class NotFound(LookupError):
    pass


class Conflict(RuntimeError):
    pass


def create(session: Session, data: InspectionCreate) -> uuid.UUID:
    kit_id = session.scalar(select(HardwareKit.id).where(HardwareKit.code == data.kit_id))
    if kit_id is None:
        raise NotFound("Kit not found")
    project_id = ensure_project(session, data.project)
    inspection = Inspection(
        kit_id=kit_id,
        sector_id=ensure_sector(session, project_id, data.sector),
        supervisor_id=ensure_supervisor(session, data.supervisor),
    )
    session.add(inspection)
    session.commit()
    return inspection.id


def start(
    session: Session, vision: VisionClient, inspection_id: uuid.UUID, source: str | None = None
) -> None:
    """The row lock is held during the call, so a repeated request waits for the first one."""
    inspection = _lock(session, inspection_id)
    if inspection.status in RUNNING:
        return
    if inspection.status not in STARTABLE:
        raise Conflict(f"Cannot start an inspection in status {inspection.status}")
    inspection.status = InspectionStatus.STARTING
    try:
        session.flush()
    except IntegrityError as exc:
        session.rollback()
        raise Conflict("The kit already has an active inspection") from exc
    try:
        vision.start(str(inspection_id), source)
    except VisionError:
        inspection.status = InspectionStatus.FAILED
        session.commit()
        raise
    inspection.status = InspectionStatus.ACTIVE
    inspection.started_at = _now()
    session.commit()


def stop(session: Session, vision: VisionClient, storage: LocalStorage, inspection_id: uuid.UUID) -> None:
    inspection = _lock(session, inspection_id)
    if inspection.status in CLOSED:
        return
    if inspection.status not in RUNNING:
        raise Conflict(f"Cannot stop an inspection in status {inspection.status}")
    try:
        complete = vision.stop(str(inspection_id))
    except VisionOffline:
        complete = False
    if not complete:
        log.warning("Inspection %s was not running in the Vision Worker", inspection_id)
    inspection.status = InspectionStatus.FINISHED if complete else InspectionStatus.PARTIAL
    inspection.ended_at = _now()
    register_recording(session, storage, inspection_id)
    session.commit()


def get(session: Session, inspection_id: uuid.UUID) -> Row:
    row = session.execute(_details().where(Inspection.id == inspection_id)).one_or_none()
    if row is None:
        raise NotFound("Inspection not found")
    return row


def elapsed_ms(inspection: Row) -> int | None:
    """Time on the video clock, or None when the inspection is not running."""
    if inspection.status not in RUNNING or inspection.started_at is None:
        return None
    return max(0, round((_now() - inspection.started_at).total_seconds() * 1000))


def list_recent(session: Session, limit: int, offset: int) -> Sequence[Row]:
    query = _details().order_by(Inspection.created_at.desc(), Inspection.id)
    return session.execute(query.limit(limit).offset(offset)).all()


def _details() -> Select:
    return (
        select(
            Inspection.id,
            HardwareKit.code.label("kit_id"),
            Project.name.label("project"),
            Sector.name.label("sector"),
            Supervisor.full_name.label("supervisor"),
            Inspection.status,
            Inspection.created_at,
            Inspection.started_at,
            Inspection.ended_at,
            select(Media.id)
            .where(Media.inspection_id == Inspection.id, *READY_RECORDING)
            .exists()
            .label("has_video"),
        )
        .join(HardwareKit, Inspection.kit_id == HardwareKit.id)
        .join(Sector, Inspection.sector_id == Sector.id)
        .join(Project, Sector.project_id == Project.id)
        .join(Supervisor, Inspection.supervisor_id == Supervisor.id)
    )


def _lock(session: Session, inspection_id: uuid.UUID) -> Inspection:
    # A plain FOR UPDATE would block the incidents the Vision Worker stores while it is stopping.
    inspection = session.get(Inspection, inspection_id, with_for_update={"key_share": True})
    if inspection is None:
        raise NotFound("Inspection not found")
    return inspection


def ensure_project(session: Session, name: str) -> uuid.UUID:
    session.execute(insert(Project).values(name=name).on_conflict_do_nothing())
    return session.scalars(select(Project.id).where(func.lower(Project.name) == func.lower(name))).one()


def ensure_sector(session: Session, project_id: uuid.UUID, name: str) -> uuid.UUID:
    session.execute(insert(Sector).values(project_id=project_id, name=name).on_conflict_do_nothing())
    return session.scalars(
        select(Sector.id).where(Sector.project_id == project_id, func.lower(Sector.name) == func.lower(name))
    ).one()


def ensure_supervisor(session: Session, name: str) -> uuid.UUID:
    query = select(Supervisor.id).where(func.lower(Supervisor.full_name) == func.lower(name))
    found = session.scalar(query.order_by(Supervisor.created_at).limit(1))
    if found is not None:
        return found
    supervisor = Supervisor(full_name=name)
    session.add(supervisor)
    session.flush()
    return supervisor.id


def _now() -> datetime:
    return datetime.now(timezone.utc)
