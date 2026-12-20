from __future__ import annotations

from datetime import date, datetime, timedelta
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session

from obravision.config.settings import TIMEZONE
from obravision.database.session import get_session
from obravision.modules.inspections.models import PpeType
from obravision.modules.inspections.service import NotFound
from obravision.modules.summaries import service
from obravision.modules.summaries.schemas import PatternsOut, Period, PeriodSummaryOut

MAX_DAYS = 366
DEFAULT_DAYS = 28

router = APIRouter(prefix="/api", tags=["summaries"])

Db = Annotated[Session, Depends(get_session)]
ProjectName = Annotated[str, Query(min_length=1, max_length=160)]


@router.get("/summaries")
def summary(
    db: Db,
    project: ProjectName,
    period: Period = Period.DAY,
    day: Annotated[date | None, Query(alias="date", description="Today when empty.")] = None,
    sector: str | None = None,
    ppe: PpeType | None = None,
) -> PeriodSummaryOut:
    """Figures of a day, or of the week from Monday to Sunday that contains the date."""
    try:
        return service.summary(db, project, period, day or _today(), sector, ppe)
    except NotFound as exc:
        raise HTTPException(404, str(exc)) from exc


@router.get("/patterns")
def patterns(
    db: Db,
    project: ProjectName,
    first: Annotated[date | None, Query(alias="from", description="28 days up to `to` when empty.")] = None,
    last: Annotated[date | None, Query(alias="to", description="Inclusive. Today when empty.")] = None,
    sector: str | None = None,
    ppe: PpeType | None = None,
) -> PatternsOut:
    last = last or _today()
    first = first or last - timedelta(days=DEFAULT_DAYS - 1)
    if not 0 <= (last - first).days < MAX_DAYS:
        raise HTTPException(422, f"The range must have between 1 and {MAX_DAYS} days")
    try:
        return service.patterns(db, project, first, last, sector, ppe)
    except NotFound as exc:
        raise HTTPException(404, str(exc)) from exc


def _today() -> date:
    return datetime.now(TIMEZONE).date()
