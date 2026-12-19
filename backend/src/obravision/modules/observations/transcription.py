from __future__ import annotations

import logging
import threading
import uuid
from datetime import datetime, timezone
from pathlib import Path
from typing import Protocol

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from obravision.database.session import SessionFactory
from obravision.integrations.storage.local import LocalStorage
from obravision.integrations.transcription.whisper import TranscriptionError
from obravision.modules.inspections.models import Inspection
from obravision.modules.inspections.service import RUNNING, Conflict
from obravision.modules.jobs.models import Job, JobStatus, JobType
from obravision.modules.media.models import Media, MediaType, Transcription
from obravision.modules.observations.models import Observation, ObservationMedia

log = logging.getLogger(__name__)

MAX_ATTEMPTS = 2
LABEL = "Transcripción del audio:"

# One transcription at a time, to keep memory free for the video.
_worker = threading.Lock()


class Transcriber(Protocol):
    provider: str
    language: str

    def transcribe(self, audio: Path) -> str: ...


def enqueue(session: Session, media_id: uuid.UUID) -> None:
    session.add(Job(type=JobType.TRANSCRIBE_AUDIO, media_id=media_id, idempotency_key=f"transcribe:{media_id}"))


def retry(session: Session, observation_id: uuid.UUID) -> None:
    """Queue a failed or missing transcription. In any other state there is nothing to repeat."""
    job = session.scalar(
        select(Job)
        .join(ObservationMedia, ObservationMedia.media_id == Job.media_id)
        .where(ObservationMedia.observation_id == observation_id, Job.type == JobType.TRANSCRIBE_AUDIO)
        .with_for_update(of=Job)
    )
    if job is None:
        media_id = session.scalar(
            select(Media.id)
            .join(ObservationMedia, ObservationMedia.media_id == Media.id)
            .where(ObservationMedia.observation_id == observation_id, Media.type == MediaType.AUDIO)
        )
        if media_id is None:
            raise Conflict("The observation has no audio to transcribe")
        enqueue(session, media_id)
    elif job.status == JobStatus.FAILED:
        job.status, job.error, job.attempts = JobStatus.PENDING, None, 0
    session.commit()


def ready(session: Session) -> bool:
    """Transcribing waits until no inspection is using the machine."""
    active = session.scalar(select(Inspection.id).where(Inspection.status.in_(RUNNING)).limit(1))
    return active is None and session.scalar(_unfinished()) is not None


def run_pending(sessions: SessionFactory, storage: LocalStorage, transcriber: Transcriber) -> None:
    """Runs after the response. An inspection that starts meanwhile leaves the rest for later."""
    with _worker:
        while _run_next(sessions, storage, transcriber):
            pass


def _run_next(sessions: SessionFactory, storage: LocalStorage, transcriber: Transcriber) -> bool:
    with sessions() as session:
        if not ready(session):
            return False
        job = session.get_one(Job, session.scalar(_unfinished()))
        job_id, media_id = job.id, job.media_id
        if job.attempts >= MAX_ATTEMPTS:
            _finish(session, job_id, JobStatus.FAILED, "La transcripción se interrumpió")
            return True
        job.status = JobStatus.RUNNING
        job.attempts += 1
        last_attempt = job.attempts >= MAX_ATTEMPTS
        job.started_at = _now()
        key = session.get_one(Media, media_id).storage_key
        session.commit()
    try:
        text = transcriber.transcribe(storage.path(key))
        with sessions() as session:
            _save(session, media_id, text, transcriber)
            _finish(session, job_id, JobStatus.DONE)
    except Exception as exc:
        log.exception("Transcription failed")
        message = str(exc) if isinstance(exc, TranscriptionError) else "No se pudo transcribir el audio"
        with sessions() as session:
            _finish(session, job_id, JobStatus.FAILED if last_attempt else JobStatus.PENDING, message)
    return True


def _save(session: Session, media_id: uuid.UUID, text: str, transcriber: Transcriber) -> None:
    values = {"text": text, "language": transcriber.language, "provider": transcriber.provider}
    statement = insert(Transcription).values(media_id=media_id, **values)
    session.execute(statement.on_conflict_do_update(index_elements=[Transcription.media_id], set_=values))
    query = (
        select(Observation)
        .join(ObservationMedia, ObservationMedia.observation_id == Observation.id)
        .where(ObservationMedia.media_id == media_id)
        .with_for_update(of=Observation)
    )
    if not text:
        return
    for observation in session.scalars(query):
        # What the supervisor wrote always stays.
        written = observation.content
        observation.content = f"{written}\n\n{LABEL} {text}" if written else text


def _unfinished():
    # Only this worker runs jobs, so one still RUNNING was cut by a restart.
    return (
        select(Job.id)
        .where(
            Job.type == JobType.TRANSCRIBE_AUDIO,
            Job.status.in_((JobStatus.PENDING, JobStatus.RUNNING)),
        )
        .order_by(Job.created_at, Job.id)
        .limit(1)
    )


def _finish(session: Session, job_id: uuid.UUID, status: JobStatus, error: str | None = None) -> None:
    job = session.get_one(Job, job_id)
    job.status, job.error, job.finished_at = status, error, _now()
    session.commit()


def _now() -> datetime:
    return datetime.now(timezone.utc)
