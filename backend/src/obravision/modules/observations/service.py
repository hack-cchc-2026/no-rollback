from __future__ import annotations

import uuid
from collections.abc import Sequence
from pathlib import Path

from sqlalchemy import Row, Select, select
from sqlalchemy.orm import Session

from obravision.integrations.storage.local import LocalStorage, audio_key
from obravision.modules.inspections import service as inspections
from obravision.modules.jobs.models import Job, JobType
from obravision.modules.media.models import Media, MediaSource, MediaStatus, MediaType
from obravision.modules.observations import transcription
from obravision.modules.observations.models import Observation, ObservationMedia


class InvalidAudio(ValueError):
    pass


def add(
    session: Session,
    storage: LocalStorage,
    inspection_id: uuid.UUID,
    text: str | None,
    audio: bytes | None,
    duration_ms: int | None,
) -> Row:
    inspection = inspections.get(session, inspection_id)
    # Checks the content: phones often send a generic content type.
    if audio is not None and audio[4:8] != b"ftyp":
        raise InvalidAudio("The audio must be an .m4a file")
    observation = Observation(inspection_id=inspection_id, content=text)
    session.add(observation)
    session.flush()
    if audio is not None:
        media_id = uuid.uuid4()
        key = audio_key(str(inspection_id), str(media_id))
        media = Media(
            id=media_id,
            inspection_id=inspection_id,
            type=MediaType.AUDIO,
            source=MediaSource.APP,
            status=MediaStatus.READY,
            storage_key=key,
            content_type="audio/mp4",
            size_bytes=len(audio),
            captured_ms=inspections.elapsed_ms(inspection),
            duration_ms=duration_ms,
        )
        session.add(media)
        session.flush()
        session.add(ObservationMedia(observation_id=observation.id, media_id=media_id))
        if text is None:
            transcription.enqueue(session, media_id)
        storage.save(key, audio)
    session.commit()
    return get(session, observation.id)


def edit(session: Session, observation_id: uuid.UUID, text: str) -> Row:
    observation = session.get(Observation, observation_id)
    if observation is None:
        raise inspections.NotFound("Observation not found")
    observation.content = text
    session.commit()
    return get(session, observation_id)


def retry_transcription(session: Session, observation_id: uuid.UUID) -> None:
    if session.get(Observation, observation_id) is None:
        raise inspections.NotFound("Observation not found")
    transcription.retry(session, observation_id)


def get(session: Session, observation_id: uuid.UUID) -> Row:
    return session.execute(_details().where(Observation.id == observation_id)).one()


def list_for_inspection(session: Session, inspection_id: uuid.UUID) -> Sequence[Row]:
    inspections.get(session, inspection_id)
    query = _details().where(Observation.inspection_id == inspection_id)
    return session.execute(query.order_by(Observation.created_at, Observation.id)).all()


def audio_path(session: Session, storage: LocalStorage, media_id: uuid.UUID) -> Path:
    key = session.scalar(
        select(Media.storage_key).where(Media.id == media_id, Media.type == MediaType.AUDIO)
    )
    if key is None or not (path := storage.path(key)).is_file():
        raise inspections.NotFound("Audio not found")
    return path


def _details() -> Select:
    """Each observation has at most one audio."""
    audio = (
        select(ObservationMedia.observation_id, Media.id, Media.duration_ms, Job.status, Job.error)
        .join(Media, ObservationMedia.media_id == Media.id)
        .outerjoin(Job, (Job.media_id == Media.id) & (Job.type == JobType.TRANSCRIBE_AUDIO))
        .where(Media.type == MediaType.AUDIO)
        .subquery()
    )
    return select(
        Observation.id,
        Observation.inspection_id,
        Observation.content.label("text"),
        Observation.created_at,
        audio.c.id.label("audio_id"),
        audio.c.duration_ms.label("audio_duration_ms"),
        audio.c.status.label("transcription"),
        audio.c.error.label("transcription_error"),
    ).outerjoin(audio, audio.c.observation_id == Observation.id)
