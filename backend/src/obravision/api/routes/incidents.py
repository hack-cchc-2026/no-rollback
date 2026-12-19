from __future__ import annotations

import uuid
from collections.abc import Sequence
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import FileResponse
from sqlalchemy import Row
from sqlalchemy.orm import Session

from obravision.database.session import get_session
from obravision.integrations.storage.local import LocalStorage, get_storage
from obravision.modules.incidents import service, sync
from obravision.modules.incidents.schemas import IncidentOut, IncidentReview, SyncOut
from obravision.modules.inspections.service import NotFound

router = APIRouter(prefix="/api", tags=["incidents"])

Db = Annotated[Session, Depends(get_session)]
Storage = Annotated[LocalStorage, Depends(get_storage)]


@router.get("/inspections/{inspection_id}/incidents")
def list_for_inspection(inspection_id: uuid.UUID, db: Db, request: Request) -> list[IncidentOut]:
    try:
        return _output(service.list_for_inspection(db, inspection_id), db, request)
    except service.NotFound as exc:
        raise HTTPException(404, str(exc)) from exc


@router.post("/inspections/{inspection_id}/sync")
def synchronize(inspection_id: uuid.UUID, db: Db, storage: Storage) -> SyncOut:
    """Recover the incidents, the PPE time and the video that did not reach the database. Safe to repeat."""
    try:
        return sync.recover(db, storage, inspection_id)
    except NotFound as exc:
        raise HTTPException(404, str(exc)) from exc


@router.patch("/incidents/{incident_id}")
def review(incident_id: uuid.UUID, body: IncidentReview, db: Db, request: Request) -> IncidentOut:
    try:
        return _output([service.review(db, incident_id, body.review_status)], db, request)[0]
    except service.NotFound as exc:
        raise HTTPException(404, str(exc)) from exc


@router.get("/photos/{media_id}", response_class=FileResponse)
def photo(media_id: uuid.UUID, db: Db, storage: Storage) -> FileResponse:
    try:
        return FileResponse(service.photo_path(db, storage, media_id), media_type="image/jpeg")
    except service.NotFound as exc:
        raise HTTPException(404, str(exc)) from exc


def _output(rows: Sequence[Row], db: Session, request: Request) -> list[IncidentOut]:
    photos = service.photo_ids(db, [row.id for row in rows])
    return [
        IncidentOut(
            **row._mapping,
            photo_urls=[str(request.url_for("photo", media_id=media_id)) for media_id in photos.get(row.id, [])],
        )
        for row in rows
    ]
