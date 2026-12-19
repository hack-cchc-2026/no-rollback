from __future__ import annotations

import logging
import uuid

from sqlalchemy import func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from obravision.integrations.storage.local import LocalStorage, evidence_key
from obravision.modules.incidents.models import Incident, IncidentMedia
from obravision.modules.incidents.schemas import IncidentEventIn
from obravision.modules.inspections.models import Inspection
from obravision.modules.media.models import Media, MediaSource, MediaStatus, MediaType

log = logging.getLogger(__name__)


class UnknownInspection(LookupError):
    pass


def record_event(session: Session, storage: LocalStorage, event: IncidentEventIn) -> None:
    """Idempotent, and tolerates ENDED arriving without its DETECTED."""
    inspection_id = _inspection_id(session, event.session_id)
    incident_id = _save_incident(session, inspection_id, event)
    for evidence_id in event.evidence_ids:
        media_id = _save_photo(session, storage, inspection_id, event, evidence_id)
        link = insert(IncidentMedia).values(incident_id=incident_id, media_id=media_id)
        session.execute(link.on_conflict_do_nothing())
    session.commit()


def _inspection_id(session: Session, session_id: str) -> uuid.UUID:
    try:
        inspection_id = uuid.UUID(session_id)
    except ValueError:
        raise UnknownInspection("Inspection not found") from None
    if session.scalar(select(Inspection.id).where(Inspection.id == inspection_id)) is None:
        raise UnknownInspection("Inspection not found")
    return inspection_id


def _save_incident(session: Session, inspection_id: uuid.UUID, event: IncidentEventIn) -> uuid.UUID:
    ended = event.event_type == "INCIDENT_ENDED"
    statement = insert(Incident).values(
        inspection_id=inspection_id,
        type_code=event.incident.type,
        event_id=event.event_id,
        track_id=event.track_id,
        started_ms=max(0, event.elapsed_ms - event.incident.duration_ms),
        ended_ms=event.elapsed_ms if ended else None,
        confidence=event.incident.confidence,
    )
    if ended:
        statement = statement.on_conflict_do_update(
            index_elements=[Incident.event_id],
            set_={
                "ended_ms": func.greatest(Incident.started_ms, statement.excluded.ended_ms),
                "confidence": func.greatest(Incident.confidence, statement.excluded.confidence),
                "updated_at": func.now(),
            },
        )
    else:
        statement = statement.on_conflict_do_nothing(index_elements=[Incident.event_id])
    session.execute(statement)
    return session.scalars(select(Incident.id).where(Incident.event_id == event.event_id)).one()


def _save_photo(
    session: Session, storage: LocalStorage, inspection_id: uuid.UUID, event: IncidentEventIn, evidence_id: str
) -> uuid.UUID:
    """Register the path only; the file stays on disk."""
    key = evidence_key(event.session_id, evidence_id)
    path = storage.path(key)
    size = path.stat().st_size if path.is_file() else None
    if size is None:
        log.warning("Evidence file is missing: %s", key)
    statement = insert(Media).values(
        inspection_id=inspection_id,
        type=MediaType.PHOTO,
        source=MediaSource.VISION,
        status=MediaStatus.FAILED if size is None else MediaStatus.READY,
        storage_key=key,
        content_type="image/jpeg",
        size_bytes=size,
        captured_ms=event.elapsed_ms,
    )
    session.execute(statement.on_conflict_do_nothing(index_elements=[Media.storage_key]))
    return session.scalars(select(Media.id).where(Media.storage_key == key)).one()
