import json
from datetime import date, datetime, timedelta

import pytest
from fastapi.testclient import TestClient

from obravision.api.main import app
from obravision.config.settings import TIMEZONE
from obravision.database.demo import DEFAULT_FILE, DemoData, load
from obravision.database.models import HardwareKit, Incident, Inspection, InspectionPpeMetric
from obravision.database.session import get_session
from obravision.integrations.storage.local import LocalStorage, summary_key
from obravision.modules.incidents import sync
from obravision.modules.inspections.service import ensure_project, ensure_sector, ensure_supervisor

HELMET, VEST = "POSSIBLE_MISSING_HELMET", "POSSIBLE_MISSING_VEST"


@pytest.fixture
def client(session):
    app.dependency_overrides = {get_session: lambda: session}
    yield TestClient(app)
    app.dependency_overrides = {}


@pytest.fixture
def record(session):
    kit = HardwareKit(code="K1", name="Kit")
    session.add(kit)
    session.flush()
    count = 0

    def add(when, *incidents, project="Obra", sector="Norte", minutes=30):
        """Each incident is (type, minute, review)."""
        nonlocal count
        started_at = datetime.fromisoformat(when).replace(tzinfo=TIMEZONE)
        inspection = Inspection(
            kit_id=kit.id,
            sector_id=ensure_sector(session, ensure_project(session, project), sector),
            supervisor_id=ensure_supervisor(session, "S"),
            status="FINISHED",
            started_at=started_at,
            ended_at=started_at + timedelta(minutes=minutes),
        )
        session.add(inspection)
        session.flush()
        for code, minute, review in incidents:
            count += 1
            session.add(
                Incident(
                    inspection_id=inspection.id,
                    type_code=code,
                    event_id=f"E{count}",
                    started_ms=minute * 60_000,
                    confidence=0.8,
                    review_status=review,
                    reviewed_at=None if review == "PENDING" else started_at,
                )
            )
        session.flush()
        return inspection

    return add


def get(client, path, status=200, **params):
    response = client.get(f"/api/{path}", params={"project": "Obra"} | params)
    assert response.status_code == status, response.text
    return response.json()


def test_day_uses_the_clock_of_the_site(client, record):
    record("2026-12-17T10:00", (VEST, 0, "CONFIRMED"), (VEST, 1, "CONFIRMED"), (VEST, 2, "DISMISSED"))
    night = record("2026-12-18T23:50", (HELMET, 5, "PENDING"), (HELMET, 15, "PENDING"), (VEST, 1, "DISMISSED"))
    record("2026-12-18T10:00", project="Otra", sector="Sur")

    day = get(client, "summaries", date="2026-12-18")
    assert (day["from"], day["to"]) == ("2026-12-18T00:00:00-03:00", "2026-12-19T00:00:00-03:00")
    assert day["inspections"] == {"count": 1, "totalDurationMs": 1_800_000}
    # The second one happened after midnight.
    assert day["incidents"] == {HELMET: 1, VEST: 0}
    assert day["previous"] == {HELMET: 0, VEST: 2}
    assert day["byHour"] == [{"hour": 23, "helmet": 1, "vest": 0}]
    assert day["bySector"] == [{"sector": "Norte", "helmet": 1, "vest": 0}]
    assert day["review"] == {"pending": 1, "confirmed": 0, "dismissed": 1}
    assert day["inspectionsWithFindings"] == [str(night.id)]
    assert day["byDay"] is None and day["ppeTime"] is None


def test_week_goes_from_monday_to_sunday(client, record):
    record("2026-12-13T12:00", (VEST, 1, "PENDING"))
    record("2026-12-14T00:00", (VEST, 0, "PENDING"))
    record("2026-12-20T12:00", (HELMET, 1, "PENDING"), sector="Sur")
    week = get(client, "summaries", period="WEEK", date="2026-12-20")
    assert [d["date"] for d in week["byDay"]] == [f"2026-12-{day}" for day in range(14, 21)]
    assert (week["byDay"][0]["vest"], week["byDay"][6]["helmet"]) == (1, 1)
    assert week["previous"] == {HELMET: 0, VEST: 1}
    assert get(client, "summaries", period="WEEK", date="2026-12-20", sector="sur")["incidents"] == {HELMET: 1, VEST: 0}
    assert get(client, "summaries", period="WEEK", date="2026-12-20", ppe="VEST")["incidents"] == {HELMET: 0, VEST: 1}


def test_period_without_data(client, record):
    record("2026-12-18T10:00")
    empty = get(client, "summaries", date="2026-11-01")
    assert (empty["inspections"]["count"], empty["previous"], empty["ppeTime"]) == (0, None, None)
    assert empty["byHour"] == empty["bySector"] == []
    get(client, "summaries", status=404, project="Nada")
    assert client.get("/api/summaries").status_code == 422


