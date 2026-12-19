"""Load simulated history: python -m obravision.database.demo [file.json] [--clear]"""

from __future__ import annotations

import argparse
import uuid
from collections import Counter, defaultdict
from collections.abc import Iterator
from datetime import date, datetime, time, timedelta
from pathlib import Path
from random import Random
from typing import Annotated, Literal

from pydantic import Field, StringConstraints, model_validator
from sqlalchemy import ColumnElement, String, cast, delete, func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from obravision.config.settings import BACKEND_ROOT, TIMEZONE
from obravision.database.seed import SeedModel
from obravision.database.session import get_engine
from obravision.modules.devices.models import HardwareKit
from obravision.modules.incidents.models import Incident, ReviewStatus
from obravision.modules.inspections.models import (
    Inspection,
    InspectionPpeMetric,
    InspectionStatus,
    PpeType,
    Project,
    Sector,
)
from obravision.modules.inspections.schemas import Name
from obravision.modules.inspections.service import ensure_project, ensure_sector, ensure_supervisor
from obravision.modules.jobs.models import Job, JobStatus, JobType
from obravision.modules.observations.models import Observation
from obravision.modules.reports.models import ItemSource, Report, ReportItem, ReportStatus, Severity
from obravision.modules.reports.service import report_job_key

DEFAULT_FILE = BACKEND_ROOT / "seeds" / "demo.json"
PROVIDER = "simulado"

IncidentCode = Literal["POSSIBLE_MISSING_HELMET", "POSSIBLE_MISSING_VEST"]
PPE: dict[str, PpeType] = {"POSSIBLE_MISSING_HELMET": PpeType.HELMET, "POSSIBLE_MISSING_VEST": PpeType.VEST}
LABELS = {"POSSIBLE_MISSING_HELMET": "casco", "POSSIBLE_MISSING_VEST": "chaleco"}

Text = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=5000)]
Rate = Annotated[float, Field(ge=0, le=1)]


class NoteSeed(SeedModel):
    text: Text
    severity: Severity
    recommendation: Text


class InspectionSeed(SeedModel):
    sector: Name
    start: time
    minutes: int = Field(ge=5, le=240)
    weekdays: list[Annotated[int, Field(ge=1, le=7)]] = Field(description="1 is Monday.")
    people: int = Field(ge=1, le=50)
    helmet: float = Field(ge=0, le=20, description="Average incidents per inspection.")
    vest: float = Field(ge=0, le=20, description="Average incidents per inspection.")
    observations: list[NoteSeed] = []


class DemoData(SeedModel):
    project: Name
    # The app can also record with this kit: only the simulated inspections are replaced.
    kit: Annotated[str, StringConstraints(pattern=r"^DEMO-[A-Z0-9-]{1,50}$")]
    supervisor: Name
    last_day: date | None = Field(default=None, description="Yesterday when empty.")
    weekly_factor: list[Annotated[float, Field(ge=0, le=10)]] = Field(
        min_length=1, max_length=26, description="Multiplies the incidents of each week, oldest first."
    )
    days_pending_review: int = Field(ge=0, description="Days with inspections left without review or report.")
    dismissed_rate: Rate
    observation_rate: Rate
    incident_seconds: tuple[Annotated[int, Field(ge=3)], Annotated[int, Field(le=900)]] = Field(
        description="Shortest and longest incident. Longer incidents lower the compliance."
    )
    random_seed: int
    inspections: list[InspectionSeed] = Field(min_length=1)
    recommendations: dict[IncidentCode, Text]

    @model_validator(mode="after")
    def _check(self) -> DemoData:
        if missing := PPE.keys() - self.recommendations.keys():
            raise ValueError(f"recommendations: missing {sorted(missing)}")
        if self.incident_seconds[0] > self.incident_seconds[1]:
            raise ValueError("incident_seconds: the shortest goes first")
        for weekday in range(1, 8):
            end = None
            for slot in sorted((i for i in self.inspections if weekday in i.weekdays), key=lambda i: i.start):
                start = slot.start.hour * 60 + slot.start.minute
                if end is not None and start < end:
                    raise ValueError(f"{slot.sector}: overlaps another inspection of the same kit")
                end = start + slot.minutes
                if end > 24 * 60:
                    raise ValueError(f"{slot.sector}: must end on the same day")
        return self


