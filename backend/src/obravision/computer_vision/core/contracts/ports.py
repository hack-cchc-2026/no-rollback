from __future__ import annotations

from pathlib import Path
from typing import Any, Protocol

import numpy as np

from obravision.computer_vision.core.contracts.types import Frame, FrameDetections, FrameResult, Pose


class FrameSource(Protocol):
    def start(self) -> None: ...

    def read(self, timeout: float) -> Frame | None:
        """Return the next frame, or None if none arrives within `timeout` seconds."""
        ...

    def stop(self) -> None: ...


class Detector(Protocol):
    names: dict[int, str]

    def detect(self, frame: Frame) -> FrameDetections: ...


class PoseEstimator(Protocol):
    def estimate(self, frame: Frame) -> tuple[Pose, ...]: ...

    def reset(self) -> None: ...


class Tracker(Protocol):
    def update(self, detections: FrameDetections) -> FrameDetections:
        """Assign track IDs to people and keep every other detection."""
        ...

    def reset(self) -> None: ...


class PrivacyProcessor(Protocol):
    def protect(self, frame: Frame, result: FrameResult) -> np.ndarray:
        """Return a copy with faces hidden. On failure, never return the original image."""
        ...


class FrameRenderer(Protocol):
    def render(self, image: np.ndarray, result: FrameResult) -> np.ndarray: ...


class StreamingProvider(Protocol):
    def publish(self, image: np.ndarray, frame: Frame) -> None: ...


class EventPublisher(Protocol):
    def publish(self, event: dict[str, Any]) -> None: ...


class FrameObserver(Protocol):
    def observe(self, frame: Frame, result: FrameResult, image: np.ndarray) -> None:
        """Receive every processed frame. `image` is already protected."""
        ...

    def status(self) -> dict[str, Any]: ...

    def close(self, metrics: dict[str, Any]) -> None: ...


class VideoRecorder(Protocol):
    def start(self, path: Path) -> None: ...

    def write(self, image: np.ndarray, t: float) -> None: ...

    def finalize(self) -> Path: ...
