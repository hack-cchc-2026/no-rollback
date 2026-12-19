from __future__ import annotations

import json
import logging
import uuid
from pathlib import Path

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from obravision.integrations.storage.local import (
    LocalStorage,
    partial_recording_key,
    recording_key,
    summary_key,
)
from obravision.modules.media.models import Media, MediaSource, MediaStatus, MediaType

log = logging.getLogger(__name__)

# Only Vision Worker recordings: their faces are already covered.
READY_RECORDING = (
    Media.type == MediaType.VIDEO,
    Media.source == MediaSource.VISION,
    Media.status == MediaStatus.READY,
)

# Every READY photo already has its faces covered, whatever its source.
READY_PHOTO = (Media.type == MediaType.PHOTO, Media.status == MediaStatus.READY)


def register_recording(session: Session, storage: LocalStorage, inspection_id: uuid.UUID) -> None:
    """Register the path only; the file stays on disk. Call it once the Vision Worker has stopped."""
    key = recording_key(str(inspection_id))
    path = storage.path(key)
    partial = storage.path(partial_recording_key(str(inspection_id)))
    try:
        if not path.is_file() and partial.is_file():
            log.warning("Inspection %s was cut; keeping its partial recording", inspection_id)
            partial.replace(path)
        size = path.stat().st_size
    except OSError:
        log.warning("Inspection %s has no recording", inspection_id)
        return
    if size == 0:
        log.warning("The recording of inspection %s is empty", inspection_id)
        return
    statement = insert(Media).values(
        inspection_id=inspection_id,
        type=MediaType.VIDEO,
        source=MediaSource.VISION,
        status=MediaStatus.READY,
        storage_key=key,
        content_type="video/mp4",
        size_bytes=size,
        captured_ms=0,
        duration_ms=_recorded_ms(storage, inspection_id),
    )
    session.execute(statement.on_conflict_do_nothing(index_elements=[Media.storage_key]))


def recording_path(session: Session, storage: LocalStorage, inspection_id: uuid.UUID) -> Path | None:
    key = session.scalar(
        select(Media.storage_key).where(Media.inspection_id == inspection_id, *READY_RECORDING)
    )
    if key is None or not (path := storage.path(key)).is_file():
        return None
    return path


def _recorded_ms(storage: LocalStorage, inspection_id: uuid.UUID) -> int | None:
    """Unknown when the Vision Worker died before writing its summary."""
    try:
        summary = json.loads(storage.path(summary_key(str(inspection_id))).read_text())
    except (OSError, ValueError):
        return None
    return summary.get("recordedMs")
