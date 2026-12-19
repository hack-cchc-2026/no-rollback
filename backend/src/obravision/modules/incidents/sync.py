from __future__ import annotations

import logging
import uuid

from pydantic import ValidationError
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from obravision.integrations.storage.local import LocalStorage, events_key
from obravision.modules.incidents.models import Incident
from obravision.modules.incidents.schemas import IncidentEventIn, SyncOut
from obravision.modules.incidents.service import record_event
from obravision.modules.inspections import service as inspections
from obravision.modules.inspections.metrics import save_ppe_time
from obravision.modules.media.service import register_recording

log = logging.getLogger(__name__)


def recover(session: Session, storage: LocalStorage, inspection_id: uuid.UUID) -> SyncOut:
    """The Vision Worker logs every event on disk before sending it, so the log is complete."""
    inspection = inspections.get(session, inspection_id)
    before = _count(session, inspection_id)
    unreadable = 0
    for line in _lines(storage, inspection_id):
        try:
            event = IncidentEventIn.model_validate_json(line)
        except ValidationError:
            unreadable += 1
            continue
        if event.session_id != str(inspection_id):
            unreadable += 1
            continue
        record_event(session, storage, event)
    # While the inspection runs, its recording is still being written.
    if inspection.status in inspections.CLOSED:
        register_recording(session, storage, inspection_id)
        save_ppe_time(session, storage, inspection_id)
        session.commit()
    recovered = _count(session, inspection_id) - before
    if recovered or unreadable:
        log.warning("Inspection %s: %s incidents recovered, %s unreadable", inspection_id, recovered, unreadable)
    return SyncOut(recovered_incidents=recovered, unreadable_events=unreadable)


def recover_quietly(session: Session, storage: LocalStorage, inspection_id: uuid.UUID) -> None:
    """A failure here must not undo an inspection that already ended."""
    try:
        recover(session, storage, inspection_id)
    except Exception:
        session.rollback()
        log.exception("Could not synchronize inspection %s", inspection_id)


def _lines(storage: LocalStorage, inspection_id: uuid.UUID) -> list[bytes]:
    try:
        data = storage.path(events_key(str(inspection_id))).read_bytes()
    except FileNotFoundError:
        return []
    return [line for line in data.splitlines() if line.strip()]


def _count(session: Session, inspection_id: uuid.UUID) -> int:
    return session.scalar(select(func.count()).where(Incident.inspection_id == inspection_id))
