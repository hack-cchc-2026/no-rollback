from __future__ import annotations

import json
import logging
import uuid
from collections.abc import Callable
from datetime import datetime, timedelta, timezone
from typing import Any, Protocol

from sqlalchemy import Row, delete, func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from obravision.agents.report_writer import PROMPT_VERSION, ReportDraft, ReportWriterError
from obravision.database.session import SessionFactory
from obravision.integrations.storage.local import LocalStorage, summary_key
from obravision.modules.incidents.models import Incident, IncidentType, ReviewStatus
from obravision.modules.inspections import service as inspections
from obravision.modules.jobs.models import Job, JobStatus, JobType
from obravision.modules.observations.models import Observation, ObservationMedia
from obravision.modules.reports.models import ItemSource, Report, ReportItem, ReportStatus
from obravision.modules.reports.schemas import ReportEdit, ReportItemOut, ReportOut, ReportState

log = logging.getLogger(__name__)

# Longer than two full attempts with SDK retries: the API process died while generating.
STUCK_AFTER = timedelta(minutes=15)


class InvalidEdit(ValueError):
    pass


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
        type=JobType.GENERATE_REPORT, inspection_id=inspection_id, idempotency_key=report_job_key(inspection_id)
    )
    created = session.scalar(new.on_conflict_do_nothing().returning(Job.id))
    if created is None:
        job = session.scalars(_job(inspection_id).with_for_update()).one()
        if _in_progress(job):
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


def edit(session: Session, inspection_id: uuid.UUID, changes: ReportEdit) -> None:
    report = _editable(session, inspection_id, changes.version)
    current = {item.id: item for item in session.scalars(_items(report.id))}
    sent = [item.id for item in changes.items if item.id is not None]
    if len(set(sent)) != len(sent) or not current.keys() >= set(sent):
        raise InvalidEdit("The items do not belong to this report")
    for item_id in current.keys() - set(sent):
        session.delete(current[item_id])
    for position, data in enumerate(changes.items, 1):
        item = current.get(data.id) or ReportItem(report_id=report.id, source=ItemSource.HUMAN)
        item.position = position
        item.description = data.description
        item.recommendation = data.recommendation or None
        item.severity = data.severity
        session.add(item)
    report.title = changes.title
    report.summary = changes.summary
    report.supervisor_notes = changes.supervisor_notes or None
    # Also raises the version when only the items changed.
    report.updated_at = _now()
    session.commit()


def approve(session: Session, inspection_id: uuid.UUID, version: int) -> None:
    """The supervisor must have reviewed every incident and rated every finding."""
    report = _editable(session, inspection_id, version)
    rows = session.execute(
        select(ReportItem, Incident.review_status)
        .outerjoin(Incident, ReportItem.incident_id == Incident.id)
        .where(ReportItem.report_id == report.id)
        .order_by(ReportItem.position)
    ).all()
    kept = [(item, review) for item, review in rows if review != ReviewStatus.DISMISSED]
    if any(review == ReviewStatus.PENDING for _, review in kept):
        raise inspections.Conflict("Some incidents are still pending review")
    if any(item.severity is None for item, _ in kept):
        raise inspections.Conflict("Some findings have no severity")
    for item, review in rows:
        if review == ReviewStatus.DISMISSED:
            session.delete(item)
    for position, (item, _) in enumerate(kept, 1):
        item.position = position
    report.status = ReportStatus.APPROVED
    report.approved_at = _now()
    session.commit()


def _editable(session: Session, inspection_id: uuid.UUID, version: int) -> Report:
    report = _report(session, inspection_id, lock=True)
    if report is None:
        raise inspections.NotFound("Report not found")
    if report.status == ReportStatus.APPROVED:
        raise inspections.Conflict("The report is already approved")
    job = session.scalars(_job(inspection_id)).one_or_none()
    if job is not None and _in_progress(job):
        raise inspections.Conflict("The report is being generated")
    if report.version != version:
        raise inspections.Conflict("The report changed; read it again")
    return report


def generate(
    sessions: SessionFactory,
    storage: LocalStorage,
    writer: ReportWriter,
    finish_transcriptions: Callable[[], None],
    job_id: uuid.UUID,
) -> None:
    """Runs after the response. No transaction stays open while Claude writes."""
    try:
        finish_transcriptions()
        with sessions() as session:
            job = session.get_one(Job, job_id)
            job.status = JobStatus.RUNNING
            job.attempts += 1
            job.started_at, job.finished_at = _now(), None
            inspection_id = job.inspection_id
            data, sources = _collect(session, storage, inspection_id)
            session.commit()
        draft = writer.write(data)
        with sessions() as session:
            _save(session, inspection_id, draft, _executive_summary(draft, data), sources, writer.provider)
            _finish(session, job_id, JobStatus.DONE)
    except Exception as exc:
        log.exception("Report generation failed")
        message = str(exc) if isinstance(exc, ReportWriterError) else "No se pudo generar el informe"
        with sessions() as session:
            _finish(session, job_id, JobStatus.FAILED, message)


