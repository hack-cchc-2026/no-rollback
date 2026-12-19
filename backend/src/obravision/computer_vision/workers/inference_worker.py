from __future__ import annotations

import logging
import threading
import time
from collections import deque
from collections.abc import Sequence

from obravision.computer_vision.core.contracts.ports import (
    FrameObserver,
    FrameRenderer,
    PrivacyProcessor,
    StreamingProvider,
)
from obravision.computer_vision.core.pipeline import Pipeline
from obravision.computer_vision.workers.latest_frame import LatestFrameBuffer

log = logging.getLogger(__name__)


def percentile(values: list[float], q: float) -> float | None:
    if not values:
        return None
    ordered = sorted(values)
    return round(ordered[min(len(ordered) - 1, int(q * len(ordered)))], 1)


class InferenceWorker(threading.Thread):
    def __init__(
        self,
        buffer: LatestFrameBuffer,
        pipeline: Pipeline,
        privacy: PrivacyProcessor,
        renderer: FrameRenderer,
        streaming: StreamingProvider,
        observers: Sequence[FrameObserver],
    ) -> None:
        super().__init__(name="inference", daemon=True)
        self._buffer = buffer
        self._pipeline = pipeline
        self._privacy = privacy
        self._renderer = renderer
        self._streaming = streaming
        self._observers = observers
        self._stopping = threading.Event()
        self._lock = threading.Lock()
        self._samples: deque[tuple[float, float, float]] = deque(maxlen=300)
        self.processed = 0
        self.errors = 0
        self.people = 0

    def run(self) -> None:
        while not self._stopping.is_set():
            frame = self._buffer.get(timeout=0.5)
            if frame is None:
                continue
            started = time.monotonic()
            try:
                result = self._pipeline.process(frame)
                inferred = time.monotonic()
                clean = self._privacy.protect(frame, result)
                image = self._renderer.render(clean.copy(), result)
                self._streaming.publish(image, frame)
                done = time.monotonic()
                for observer in self._observers:
                    observer.observe(frame, result, image, clean)
            except Exception:
                self.errors += 1
                log.exception("Frame %s failed", frame.frame_id)
                continue
            self.processed += 1
            self.people = len(result.stable or ())
            with self._lock:
                self._samples.append((done, (inferred - started) * 1000, (done - frame.t_monotonic) * 1000))

    def stop(self) -> None:
        self._stopping.set()
        self.join(timeout=5)

    def metrics(self) -> dict[str, float | int | None]:
        with self._lock:
            samples = list(self._samples)
        span = samples[-1][0] - samples[0][0] if len(samples) > 1 else 0
        inference = [s[1] for s in samples]
        latency = [s[2] for s in samples]
        return {
            "processedFrames": self.processed,
            "failedFrames": self.errors,
            "fps": round((len(samples) - 1) / span, 1) if span else None,
            "inferenceMsP50": percentile(inference, 0.5),
            "inferenceMsP95": percentile(inference, 0.95),
            "captureToPublishMsP50": percentile(latency, 0.5),
            "captureToPublishMsP95": percentile(latency, 0.95),
        }
