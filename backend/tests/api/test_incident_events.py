import uuid

import httpx2 as httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select

from obravision.api.main import app
from obravision.api.routes.events import get_storage
from obravision.computer_vision.adapters.events import http as http_events
from obravision.database.models import HardwareKit, Incident, IncidentMedia, Media
from obravision.database.session import get_session
from obravision.integrations.storage.local import LocalStorage, evidence_key
from obravision.modules.incidents.service import photo_ids
from obravision.modules.inspections import service
from obravision.modules.inspections.schemas import InspectionCreate

URL = "/internal/events/incident"


@pytest.fixture
def storage(tmp_path):
    return LocalStorage(tmp_path)


@pytest.fixture
def client(session, storage):
    app.dependency_overrides = {get_session: lambda: session, get_storage: lambda: storage}
    yield TestClient(app, client=("127.0.0.1", 5000))
    app.dependency_overrides = {}


@pytest.fixture
def inspection_id(session):
    session.add(HardwareKit(code="K1", name="Kit"))
    session.flush()
    return str(service.create(session, InspectionCreate(kit_id="K1", project="A", sector="B", supervisor="C")))


def event(session_id, kind="DETECTED", elapsed=4000, duration=3000, evidence=(), **changes):
    return {
        "schemaVersion": "1.0",
        "eventId": "E1",
        "eventType": f"INCIDENT_{kind}",
        "sessionId": session_id,
        "deviceId": "CAM-001",
        "elapsedMs": elapsed,
        "frameId": 10,
        "trackId": 1,
        "incident": {
            "type": "POSSIBLE_MISSING_HELMET",
            "confidence": 0.8,
            "durationMs": duration,
            "requiresHumanReview": True,
        },
        "evidenceIds": list(evidence),
    } | changes


def test_repeated_events_store_one_incident_and_the_photo_path(client, session, storage, inspection_id):
    key = evidence_key(inspection_id, "photo1")
    storage.save(key, b"jpeg")
    detected = event(inspection_id, evidence=["photo1"])
    ended = event(inspection_id, "ENDED", elapsed=9000, duration=8000)
    for body in (detected, detected, ended, ended, detected):
        assert client.post(URL, json=body).status_code == 204

    incident = session.scalars(select(Incident)).one()
    assert (incident.started_ms, incident.ended_ms, incident.review_status) == (1000, 9000, "PENDING")
    media = session.scalars(select(Media)).one()
    assert (media.storage_key, media.size_bytes, media.status) == (key, 4, "READY")
    assert session.scalars(select(IncidentMedia)).one().media_id == media.id


def test_photos_keep_the_order_of_their_names(client, session, storage, inspection_id):
    names = [f"E1-{number}" for number in range(1, 7)]
    for name in names:
        storage.save(evidence_key(inspection_id, name), b"jpeg")
    assert client.post(URL, json=event(inspection_id, evidence=reversed(names))).status_code == 204
    incident_id = session.scalars(select(Incident.id)).one()
    keys = [session.get(Media, media_id).storage_key for media_id in photo_ids(session, [incident_id])[incident_id]]
    assert keys == [evidence_key(inspection_id, name) for name in names]


def test_end_without_detection_still_creates_the_incident(client, session, inspection_id):
    assert client.post(URL, json=event(inspection_id, "ENDED", elapsed=9000, duration=8000)).status_code == 204
    incident = session.scalars(select(Incident)).one()
    assert (incident.started_ms, incident.ended_ms) == (1000, 9000)


def test_missing_photo_is_marked_as_failed(client, session, inspection_id):
    assert client.post(URL, json=event(inspection_id, evidence=["lost"])).status_code == 204
    assert session.scalars(select(Media.status)).one() == "FAILED"


def test_rejects_invalid_events(client, session, inspection_id):
    assert client.post(URL, json=event("TEST-1")).status_code == 404
    assert client.post(URL, json=event(str(uuid.uuid4()))).status_code == 404
    assert client.post(URL, json=event(inspection_id, evidence=["../x"])).status_code == 422
    assert client.post(URL, json=event(inspection_id, schemaVersion="2.0")).status_code == 422
    remote = TestClient(app, client=("192.168.1.50", 5000))
    assert remote.post(URL, json=event(inspection_id)).status_code == 403
    assert session.scalars(select(Incident)).all() == []


def test_publisher_retries_and_reports_failures(monkeypatch):
    monkeypatch.setattr(http_events, "RETRY_DELAY_S", 0)
    answers = []

    def handle(request):
        answer = answers.pop(0)
        if isinstance(answer, Exception):
            raise answer
        return httpx.Response(answer)

    publisher = http_events.HttpEventPublisher("http://api", httpx.MockTransport(handle))
    for sequence in ([httpx.ConnectError("x"), 204], [404]):
        answers[:] = sequence
        publisher.publish(event("TEST-1"))
        assert answers == []
    for sequence in ([httpx.ConnectError("x"), httpx.ConnectError("x")], [500]):
        answers[:] = sequence
        with pytest.raises(httpx.HTTPError):
            publisher.publish(event("TEST-1"))


@pytest.mark.parametrize("reviewed, code", [(False, "POSSIBLE_MISSING_HELMET_AND_VEST"), (True, "POSSIBLE_MISSING_HELMET")])
def test_second_item_is_added_unless_already_reviewed(client, session, inspection_id, reviewed, code):
    client.post(URL, json=event(inspection_id))
    incident = session.scalars(select(Incident)).one()
    if reviewed:
        assert client.patch(f"/api/incidents/{incident.id}", json={"reviewStatus": "CONFIRMED"}).status_code == 200
    ended = event(inspection_id, "ENDED", elapsed=9000, duration=8000)
    ended["incident"]["type"] = "POSSIBLE_MISSING_HELMET_AND_VEST"
    assert client.post(URL, json=ended).status_code == 204
    session.refresh(incident)
    assert (incident.type_code, incident.ended_ms) == (code, 9000)
