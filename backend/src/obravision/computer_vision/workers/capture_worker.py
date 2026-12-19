from __future__ import annotations

import logging
import threading
import time

from obravision.computer_vision.core.contracts.ports import FrameSource
from obravision.computer_vision.workers.latest_frame import LatestFrameBuffer

log = logging.getLogger(__name__)


class CaptureWorker(threading.Thread):
    def __init__(self, source: FrameSource, buffer: LatestFrameBuffer) -> None:
        super().__init__(name="capture", daemon=True)
        self._source = source
        self._buffer = buffer
        self._stopping = threading.Event()
        self.frames = 0
        self.last_frame_at: float | None = None

    def run(self) -> None:
        try:
            while not self._stopping.is_set():
                try:
                    frame = self._source.read(timeout=0.5)
                except Exception:
                    log.exception("Video source read failed")
                    self._stopping.wait(0.5)
                    continue
                if frame is not None:
                    self.frames += 1
                    self.last_frame_at = time.monotonic()
                    self._buffer.put(frame)
        finally:
            self._source.stop()

    def stop(self) -> None:
        self._stopping.set()
        self.join(timeout=5)
