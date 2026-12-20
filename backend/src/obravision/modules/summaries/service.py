"""Deterministic figures for the reports. Nothing here counts or identifies people."""

from __future__ import annotations

import math
import uuid
from collections import Counter, defaultdict
from collections.abc import Sequence
from dataclasses import dataclass
from datetime import date, datetime, time, timedelta

from sqlalchemy import Interval, cast, func, literal, select
from sqlalchemy.orm import Session

from obravision.config.settings import TIMEZONE
from obravision.modules.incidents.models import Incident, ReviewStatus
from obravision.modules.inspections.models import Inspection, InspectionPpeMetric, PpeType, Project, Sector
from obravision.modules.inspections.service import NotFound
from obravision.modules.summaries.schemas import (
    DayTotals,
    HeatmapCell,
    HourTotals,
    InspectionTotals,
    PatternOut,
    PatternsOut,
    Period,
    PeriodPpeTime,
    PeriodSummaryOut,
    PpeTime,
    ReviewTotals,
    SectorTotals,
    Thresholds,
)

# One incident can count for both items.
BOTH = "POSSIBLE_MISSING_HELMET_AND_VEST"
CODES = {PpeType.HELMET: "POSSIBLE_MISSING_HELMET", PpeType.VEST: "POSSIBLE_MISSING_VEST"}
FIELDS = {"POSSIBLE_MISSING_HELMET": "helmet", "POSSIBLE_MISSING_VEST": "vest"}

MIN_CASES = 5
MIN_DAYS = 3
WINDOW_MINUTES = 90
SAMPLES = 5


@dataclass(frozen=True, slots=True)
class _Case:
    id: uuid.UUID
    inspection_id: uuid.UUID
    type: str
    sector: str
    review: ReviewStatus
    at: datetime  # site time

    @property
    def minute(self) -> int:
        return self.at.hour * 60 + self.at.minute


@dataclass(frozen=True, slots=True)
class _Scope:
    """Every figure belongs to one project, so simulated and real data never mix."""

    project_id: uuid.UUID
    sector: str | None
    ppe: PpeType | None


def summary(
    session: Session, project: str, period: Period, day: date, sector: str | None, ppe: PpeType | None
) -> PeriodSummaryOut:
    name, scope = _scope(session, project, sector, ppe)
    days = 1 if period is Period.DAY else 7
    first = day if period is Period.DAY else day - timedelta(days=day.weekday())
    start, end = _midnight(first), _midnight(first + timedelta(days=days))
    before = _midnight(first - timedelta(days=days))

    inspections = _inspections(session, scope, start, end)
    cases = _cases(session, scope, start, end)
    kept = [c for c in cases if c.review != ReviewStatus.DISMISSED]
    had_previous = bool(_inspections(session, scope, before, start))
    previous = [c for c in _cases(session, scope, before, start) if c.review != ReviewStatus.DISMISSED]
    by_day = _group(kept, lambda c: c.at.date())
    reviews = Counter({c.id: c.review for c in cases}.values())
    return PeriodSummaryOut(
        period=period,
        from_=start,
        to=end,
        timezone=TIMEZONE.key,
        project=name,
        inspections=InspectionTotals(
            count=len(inspections),
            total_duration_ms=sum(
                round((i.ended_at - i.started_at).total_seconds() * 1000) for i in inspections if i.ended_at
            ),
        ),
        incidents=_by_type(kept),
        previous=_by_type(previous) if had_previous else None,
        by_hour=[HourTotals(hour=h, **t) for h, t in sorted(_group(kept, lambda c: c.at.hour).items())],
        by_sector=[
            SectorTotals(sector=s, **t)
            for s, t in sorted(_group(kept, lambda c: c.sector).items(), key=lambda x: (-sum(x[1].values()), x[0]))
        ],
        by_day=None
        if period is Period.DAY
        else [DayTotals(date=d, **by_day.get(d, {})) for d in (first + timedelta(days=n) for n in range(days))],
        ppe_time=_ppe_time(session, [i.id for i in inspections], ppe),
        inspections_with_findings=list(dict.fromkeys(c.inspection_id for c in kept)),
        review=ReviewTotals(
            pending=reviews[ReviewStatus.PENDING],
            confirmed=reviews[ReviewStatus.CONFIRMED],
            dismissed=reviews[ReviewStatus.DISMISSED],
        ),
    )


def patterns(
    session: Session, project: str, first: date, last: date, sector: str | None, ppe: PpeType | None
) -> PatternsOut:
    """Repeated incidents of one type, in one sector and at the same time of the day."""
    _, scope = _scope(session, project, sector, ppe)
    length = (last - first).days + 1
    start, end = _midnight(first), _midnight(last + timedelta(days=1))
    cases = [c for c in _cases(session, scope, start, end) if c.review != ReviewStatus.DISMISSED]
    previous = [
        c
        for c in _cases(session, scope, _midnight(first - timedelta(days=length)), start)
        if c.review != ReviewStatus.DISMISSED
    ]
    cells = Counter((c.at.isoweekday(), c.at.hour, c.sector, c.type) for c in cases)
    groups: dict[tuple[str, str], list[_Case]] = defaultdict(list)
    for case in cases:
        groups[(case.sector, case.type)].append(case)
    totals = Counter(c.type for c in cases)
    found = [
        _pattern(scope.project_id, window, totals, previous)
        for group in groups.values()
        for window in _windows(group)
    ]
    return PatternsOut(
        heatmap=[
            HeatmapCell(weekday=weekday, hour=hour, sector=name, type=code, count=count)
            for (weekday, hour, name, code), count in sorted(cells.items())
        ],
        patterns=sorted(found, key=lambda p: (-p.cases, p.sector, p.type, p.from_hour)),
        thresholds=Thresholds(min_cases=MIN_CASES, min_days=MIN_DAYS, window_minutes=WINDOW_MINUTES),
    )


