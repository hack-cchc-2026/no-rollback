import uuid
from contextlib import nullcontext

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import delete, select

from obravision.api import uploads
from obravision.api.main import app
from obravision.database.models import HardwareKit, Job, Observation
from obravision.database.session import get_session, get_session_factory
from obravision.integrations.storage.local import LocalStorage, get_storage
from obravision.integrations.vision_client.client import InvalidPhoto, VisionOffline, get_vision_client
from obravision.integrations.transcription.whisper import TranscriptionError, get_transcriber
from obravision.modules.incidents import service as incidents
from obravision.modules.incidents.schemas import IncidentEventIn
from obravision.modules.inspections import service as inspections
from obravision.modules.inspections.schemas import InspectionCreate

M4A = b"\x00\x00\x00\x18ftypM4A " + b"voice" * 20


class FakeVision:
    error = None

    def start(self, session_id, source=None):
        pass

    def stop(self, session_id):
        return True

    def protect_photo(self, data):
        if self.error:
            raise self.error
        return b"protected"


class FakeTranscriber:
    provider = "fake"
    language = "es"
    text = "Falta una baranda"
    error = None
    fail_times = 100

    def __init__(self):
        self.calls = 0

    def transcribe(self, audio):
        self.calls += 1
        assert audio.read_bytes() == M4A
        if self.error and self.calls <= self.fail_times:
            raise self.error
        return self.text


@pytest.fixture
def vision():
    return FakeVision()


@pytest.fixture
def transcriber():
    return FakeTranscriber()


@pytest.fixture
def client(session, tmp_path, vision, transcriber):
    app.dependency_overrides = {
        get_session: lambda: session,
        get_storage: lambda: LocalStorage(tmp_path),
        get_vision_client: lambda: vision,
        get_session_factory: lambda: lambda: nullcontext(session),
        get_transcriber: lambda: transcriber,
    }
    yield TestClient(app, base_url="http://192.168.1.10:8000")
    app.dependency_overrides = {}


@pytest.fixture
def inspection_id(session):
    session.add(HardwareKit(code="K1", name="Kit"))
    session.flush()
    return str(inspections.create(session, InspectionCreate(kit_id="K1", project="A", sector="B", supervisor="C")))


def files(root):
    return [p for p in root.rglob("*") if p.is_file()]


def test_typed_observation_can_be_edited(client, inspection_id):
    url = f"/api/inspections/{inspection_id}/observations"
    created = client.post(url, data={"text": "  Baranda suelta "})
    assert created.status_code == 201
    note = created.json()
    assert (note["text"], note["audioUrl"], note["audioDurationMs"]) == ("Baranda suelta", None, None)

    edited = client.patch(f"/api/observations/{note['id']}", json={"text": "Baranda reparada"}).json()
    assert edited["text"] == "Baranda reparada"
    assert client.get(url).json() == [edited]
    assert client.patch(f"/api/observations/{note['id']}", json={"text": "  "}).status_code == 422


def test_audio_observation_is_stored_and_played(client, inspection_id):
    url = f"/api/inspections/{inspection_id}/observations"
    # Flutter sends this content type unless told otherwise.
    audio = {"audio": ("note.m4a", M4A, "application/octet-stream")}
    note = client.post(url, files=audio, data={"durationMs": "4200"}).json()
    assert (note["text"], note["audioDurationMs"]) == (None, 4200)
    assert note["audioUrl"].startswith("http://192.168.1.10:8000/api/audio/")
    played = client.get(note["audioUrl"], headers={"Range": "bytes=4-7"})
    assert (played.status_code, played.content, played.headers["content-type"]) == (206, b"ftyp", "audio/mp4")


def send_audio(client, url, **data):
    return client.post(url, files={"audio": ("note.m4a", M4A)}, data=data).json()


