from datetime import datetime, timezone

import cv2
import numpy as np
import pytest
from fastapi.testclient import TestClient

from obravision.computer_vision.core.contracts.types import BBox, Detection, FrameDetections
from obravision.computer_vision.main import create_app
from obravision.computer_vision.processors.photo_protector import InvalidImage, PhotoProtector


def photo(width=200, height=200):
    image = np.full((height, width, 3), 128, np.uint8)
    image[50:80, 50:100:4] = 0
    return image, cv2.imencode(".png", image)[1].tobytes()


def detect(frame):
    person = Detection(0, "person", 0.9, BBox(50, 50, 100, 190))
    return FrameDetections(0, datetime.now(timezone.utc), (person,))


def test_covers_the_head_and_limits_the_size():
    original, data = photo()
    protected = cv2.imdecode(np.frombuffer(PhotoProtector(detect, lambda _: ()).protect(data), np.uint8), 1)
    difference = np.abs(protected.astype(int) - original)
    assert difference[50:80, 50:100].mean() > 20
    assert difference[110:].mean() < 1
    _, big = photo(4000, 100)
    assert cv2.imdecode(np.frombuffer(PhotoProtector(detect, lambda _: ()).protect(big), np.uint8), 1).shape[1] == 1920


def test_failure_never_returns_the_original():
    def broken(frame):
        raise RuntimeError("model failed")

    with pytest.raises(RuntimeError):
        PhotoProtector(broken, lambda _: ()).protect(photo()[1])
    with pytest.raises(InvalidImage):
        PhotoProtector(detect, lambda _: ()).protect(b"text")


def test_endpoint():
    class Engine:
        protect_photo = staticmethod(PhotoProtector(detect, lambda _: ()).protect)

        def stop(self):
            pass

    with TestClient(create_app(Engine)) as client:
        headers = {"Content-Type": "image/jpeg"}
        response = client.post("/internal/photos/protect", content=photo()[1], headers=headers)
        assert response.status_code == 200 and response.content[:2] == b"\xff\xd8"
        assert client.post("/internal/photos/protect", content=b"text", headers=headers).status_code == 422
