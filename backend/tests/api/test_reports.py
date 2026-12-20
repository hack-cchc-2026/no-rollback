import uuid
from contextlib import nullcontext
from datetime import datetime, timedelta, timezone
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
from obravision.database.models import HardwareKit, Incident, Inspection, Job, Observation, Report
from obravision.database.session import get_session
from obravision.integrations.storage.local import LocalStorage, get_storage
from obravision.integrations.transcription.whisper import TranscriptionError, get_transcriber
from obravision.modules.inspections import service as inspections
from obravision.modules.inspections.schemas import InspectionCreate
from obravision.modules.observations import service as observations
from obravision.modules.reports import service


def draft(*refs):
    items = [DraftItem(ref=ref, description=f"Hallazgo {ref}", recommendation="Accion") for ref in refs]
    return ReportDraft(title="Informe", summary="Resumen", activities=[], items=items)


class FakeWriter:
    provider = "fake"

    def __init__(self):
        self.calls = []
        self.error = None

    def write(self, data):
        self.calls.append(data)
        if self.error:
            raise self.error
        return draft(*reversed([source["ref"] for source in (*data["incidents"], *data["observations"])]))


class FakeTranscriber:
    provider = "fake"
    language = "es"
    error = None

    def transcribe(self, audio):
        if self.error:
            raise self.error
        return "Nota dictada"


@pytest.fixture
def writer():
    return FakeWriter()


@pytest.fixture
def transcriber():
    return FakeTranscriber()


