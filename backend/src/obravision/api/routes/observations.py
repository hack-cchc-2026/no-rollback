from __future__ import annotations

import uuid
from collections.abc import Callable
from typing import Annotated

from fastapi import APIRouter, Depends, File, Form, HTTPException, Request, UploadFile
from fastapi.responses import FileResponse
from sqlalchemy import Row
from sqlalchemy.orm import Session

from obravision.api.transcribe import transcribe_later
from obravision.api.uploads import read_upload
from obravision.database.session import get_session
from obravision.integrations.storage.local import LocalStorage, get_storage
from obravision.modules.inspections.service import Conflict, NotFound
from obravision.modules.observations import service
from obravision.modules.observations.schemas import ObservationEdit, ObservationOut

router = APIRouter(prefix="/api", tags=["observations"])

Db = Annotated[Session, Depends(get_session)]
Storage = Annotated[LocalStorage, Depends(get_storage)]


@router.post("/inspections/{inspection_id}/observations", status_code=201)
def add(
    inspection_id: uuid.UUID,
    db: Db,
    storage: Storage,
    transcribe: Annotated[Callable[[Session], None], Depends(transcribe_later)],
    request: Request,
    text: Annotated[str | None, Form(max_length=5000)] = None,
    audio: Annotated[UploadFile | None, File(description=".m4a, up to 25 MB.")] = None,
    duration_ms: Annotated[int | None, Form(alias="durationMs", ge=0, le=24 * 3600 * 1000)] = None,
) -> ObservationOut:
    """Send `text`, `audio` or both. Audio is always transcribed, once no inspection is running."""
    text = (text or "").strip() or None
    if text is None and audio is None:
        raise HTTPException(422, "Send text, audio or both")
    data = None if audio is None else read_upload(audio)
    try:
        row = service.add(db, storage, inspection_id, text, data, duration_ms)
    except NotFound as exc:
        raise HTTPException(404, str(exc)) from exc
    except service.InvalidAudio as exc:
        raise HTTPException(422, str(exc)) from exc
    transcribe(db)
    return _output(row, request)


@router.get("/inspections/{inspection_id}/observations")
def list_for_inspection(inspection_id: uuid.UUID, db: Db, request: Request) -> list[ObservationOut]:
    try:
        return [_output(row, request) for row in service.list_for_inspection(db, inspection_id)]
    except NotFound as exc:
        raise HTTPException(404, str(exc)) from exc


@router.patch("/observations/{observation_id}")
def edit(observation_id: uuid.UUID, body: ObservationEdit, db: Db, request: Request) -> ObservationOut:
    try:
        return _output(service.edit(db, observation_id, body.text), request)
    except NotFound as exc:
        raise HTTPException(404, str(exc)) from exc


@router.post("/observations/{observation_id}/transcription", status_code=202)
def retry_transcription(
    observation_id: uuid.UUID,
    db: Db,
    transcribe: Annotated[Callable[[Session], None], Depends(transcribe_later)],
    request: Request,
) -> ObservationOut:
    """Transcribe an audio that FAILED or was never transcribed. It also waits until no inspection is running."""
    try:
        service.retry_transcription(db, observation_id)
    except NotFound as exc:
        raise HTTPException(404, str(exc)) from exc
    except Conflict as exc:
        raise HTTPException(409, str(exc)) from exc
    transcribe(db)
    return _output(service.get(db, observation_id), request)


@router.get("/audio/{media_id}", response_class=FileResponse)
def audio(media_id: uuid.UUID, db: Db, storage: Storage) -> FileResponse:
    try:
        return FileResponse(service.audio_path(db, storage, media_id), media_type="audio/mp4")
    except NotFound as exc:
        raise HTTPException(404, str(exc)) from exc


def _output(row: Row, request: Request) -> ObservationOut:
    return ObservationOut(
        id=row.id,
        inspection_id=row.inspection_id,
        text=row.text,
        transcription=row.transcription,
        transcription_error=row.transcription_error,
        created_at=row.created_at,
        audio_url=row.audio_id and str(request.url_for("audio", media_id=row.audio_id)),
        audio_duration_ms=row.audio_duration_ms,
    )
