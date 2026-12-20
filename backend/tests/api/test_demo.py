from datetime import date, datetime, timezone

import pytest
from pydantic import ValidationError
from sqlalchemy import func, select

from obravision.database.demo import DEFAULT_FILE, DemoData, clear, load
from obravision.database.models import (
    HardwareKit,
    Incident,
    Inspection,
    InspectionPpeMetric,
    Observation,
    Project,
    Report,
    ReportItem,
    Sector,
)
from obravision.modules.inspections.service import ensure_project, ensure_sector, ensure_supervisor
from obravision.modules.reports import service as reports

SUNDAY = date(2026, 12, 20)
MODELS = (Project, Sector, Inspection, Incident, InspectionPpeMetric, Observation, Report, ReportItem)


@pytest.fixture
def data():
    return DemoData.model_validate_json(DEFAULT_FILE.read_text(encoding="utf-8"))


def snapshot(session):
    rows = session.execute(
        select(Incident.id, Incident.inspection_id, Incident.started_ms, Incident.review_status).order_by(Incident.id)
    )
    return [session.scalar(select(func.count()).select_from(m)) for m in MODELS], rows.all()


def test_loading_twice_gives_the_same_rows(session, data):
    load(session, data, SUNDAY)
    first = snapshot(session)
    assert all(first[0])
    load(session, data, SUNDAY)
    assert snapshot(session) == first


def test_history_is_coherent(session, data):
    load(session, data, SUNDAY)
    inspections = session.scalars(select(Inspection).order_by(Inspection.started_at)).all()
    assert inspections[-1].ended_at < datetime(2026, 12, 20, 3, tzinfo=timezone.utc)
    for inspection in inspections:
        length = (inspection.ended_at - inspection.started_at).total_seconds() * 1000
        incidents = session.scalars(select(Incident).where(Incident.inspection_id == inspection.id)).all()
        assert all(0 <= i.started_ms < i.ended_ms <= length for i in incidents)
        metrics = {
            m.ppe_type: m
            for m in session.scalars(
                select(InspectionPpeMetric).where(InspectionPpeMetric.inspection_id == inspection.id)
            )
        }
        for code, ppe in (("POSSIBLE_MISSING_HELMET", "HELMET"), ("POSSIBLE_MISSING_VEST", "VEST")):
            assert metrics[ppe].absent_ms == sum(i.ended_ms - i.started_ms for i in incidents if i.type_code == code)
        report = session.scalar(select(Report).where(Report.inspection_id == inspection.id))
        if report is not None:
            assert reports.state(session, inspection.id).report.status == "APPROVED"
        assert (report is None) == any(i.review_status == "PENDING" for i in incidents) or not incidents
    unrated = select(func.count()).select_from(ReportItem).where(ReportItem.severity.is_(None))
    assert session.scalar(unrated) == 0


def test_changes_in_the_file_replace_the_history(session, data):
    load(session, data, SUNDAY)
    kept = data.inspections[0]
    changed = data.model_copy(update={"project": "Otra (simulada)", "inspections": [kept], "weekly_factor": [0, 0]})
    load(session, changed, SUNDAY)
    assert session.scalars(select(Project.name)).all() == ["Otra (simulada)"]
    assert session.scalars(select(Sector.name)).all() == [kept.sector]
    assert session.scalar(select(func.count()).select_from(Inspection)) == 12
    assert session.scalar(select(func.count()).select_from(Incident)) == 0


def test_real_inspections_are_never_touched(session, data):
    load(session, data, SUNDAY)
    kit = HardwareKit(code="OV-KIT-001", name="Real")
    session.add(kit)
    session.flush()
    # Even inside the simulated project.
    sector = ensure_sector(session, ensure_project(session, data.project), data.inspections[0].sector)
    real = Inspection(kit_id=kit.id, sector_id=sector, supervisor_id=ensure_supervisor(session, "Real"))
    session.add(real)
    session.flush()
    real_id = real.id
    load(session, data, SUNDAY)
    clear(session, data.kit)
    assert session.scalars(select(Inspection.id)).all() == [real_id]
    assert session.scalars(select(HardwareKit.code)).all() == ["OV-KIT-001"]
    assert session.scalars(select(Sector.id)).all() == [sector]


def test_keeps_what_the_app_recorded_with_the_simulated_kit(session, data):
    load(session, data, SUNDAY)
    kit_id = session.scalar(select(HardwareKit.id).where(HardwareKit.code == data.kit))
    sector = ensure_sector(session, ensure_project(session, data.project), data.inspections[0].sector)
    real = Inspection(kit_id=kit_id, sector_id=sector, supervisor_id=ensure_supervisor(session, "Real"))
    session.add(real)
    session.flush()
    real_id, simulated = real.id, session.scalar(select(func.count()).select_from(Inspection)) - 1
    load(session, data, SUNDAY)
    assert session.get(Inspection, real_id) is not None
    assert session.scalar(select(func.count()).select_from(Inspection)) == simulated + 1
    clear(session, data.kit)
    assert session.scalars(select(Inspection.id)).all() == [real_id]
    assert session.scalars(select(HardwareKit.code)).all() == [data.kit]


def test_rejects_unsafe_or_impossible_files(data):
    values = data.model_dump()
    with pytest.raises(ValidationError, match="kit"):
        DemoData.model_validate(values | {"kit": "OV-KIT-001"})
    with pytest.raises(ValidationError, match="overlaps"):
        DemoData.model_validate(values | {"inspections": [values["inspections"][0]] * 2})
