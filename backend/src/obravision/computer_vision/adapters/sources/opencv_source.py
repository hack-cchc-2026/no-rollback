from __future__ import annotations

import time
from datetime import datetime, timezone
from pathlib import Path

import cv2
import numpy as np

from obravision.computer_vision.core.contracts.types import Frame


class SourceError(RuntimeError):
    pass


def fit(image: np.ndarray, max_side: int) -> np.ndarray:
    h, w = image.shape[:2]
    scale = max_side / max(h, w)
    if scale >= 1:
        return image
    return cv2.resize(image, (round(w * scale), round(h * scale)), interpolation=cv2.INTER_AREA)


class _OpenCvSource:
    def __init__(self, target: int | str, name: str, max_side: int) -> None:
        self._target = target
        self._name = name
        self._max_side = max_side
        self._capture: cv2.VideoCapture | None = None
        self._frame_id = 0

    def start(self) -> None:
        capture = cv2.VideoCapture(self._target)
        if not capture.isOpened():
            capture.release()
            raise SourceError(f"Cannot open video source: {self._name}")
        self._capture = capture

    def stop(self) -> None:
        if self._capture is not None:
            self._capture.release()
            self._capture = None

    def _frame(self, image: np.ndarray) -> Frame:
        self._frame_id += 1
        now = time.monotonic()
        return Frame(fit(image, self._max_side), self._frame_id, datetime.now(timezone.utc), now, self._name)


class UsbCameraSource(_OpenCvSource):
    def __init__(self, index: int, max_side: int) -> None:
        super().__init__(index, f"usb:{index}", max_side)

    def read(self, timeout: float) -> Frame | None:
        ok, image = self._capture.read()
        if not ok:
            time.sleep(min(timeout, 0.1))
            return None
        return self._frame(image)


class VideoFileSource(_OpenCvSource):
    """Plays a file in a loop at its original speed, like a live camera."""

    def __init__(self, path: Path, max_side: int) -> None:
        super().__init__(str(path), path.name, max_side)

    def start(self) -> None:
        super().start()
        self._interval = 1 / (self._capture.get(cv2.CAP_PROP_FPS) or 30)
        self._due = time.monotonic()

    def read(self, timeout: float) -> Frame | None:
        ok, image = self._capture.read()
        if not ok:
            self._capture.set(cv2.CAP_PROP_POS_FRAMES, 0)
            ok, image = self._capture.read()
            if not ok:
                time.sleep(min(timeout, 0.1))
                return None
        self._due = max(self._due + self._interval, time.monotonic() - self._interval)
        time.sleep(max(0.0, self._due - time.monotonic()))
        return self._frame(image)