def test_unknown_time_is_not_compliance(client, session, record):
    inspection = record("2026-12-18T10:00")
    for ppe, values in (("HELMET", (90, 10, 900)), ("VEST", (0, 0, 50))):
        names = ("present_ms", "absent_ms", "unknown_ms")
        session.add(InspectionPpeMetric(inspection_id=inspection.id, ppe_type=ppe, **dict(zip(names, values))))
    session.flush()
    ppe = get(client, "summaries", date="2026-12-18")["ppeTime"]
    assert (ppe["compliantMs"], ppe["nonCompliantMs"], ppe["unknownMs"], ppe["compliance"]) == (90, 10, 950, 0.9)
    assert ppe["byType"]["VEST"]["compliance"] is None


def test_pattern_needs_cases_on_different_days(client, record):
    twice = [(VEST, 5, "CONFIRMED"), (VEST, 20, "PENDING"), (HELMET, 3, "DISMISSED")]
    record("2026-12-14T14:00", *twice)
    record("2026-12-15T14:10", *twice, (VEST, 25, "PENDING"))
    few_days = get(client, "patterns", **{"from": "2026-12-14", "to": "2026-12-20"})
    assert few_days["patterns"] == []
    assert few_days["thresholds"] == {"minCases": 5, "minDays": 3, "windowMinutes": 90}
    assert {(c["weekday"], c["hour"], c["count"]) for c in few_days["heatmap"]} == {(1, 14, 2), (2, 14, 3)}

    record("2026-12-17T14:40", (VEST, 10, "PENDING"))
    record("2026-12-16T08:00", (VEST, 10, "PENDING"))
    record("2026-12-08T14:00", (VEST, 5, "PENDING"), (VEST, 6, "PENDING"), (VEST, 7, "PENDING"))
    (pattern,) = get(client, "patterns", **{"from": "2026-12-14", "to": "2026-12-20"})["patterns"]
    assert (pattern["sector"], pattern["type"], pattern["cases"], pattern["days"]) == ("Norte", VEST, 6, 3)
    assert (pattern["fromHour"], pattern["toHour"], pattern["weekdays"]) == (14, 15, [1, 2, 4])
    assert (pattern["shareOfType"], pattern["trendVsPrevious"]) == (0.86, 1.0)
    assert len(pattern["sampleIncidentIds"]) == 5


def test_rejects_invalid_ranges(client, record):
    record("2026-12-18T10:00")
    get(client, "patterns", status=422, **{"from": "2026-12-20", "to": "2026-12-19"})
    get(client, "patterns", status=422, **{"from": "2020-01-01", "to": "2026-12-19"})


def test_demo_history_shows_its_pattern(client, session):
    data = DemoData.model_validate_json(DEFAULT_FILE.read_text(encoding="utf-8"))
    load(session, data, date(2026, 12, 20))
    found = get(client, "patterns", project=data.project, to="2026-12-20")["patterns"]
    assert (found[0]["sector"], found[0]["type"], found[0]["fromHour"]) == ("Sector B · Acopio", VEST, 14)
    week = get(client, "summaries", project=data.project, period="WEEK", date="2026-12-20")
    assert week["inspections"]["count"] == 16 and 0.8 < week["ppeTime"]["compliance"] < 1


def test_ppe_time_is_saved_when_the_inspection_ends(session, tmp_path, record):
    storage = LocalStorage(tmp_path)
    inspection = record("2026-12-18T10:00")
    key = summary_key(str(inspection.id))
    sync.recover(session, storage, inspection.id)
    assert session.get(InspectionPpeMetric, (inspection.id, "HELMET")) is None
    for present in (5, 8):
        times = {"presentMs": present, "absentMs": 2, "unknownMs": 3}
        storage.save(key, json.dumps({"ppeTime": {"helmet": times, "vest": times}}).encode())
        sync.recover(session, storage, inspection.id)
    session.expire_all()
    metric = session.get(InspectionPpeMetric, (inspection.id, "HELMET"))
    assert (metric.present_ms, metric.absent_ms, metric.unknown_ms) == (8, 2, 3)


def test_incident_of_both_items_counts_once_in_each(client, record):
    record("2026-12-18T10:00", ("POSSIBLE_MISSING_HELMET_AND_VEST", 5, "CONFIRMED"), (VEST, 6, "PENDING"))
    day = get(client, "summaries", date="2026-12-18")
    assert day["incidents"] == {HELMET: 1, VEST: 2}
    assert day["review"] == {"pending": 1, "confirmed": 1, "dismissed": 0}
    assert get(client, "summaries", date="2026-12-18", ppe="HELMET")["incidents"] == {HELMET: 1, VEST: 0}
