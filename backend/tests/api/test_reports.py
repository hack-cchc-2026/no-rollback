import uuid
from contextlib import nullcontext
from datetime import datetime, timezone
from types import SimpleNamespace

import anthropic
import httpx2 as httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select

from obravision.agents import report_writer
from obravision.agents.report_writer import ClaudeReportWriter, DraftItem, ReportDraft, ReportWriterError
from obravision.api.main import app
from obravision.api.routes.reports import get_report_writer, get_session_factory
from obravision.database.models import HardwareKit, Incident, Inspection, Job, Report
from obravision.database.session import get_session
from obravision.integrations.storage.local import LocalStorage, get_storage
from obravision.modules.inspections import service as inspections
from obravision.modules.inspections.schemas import InspectionCreate


def draft(*refs):
    items = [DraftItem(incident_ref=ref, description=f"Hallazgo {ref}", recommendation="Accion") for ref in refs]
    return ReportDraft(title="Informe", summary="Resumen", items=items)


class FakeWriter:
    provider = "fake"

    def __init__(self):
        self.calls = []
        self.error = None

    def write(self, data):
        self.calls.append(data)
        if self.error:
            raise self.error
        return draft(*reversed([incident["ref"] for incident in data["incidents"]]))


@pytest.fixture
def writer():
    return FakeWriter()


@pytest.fixture
def client(session, writer, tmp_path):
    app.dependency_overrides = {
        get_session: lambda: session,
        get_session_factory: lambda: lambda: nullcontext(session),
        get_storage: lambda: LocalStorage(tmp_path),
        get_report_writer: lambda: writer,
    }
    yield TestClient(app)
    app.dependency_overrides = {}


@pytest.fixture
def inspection(session):
    session.add(HardwareKit(code="K1", name="Kit"))
    session.flush()
    body = InspectionCreate(kit_id="K1", project="Edificio A", sector="Piso 2", supervisor="Ana Soto")
    item = session.get_one(Inspection, inspections.create(session, body))
    item.status = "FINISHED"
    item.started_at = item.ended_at = datetime.now(timezone.utc)
    for number, review in enumerate(("CONFIRMED", "DISMISSED", "PENDING"), 1):
        session.add(
            Incident(
                inspection_id=item.id,
                type_code="POSSIBLE_MISSING_HELMET",
                event_id=f"E{number}",
                started_ms=number * 1000,
                confidence=0.8,
                review_status=review,
                reviewed_at=None if review == "PENDING" else datetime.now(timezone.utc),
            )
        )
    session.flush()
    return item


def test_generates_a_draft_after_the_inspection(client, session, writer, inspection):
    url = f"/api/inspections/{inspection.id}/report"
    assert client.get(url).status_code == 404
    LocalStorage.save(app.dependency_overrides[get_storage](), f"{inspection.id}/summary.json", b'{"ppeTime": {"a": 1}}')
    assert client.post(url).status_code == 202

    body = client.get(url).json()
    assert (body["generation"], body["error"], body["report"]["status"]) == ("DONE", None, "DRAFT")
    assert [(i["position"], i["description"], i["source"]) for i in body["report"]["items"]] == [
        (1, "Hallazgo I1", "AI"),
        (2, "Hallazgo I2", "AI"),
    ]
    data = writer.calls[0]
    assert [i["review"] for i in data["incidents"]] == ["CONFIRMED", "PENDING"]
    assert data["dismissedIncidents"] == 1 and data["ppeTime"] == {"a": 1}
    assert "Ana Soto" not in str(data)

    assert client.post(url).status_code == 202
    again = client.get(url).json()["report"]
    assert again["id"] == body["report"]["id"] and len(again["items"]) == 2


def test_failure_is_reported_and_can_be_retried(client, session, writer, inspection):
    url = f"/api/inspections/{inspection.id}/report"
    writer.error = ReportWriterError("Sin conexion")
    client.post(url)
    assert client.get(url).json() == {"generation": "FAILED", "error": "Sin conexion", "report": None}
    writer.error = RuntimeError("secret detail")
    client.post(url)
    assert "secret" not in client.get(url).json()["error"]
    writer.error = None
    client.post(url)
    assert client.get(url).json()["generation"] == "DONE"


def test_rejects_requests_that_do_not_apply(client, session, writer, inspection):
    url = f"/api/inspections/{inspection.id}/report"
    assert client.post(f"/api/inspections/{uuid.uuid4()}/report").status_code == 404
    inspection.status = "ACTIVE"
    session.flush()
    assert client.post(url).status_code == 409
    inspection.status = "FINISHED"
    client.post(url)

    job = session.scalars(select(Job)).one()
    job.status = "RUNNING"
    session.flush()
    assert client.post(url).json()["generation"] == "RUNNING"
    assert len(writer.calls) == 1

    job.status = "DONE"
    report = session.scalars(select(Report)).one()
    report.status, report.approved_at = "APPROVED", datetime.now(timezone.utc)
    session.flush()
    assert client.post(url).status_code == 409


def fake_claude(monkeypatch, answers):
    def parse(**kwargs):
        answer = answers.pop(0)
        if isinstance(answer, Exception):
            raise answer
        return answer

    client = SimpleNamespace(messages=SimpleNamespace(parse=parse))
    monkeypatch.setattr(report_writer.anthropic, "Anthropic", lambda **_: client)


def answer(*refs, stop_reason="end_turn"):
    return SimpleNamespace(stop_reason=stop_reason, parsed_output=draft(*refs))


def test_writer_only_accepts_the_incidents_it_received(monkeypatch):
    data = {"incidents": [{"ref": "I1"}, {"ref": "I2"}]}
    answers = [answer("I1", "I9"), answer("I2", "I1")]
    fake_claude(monkeypatch, answers)
    assert len(ClaudeReportWriter("test-model").write(data).items) == 2
    assert answers == []
    fake_claude(monkeypatch, [answer("I1"), answer("I1", "I1", "I2")])
    with pytest.raises(ReportWriterError, match="no coincide"):
        ClaudeReportWriter("test-model").write(data)


def test_writer_explains_api_failures(monkeypatch):
    request = httpx.Request("POST", "http://claude")
    failures = {
        "conexión": anthropic.APIConnectionError(request=request),
        "clave": anthropic.AuthenticationError("x", response=httpx.Response(401, request=request), body=None),
        "Falta configurar": TypeError("no credentials"),
        "rechazó": answer(stop_reason="refusal"),
    }
    for message, failure in failures.items():
        fake_claude(monkeypatch, [failure])
        with pytest.raises(ReportWriterError, match=message):
            ClaudeReportWriter("test-model").write({"incidents": []})
