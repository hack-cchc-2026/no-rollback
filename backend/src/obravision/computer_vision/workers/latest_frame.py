from __future__ import annotations

import threading

from obravision.computer_vision.core.contracts.types import Frame


class LatestFrameBuffer:
    """Holds one pending frame. A new frame replaces it, so latency never accumulates."""

    def __init__(self) -> None:
        self._condition = threading.Condition()
        self._frame: Frame | None = None
        self.dropped = 0

    def put(self, frame: Frame) -> None:
        with self._condition:
            self.dropped += self._frame is not None
            self._frame = frame
            self._condition.notify()

    def get(self, timeout: float) -> Frame | None:
        with self._condition:
            self._condition.wait_for(lambda: self._frame is not None, timeout)
            frame, self._frame = self._frame, None
            return frame
