import uuid

import pytest
from fastapi.testclient import TestClient

from obravision.api.main import app
from obravision.database.models import HardwareKit, Media
from obravision.database.session import get_session
from obravision.integrations.storage.local import LocalStorage, evidence_key, get_storage
from obravision.modules.incidents import service as incidents
from obravision.modules.incidents.schemas import IncidentEventIn
from obravision.modules.inspections import service as inspections
from obravision.modules.inspections.schemas import InspectionCreate


@pytest.fixture
def storage(tmp_path):
    return LocalStorage(tmp_path)


@pytest.fixture
def client(session, storage):
    app.dependency_overrides = {get_session: lambda: session, get_storage: lambda: storage}
    yield TestClient(app, base_url="http://192.168.1.10:8000")
    app.dependency_overrides = {}


@pytest.fixture
def inspection_id(session):
    session.add(HardwareKit(code="K1", name="Kit"))
    session.flush()
    return str(inspections.create(session, InspectionCreate(kit_id="K1", project="A", sector="B", supervisor="C")))


def record(session, storage, inspection_id, event_id, elapsed, evidence=()):
    event = IncidentEventIn.model_validate(
        {
            "schemaVersion": "1.0",
            "eventId": event_id,
            "eventType": "INCIDENT_DETECTED",
            "sessionId": inspection_id,
            "deviceId": "CAM-001",
            "elapsedMs": elapsed,
            "frameId": 10,
            "trackId": 1,
            "incident": {
                "type": "POSSIBLE_MISSING_HELMET",
                "confidence": 0.8,
                "durationMs": 1000,
                "requiresHumanReview": True,
            },
            "evidenceIds": list(evidence),
        }
    )
    incidents.record_event(session, storage, event)


def test_lists_incidents_in_order_with_their_photos(client, session, storage, inspection_id):
    storage.save(evidence_key(inspection_id, "photo1"), b"jpeg")
    record(session, storage, inspection_id, "E2", 9000, ["lost"])
    record(session, storage, inspection_id, "E1", 4000, ["photo1"])

    first, second = client.get(f"/api/inspections/{inspection_id}/incidents").json()
    assert (first["startedMs"], first["type"], first["reviewStatus"]) == (3000, "POSSIBLE_MISSING_HELMET", "PENDING")
    assert first["typeName"]
    assert (second["startedMs"], second["photoUrls"]) == (8000, [])

    (url,) = first["photoUrls"]
    assert url.startswith("http://192.168.1.10:8000/api/photos/")
    photo = client.get(url)
    assert (photo.content, photo.headers["content-type"]) == (b"jpeg", "image/jpeg")
    storage.path(evidence_key(inspection_id, "photo1")).unlink()
    assert client.get(url).status_code == 404


def test_review_can_be_changed_and_undone(client, session, storage, inspection_id):
    record(session, storage, inspection_id, "E1", 4000)
    list_url = f"/api/inspections/{inspection_id}/incidents"
    url = f"/api/incidents/{client.get(list_url).json()[0]['id']}"

    confirmed = client.patch(url, json={"reviewStatus": "CONFIRMED"}).json()
    assert confirmed["reviewStatus"] == "CONFIRMED" and confirmed["reviewedAt"]
    assert client.patch(url, json={"reviewStatus": "CONFIRMED"}).json() == confirmed
    assert client.patch(url, json={"reviewStatus": "DISMISSED"}).json()["reviewStatus"] == "DISMISSED"
    assert client.get(list_url).json()[0]["reviewStatus"] == "DISMISSED"
    assert client.patch(url, json={"reviewStatus": "PENDING"}).json()["reviewedAt"] is None
    assert client.patch(url, json={"reviewStatus": "OTHER"}).status_code == 422


def test_photos_without_protection_are_not_served(client, session, storage, inspection_id):
    storage.save("raw.jpg", b"raw")
    media = Media(
        inspection_id=uuid.UUID(inspection_id),
        type="PHOTO",
        source="APP",
        status="PENDING",
        storage_key="raw.jpg",
        content_type="image/jpeg",
    )
    session.add(media)
    session.flush()
    assert client.get(f"/api/photos/{media.id}").status_code == 404


def test_unknown_ids_and_empty_inspection(client, inspection_id):
    assert client.get(f"/api/inspections/{inspection_id}/incidents").json() == []
    unknown = uuid.uuid4()
    assert client.get(f"/api/inspections/{unknown}/incidents").status_code == 404
    assert client.patch(f"/api/incidents/{unknown}", json={"reviewStatus": "CONFIRMED"}).status_code == 404
    assert client.get(f"/api/photos/{unknown}").status_code == 404
