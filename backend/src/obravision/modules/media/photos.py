from __future__ import annotations

import uuid
from collections.abc import Sequence

from sqlalchemy import select
from sqlalchemy.orm import Session

from obravision.integrations.storage.local import LocalStorage, photo_key
from obravision.integrations.vision_client.client import VisionClient
from obravision.modules.incidents.models import Incident, IncidentMedia
from obravision.modules.inspections import service as inspections
from obravision.modules.media.models import Media, MediaSource, MediaStatus, MediaType
from obravision.modules.media.service import READY_PHOTO


def add(
    session: Session,
    vision: VisionClient,
    storage: LocalStorage,
    inspection_id: uuid.UUID,
    data: bytes,
    incident_id: uuid.UUID | None,
) -> Media:
    """The original photo is never stored: without protection, nothing is saved."""
    inspection = inspections.get(session, inspection_id)
    if incident_id is not None:
        incident = session.get(Incident, incident_id)
        if incident is None or incident.inspection_id != inspection_id:
            raise inspections.NotFound("Incident not found")
    captured_ms = inspections.elapsed_ms(inspection)
    protected = vision.protect_photo(data)
    media_id = uuid.uuid4()
    media = Media(
        id=media_id,
        inspection_id=inspection_id,
        type=MediaType.PHOTO,
        source=MediaSource.APP,
        status=MediaStatus.READY,
        storage_key=photo_key(str(inspection_id), str(media_id)),
        content_type="image/jpeg",
        size_bytes=len(protected),
        captured_ms=captured_ms,
    )
    session.add(media)
    session.flush()
    if incident_id is not None:
        session.add(IncidentMedia(incident_id=incident_id, media_id=media_id))
    storage.save(media.storage_key, protected)
    session.commit()
    return media


def list_for_inspection(session: Session, inspection_id: uuid.UUID) -> Sequence[Media]:
    inspections.get(session, inspection_id)
    query = select(Media).where(Media.inspection_id == inspection_id, *READY_PHOTO)
    return session.scalars(query.order_by(Media.created_at, Media.id)).all()
