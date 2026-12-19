from __future__ import annotations

import logging
import uuid
from collections.abc import Sequence
from datetime import datetime, timezone
from pathlib import Path

from sqlalchemy import Row, Select, case, func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from obravision.integrations.storage.local import LocalStorage, evidence_key
from obravision.modules.incidents.models import Incident, IncidentMedia, IncidentType, ReviewStatus
from obravision.modules.incidents.schemas import IncidentEventIn
from obravision.modules.inspections.models import Inspection
from obravision.modules.media.models import Media, MediaSource, MediaStatus, MediaType
from obravision.modules.media.service import READY_PHOTO

log = logging.getLogger(__name__)


class NotFound(LookupError):
    pass


class UnknownInspection(NotFound):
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
                # A second item may be missing later. After the review the type stays as the supervisor saw it.
                "type_code": case(
                    (Incident.review_status == ReviewStatus.PENDING, statement.excluded.type_code),
                    else_=Incident.type_code,
                ),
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


def list_for_inspection(session: Session, inspection_id: uuid.UUID) -> Sequence[Row]:
    if session.get(Inspection, inspection_id) is None:
        raise UnknownInspection("Inspection not found")
    query = _details().where(Incident.inspection_id == inspection_id)
    return session.execute(query.order_by(Incident.started_ms, Incident.id)).all()


def review(session: Session, incident_id: uuid.UUID, status: ReviewStatus) -> Row:
    incident = session.get(Incident, incident_id, with_for_update=True)
    if incident is None:
        raise NotFound("Incident not found")
    if incident.review_status != status:
        incident.review_status = status
        incident.reviewed_at = None if status == ReviewStatus.PENDING else datetime.now(timezone.utc)
    session.commit()
    return session.execute(_details().where(Incident.id == incident_id)).one()


def photo_ids(session: Session, incident_ids: Sequence[uuid.UUID]) -> dict[uuid.UUID, list[uuid.UUID]]:
    query = (
        select(IncidentMedia.incident_id, Media.id)
        .join(Media, IncidentMedia.media_id == Media.id)
        .where(IncidentMedia.incident_id.in_(incident_ids), *READY_PHOTO)
        .order_by(Media.source != MediaSource.VISION, Media.captured_ms, Media.storage_key)
    )
    photos: dict[uuid.UUID, list[uuid.UUID]] = {}
    for incident_id, media_id in session.execute(query):
        photos.setdefault(incident_id, []).append(media_id)
    return photos


def photo_path(session: Session, storage: LocalStorage, media_id: uuid.UUID) -> Path:
    key = session.scalar(select(Media.storage_key).where(Media.id == media_id, *READY_PHOTO))
    if key is None or not (path := storage.path(key)).is_file():
        raise NotFound("Photo not found")
    return path


def _details() -> Select:
    return select(
        Incident.id,
        Incident.inspection_id,
        Incident.type_code.label("type"),
        IncidentType.name.label("type_name"),
        Incident.track_id,
        Incident.started_ms,
        Incident.ended_ms,
        Incident.confidence,
        Incident.review_status,
        Incident.reviewed_at,
    ).join(IncidentType, Incident.type_code == IncidentType.code)