def test_audio_waits_for_the_inspection_to_end(client, transcriber, inspection_id):
    url = f"/api/inspections/{inspection_id}/observations"
    client.post(f"/api/inspections/{inspection_id}/start")
    first = send_audio(client, url)
    edited = send_audio(client, url)
    send_audio(client, url, text="Ya escrita")
    client.patch(f"/api/observations/{edited['id']}", json={"text": "Corregida"})
    assert first["transcription"] == "PENDING" and transcriber.calls == 0

    client.post(f"/api/inspections/{inspection_id}/stop")
    notes = {n["text"]: n["transcription"] for n in client.get(url).json()}
    said = "Transcripción del audio: Falta una baranda"
    assert notes == {text: "DONE" for text in ("Falta una baranda", f"Corregida\n\n{said}", f"Ya escrita\n\n{said}")}
    assert transcriber.calls == 3


@pytest.mark.parametrize(
    ("error", "message"),
    [(TranscriptionError("Falta Whisper"), "Falta Whisper"), (OSError("/secret"), "No se pudo transcribir el audio")],
)
def test_failed_transcription_keeps_the_audio(client, transcriber, inspection_id, error, message):
    url = f"/api/inspections/{inspection_id}/observations"
    transcriber.error = error
    send_audio(client, url)
    note = client.get(url).json()[0]
    assert (note["text"], note["transcription"], note["transcriptionError"]) == (None, "FAILED", message)
    assert client.get(note["audioUrl"]).content == M4A
    assert transcriber.calls == 2


def test_failed_transcription_can_be_retried(client, transcriber, inspection_id):
    url = f"/api/inspections/{inspection_id}/observations"
    transcriber.error = TranscriptionError("Falta Whisper")
    retry_url = f"/api/observations/{send_audio(client, url)['id']}/transcription"
    transcriber.error = None
    queued = client.post(retry_url)
    assert (queued.status_code, queued.json()["transcription"]) == (202, "PENDING")
    assert queued.json()["transcriptionError"] is None
    note = client.get(url).json()[0]
    assert (note["text"], note["transcription"]) == ("Falta una baranda", "DONE")

    calls = transcriber.calls
    assert client.post(retry_url).json()["transcription"] == "DONE"
    assert transcriber.calls == calls


def test_audio_without_transcription_can_be_transcribed(client, session, inspection_id):
    note = send_audio(client, f"/api/inspections/{inspection_id}/observations", text="Ya escrita")
    session.execute(delete(Job))
    session.get_one(Observation, uuid.UUID(note["id"])).content = "Ya escrita"
    session.flush()
    for _ in range(2):
        assert client.post(f"/api/observations/{note['id']}/transcription").status_code == 202
    (saved,) = client.get(f"/api/inspections/{inspection_id}/observations").json()
    assert saved["text"] == "Ya escrita\n\nTranscripción del audio: Falta una baranda"


def test_retry_needs_an_audio(client, inspection_id):
    typed = client.post(f"/api/inspections/{inspection_id}/observations", data={"text": "Nota"}).json()
    assert client.post(f"/api/observations/{typed['id']}/transcription").status_code == 409
    assert client.post(f"/api/observations/{uuid.uuid4()}/transcription").status_code == 404


def test_one_failure_is_retried_automatically(client, transcriber, inspection_id):
    url = f"/api/inspections/{inspection_id}/observations"
    transcriber.error = OSError("busy")
    transcriber.fail_times = 1
    send_audio(client, url)
    note = client.get(url).json()[0]
    assert (note["transcription"], note["transcriptionError"], transcriber.calls) == ("DONE", None, 2)


def test_silence_leaves_the_text_empty(client, transcriber, inspection_id):
    url = f"/api/inspections/{inspection_id}/observations"
    transcriber.text = ""
    send_audio(client, url)
    note = client.get(url).json()[0]
    assert (note["text"], note["transcription"]) == (None, "DONE")
    assert send_audio(client, url, text="Ya escrita")["text"] == "Ya escrita"
    assert {n["text"] for n in client.get(url).json()} == {None, "Ya escrita"}


