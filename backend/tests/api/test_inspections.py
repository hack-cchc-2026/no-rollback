import uuid

import httpx2 as httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select

from obravision.api.main import app
from obravision.database.models import HardwareKit, Media
from obravision.database.session import get_session
from obravision.integrations.storage.local import LocalStorage, get_storage
from obravision.integrations.vision_client.client import (
    VisionClient,
    VisionError,
    VisionOffline,
    get_vision_client,
)

BODY = {"kitId": "OV-KIT-001", "project": "Edificio A", "sector": "Piso 2", "supervisor": "Ana Soto"}


class FakeVision:
    def __init__(self):
        self.calls = []
        self.error = None
        self.running = True

    def start(self, session_id, source=None):
        self.calls.append(("start", session_id))
        self.source = source
        if self.error:
            raise self.error

    def stop(self, session_id):
        self.calls.append(("stop", session_id))
        if self.error:
            raise self.error
        return self.running


@pytest.fixture
def vision():
    return FakeVision()


@pytest.fixture
def storage(tmp_path):
    return LocalStorage(tmp_path)


@pytest.fixture
def client(session, vision, storage):
    session.add(HardwareKit(code=BODY["kitId"], name="Kit"))
    session.flush()
    app.dependency_overrides = {
        get_session: lambda: session,
        get_vision_client: lambda: vision,
        get_storage: lambda: storage,
    }
    yield TestClient(app, base_url="http://192.168.1.10:8000")
    app.dependency_overrides = {}


def create(client, **changes):
    response = client.post("/api/inspections", json=BODY | changes)
    assert response.status_code == 201, response.text
    return response.json()


def act(client, item, action, status=200):
    response = client.post(f"/api/inspections/{item['id']}/{action}")
    assert response.status_code == status, response.text
    return response.json()


def test_full_cycle(client, vision):
    item = create(client)
    assert item["status"] == "CREATED" and item["streamUrl"] is None
    assert {k: item[k] for k in BODY} == BODY

    started = act(client, item, "start")
    assert started["status"] == "ACTIVE" and started["startedAt"]
    assert started["streamUrl"] == f"http://192.168.1.10:8001/streams/{item['id']}/processed"
    assert act(client, item, "start") == started

    stopped = act(client, item, "stop")
    assert stopped["status"] == "FINISHED" and stopped["endedAt"] and stopped["streamUrl"] is None
    assert act(client, item, "stop") == stopped
    assert client.get(f"/api/inspections/{item['id']}").json() == stopped
    assert vision.calls == [("start", item["id"]), ("stop", item["id"])]
    act(client, item, "start", 409)


def test_start_chooses_the_camera(client, vision):
    for body, expected in ((None, None), ({}, None), ({"source": "esp32"}, "esp32"), ({"source": "push"}, "push")):
        item = create(client)
        assert client.post(f"/api/inspections/{item['id']}/start", json=body).status_code == 200
        assert vision.source == expected
        act(client, item, "stop")
    item = create(client)
    assert client.post(f"/api/inspections/{item['id']}/start", json={"source": "file"}).status_code == 422


def test_names_are_reused_ignoring_case(client):
    create(client)
    item = create(client, project=" EDIFICIO A ", sector="piso 2", supervisor="ana soto")
    assert {k: item[k] for k in BODY} == BODY


def test_kit_runs_one_inspection_at_a_time(client, vision):
    first, second = create(client), create(client)
    act(client, first, "start")
    act(client, second, "start", 409)
    assert client.get(f"/api/inspections/{second['id']}").json()["status"] == "CREATED"
    act(client, first, "stop")
    act(client, second, "start")


def test_failed_start_can_be_retried(client, vision):
    item = create(client)
    vision.error = VisionError("no camera")
    act(client, item, "start", 503)
    assert client.get(f"/api/inspections/{item['id']}").json()["status"] == "FAILED"
    vision.error = None
    assert act(client, item, "start")["status"] == "ACTIVE"


def test_stop_without_worker_session_is_partial(client, vision):
    item = create(client)
    act(client, item, "stop", 409)
    act(client, item, "start")
    vision.error = VisionError("timeout")
    act(client, item, "stop", 503)
    assert client.get(f"/api/inspections/{item['id']}").json()["status"] == "ACTIVE"
    vision.error = VisionOffline("down")
    assert act(client, item, "stop")["status"] == "PARTIAL"

    other = create(client)
    vision.error = None
    act(client, other, "start")
    vision.running = False
    assert act(client, other, "stop")["status"] == "PARTIAL"


def test_rejects_invalid_requests(client):
    assert client.post("/api/inspections", json=BODY | {"kitId": "NOPE"}).status_code == 404
    assert client.post("/api/inspections", json=BODY | {"project": "  "}).status_code == 422
    assert client.get(f"/api/inspections/{uuid.uuid4()}").status_code == 404


def test_list_is_paginated(client):
    ids = {create(client)["id"] for _ in range(3)}
    pages = [client.get("/api/inspections", params={"limit": 2, "offset": o}).json() for o in (0, 2)]
    assert [len(p) for p in pages] == [2, 1]
    assert {i["id"] for p in pages for i in p} == ids


def vision_client(handler):
    return VisionClient(httpx.Client(base_url="http://vision", transport=httpx.MockTransport(handler)))


def test_vision_client_maps_responses():
    assert vision_client(lambda r: httpx.Response(200)).stop("A") is True
    assert vision_client(lambda r: httpx.Response(404)).stop("A") is False
    with pytest.raises(VisionError, match="503"):
        vision_client(lambda r: httpx.Response(503, text="no camera")).start("A")

    def refuse(request):
        raise httpx.ConnectError("refused")

    def hang(request):
        raise httpx.ReadTimeout("slow")

    with pytest.raises(VisionOffline):
        vision_client(refuse).stop("A")
    with pytest.raises(VisionError) as error:
        vision_client(hang).stop("A")
    assert not isinstance(error.value, VisionOffline)


def test_recording_is_available_after_stop(client, session, storage):
    item = create(client)
    act(client, item, "start")
    assert client.get(f"/api/inspections/{item['id']}/video").status_code == 404
    storage.save(f"{item['id']}/recording.mp4", b"0123456789")
    storage.save(f"{item['id']}/summary.json", b'{"recordedMs": 4000}')

    stopped = act(client, item, "stop")
    assert stopped["videoUrl"] == f"http://192.168.1.10:8000/api/inspections/{item['id']}/video"
    assert act(client, item, "stop") == stopped
    media = session.scalars(select(Media)).one()
    assert (media.type, media.storage_key) == ("VIDEO", f"{item['id']}/recording.mp4")
    assert (media.size_bytes, media.duration_ms) == (10, 4000)

    video = client.get(stopped["videoUrl"])
    assert (video.content, video.headers["content-type"]) == (b"0123456789", "video/mp4")
    part = client.get(stopped["videoUrl"], headers={"Range": "bytes=2-4"})
    assert (part.status_code, part.content) == (206, b"234")


def test_cut_recording_is_kept(client, session, vision, storage):
    item = create(client)
    act(client, item, "start")
    storage.save(f"{item['id']}/recording.partial.mp4", b"partial")
    vision.error = VisionOffline("offline")

    stopped = act(client, item, "stop")
    assert stopped["status"] == "PARTIAL"
    assert client.get(stopped["videoUrl"]).content == b"partial"
    assert session.scalars(select(Media.duration_ms)).one() is None


def test_inspection_without_recording_has_no_video(client, session):
    item = create(client)
    act(client, item, "start")
    assert act(client, item, "stop")["videoUrl"] is None
    assert session.scalars(select(Media)).all() == []