def _windows(cases: Sequence[_Case]) -> list[list[_Case]]:
    """Take the fullest window first, then look for others in the remaining cases."""
    remaining = sorted(cases, key=lambda c: (c.minute, c.at, c.id))
    windows = []
    while True:
        options = (
            [c for c in remaining if 0 <= c.minute - opening.minute < WINDOW_MINUTES] for opening in remaining
        )
        valid = [w for w in options if len(w) >= MIN_CASES and len({c.at.date() for c in w}) >= MIN_DAYS]
        if not valid:
            return windows
        best = max(valid, key=len)
        windows.append(best)
        taken = {c.id for c in best}
        remaining = [c for c in remaining if c.id not in taken]


def _pattern(
    project_id: uuid.UUID, window: list[_Case], totals: Counter[str], previous: Sequence[_Case]
) -> PatternOut:
    sector, code = window[0].sector, window[0].type
    # Rounded outwards to half hours, which read better than the exact minutes.
    first = math.floor(window[0].minute / 30) / 2
    last = (math.floor(window[-1].minute / 30) + 1) / 2
    before = sum(
        c.sector == sector and c.type == code and first * 60 <= c.minute < last * 60 for c in previous
    )
    latest = sorted(window, key=lambda c: c.at, reverse=True)
    return PatternOut(
        id=uuid.uuid5(project_id, f"{sector}:{code}:{first}"),
        type=code,
        sector=sector,
        weekdays=sorted({c.at.isoweekday() for c in window}),
        from_hour=first,
        to_hour=last,
        cases=len(window),
        days=len({c.at.date() for c in window}),
        share_of_type=round(len(window) / totals[code], 2),
        trend_vs_previous=round((len(window) - before) / before, 2) if before else None,
        sample_incident_ids=[c.id for c in latest[:SAMPLES]],
    )


def _scope(session: Session, project: str, sector: str | None, ppe: PpeType | None) -> tuple[str, _Scope]:
    found = session.execute(
        select(Project.id, Project.name).where(func.lower(Project.name) == func.lower(project.strip()))
    ).one_or_none()
    if found is None:
        raise NotFound("Project not found")
    return found.name, _Scope(found.id, sector, ppe)


def _inspections(session: Session, scope: _Scope, start: datetime, end: datetime):
    query = (
        select(Inspection.id, Inspection.started_at, Inspection.ended_at)
        .join(Sector, Inspection.sector_id == Sector.id)
        .where(Sector.project_id == scope.project_id, Inspection.started_at >= start, Inspection.started_at < end)
    )
    if scope.sector:
        query = query.where(func.lower(Sector.name) == scope.sector.strip().lower())
    return session.execute(query).all()


def _cases(session: Session, scope: _Scope, start: datetime, end: datetime) -> list[_Case]:
    at = Inspection.started_at + Incident.started_ms * cast(literal("1 millisecond"), Interval)
    query = (
        select(
            Incident.id,
            Incident.inspection_id,
            Incident.type_code,
            Sector.name,
            Incident.review_status,
            at.label("at"),
        )
        .join(Inspection, Incident.inspection_id == Inspection.id)
        .join(Sector, Inspection.sector_id == Sector.id)
        .where(Sector.project_id == scope.project_id, at >= start, at < end, Incident.type_code.in_([*FIELDS, BOTH]))
        .order_by(at, Incident.id)
    )
    if scope.sector:
        query = query.where(func.lower(Sector.name) == scope.sector.strip().lower())
    if scope.ppe:
        query = query.where(Incident.type_code.in_([CODES[scope.ppe], BOTH]))
    wanted = [CODES[scope.ppe]] if scope.ppe else list(FIELDS)
    return [
        _Case(row.id, row.inspection_id, code, row.name, row.review_status, row.at.astimezone(TIMEZONE))
        for row in session.execute(query)
        for code in (wanted if row.type_code == BOTH else [row.type_code])
    ]


def _ppe_time(session: Session, inspection_ids: list[uuid.UUID], ppe: PpeType | None) -> PeriodPpeTime | None:
    query = (
        select(
            InspectionPpeMetric.ppe_type,
            func.sum(InspectionPpeMetric.present_ms),
            func.sum(InspectionPpeMetric.absent_ms),
            func.sum(InspectionPpeMetric.unknown_ms),
        )
        .where(InspectionPpeMetric.inspection_id.in_(inspection_ids))
        .group_by(InspectionPpeMetric.ppe_type)
    )
    if ppe:
        query = query.where(InspectionPpeMetric.ppe_type == ppe)
    rows = {row[0]: tuple(int(v) for v in row[1:]) for row in session.execute(query)}
    if not rows:
        return None
    total = _time(*(sum(values) for values in zip(*rows.values())))
    return PeriodPpeTime(**total.model_dump(), by_type={p: _time(*v) for p, v in sorted(rows.items())})


def _time(present: int, absent: int, unknown: int) -> PpeTime:
    evidence = present + absent
    return PpeTime(
        compliant_ms=present,
        non_compliant_ms=absent,
        unknown_ms=unknown,
        compliance=round(present / evidence, 4) if evidence else None,
    )


def _group(cases: Sequence[_Case], key) -> dict:
    groups: dict = defaultdict(lambda: {"helmet": 0, "vest": 0})
    for case in cases:
        groups[key(case)][FIELDS[case.type]] += 1
    return dict(groups)


def _by_type(cases: Sequence[_Case]) -> dict[str, int]:
    counts = Counter(c.type for c in cases)
    return {code: counts[code] for code in FIELDS}


def _midnight(day: date) -> datetime:
    return datetime.combine(day, time.min, TIMEZONE)
