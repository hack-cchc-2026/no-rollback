import pytest
from fastapi.testclient import TestClient
from test_engine import FakePipeline, FakeRenderer, FakeSource

from obravision.computer_vision.core.config import VisionConfig
from obravision.computer_vision.engine import VisionEngine
from obravision.computer_vision.factory import session_settings
from obravision.computer_vision.main import create_app
from obravision.config.settings import BACKEND_ROOT, FrameSourceKind


@pytest.fixture(autouse=True)
def server_camera(monkeypatch):
    monkeypatch.setenv("FRAME_SOURCE", "usb")
    monkeypatch.setenv("VISION_CONFIG", "configs/vision/killuminati.yaml")


def test_without_a_choice_uses_the_server_settings():
    settings = session_settings(None)
    assert settings.frame_source is FrameSourceKind.USB
    assert settings.vision_config.name == "killuminati.yaml"


@pytest.mark.parametrize(("kind", "window_s"), [("esp32", 2.0), ("push", 1.0)])
def test_each_camera_brings_its_own_tuning(kind, window_s):
    settings = session_settings(FrameSourceKind(kind))
    assert settings.frame_source.value == kind
    assert VisionConfig.from_yaml(BACKEND_ROOT / settings.vision_config).temporal.window_s == window_s


def test_worker_passes_the_choice_to_the_session():
    chosen = []

    def pipeline(kind):
        chosen.append(("pipeline", kind))
        return FakePipeline()

    def source(kind):
        chosen.append(("source", kind))
        return FakeSource()

    engine = VisionEngine(pipeline, FakeRenderer(), source, lambda *_: [])
    with TestClient(create_app(lambda: engine)) as client:
        for body, kind in (({"source": "push"}, FrameSourceKind.PUSH), ({}, None)):
            chosen.clear()
            assert client.post("/internal/processing/start", json={"sessionId": "a", **body}).status_code == 200
            client.post("/internal/processing/stop", json={"sessionId": "a"})
            assert chosen == [("pipeline", kind), ("source", kind)]
