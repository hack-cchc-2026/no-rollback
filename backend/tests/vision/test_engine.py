import time
from datetime import datetime, timezone

import numpy as np
import pytest

from obravision.computer_vision.core.contracts.types import Frame, FrameDetections, FrameResult
from obravision.computer_vision.engine import SessionConflict, VisionEngine


class FakeSource:
    def __init__(self):
        self.stopped = False
        self.count = 0

    def start(self):
        pass

    def read(self, timeout):
        time.sleep(0.005)
        self.count += 1
        image = np.zeros((48, 64, 3), np.uint8)
        return Frame(image, self.count, datetime.now(timezone.utc), time.monotonic(), "fake")

    def stop(self):
        self.stopped = True


class FakePipeline:
    def reset(self):
        pass

    def process(self, frame):
        if frame.frame_id == 2:
            raise ValueError("bad frame")
        return FrameResult(FrameDetections(frame.frame_id, frame.timestamp_utc, ()))


class FakeObserver:
    def __init__(self):
        self.frames = 0
        self.summary = None

    def observe(self, frame, result, image, clean):
        self.frames += 1

    def status(self):
        return {"detectedIncidents": 0}

    def close(self, metrics):
        self.summary = metrics


class FakeRenderer:
    def render(self, image, result):
        return image


def test_session_lifecycle():
    source = FakeSource()
    observer = FakeObserver()
    engine = VisionEngine(lambda _: FakePipeline(), FakeRenderer(), lambda _: source, lambda *_: [observer])
    engine.start("a")
    engine.start("a")
    with pytest.raises(SessionConflict):
        engine.start("b")
    deadline = time.monotonic() + 3
    while engine.status()["processedFrames"] < 5 and time.monotonic() < deadline:
        time.sleep(0.01)
    status = engine.status()
    assert status["processedFrames"] >= 5
    assert status["source"] == "CONNECTED"
    assert engine.streaming("b") is None
    assert not engine.stop("b")
    assert engine.stop("a")
    assert source.stopped
    assert observer.frames >= 5
    assert observer.summary["sessionId"] == "a"
    assert engine.status()["status"] == "IDLE"
