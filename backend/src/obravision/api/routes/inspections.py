from __future__ import annotations

import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from sqlalchemy import Row
from sqlalchemy.orm import Session

from obravision.config.settings import get_settings
from obravision.database.session import get_session
from obravision.integrations.vision_client.client import VisionClient, VisionError, get_vision_client
from obravision.modules.inspections import service
from obravision.modules.inspections.schemas import InspectionCreate, InspectionOut

router = APIRouter(prefix="/api/inspections", tags=["inspections"])

Db = Annotated[Session, Depends(get_session)]
Vision = Annotated[VisionClient, Depends(get_vision_client)]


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
def start(inspection_id: uuid.UUID, db: Db, vision: Vision, request: Request) -> InspectionOut:
    return _change(service.start, inspection_id, db, vision, request)


@router.post("/{inspection_id}/stop")
def stop(inspection_id: uuid.UUID, db: Db, vision: Vision, request: Request) -> InspectionOut:
    return _change(service.stop, inspection_id, db, vision, request)


def _change(action, inspection_id: uuid.UUID, db: Session, vision: VisionClient, request: Request) -> InspectionOut:
    try:
        action(db, vision, inspection_id)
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
    return output
