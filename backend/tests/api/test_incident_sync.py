import json
import uuid
from contextlib import nullcontext

import pytest
from fastapi.testclient import TestClient

from obravision.api.main import app
from obravision.database.models import HardwareKit
from obravision.database.session import get_session, get_session_factory
from obravision.integrations.storage.local import (
    LocalStorage,
    events_key,
    evidence_key,
    get_storage,
    recording_key,
)
from obravision.integrations.vision_client.client import get_vision_client
from obravision.modules.incidents import sync
from obravision.modules.inspections import service as inspections
from obravision.modules.inspections.schemas import InspectionCreate


class FakeVision:
    def start(self, session_id, source=None):
        pass

    def stop(self, session_id):
        return True


@pytest.fixture
def storage(tmp_path):
    return LocalStorage(tmp_path)


@pytest.fixture
def client(session, storage):
    app.dependency_overrides = {
        get_session: lambda: session,
        get_session_factory: lambda: lambda: nullcontext(session),
        get_storage: lambda: storage,
        get_vision_client: FakeVision,
    }
    yield TestClient(app)
    app.dependency_overrides = {}


@pytest.fixture
def base(client, session):
    session.add(HardwareKit(code="K1", name="Kit"))
    session.flush()
    body = InspectionCreate(kit_id="K1", project="A", sector="B", supervisor="C")
    url = f"/api/inspections/{inspections.create(session, body)}"
    client.post(f"{url}/start")
    return url


def event(session_id, event_id, kind="INCIDENT_DETECTED", elapsed=4000, evidence=()):
    return {
        "schemaVersion": "1.0",
        "eventId": event_id,
        "eventType": kind,
        "sessionId": session_id,
        "deviceId": "CAM-001",
        "elapsedMs": elapsed,
        "frameId": 1,
        "trackId": 1,
        "incident": {
            "type": "POSSIBLE_MISSING_VEST",
            "confidence": 0.8,
            "durationMs": 3000,
            "requiresHumanReview": True,
        },
        "evidenceIds": list(evidence),
    }


def write_log(storage, base, *events, tail=""):
    session_id = base.rsplit("/", 1)[1]
    lines = [json.dumps(event(session_id, *args)) for args in events]
    storage.save(events_key(session_id), ("\n".join(lines) + "\n" + tail).encode())


def test_stopping_recovers_lost_incidents(client, storage, base):
    storage.save(evidence_key(base.rsplit("/", 1)[1], "photo1"), b"jpeg")
    detected = ("E1", "INCIDENT_DETECTED", 4000, ["photo1"])
    write_log(storage, base, detected, ("E1", "INCIDENT_ENDED", 9000))
    assert client.get(f"{base}/incidents").json() == []

    assert client.post(f"{base}/stop").json()["status"] == "FINISHED"
    (incident,) = client.get(f"{base}/incidents").json()
    assert (incident["startedMs"], incident["endedMs"], len(incident["photoUrls"])) == (1000, 9000, 1)


def test_sync_is_repeatable_and_keeps_reviews(client, storage, base):
    write_log(storage, base, ("E1",))
    assert client.post(f"{base}/sync").json() == {"recoveredIncidents": 1, "unreadableEvents": 0}
    incident = client.get(f"{base}/incidents").json()[0]
    client.patch(f"/api/incidents/{incident['id']}", json={"reviewStatus": "DISMISSED"})

    # The worker may be writing the last line.
    write_log(storage, base, ("E1",), ("E2",), tail='{"schemaVersion": "1.')
    assert client.post(f"{base}/sync").json() == {"recoveredIncidents": 1, "unreadableEvents": 1}
    reviews = {i["reviewStatus"] for i in client.get(f"{base}/incidents").json()}
    assert reviews == {"DISMISSED", "PENDING"}
    assert client.post(f"{base}/sync").json()["recoveredIncidents"] == 0


def test_sync_registers_the_video_only_after_the_end(client, storage, base):
    storage.save(recording_key(base.rsplit("/", 1)[1]), b"mp4")
    client.post(f"{base}/sync")
    assert client.get(f"{base}/video").status_code == 404
    client.post(f"{base}/stop")
    client.post(f"{base}/sync")
    assert client.get(f"{base}/video").content == b"mp4"


def test_failed_sync_does_not_block_the_stop(client, storage, base, monkeypatch):
    def broken(*args):
        raise OSError("disk")

    monkeypatch.setattr(sync, "recover", broken)
    assert client.post(f"{base}/stop").json()["status"] == "FINISHED"
    assert client.get(base).json()["status"] == "FINISHED"


def test_ignores_events_of_another_session(client, storage, base):
    other = json.dumps(event(str(uuid.uuid4()), "E1"))
    write_log(storage, base, tail=other)
    assert client.post(f"{base}/sync").json() == {"recoveredIncidents": 0, "unreadableEvents": 1}
    assert client.post(f"/api/inspections/{uuid.uuid4()}/sync").status_code == 404
