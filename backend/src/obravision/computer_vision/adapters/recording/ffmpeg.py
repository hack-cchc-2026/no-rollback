from __future__ import annotations

import logging
import subprocess
import threading
import time
from pathlib import Path
from typing import Any

import cv2
import numpy as np

from obravision.computer_vision.core.contracts.types import Frame, FrameResult

log = logging.getLogger(__name__)

FPS = 15
BITRATE = "2M"
STALE_AFTER_S = 2.0
CLOSE_TIMEOUT_S = 5.0


class FfmpegRecorder(threading.Thread):
    """Records the protected video at a constant rate, aligned with the session clock.

    It samples the latest image on its own thread, so a slow encoder never delays inference.
    Periods without video are recorded as black, so incident times always match the file.
    """

    def __init__(self, path: Path, started_at: float) -> None:
        super().__init__(name="recording", daemon=True)
        self._path = path
        self._partial = path.with_name(f"{path.stem}.partial{path.suffix}")
        self._started_at = started_at
        self._first_at: float | None = None
        self._latest: tuple[np.ndarray, float] | None = None
        self._has_image = threading.Event()
        self._closing = threading.Event()
        self._closed_at = float("inf")
        self._process: subprocess.Popen[bytes] | None = None
        self._frames = 0
        self._status = "RECORDING"
        self.start()

    def observe(self, frame: Frame, result: FrameResult, image: np.ndarray, clean: np.ndarray) -> None:
        now = time.monotonic()
        if self._first_at is None:
            self._first_at = now
        self._latest = (image, now)
        self._has_image.set()

    def status(self) -> dict[str, Any]:
        return {"recording": self._status, "recordedMs": round(self._frames * 1000 / FPS)}

    def close(self, metrics: dict[str, Any]) -> None:
        self._closed_at = time.monotonic()
        self._closing.set()
        self._has_image.set()
        self.join(CLOSE_TIMEOUT_S)
        if self.is_alive() and self._process is not None:
            log.error("ffmpeg did not finish in time; stopping it")
            self._process.kill()
            self.join(1)

    def run(self) -> None:
        try:
            self._has_image.wait()
            if self._latest is None:
                raise RuntimeError("no video was received")
            self._record(self._latest[0])
            self._partial.replace(self._path)
            self._status = "READY"
        except Exception:
            self._status = "FAILED"
            log.exception("Recording failed; the inspection continues without it")

    def _record(self, first: np.ndarray) -> None:
        height, width = first.shape[:2]
        black = np.zeros_like(first)
        self._partial.parent.mkdir(parents=True, exist_ok=True)
        self._process = subprocess.Popen(
            _command(width, height, self._partial),
            stdin=subprocess.PIPE,
            # Ctrl+C in the terminal must not cut the file before the last frame.
            start_new_session=True,
        )
        with self._process as process:
            while (due := self._started_at + self._frames / FPS) < self._closed_at:
                self._closing.wait(max(0.0, due - time.monotonic()))
                if due >= self._closed_at:
                    break
                image = self._image_at(due)
                if image is None:
                    image = black
                elif image.shape != first.shape:
                    image = cv2.resize(image, (width, height))
                process.stdin.write(np.ascontiguousarray(image).data)
                self._frames += 1
        if process.returncode != 0:
            raise RuntimeError(f"ffmpeg exited with code {process.returncode}")

    def _image_at(self, t: float) -> np.ndarray | None:
        image, received_at = self._latest
        if t < self._first_at or t - received_at > STALE_AFTER_S:
            return None
        return image


def _command(width: int, height: int, output: Path) -> list[str]:
    return [
        *("ffmpeg", "-hide_banner", "-loglevel", "error", "-y"),
        *("-f", "rawvideo", "-pix_fmt", "bgr24", "-s", f"{width}x{height}", "-r", str(FPS), "-i", "pipe:0"),
        # H.264 in yuv420p needs even dimensions.
        *("-vf", "pad=ceil(iw/2)*2:ceil(ih/2)*2,format=yuv420p"),
        # The Mac encodes in hardware, leaving the CPU for YOLO.
        *("-c:v", "h264_videotoolbox", "-b:v", BITRATE, "-g", str(FPS * 2)),
        # Keeps what was already written if the process dies; needs ffmpeg 7.1 or later.
        *("-movflags", "+hybrid_fragmented", "-f", "mp4", str(output)),
    ]
