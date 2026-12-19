from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy.orm import Session

from obravision.config.settings import get_settings
from obravision.database.session import get_session
from obravision.integrations.storage.local import LocalStorage
from obravision.modules.incidents import service
from obravision.modules.incidents.schemas import IncidentEventIn


def local_only(request: Request) -> None:
    """The API listens on the network for the phone; these routes are for this machine."""
    if request.client is None or request.client.host not in ("127.0.0.1", "::1"):
        raise HTTPException(403, "Only available from this machine")


def get_storage() -> LocalStorage:
    return LocalStorage(get_settings().storage_path)


router = APIRouter(prefix="/internal/events", tags=["internal"], dependencies=[Depends(local_only)])


@router.post("/incident", status_code=204)
def incident(
    body: IncidentEventIn,
    db: Annotated[Session, Depends(get_session)],
    storage: Annotated[LocalStorage, Depends(get_storage)],
) -> None:
    try:
        service.record_event(db, storage, body)
    except service.UnknownInspection as exc:
        raise HTTPException(404, str(exc)) from exc
