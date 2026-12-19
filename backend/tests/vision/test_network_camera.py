import threading
import time
from http.server import BaseHTTPRequestHandler
from socketserver import ThreadingTCPServer

import cv2
import numpy as np
import pytest

from obravision.computer_vision.adapters.sources import opencv_source
from obravision.computer_vision.adapters.sources.opencv_source import NetworkCameraSource, SourceError
from obravision.computer_vision.factory import build_source
from obravision.config.settings import Settings

FRAMES_PER_CONNECTION = 30


@pytest.fixture
def camera():
    """MJPEG camera that drops every connection after a few frames."""
    jpeg = cv2.imencode(".jpg", np.full((240, 320, 3), 90, np.uint8))[1].tobytes()
    connections = []

    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            connections.append(self.path)
            self.send_response(200)
            self.send_header("Content-Type", "multipart/x-mixed-replace; boundary=frame")
            self.end_headers()
            for _ in range(FRAMES_PER_CONNECTION):
                head = f"--frame\r\nContent-Type: image/jpeg\r\nContent-Length: {len(jpeg)}\r\n\r\n"
                self.wfile.write(head.encode() + jpeg + b"\r\n")

        def log_message(self, *args):
            pass

    server = ThreadingTCPServer(("127.0.0.1", 0), Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    yield f"127.0.0.1:{server.server_address[1]}", connections
    server.shutdown()
    server.server_close()


def test_reconnects_when_the_stream_drops(camera, monkeypatch):
    monkeypatch.setattr(opencv_source, "RECONNECT_DELAY_S", 0.01)
    host, connections = camera
    source = NetworkCameraSource(f"http://{host}/streaming", max_side=160)
    source.start()
    frames = []
    deadline = time.monotonic() + 10
    while len(frames) <= FRAMES_PER_CONNECTION and time.monotonic() < deadline:
        if frame := source.read(timeout=0.5):
            frames.append(frame)
    source.stop()
    assert len(frames) > FRAMES_PER_CONNECTION
    assert len(connections) >= 2
    assert frames[0].image.shape == (120, 160, 3)
    assert [f.frame_id for f in frames] == list(range(1, len(frames) + 1))


def test_unreachable_camera_hides_credentials():
    source = NetworkCameraSource("http://user:secret@127.0.0.1:1/stream", max_side=960)
    with pytest.raises(SourceError) as error:
        source.start()
    assert "127.0.0.1:1" in str(error.value)
    assert "secret" not in str(error.value)


@pytest.mark.parametrize("kind", ["esp32", "phone"])
def test_network_kinds_use_camera_url(kind):
    settings = Settings(frame_source=kind, camera_url="http://10.0.0.1:8080/streaming", _env_file=None)
    assert isinstance(build_source(settings), NetworkCameraSource)


@pytest.mark.parametrize("url", ["", "10.0.0.1:8080/streaming", "file:///etc/hosts"])
def test_rejects_invalid_camera_url(url):
    with pytest.raises(SourceError, match="CAMERA_URL"):
        NetworkCameraSource(url, max_side=960)
