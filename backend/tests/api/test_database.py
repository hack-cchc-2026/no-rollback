import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path

import pytest
from alembic import command
from alembic.autogenerate import compare_metadata
from alembic.config import Config
from alembic.migration import MigrationContext
from sqlalchemy import create_engine, select, text
from sqlalchemy.exc import IntegrityError, OperationalError
from sqlalchemy.orm import Session
from sqlalchemy.orm.exc import StaleDataError

from obravision.config.settings import get_settings
from obravision.database.models import (
    Base,
    HardwareKit,
    Incident,
    IncidentMedia,
    Inspection,
    Job,
    Media,
    Observation,
    ObservationMedia,
    Project,
    Report,
    Sector,
    Supervisor,
    Transcription,
)

NOW = datetime.now(timezone.utc)


@pytest.fixture(scope="module")
def connection():
    """Migrated throwaway schema, so tests never touch application data."""
    engine = create_engine(get_settings().database_url)
    try:
        conn = engine.connect()
    except OperationalError:
        pytest.skip("PostgreSQL is not available")
    schema = f"test_{uuid.uuid4().hex}"
    conn.execute(text(f"CREATE SCHEMA {schema}"))
    conn.execute(text(f"SET search_path TO {schema}"))
    conn.commit()
    config = Config(Path(__file__).parents[2] / "alembic.ini")
    config.attributes["connection"] = conn
    try:
        command.upgrade(config, "head")
        conn.commit()
        yield conn
    finally:
        conn.rollback()
        conn.execute(text(f"DROP SCHEMA {schema} CASCADE"))
        conn.commit()
        conn.close()


@pytest.fixture
def session(connection):
    connection.rollback()
    transaction = connection.begin()
    with Session(connection, join_transaction_mode="create_savepoint") as s:
        yield s
    transaction.rollback()


@pytest.fixture
def inspection(session):
    kit = HardwareKit(code="KIT", name="Kit")
    project = Project(name="Edificio A")
    supervisor = Supervisor(full_name="Test")
    session.add_all([kit, project, supervisor])
    session.flush()
    sector = Sector(project_id=project.id, name="Piso 2")
    session.add(sector)
    session.flush()
    item = Inspection(
        kit_id=kit.id, sector_id=sector.id, supervisor_id=supervisor.id, status="ACTIVE", started_at=NOW
    )
    session.add(item)
    session.flush()
    return item


def make_incident(inspection, **changes):
    values = {
        "inspection_id": inspection.id,
        "type_code": "POSSIBLE_MISSING_HELMET",
        "event_id": uuid.uuid4().hex,
        "started_ms": 1000,
        "confidence": 0.9,
    }
    return Incident(**values | changes)


def make_media(inspection, media_type="PHOTO"):
    return Media(
        inspection_id=inspection.id,
        type=media_type,
        source="APP",
        storage_key=uuid.uuid4().hex,
        content_type="application/octet-stream",
    )


def rejects(session, item):
    with pytest.raises(IntegrityError), session.begin_nested():
        session.add(item)
        session.flush()


def test_migrations_match_models(connection):
    assert compare_metadata(MigrationContext.configure(connection), Base.metadata) == []


def test_kit_allows_one_active_inspection(session, inspection):
    def another():
        return Inspection(
            kit_id=inspection.kit_id,
            sector_id=inspection.sector_id,
            supervisor_id=inspection.supervisor_id,
            status="STARTING",
        )

    rejects(session, another())
    inspection.status = "FINISHED"
    session.flush()
    session.add(another())
    session.flush()


def test_names_ignore_case(session, inspection):
    rejects(session, Project(name="EDIFICIO a"))


def test_incident_rules(session, inspection):
    session.add(make_incident(inspection, event_id="EVT-1"))
    session.flush()
    rejects(session, make_incident(inspection, event_id="EVT-1"))
    rejects(session, make_incident(inspection, confidence=1.5))
    rejects(session, make_incident(inspection, ended_ms=500))
    rejects(session, make_incident(inspection, type_code="OTHER"))
    rejects(session, make_incident(inspection, review_status="CONFIRMED"))
    session.add(make_incident(inspection, review_status="CONFIRMED", reviewed_at=NOW))
    session.flush()


def test_inspection_cannot_end_before_it_starts(session, inspection):
    with pytest.raises(IntegrityError), session.begin_nested():
        inspection.ended_at = NOW - timedelta(seconds=1)
        session.flush()


def test_incident_with_photos_and_audio_note(session, inspection):
    incident = make_incident(inspection)
    note = Observation(inspection_id=inspection.id)
    photos = [make_media(inspection), make_media(inspection)]
    audio = make_media(inspection, "AUDIO")
    session.add_all([incident, note, *photos, audio])
    session.flush()
    session.add_all(
        [
            *(IncidentMedia(incident_id=incident.id, media_id=m.id) for m in (*photos, audio)),
            ObservationMedia(observation_id=note.id, media_id=audio.id),
            Job(type="TRANSCRIBE_AUDIO", media_id=audio.id, idempotency_key=f"transcribe:{audio.id}"),
            Transcription(media_id=audio.id, text="hola", language="es", provider="test"),
        ]
    )
    session.flush()
    rejects(session, Job(type="TRANSCRIBE_AUDIO", inspection_id=inspection.id, idempotency_key="wrong-target"))

    session.delete(inspection)
    session.flush()
    for model in (Incident, Observation, Media, IncidentMedia, Job, Transcription):
        assert session.scalars(select(model)).first() is None


def test_report_rejects_outdated_edit(session, inspection):
    report = Report(inspection_id=inspection.id, title="Informe", summary="")
    session.add(report)
    session.flush()
    session.execute(text("UPDATE report SET version = version + 1"))
    report.title = "Otro"
    with pytest.raises(StaleDataError):
        session.flush()