def _collect(
    session: Session, storage: LocalStorage, inspection_id: uuid.UUID
) -> tuple[dict[str, Any], dict[str, uuid.UUID | None]]:
    """Only what the report needs: no photos, audio or video leave this machine, nor the supervisor's name.

    Also returns the order of the findings, each with its incident or None for an observation.
    """
    inspection = inspections.get(session, inspection_id)
    rows = session.execute(
        select(Incident, IncidentType.name)
        .join(IncidentType, Incident.type_code == IncidentType.code)
        .where(Incident.inspection_id == inspection_id)
        .order_by(Incident.started_ms, Incident.id)
    ).all()
    observations = session.scalars(
        select(Observation)
        .where(Observation.inspection_id == inspection_id)
        .order_by(Observation.created_at, Observation.id)
    ).all()
    notes = [o for o in observations if o.content]
    kept = [(i, name) for i, name in rows if i.review_status != ReviewStatus.DISMISSED]
    data = {
        "project": inspection.project,
        "sector": inspection.sector,
        "startedAt": inspection.started_at and inspection.started_at.astimezone().isoformat(timespec="minutes"),
        "endedAt": inspection.ended_at and inspection.ended_at.astimezone().isoformat(timespec="minutes"),
        "complete": inspection.status == inspections.InspectionStatus.FINISHED,
        "ppeTime": _ppe_time(storage, inspection_id),
        "incidents": [
            {
                "ref": f"I{number}",
                "type": name,
                "trackId": incident.track_id,
                "startedMs": incident.started_ms,
                "endedMs": incident.ended_ms,
                "confidence": round(incident.confidence, 2),
            }
            for number, (incident, name) in enumerate(kept, 1)
        ],
        "observations": [
            {"ref": f"O{number}", "atMs": _elapsed_ms(inspection, note.created_at), "text": note.content}
            for number, note in enumerate(notes, 1)
        ],
        "untranscribedAudios": _untranscribed(session, inspection_id),
    }
    sources: dict[str, uuid.UUID | None] = {f"I{n}": incident.id for n, (incident, _) in enumerate(kept, 1)}
    return data, sources | {note["ref"]: None for note in data["observations"]}


def _elapsed_ms(inspection: Row, at: datetime) -> int | None:
    """None for notes written outside the inspection."""
    start, end = inspection.started_at, inspection.ended_at
    if start is None or at < start or (end is not None and at > end):
        return None
    return round((at - start).total_seconds() * 1000)


def _untranscribed(session: Session, inspection_id: uuid.UUID) -> int:
    """Notes whose audio was not processed."""
    return session.scalar(
        select(func.count())
        .select_from(Observation)
        .join(ObservationMedia, ObservationMedia.observation_id == Observation.id)
        .join(Job, Job.media_id == ObservationMedia.media_id)
        .where(
            Observation.inspection_id == inspection_id,
            Job.type == JobType.TRANSCRIBE_AUDIO,
            Job.status != JobStatus.DONE,
        )
    )


def _ppe_time(storage: LocalStorage, inspection_id: uuid.UUID) -> dict[str, Any] | None:
    try:
        return json.loads(storage.path(summary_key(str(inspection_id))).read_text()).get("ppeTime")
    except (OSError, ValueError):
        return None


def _executive_summary(draft: ReportDraft, data: dict[str, Any]) -> str:
    """Plain text, because the supervisor edits it as a single field."""
    if draft.activities:
        work = "\n".join(["Lo revisado por el supervisor:", *(f"• {activity}" for activity in draft.activities)])
    elif data["observations"]:
        work = "Las notas del supervisor no describen trabajos ni condiciones de la obra."
    else:
        work = "El supervisor no dejó notas en esta inspección."
    parts = [draft.summary, work]
    if types := dict.fromkeys(incident["type"] for incident in data["incidents"]):
        parts.append("\n".join(["Detectado por la cámara:", *(f"• {name}" for name in types)]))
    if missing := data["untranscribedAudios"]:
        parts.append(f"Notas de voz sin transcribir: {missing}.")
    return "\n\n".join(parts)


def _save(
    session: Session,
    inspection_id: uuid.UUID,
    draft: ReportDraft,
    summary: str,
    sources: dict[str, uuid.UUID | None],
    provider: str,
) -> None:
    report = _report(session, inspection_id, lock=True)
    if report is None:
        report = Report(inspection_id=inspection_id)
        session.add(report)
    elif report.status == ReportStatus.APPROVED:
        raise ReportWriterError("El informe ya está aprobado")
    report.title = draft.title[:200]
    report.summary = summary
    report.ai_draft = draft.model_dump()
    report.ai_provider = provider
    report.prompt_version = PROMPT_VERSION
    session.flush()
    session.execute(delete(ReportItem).where(ReportItem.report_id == report.id))
    order = list(sources)
    for item in sorted(draft.items, key=lambda item: order.index(item.ref)):
        session.add(
            ReportItem(
                report_id=report.id,
                incident_id=sources[item.ref],
                position=order.index(item.ref) + 1,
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
    items = session.scalars(_items(report.id))
    return ReportOut(
        id=report.id,
        title=report.title,
        summary=report.summary,
        supervisor_notes=report.supervisor_notes,
        status=report.status,
        version=report.version,
        approved_at=report.approved_at,
        items=[ReportItemOut.model_validate(item, from_attributes=True) for item in items],
    )


def _report(session: Session, inspection_id: uuid.UUID, lock: bool = False) -> Report | None:
    query = select(Report).where(Report.inspection_id == inspection_id)
    return session.scalars(query.with_for_update() if lock else query).one_or_none()


def _job(inspection_id: uuid.UUID):
    return select(Job).where(Job.idempotency_key == report_job_key(inspection_id))


def _in_progress(job: Job) -> bool:
    return job.status in (JobStatus.PENDING, JobStatus.RUNNING) and _now() - job.updated_at < STUCK_AFTER


def _items(report_id: uuid.UUID):
    return select(ReportItem).where(ReportItem.report_id == report_id).order_by(ReportItem.position)


def report_job_key(inspection_id: uuid.UUID) -> str:
    return f"report:{inspection_id}"


def _now() -> datetime:
    return datetime.now(timezone.utc)
