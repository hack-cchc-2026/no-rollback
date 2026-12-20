from __future__ import annotations

import threading
import time
from collections.abc import Callable, Sequence
from dataclasses import dataclass
from typing import Any

from obravision.computer_vision.adapters.sources.push_source import PushSource
from obravision.computer_vision.adapters.streaming.mjpeg import MjpegStreamingProvider
from obravision.computer_vision.core.contracts.ports import FrameObserver, FrameRenderer, FrameSource
from obravision.computer_vision.core.pipeline import Pipeline
from obravision.computer_vision.processors.privacy_processor import FacePixelator
from obravision.computer_vision.workers.capture_worker import CaptureWorker
from obravision.computer_vision.workers.inference_worker import InferenceWorker
from obravision.computer_vision.workers.latest_frame import LatestFrameBuffer
from obravision.config.settings import FrameSourceKind

SIGNAL_TIMEOUT_S = 2.0


class SessionConflict(RuntimeError):
    pass


@dataclass
class _Session:
    session_id: str
    started_at: float
    source: FrameSource
    buffer: LatestFrameBuffer
    capture: CaptureWorker
    inference: InferenceWorker
    streaming: MjpegStreamingProvider
    observers: Sequence[FrameObserver]


class VisionEngine:
    """Owns the loaded models and runs at most one session."""

    def __init__(
        self,
        pipeline_factory: Callable[[FrameSourceKind | None], Pipeline],
        renderer: FrameRenderer,
        source_factory: Callable[[FrameSourceKind | None], FrameSource],
        observers_factory: Callable[[str, float], Sequence[FrameObserver]],
        stream_max_fps: float = 30,
        photo_protector: Callable[[bytes], bytes] | None = None,
    ) -> None:
        self._pipeline_factory = pipeline_factory
        self._renderer = renderer
        self._source_factory = source_factory
        self._observers_factory = observers_factory
        self._stream_max_fps = stream_max_fps
        self.protect_photo = photo_protector
        self._lock = threading.Lock()
        self._session: _Session | None = None

    def start(self, session_id: str, source_kind: FrameSourceKind | None = None) -> None:
        """Without `source_kind`, the session uses the camera configured in .env."""
        with self._lock:
            if self._session is not None:
                if self._session.session_id == session_id:
                    return
                raise SessionConflict(f"Session {self._session.session_id} is already active")
            pipeline = self._pipeline_factory(source_kind)
            pipeline.reset()
            source = self._source_factory(source_kind)
            source.start()
            buffer = LatestFrameBuffer()
            streaming = MjpegStreamingProvider(max_fps=self._stream_max_fps)
            started_at = time.monotonic()
            observers = self._observers_factory(session_id, started_at)
            capture = CaptureWorker(source, buffer)
            inference = InferenceWorker(
                buffer, pipeline, FacePixelator(), self._renderer, streaming, observers
            )
            self._session = _Session(
                session_id, started_at, source, buffer, capture, inference, streaming, observers
            )
            inference.start()
            capture.start()

    def stop(self, session_id: str | None = None) -> bool:
        with self._lock:
            session = self._session
            if session is None or session_id not in (None, session.session_id):
                return False
            session.capture.stop()
            session.inference.stop()
            session.streaming.close()
            for observer in session.observers:
                observer.close(self.status())
            self._session = None
            return True

    def push_frame(self, jpeg: bytes) -> bool:
        """Return False when no active session takes images from a phone."""
        session = self._session
        if session is None or not isinstance(session.source, PushSource):
            return False
        session.source.push(jpeg)
        return True

    def streaming(self, session_id: str) -> MjpegStreamingProvider | None:
        session = self._session
        return session.streaming if session and session.session_id == session_id else None

    def status(self) -> dict[str, Any]:
        session = self._session
        if session is None:
            return {"status": "IDLE", "sessionId": None}
        last = session.capture.last_frame_at
        age = None if last is None else time.monotonic() - last
        details = {key: value for observer in session.observers for key, value in observer.status().items()}
        return {
            "status": "RUNNING",
            "sessionId": session.session_id,
            "elapsedMs": int((time.monotonic() - session.started_at) * 1000),
            "source": "CONNECTED" if age is not None and age < SIGNAL_TIMEOUT_S else "NO_SIGNAL",
            "lastFrameAgeMs": None if age is None else int(age * 1000),
            "trackedPeople": session.inference.people,
            "capturedFrames": session.capture.frames,
            "droppedFrames": session.buffer.dropped,
            **session.inference.metrics(),
            **details,
        }
