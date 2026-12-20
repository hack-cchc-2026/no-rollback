from __future__ import annotations

import threading
import time
from datetime import datetime, timezone

import cv2
import numpy as np

from obravision.computer_vision.adapters.sources.opencv_source import fit
from obravision.computer_vision.core.contracts.types import Frame


class PushSource:
    """Receives JPEG images from a phone. Only the latest one waits, so delay never builds up."""

    def __init__(self, max_side: int) -> None:
        self._max_side = max_side
        self._changed = threading.Condition()
        self._latest: tuple[bytes, float, datetime] | None = None
        self._frame_id = 0

    def start(self) -> None:
        """The phone may connect after the session starts."""

    def push(self, jpeg: bytes) -> None:
        with self._changed:
            self._latest = (jpeg, time.monotonic(), datetime.now(timezone.utc))
            self._changed.notify()

    def read(self, timeout: float) -> Frame | None:
        with self._changed:
            if not self._changed.wait_for(lambda: self._latest is not None, timeout):
                return None
            (jpeg, received_at, received_utc), self._latest = self._latest, None
        image = cv2.imdecode(np.frombuffer(jpeg, np.uint8), cv2.IMREAD_COLOR)
        if image is None:
            return None
        self._frame_id += 1
        return Frame(fit(image, self._max_side), self._frame_id, received_utc, received_at, "push")

    def stop(self) -> None:
        with self._changed:
            self._latest = None