def load(session: Session, data: DemoData, today: date) -> None:
    """Replace the whole simulated history in one transaction. The same file and day give the same rows."""
    kit_id = session.scalar(
        insert(HardwareKit)
        .values(code=data.kit, name=data.kit)
        .on_conflict_do_update(index_elements=[HardwareKit.code], set_={"name": data.kit})
        .returning(HardwareKit.id)
    )
    old_sectors = _clear_inspections(session, data.kit)
    project_id = ensure_project(session, data.project)
    supervisor_id = ensure_supervisor(session, data.supervisor)
    planned = list(_plan(data, data.last_day or today - timedelta(days=1)))
    days = sorted({day for day, _, _ in planned})
    pending = set(days[len(days) - data.days_pending_review :]) if data.days_pending_review else set()
    for day, slot, factor in planned:
        sector_id = ensure_sector(session, project_id, slot.sector)
        key = f"{data.kit}:{day}:{slot.sector.lower()}:{slot.start:%H:%M}"
        started_at = datetime.combine(day, slot.start, TIMEZONE)
        inspection = Inspection(
            id=_id(key),
            kit_id=kit_id,
            sector_id=sector_id,
            supervisor_id=supervisor_id,
            status=InspectionStatus.FINISHED,
            created_at=started_at - timedelta(minutes=2),
            started_at=started_at,
            ended_at=started_at + timedelta(minutes=slot.minutes),
        )
        session.add(inspection)
        session.flush()
        _fill(session, data, slot, factor, key, inspection, reviewed=day not in pending)
    _drop_unused(session, old_sectors)
    session.commit()


def clear(session: Session, kit: str) -> None:
    _drop_unused(session, _clear_inspections(session, kit))
    used = select(Inspection.id).where(Inspection.kit_id == HardwareKit.id).exists()
    session.execute(delete(HardwareKit).where(HardwareKit.code == kit, ~used))
    session.commit()


def _plan(data: DemoData, last_day: date) -> Iterator[tuple[date, InspectionSeed, float]]:
    """Calendar weeks, the last one up to `last_day`."""
    monday = last_day - timedelta(days=last_day.weekday(), weeks=len(data.weekly_factor) - 1)
    for week, factor in enumerate(data.weekly_factor):
        for offset in range(7):
            day = monday + timedelta(weeks=week, days=offset)
            if day > last_day:
                return
            for slot in data.inspections:
                if day.isoweekday() in slot.weekdays:
                    yield day, slot, factor


