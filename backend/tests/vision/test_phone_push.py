import time

import cv2
import numpy as np
import pytest
from fastapi.testclient import TestClient
from test_engine import FakePipeline, FakeRenderer, FakeSource

from obravision.computer_vision.adapters.sources.push_source import PushSource
from obravision.computer_vision.engine import VisionEngine
from obravision.computer_vision.factory import build_source
from obravision.computer_vision.main import MAX_FRAME_BYTES, create_app
from obravision.config.settings import Settings

JPEG = {"Content-Type": "image/jpeg"}


def jpeg(value=90):
    return cv2.imencode(".jpg", np.full((240, 320, 3), value, np.uint8))[1].tobytes()


def make_client(source_factory):
    engine = VisionEngine(lambda _: FakePipeline(), FakeRenderer(), source_factory, lambda *_: [])
    return TestClient(create_app(lambda: engine))


@pytest.fixture
def client():
    with make_client(lambda _: PushSource(max_side=160)) as client:
        yield client


def wait_for_source(client, expected):
    deadline = time.monotonic() + 3
    while time.monotonic() < deadline:
        status = client.get("/internal/processing/status").json()
        if status["source"] == expected:
            return status
        time.sleep(0.01)
    pytest.fail(f"source never became {expected}")


def test_push_is_a_frame_source():
    assert isinstance(build_source(Settings(frame_source="push", _env_file=None)), PushSource)


def test_reads_only_the_latest_image():
    source = PushSource(max_side=160)
    assert source.read(timeout=0) is None
    source.push(jpeg(10))
    source.push(jpeg(200))
    frame = source.read(timeout=0)
    assert frame.image.shape == (120, 160, 3)
    assert abs(int(frame.image.mean()) - 200) < 3
    assert source.read(timeout=0) is None


def test_skips_a_broken_image():
    source = PushSource(max_side=160)
    source.push(b"\xff\xd8broken")
    assert source.read(timeout=0) is None
    source.push(jpeg())
    assert source.read(timeout=0).frame_id == 1


def test_session_starts_without_phone_and_recovers_after_a_cut(client, monkeypatch):
    monkeypatch.setattr("obravision.computer_vision.engine.SIGNAL_TIMEOUT_S", 0.2)
    assert client.post("/internal/processing/start", json={"sessionId": "a"}).status_code == 200
    wait_for_source(client, "NO_SIGNAL")
    assert client.post("/ingest/frame", content=jpeg(), headers=JPEG).status_code == 204
    wait_for_source(client, "CONNECTED")
    wait_for_source(client, "NO_SIGNAL")
    assert client.post("/ingest/frame", content=jpeg(), headers=JPEG).status_code == 204
    assert wait_for_source(client, "CONNECTED")["capturedFrames"] == 2


def test_needs_an_active_session(client):
    assert client.post("/ingest/frame", content=jpeg(), headers=JPEG).status_code == 409


def test_other_cameras_ignore_the_phone():
    with make_client(lambda _: FakeSource()) as client:
        client.post("/internal/processing/start", json={"sessionId": "a"})
        assert client.post("/ingest/frame", content=jpeg(), headers=JPEG).status_code == 409


@pytest.mark.parametrize(
    ("content", "content_type", "status"),
    [
        (b"hello", "image/jpeg", 422),
        (b"\xff\xd8", "text/plain", 415),
        (b"\xff\xd8" + bytes(MAX_FRAME_BYTES), "image/jpeg", 413),
    ],
)
def test_rejects_what_is_not_a_phone_image(client, content, content_type, status):
    response = client.post("/ingest/frame", content=content, headers={"Content-Type": content_type})
    assert response.status_code == status


def test_serves_the_camera_page(client):
    response = client.get("/camera")
    assert response.headers["content-type"].startswith("text/html")
    assert "/ingest/frame" in response.text
