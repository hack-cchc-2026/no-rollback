from __future__ import annotations

import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, File, Form, HTTPException, Request, UploadFile
from sqlalchemy.orm import Session

from obravision.api.uploads import read_upload
from obravision.database.session import get_session
from obravision.integrations.storage.local import LocalStorage, get_storage
from obravision.integrations.vision_client.client import (
    InvalidPhoto,
    VisionClient,
    VisionError,
    get_vision_client,
)
from obravision.modules.inspections.service import NotFound
from obravision.modules.media import photos
from obravision.modules.media.models import Media
from obravision.modules.media.schemas import PhotoOut

router = APIRouter(prefix="/api/inspections/{inspection_id}/photos", tags=["photos"])

Db = Annotated[Session, Depends(get_session)]
Storage = Annotated[LocalStorage, Depends(get_storage)]
Vision = Annotated[VisionClient, Depends(get_vision_client)]


@router.post("", status_code=201)
def add(
    inspection_id: uuid.UUID,
    db: Db,
    vision: Vision,
    storage: Storage,
    request: Request,
    photo: Annotated[UploadFile, File(description="JPEG or PNG, up to 25 MB.")],
    incident_id: Annotated[uuid.UUID | None, Form(alias="incidentId")] = None,
) -> PhotoOut:
    """Faces are covered before saving. On 503 nothing was stored: keep the photo and retry."""
    try:
        return _output(photos.add(db, vision, storage, inspection_id, read_upload(photo), incident_id), request)
    except NotFound as exc:
        raise HTTPException(404, str(exc)) from exc
    except InvalidPhoto as exc:
        raise HTTPException(422, str(exc)) from exc
    except VisionError as exc:
        raise HTTPException(503, str(exc)) from exc


@router.get("")
def list_for_inspection(inspection_id: uuid.UUID, db: Db, request: Request) -> list[PhotoOut]:
    try:
        return [_output(media, request) for media in photos.list_for_inspection(db, inspection_id)]
    except NotFound as exc:
        raise HTTPException(404, str(exc)) from exc


def _output(media: Media, request: Request) -> PhotoOut:
    return PhotoOut(
        id=media.id,
        inspection_id=media.inspection_id,
        source=media.source,
        captured_ms=media.captured_ms,
        created_at=media.created_at,
        url=str(request.url_for("photo", media_id=media.id)),
    )