def test_interrupted_transcription_is_retried_once(client, session, transcriber, inspection_id):
    url = f"/api/inspections/{inspection_id}/observations"
    client.post(f"/api/inspections/{inspection_id}/start")
    send_audio(client, url)
    send_audio(client, url)
    once, twice = session.scalars(select(Job).order_by(Job.created_at, Job.id)).all()
    once.status, once.attempts, twice.status, twice.attempts = "RUNNING", 1, "RUNNING", 2
    session.flush()
    client.post(f"/api/inspections/{inspection_id}/stop")
    assert (once.status, twice.status, transcriber.calls) == ("DONE", "FAILED", 1)


def test_rejects_invalid_observations(client, tmp_path, inspection_id, monkeypatch):
    url = f"/api/inspections/{inspection_id}/observations"
    assert client.post(url, data={"text": " "}).status_code == 422
    assert client.post(url, files={"audio": ("a.m4a", b"not an audio")}).status_code == 422
    assert client.post(url, files={"audio": ("a.m4a", b"")}).status_code == 422
    monkeypatch.setattr(uploads, "MAX_UPLOAD_BYTES", 10)
    assert client.post(url, files={"audio": ("a.m4a", M4A)}).status_code == 413
    assert client.get(url).json() == []
    assert files(tmp_path) == []


def test_only_the_protected_photo_is_stored(client, tmp_path, inspection_id):
    url = f"/api/inspections/{inspection_id}/photos"
    client.post(f"/api/inspections/{inspection_id}/start")
    created = client.post(url, files={"photo": ("p.jpg", b"original")})
    assert created.status_code == 201
    photo = created.json()
    assert photo["source"] == "APP" and photo["capturedMs"] >= 0
    assert client.get(photo["url"]).content == b"protected"
    assert [p.read_bytes() for p in files(tmp_path)] == [b"protected"]
    assert client.get(url).json() == [photo]


@pytest.mark.parametrize(("error", "status"), [(VisionOffline("offline"), 503), (InvalidPhoto("bad"), 422)])
def test_nothing_is_stored_without_protection(client, vision, tmp_path, inspection_id, error, status):
    vision.error = error
    url = f"/api/inspections/{inspection_id}/photos"
    assert client.post(url, files={"photo": ("p.jpg", b"original")}).status_code == status
    assert client.get(url).json() == []
    assert files(tmp_path) == []


def test_photo_can_belong_to_an_incident(client, session, tmp_path, inspection_id):
    event = {
        "schemaVersion": "1.0",
        "eventId": "E1",
        "eventType": "INCIDENT_DETECTED",
        "sessionId": inspection_id,
        "deviceId": "CAM-001",
        "elapsedMs": 4000,
        "frameId": 1,
        "trackId": 1,
        "incident": {
            "type": "POSSIBLE_MISSING_VEST",
            "confidence": 0.8,
            "durationMs": 1000,
            "requiresHumanReview": True,
        },
        "evidenceIds": [],
    }
    incidents.record_event(session, LocalStorage(tmp_path), IncidentEventIn.model_validate(event))
    incidents_url = f"/api/inspections/{inspection_id}/incidents"
    incident_id = client.get(incidents_url).json()[0]["id"]

    url = f"/api/inspections/{inspection_id}/photos"
    photo = client.post(url, files={"photo": ("p.jpg", b"x")}, data={"incidentId": incident_id}).json()
    assert client.get(incidents_url).json()[0]["photoUrls"] == [photo["url"]]
    unknown = {"incidentId": str(uuid.uuid4())}
    assert client.post(url, files={"photo": ("p.jpg", b"x")}, data=unknown).status_code == 404


def test_unknown_inspection(client):
    base = f"/api/inspections/{uuid.uuid4()}"
    assert client.post(f"{base}/observations", data={"text": "x"}).status_code == 404
    assert client.get(f"{base}/observations").status_code == 404
    assert client.post(f"{base}/photos", files={"photo": ("p.jpg", b"x")}).status_code == 404
    assert client.get(f"{base}/photos").status_code == 404
    assert client.get(f"/api/audio/{uuid.uuid4()}").status_code == 404
