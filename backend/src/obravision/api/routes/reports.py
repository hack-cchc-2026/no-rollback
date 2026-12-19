from __future__ import annotations

import uuid
from functools import partial
from typing import Annotated

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException
from sqlalchemy.orm import Session

from obravision.agents.report_writer import get_report_writer
from obravision.database.session import SessionFactory, get_session, get_session_factory
from obravision.integrations.storage.local import LocalStorage, get_storage
from obravision.integrations.transcription.whisper import get_transcriber
from obravision.modules.inspections.service import Conflict, NotFound
from obravision.modules.observations import transcription
from obravision.modules.reports import service
from obravision.modules.reports.schemas import ReportState

router = APIRouter(prefix="/api/inspections/{inspection_id}/report", tags=["reports"])


Db = Annotated[Session, Depends(get_session)]


@router.post("", status_code=202)
def generate(
    inspection_id: uuid.UUID,
    db: Db,
    sessions: Annotated[SessionFactory, Depends(get_session_factory)],
    storage: Annotated[LocalStorage, Depends(get_storage)],
    writer: Annotated[service.ReportWriter, Depends(get_report_writer)],
    transcriber: Annotated[transcription.Transcriber, Depends(get_transcriber)],
    background: BackgroundTasks,
) -> ReportState:
    """Writes a new draft in the background. Ask again with GET until `generation` is DONE or FAILED."""
    try:
        job_id = service.request(db, inspection_id)
        if job_id is not None:
            transcribe = partial(transcription.run_pending, sessions, storage, transcriber)
            background.add_task(service.generate, sessions, storage, writer, transcribe, job_id)
        return service.state(db, inspection_id)
    except NotFound as exc:
        raise HTTPException(404, str(exc)) from exc
    except Conflict as exc:
        raise HTTPException(409, str(exc)) from exc


@router.get("")
def detail(inspection_id: uuid.UUID, db: Db) -> ReportState:
    try:
        return service.state(db, inspection_id)
    except NotFound as exc:
        raise HTTPException(404, str(exc)) from exc
