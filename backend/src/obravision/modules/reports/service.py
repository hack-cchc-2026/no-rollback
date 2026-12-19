from __future__ import annotations

import json
import logging
import uuid
from collections.abc import Callable
from contextlib import AbstractContextManager
from datetime import datetime, timedelta, timezone
from typing import Any, Protocol

from sqlalchemy import delete, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from obravision.agents.report_writer import PROMPT_VERSION, ReportDraft, ReportWriterError
from obravision.integrations.storage.local import LocalStorage, summary_key
from obravision.modules.incidents.models import Incident, IncidentType, ReviewStatus
from obravision.modules.inspections import service as inspections
from obravision.modules.jobs.models import Job, JobStatus, JobType
from obravision.modules.reports.models import ItemSource, Report, ReportItem, ReportStatus
from obravision.modules.reports.schemas import ReportItemOut, ReportOut, ReportState

log = logging.getLogger(__name__)

# Longer than two full attempts with SDK retries: the API process died while generating.
STUCK_AFTER = timedelta(minutes=15)

SessionFactory = Callable[[], AbstractContextManager[Session]]


class ReportWriter(Protocol):
    provider: str

    def write(self, data: dict[str, Any]) -> ReportDraft: ...


def request(session: Session, inspection_id: uuid.UUID) -> uuid.UUID | None:
    """Return the job to run, or None if it is already in progress."""
    inspection = inspections.get(session, inspection_id)
    if inspection.status not in inspections.CLOSED:
        raise inspections.Conflict("The inspection has not ended")
    report = _report(session, inspection_id)
    if report is not None and report.status == ReportStatus.APPROVED:
        raise inspections.Conflict("The report is already approved")
    new = insert(Job).values(
        type=JobType.GENERATE_REPORT, inspection_id=inspection_id, idempotency_key=_job_key(inspection_id)
    )
    created = session.scalar(new.on_conflict_do_nothing().returning(Job.id))
    if created is None:
        job = session.scalars(_job(inspection_id).with_for_update()).one()
        in_progress = job.status in (JobStatus.PENDING, JobStatus.RUNNING)
        if in_progress and _now() - job.updated_at < STUCK_AFTER:
            return None
        job.status = JobStatus.PENDING
        job.error = None
        job.updated_at = _now()
        created = job.id
    session.commit()
    return created


def state(session: Session, inspection_id: uuid.UUID) -> ReportState:
    job = session.scalars(_job(inspection_id)).one_or_none()
    if job is None:
        raise inspections.NotFound("Report not found")
    report = _report(session, inspection_id)
    return ReportState(generation=job.status, error=job.error, report=report and _output(session, report))


def generate(sessions: SessionFactory, storage: LocalStorage, writer: ReportWriter, job_id: uuid.UUID) -> None:
    """Runs after the response. No transaction stays open while Claude writes."""
    try:
        with sessions() as session:
            job = session.get_one(Job, job_id)
            job.status = JobStatus.RUNNING
            job.attempts += 1
            job.started_at, job.finished_at = _now(), None
            inspection_id = job.inspection_id
            data, incidents = _collect(session, storage, inspection_id)
            session.commit()
        draft = writer.write(data)
        with sessions() as session:
            _save(session, inspection_id, draft, incidents, writer.provider)
            _finish(session, job_id, JobStatus.DONE)
    except Exception as exc:
        log.exception("Report generation failed")
        message = str(exc) if isinstance(exc, ReportWriterError) else "No se pudo generar el informe"
        with sessions() as session:
            _finish(session, job_id, JobStatus.FAILED, message)


def _collect(
    session: Session, storage: LocalStorage, inspection_id: uuid.UUID
) -> tuple[dict[str, Any], dict[str, uuid.UUID]]:
    """Only what the report needs: no names of people, no photos and no video leave this machine."""
    inspection = inspections.get(session, inspection_id)
    rows = session.execute(
        select(Incident, IncidentType.name)
        .join(IncidentType, Incident.type_code == IncidentType.code)
        .where(Incident.inspection_id == inspection_id)
        .order_by(Incident.started_ms, Incident.id)
    ).all()
    kept = [(i, name) for i, name in rows if i.review_status != ReviewStatus.DISMISSED]
    data = {
        "project": inspection.project,
        "sector": inspection.sector,
        "startedAt": inspection.started_at and inspection.started_at.astimezone().isoformat(timespec="minutes"),
        "endedAt": inspection.ended_at and inspection.ended_at.astimezone().isoformat(timespec="minutes"),
        "complete": inspection.status == inspections.InspectionStatus.FINISHED,
        "ppeTime": _ppe_time(storage, inspection_id),
        "dismissedIncidents": len(rows) - len(kept),
        "incidents": [
            {
                "ref": f"I{number}",
                "type": name,
                "trackId": incident.track_id,
                "startedMs": incident.started_ms,
                "endedMs": incident.ended_ms,
                "confidence": round(incident.confidence, 2),
                "review": incident.review_status.value,
            }
            for number, (incident, name) in enumerate(kept, 1)
        ],
    }
    return data, {f"I{number}": incident.id for number, (incident, _) in enumerate(kept, 1)}


def _ppe_time(storage: LocalStorage, inspection_id: uuid.UUID) -> dict[str, Any] | None:
    try:
        return json.loads(storage.path(summary_key(str(inspection_id))).read_text()).get("ppeTime")
    except (OSError, ValueError):
        return None


def _save(
    session: Session, inspection_id: uuid.UUID, draft: ReportDraft, incidents: dict[str, uuid.UUID], provider: str
) -> None:
    report = _report(session, inspection_id, lock=True)
    if report is None:
        report = Report(inspection_id=inspection_id)
        session.add(report)
    elif report.status == ReportStatus.APPROVED:
        raise ReportWriterError("El informe ya está aprobado")
    report.title = draft.title[:200]
    report.summary = draft.summary
    report.ai_draft = draft.model_dump()
    report.ai_provider = provider
    report.prompt_version = PROMPT_VERSION
    session.flush()
    session.execute(delete(ReportItem).where(ReportItem.report_id == report.id))
    order = list(incidents)
    for item in sorted(draft.items, key=lambda item: order.index(item.incident_ref)):
        session.add(
            ReportItem(
                report_id=report.id,
                incident_id=incidents[item.incident_ref],
                position=order.index(item.incident_ref) + 1,
                description=item.description,
                recommendation=item.recommendation,
                source=ItemSource.AI,
            )
        )


def _finish(session: Session, job_id: uuid.UUID, status: JobStatus, error: str | None = None) -> None:
    job = session.get_one(Job, job_id)
    job.status, job.error, job.finished_at = status, error, _now()
    session.commit()


def _output(session: Session, report: Report) -> ReportOut:
    items = session.scalars(
        select(ReportItem).where(ReportItem.report_id == report.id).order_by(ReportItem.position)
    )
    return ReportOut(
        id=report.id,
        title=report.title,
        summary=report.summary,
        status=report.status,
        version=report.version,
        approved_at=report.approved_at,
        items=[ReportItemOut.model_validate(item, from_attributes=True) for item in items],
    )


def _report(session: Session, inspection_id: uuid.UUID, lock: bool = False) -> Report | None:
    query = select(Report).where(Report.inspection_id == inspection_id)
    return session.scalars(query.with_for_update() if lock else query).one_or_none()


def _job(inspection_id: uuid.UUID):
    return select(Job).where(Job.idempotency_key == _job_key(inspection_id))


def _job_key(inspection_id: uuid.UUID) -> str:
    return f"report:{inspection_id}"


def _now() -> datetime:
    return datetime.now(timezone.utc)
