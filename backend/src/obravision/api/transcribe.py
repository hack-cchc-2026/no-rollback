from __future__ import annotations

from collections.abc import Callable
from typing import Annotated

from fastapi import BackgroundTasks, Depends
from sqlalchemy.orm import Session

from obravision.database.session import SessionFactory, get_session_factory
from obravision.integrations.storage.local import LocalStorage, get_storage
from obravision.integrations.transcription.whisper import get_transcriber
from obravision.modules.observations import transcription


def transcribe_later(
    background: BackgroundTasks,
    sessions: Annotated[SessionFactory, Depends(get_session_factory)],
    storage: Annotated[LocalStorage, Depends(get_storage)],
    transcriber: Annotated[transcription.Transcriber, Depends(get_transcriber)],
) -> Callable[[Session], None]:
    """Transcribe the waiting audios after the response, unless an inspection is running."""

    def schedule(session: Session) -> None:
        if transcription.ready(session):
            background.add_task(transcription.run_pending, sessions, storage, transcriber)

    return schedule