def _fill(
    session: Session,
    data: DemoData,
    slot: InspectionSeed,
    factor: float,
    key: str,
    inspection: Inspection,
    reviewed: bool,
) -> None:
    # One generator per inspection: changing one leaves the others as they were.
    random = Random(f"{data.random_seed}:{key}")
    length_ms = slot.minutes * 60_000
    incidents = []
    for code, average in (("POSSIBLE_MISSING_HELMET", slot.helmet), ("POSSIBLE_MISSING_VEST", slot.vest)):
        expected = average * factor
        for number in range(int(expected) + (random.random() < expected % 1)):
            shortest, longest = (min(s * 1000, length_ms // 3) for s in data.incident_seconds)
            duration = random.randint(shortest, longest)
            started = random.randint(5_000, length_ms - duration - 5_000)
            status = ReviewStatus.PENDING
            if reviewed:
                status = ReviewStatus.DISMISSED if random.random() < data.dismissed_rate else ReviewStatus.CONFIRMED
            incidents.append(
                Incident(
                    id=_id(f"{key}:{code}:{number}"),
                    inspection_id=inspection.id,
                    type_code=code,
                    event_id=f"demo-{_id(f'{key}:{code}:{number}').hex}",
                    started_ms=started,
                    ended_ms=started + duration,
                    confidence=round(random.uniform(0.55, 0.93), 2),
                    review_status=status,
                    reviewed_at=inspection.ended_at + timedelta(minutes=20) if reviewed else None,
                )
            )
    incidents.sort(key=lambda incident: incident.started_ms)
    for number, incident in enumerate(incidents, 1):
        incident.track_id = number
    session.add_all(incidents)

    for code, ppe_type in PPE.items():
        # The time without PPE matches the incidents, and people are not visible all the time.
        absent = sum(i.ended_ms - i.started_ms for i in incidents if i.type_code == code)
        observed = round(length_ms * slot.people * random.uniform(0.25, 0.4))
        unknown = round(observed * random.uniform(0.08, 0.18))
        session.add(
            InspectionPpeMetric(
                inspection_id=inspection.id,
                ppe_type=ppe_type,
                present_ms=max(0, observed - unknown - absent),
                absent_ms=absent,
                unknown_ms=unknown,
            )
        )

    note = None
    if slot.observations and random.random() < data.observation_rate:
        note = random.choice(slot.observations)
        at = inspection.started_at + timedelta(milliseconds=random.randint(60_000, length_ms - 60_000))
        session.add(
            Observation(id=_id(f"{key}:note"), inspection_id=inspection.id, content=note.text, created_at=at)
        )
    session.flush()
    if reviewed:
        _add_report(session, data, slot, key, inspection, incidents, note)


def _add_report(
    session: Session,
    data: DemoData,
    slot: InspectionSeed,
    key: str,
    inspection: Inspection,
    incidents: list[Incident],
    note: NoteSeed | None,
) -> None:
    confirmed = [i for i in incidents if i.review_status == ReviewStatus.CONFIRMED]
    counts = Counter(LABELS[i.type_code] for i in confirmed)
    found = " y ".join(f"{count} de {label}" for label, count in counts.items())
    summary = f"Inspección de {slot.minutes} minutos en {slot.sector}. " + (
        f"El supervisor confirmó posibles faltas: {found}." if found else "No quedaron incidencias confirmadas."
    )
    report = Report(
        id=_id(f"{key}:report"),
        inspection_id=inspection.id,
        title=f"Informe de inspección: {slot.sector}"[:200],
        summary=summary,
        status=ReportStatus.APPROVED,
        ai_provider=PROVIDER,
        created_at=inspection.ended_at + timedelta(minutes=10),
        approved_at=inspection.ended_at + timedelta(minutes=30),
    )
    session.add(report)
    session.add(
        Job(
            id=_id(f"{key}:job"),
            type=JobType.GENERATE_REPORT,
            status=JobStatus.DONE,
            inspection_id=inspection.id,
            idempotency_key=report_job_key(inspection.id),
            attempts=1,
            created_at=inspection.ended_at,
            finished_at=report.created_at,
        )
    )
    session.flush()
    items = [
        ReportItem(
            incident_id=i.id,
            description=f"Posible falta de {LABELS[i.type_code]} entre {_clock(i.started_ms)} y {_clock(i.ended_ms)}.",
            recommendation=data.recommendations[i.type_code],
            severity=Severity.CRITICAL if PPE[i.type_code] is PpeType.HELMET else Severity.WARNING,
        )
        for i in confirmed
    ]
    if note is not None:
        items.append(ReportItem(description=note.text, recommendation=note.recommendation, severity=note.severity))
    for position, item in enumerate(items, 1):
        item.id = _id(f"{key}:report:{position}")
        item.report_id = report.id
        item.position = position
        item.source = ItemSource.AI
    session.add_all(items)


def _clear_inspections(session: Session, kit: str) -> set[uuid.UUID]:
    """Incidents, observations, metrics and reports go with their inspection."""
    simulated = _simulated(kit)
    sectors = set(session.scalars(select(Inspection.sector_id).where(simulated)))
    session.execute(delete(Inspection).where(simulated))
    session.expire_all()
    return sectors


def _drop_unused(session: Session, sector_ids: set[uuid.UUID]) -> None:
    """Remove what a previous file created, unless another inspection uses it."""
    projects = set(session.scalars(select(Sector.project_id).where(Sector.id.in_(sector_ids))))
    used = select(Inspection.id).where(Inspection.sector_id == Sector.id).exists()
    session.execute(delete(Sector).where(Sector.id.in_(sector_ids), ~used))
    has_sectors = select(Sector.id).where(Sector.project_id == Project.id).exists()
    session.execute(delete(Project).where(Project.id.in_(projects), ~has_sectors))


def _simulated(kit: str) -> ColumnElement[bool]:
    """Simulated ids are UUID version 5 (see `_id`); the ones of the API are version 4."""
    owned = Inspection.kit_id.in_(select(HardwareKit.id).where(HardwareKit.code == kit))
    return owned & (func.substr(cast(Inspection.id, String), 15, 1) == "5")


def _id(key: str) -> uuid.UUID:
    return uuid.uuid5(uuid.NAMESPACE_URL, f"obravision-demo:{key}")


def _clock(ms: int) -> str:
    return f"{ms // 60_000}:{ms // 1000 % 60:02d}"


def overview(session: Session, kit: str) -> str:
    """What the screens will show, to adjust the file without opening the app."""
    inspections = session.scalars(select(Inspection).where(_simulated(kit))).all()
    weeks: dict[date, Counter[str]] = defaultdict(Counter)
    hours: Counter[tuple[str, str, int]] = Counter()
    for inspection in inspections:
        local = inspection.started_at.astimezone(TIMEZONE)
        week = weeks[local.date() - timedelta(days=local.weekday())]
        week["inspections"] += 1
        sector = session.get_one(Sector, inspection.sector_id).name
        for incident in session.scalars(select(Incident).where(Incident.inspection_id == inspection.id)):
            week[incident.review_status] += 1
            if incident.review_status != ReviewStatus.DISMISSED:
                week[incident.type_code] += 1
                at = local + timedelta(milliseconds=incident.started_ms)
                hours[(sector, LABELS[incident.type_code], at.hour)] += 1
        for metric in session.scalars(
            select(InspectionPpeMetric).where(InspectionPpeMetric.inspection_id == inspection.id)
        ):
            week[f"{metric.ppe_type}:present"] += metric.present_ms
            week[f"{metric.ppe_type}:observed"] += metric.present_ms + metric.absent_ms
    lines = ["Semana      Insp.  Casco  Chaleco  Pend.  Desc.  Cumple casco  Cumple chaleco"]
    for monday, week in sorted(weeks.items()):
        rates = [100 * week[f"{p}:present"] / (week[f"{p}:observed"] or 1) for p in PpeType]
        lines.append(
            f"{monday}  {week['inspections']:5}  {week['POSSIBLE_MISSING_HELMET']:5}"
            f"  {week['POSSIBLE_MISSING_VEST']:7}  {week[ReviewStatus.PENDING]:5}"
            f"  {week[ReviewStatus.DISMISSED]:5}  {rates[0]:11.1f}%  {rates[1]:13.1f}%"
        )
    lines.append("Más frecuentes (sin descartadas):")
    lines += [f"  {count:3}  {sector}, {label}, {hour}:00" for (sector, label, hour), count in hours.most_common(4)]
    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(prog="python -m obravision.database.demo")
    parser.add_argument("file", type=Path, nargs="?", default=DEFAULT_FILE)
    parser.add_argument("--clear", action="store_true", help="delete the simulated history of this file")
    args = parser.parse_args()
    data = DemoData.model_validate_json(args.file.read_text(encoding="utf-8"))
    with Session(get_engine()) as session:
        if args.clear:
            clear(session, data.kit)
            print(f"Cleared {data.kit}")
            return
        load(session, data, datetime.now(TIMEZONE).date())
        print(f"Loaded {data.project}\n{overview(session, data.kit)}")


if __name__ == "__main__":
    main()
