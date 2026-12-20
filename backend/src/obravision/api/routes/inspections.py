from __future__ import annotations

import uuid
from collections.abc import Callable
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from fastapi.responses import FileResponse
from sqlalchemy import Row
from sqlalchemy.orm import Session

from obravision.api.transcribe import transcribe_later
from obravision.config.settings import get_settings
from obravision.database.session import get_session
from obravision.integrations.storage.local import LocalStorage, get_storage
from obravision.integrations.vision_client.client import VisionClient, VisionError, get_vision_client
from obravision.modules.incidents import sync
from obravision.modules.inspections import service
from obravision.modules.inspections.schemas import InspectionCreate, InspectionOut, InspectionStart
from obravision.modules.media.service import recording_path

router = APIRouter(prefix="/api/inspections", tags=["inspections"])

Db = Annotated[Session, Depends(get_session)]
Vision = Annotated[VisionClient, Depends(get_vision_client)]
Storage = Annotated[LocalStorage, Depends(get_storage)]


@router.post("", status_code=201)
def create(body: InspectionCreate, db: Db, request: Request) -> InspectionOut:
    try:
        return _output(service.get(db, service.create(db, body)), request)
    except service.NotFound as exc:
        raise HTTPException(404, str(exc)) from exc


@router.get("")
def list_recent(
    db: Db,
    request: Request,
    limit: Annotated[int, Query(ge=1, le=100)] = 20,
    offset: Annotated[int, Query(ge=0)] = 0,
) -> list[InspectionOut]:
    return [_output(row, request) for row in service.list_recent(db, limit, offset)]


@router.get("/{inspection_id}")
def detail(inspection_id: uuid.UUID, db: Db, request: Request) -> InspectionOut:
    try:
        return _output(service.get(db, inspection_id), request)
    except service.NotFound as exc:
        raise HTTPException(404, str(exc)) from exc


@router.post("/{inspection_id}/start")
def start(
    inspection_id: uuid.UUID, db: Db, vision: Vision, request: Request, body: InspectionStart | None = None
) -> InspectionOut:
    source = body.source if body else None
    return _change(lambda: service.start(db, vision, inspection_id, source), inspection_id, db, request)


@router.post("/{inspection_id}/stop")
def stop(
    inspection_id: uuid.UUID,
    db: Db,
    vision: Vision,
    storage: Storage,
    transcribe: Annotated[Callable[[Session], None], Depends(transcribe_later)],
    request: Request,
) -> InspectionOut:
    output = _change(lambda: service.stop(db, vision, storage, inspection_id), inspection_id, db, request)
    sync.recover_quietly(db, storage, inspection_id)
    transcribe(db)
    return output


@router.get("/{inspection_id}/video", response_class=FileResponse)
def video(inspection_id: uuid.UUID, db: Db, storage: Storage) -> FileResponse:
    """Supports range requests, so the player can jump to an incident."""
    path = recording_path(db, storage, inspection_id)
    if path is None:
        raise HTTPException(404, "Video not found")
    return FileResponse(path, media_type="video/mp4")


def _change(
    action: Callable[[], None], inspection_id: uuid.UUID, db: Session, request: Request
) -> InspectionOut:
    try:
        action()
        return _output(service.get(db, inspection_id), request)
    except service.NotFound as exc:
        raise HTTPException(404, str(exc)) from exc
    except service.Conflict as exc:
        raise HTTPException(409, str(exc)) from exc
    except VisionError as exc:
        raise HTTPException(503, str(exc)) from exc


def _output(row: Row, request: Request) -> InspectionOut:
    output = InspectionOut.model_validate(dict(row._mapping))
    if output.status in service.RUNNING:
        # Same host the phone used to reach the API.
        url = request.url.replace(port=get_settings().vision_port, path=f"/streams/{output.id}/processed", query="")
        output.stream_url = str(url)
    if row.has_video:
        output.video_url = str(request.url_for("video", inspection_id=output.id))
    return output
