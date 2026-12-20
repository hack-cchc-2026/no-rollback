from __future__ import annotations

import asyncio
import threading
import time
from collections.abc import AsyncIterator

import cv2
import numpy as np

from obravision.computer_vision.core.contracts.types import Frame

BOUNDARY = "frame"
MEDIA_TYPE = f"multipart/x-mixed-replace; boundary={BOUNDARY}"


def encode_jpeg(image: np.ndarray, quality: int) -> bytes:
    ok, data = cv2.imencode(".jpg", image, [cv2.IMWRITE_JPEG_QUALITY, quality])
    if not ok:
        raise RuntimeError("JPEG encoding failed")
    return data.tobytes()


def no_signal_jpeg() -> bytes:
    image = np.full((360, 640, 3), 25, np.uint8)
    cv2.putText(image, "SIN SENAL", (200, 190), cv2.FONT_HERSHEY_SIMPLEX, 1.4, (255, 255, 255), 2)
    return encode_jpeg(image, 80)


class MjpegStreamingProvider:
    """Encodes each frame once. Every client gets the latest one, so slow clients skip frames."""

    def __init__(self, quality: int = 75, max_fps: float = 30, stale_after_s: float = 2.0) -> None:
        self._quality = quality
        self._interval = 1 / max_fps
        self._stale_after_s = stale_after_s
        self._no_signal = no_signal_jpeg()
        self._lock = threading.Lock()
        self._latest: tuple[int, float, bytes] | None = None
        self._clients: set[tuple[asyncio.AbstractEventLoop, asyncio.Event]] = set()
        self._closed = False

    def publish(self, image: np.ndarray, frame: Frame) -> None:
        jpeg = encode_jpeg(image, self._quality)
        with self._lock:
            self._latest = (frame.frame_id, frame.t_monotonic, jpeg)
        self._notify()

    def close(self) -> None:
        self._closed = True
        self._notify()

    def _notify(self) -> None:
        with self._lock:
            clients = tuple(self._clients)
        for loop, event in clients:
            loop.call_soon_threadsafe(event.set)

    async def stream(self) -> AsyncIterator[bytes]:
        event = asyncio.Event()
        client = (asyncio.get_running_loop(), event)
        with self._lock:
            self._clients.add(client)
        last_id = 0
        try:
            yield f"--{BOUNDARY}\r\n".encode()
            while not self._closed:
                event.clear()
                latest = self._latest
                if latest is not None and latest[0] != last_id:
                    last_id, captured_at, jpeg = latest
                    age_ms = (time.monotonic() - captured_at) * 1000
                    sent_at = time.monotonic()
                    yield self._part(jpeg, last_id, age_ms)
                    await asyncio.sleep(max(0.0, sent_at + self._interval - time.monotonic()))
                    continue
                try:
                    await asyncio.wait_for(event.wait(), self._stale_after_s)
                except TimeoutError:
                    yield self._part(self._no_signal, 0, 0)
        finally:
            with self._lock:
                self._clients.discard(client)

    @staticmethod
    def _part(jpeg: bytes, frame_id: int, age_ms: float) -> bytes:
        # The trailing boundary lets browsers show this frame without waiting for the next one.
        head = (
            f"Content-Type: image/jpeg\r\nContent-Length: {len(jpeg)}\r\n"
            f"X-Frame-Id: {frame_id}\r\nX-Age-Ms: {age_ms:.0f}\r\n\r\n"
        )
        return head.encode() + jpeg + f"\r\n--{BOUNDARY}\r\n".encode()