@pytest.fixture
def client(session, writer, transcriber, tmp_path):
    app.dependency_overrides = {
        get_session: lambda: session,
        get_session_factory: lambda: lambda: nullcontext(session),
        get_storage: lambda: LocalStorage(tmp_path),
        get_report_writer: lambda: writer,
        get_transcriber: lambda: transcriber,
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
    # The review can change after the draft, so the writer never sees it.
    assert len(data["incidents"]) == 2 and "review" not in data["incidents"][0]
    assert "dismissedIncidents" not in data and data["ppeTime"] == {"a": 1}
    assert "Ana Soto" not in str(data)

    assert client.post(url).status_code == 202
    again = client.get(url).json()["report"]
    assert again["id"] == body["report"]["id"] and len(again["items"]) == 2


def add_note(session, inspection, text, seconds):
    created_at = inspection.started_at + timedelta(seconds=seconds)
    session.add(Observation(inspection_id=inspection.id, content=text, created_at=created_at))
    session.flush()


def add_audio(session, inspection):
    storage = app.dependency_overrides[get_storage]()
    observations.add(session, storage, inspection.id, None, b"\x00\x00\x00\x18ftypM4A ", 1000)


def test_observations_are_findings_after_the_incidents(client, session, writer, inspection):
    url = f"/api/inspections/{inspection.id}/report"
    inspection.ended_at = inspection.started_at + timedelta(seconds=60)
    add_note(session, inspection, "Baranda suelta", 5)
    add_note(session, inspection, "Escrita al cierre", 90)
    client.post(url)

    assert writer.calls[0]["observations"] == [
        {"ref": "O1", "atMs": 5000, "text": "Baranda suelta"},
        {"ref": "O2", "atMs": None, "text": "Escrita al cierre"},
    ]
    items = client.get(url).json()["report"]["items"]
    assert [i["description"] for i in items] == ["Hallazgo I1", "Hallazgo I2", "Hallazgo O1", "Hallazgo O2"]
    assert [i["incidentId"] is None for i in items] == [False, False, True, True]


def test_report_waits_for_the_transcriptions(client, session, writer, transcriber, inspection):
    url = f"/api/inspections/{inspection.id}/report"
    add_audio(session, inspection)
    client.post(url)
    assert [o["text"] for o in writer.calls[0]["observations"]] == ["Nota dictada"]
    assert writer.calls[0]["untranscribedAudios"] == 0

    transcriber.error = TranscriptionError("Falta Whisper")
    add_audio(session, inspection)
    client.post(url)
    assert len(writer.calls[1]["observations"]) == 1
    assert writer.calls[1]["untranscribedAudios"] == 1


def edited(report, **changes):
    items = [{k: i[k] for k in ("id", "description", "recommendation", "severity")} for i in report["items"]]
    body = {k: report[k] for k in ("version", "title", "summary", "supervisorNotes")}
    return body | {"items": items} | changes


def test_supervisor_corrects_the_report(client, inspection):
    url = f"/api/inspections/{inspection.id}/report"
    client.post(url)
    report = client.get(url).json()["report"]
    assert {i["severity"] for i in report["items"]} == {None}

    second = edited(report)["items"][1] | {"severity": "CRITICAL", "description": "Corregido"}
    added = {"description": "Extintor vencido", "severity": "WARNING"}
    body = edited(report, title="Nuevo", supervisorNotes="Nota", items=[added, second])
    saved = client.put(url, json=body).json()["report"]
    assert (saved["title"], saved["supervisorNotes"]) == ("Nuevo", "Nota")
    assert [(i["position"], i["description"], i["severity"], i["source"]) for i in saved["items"]] == [
        (1, "Extintor vencido", "WARNING", "HUMAN"),
        (2, "Corregido", "CRITICAL", "AI"),
    ]
    assert saved["version"] > report["version"]
    assert client.put(url, json=body).status_code == 409

    only_items = edited(saved, items=edited(saved)["items"][:1])
    assert client.put(url, json=only_items).json()["report"]["version"] > saved["version"]


def test_approval_needs_reviews_and_severities(client, session, inspection):
    url = f"/api/inspections/{inspection.id}/report"
    client.post(url)
    report = client.get(url).json()["report"]

    def approve():
        return client.post(f"{url}/approve", json={"version": client.get(url).json()["report"]["version"]})

    assert approve().json()["detail"] == "Some incidents are still pending review"
    confirmed, pending = report["items"]
    client.patch(f"/api/incidents/{pending['incidentId']}", json={"reviewStatus": "DISMISSED"})
    assert approve().json()["detail"] == "Some findings have no severity"
    items = edited(report)["items"]
    items[0]["severity"] = "WARNING"
    client.put(url, json=edited(report, items=items))
    assert client.post(f"{url}/approve", json={"version": report["version"]}).status_code == 409

    approved = approve().json()["report"]
    assert approved["status"] == "APPROVED" and approved["approvedAt"]
    assert [i["id"] for i in approved["items"]] == [confirmed["id"]]
    assert client.put(url, json=edited(approved)).status_code == 409
    assert approve().status_code == 409
    assert client.post(url).status_code == 409


def test_rejects_edits_that_do_not_apply(client, session, inspection):
    url = f"/api/inspections/{inspection.id}/report"
    empty = {"version": 1, "title": "T", "summary": "S", "items": []}
    assert client.put(url, json=empty).status_code == 404
    assert client.post(f"{url}/approve", json={"version": 1}).status_code == 404
    client.post(url)
    report = client.get(url).json()["report"]
    foreign = {"id": str(uuid.uuid4()), "description": "x"}
    repeated = [edited(report)["items"][0]] * 2
    for items in ([foreign], repeated):
        assert client.put(url, json=edited(report, items=items)).status_code == 422
    session.scalars(select(Job)).one().status = "RUNNING"
    session.flush()
    assert client.put(url, json=edited(report)).status_code == 409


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
    data = {"incidents": [{"ref": "I1"}], "observations": [{"ref": "O1"}]}
    answers = [answer("I1", "I9"), answer("O1", "I1")]
    fake_claude(monkeypatch, answers)
    assert len(ClaudeReportWriter("test-model").write(data).items) == 2
    assert answers == []
    fake_claude(monkeypatch, [answer("I1"), answer("I1", "I1", "O1")])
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
            ClaudeReportWriter("test-model").write({"incidents": [], "observations": []})


def test_executive_summary_lists_the_work_of_the_supervisor():
    data = {
        "incidents": [{"type": "Posible falta de casco"}, {"type": "Posible falta de casco"}],
        "observations": [{"ref": "O1"}],
        "untranscribedAudios": 1,
    }
    written = draft("O1")
    written.activities = ["Revisó los andamios.", "Pidió cerrar el paso."]
    assert service._executive_summary(written, data) == (
        "Resumen\n\n"
        "Lo revisado por el supervisor:\n• Revisó los andamios.\n• Pidió cerrar el paso.\n\n"
        "Detectado por la cámara:\n• Posible falta de casco\n\n"
        "Notas de voz sin transcribir: 1."
    )
    written.activities = []
    assert "no describen trabajos" in service._executive_summary(written, data)
    empty = {"incidents": [], "observations": [], "untranscribedAudios": 0}
    assert service._executive_summary(written, empty) == "Resumen\n\nEl supervisor no dejó notas en esta inspección."
