from __future__ import annotations

import time
from collections.abc import Callable
from datetime import datetime, timezone

import cv2
import numpy as np

from obravision.computer_vision.core.analysis.pose import add_missing_people
from obravision.computer_vision.core.contracts.types import Frame, FrameDetections, Pose
from obravision.computer_vision.processors.privacy_processor import face_regions, pixelate

MAX_SIDE = 1920
JPEG_QUALITY = 88


class InvalidImage(ValueError):
    pass


class PhotoProtector:
    """Covers the faces of one photo. Any failure raises, so the original never goes through."""

    def __init__(
        self,
        detect: Callable[[Frame], FrameDetections],
        estimate_poses: Callable[[np.ndarray], tuple[Pose, ...]],
    ) -> None:
        self._detect = detect
        self._estimate_poses = estimate_poses

    def protect(self, data: bytes) -> bytes:
        # Decoding applies the EXIF rotation; encoding again drops the metadata, including GPS.
        image = cv2.imdecode(np.frombuffer(data, np.uint8), cv2.IMREAD_COLOR) if data else None
        if image is None:
            raise InvalidImage("The file is not a valid image")
        scale = MAX_SIDE / max(image.shape[:2])
        if scale < 1:
            image = cv2.resize(image, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA)
        frame = Frame(image, 0, datetime.now(timezone.utc), time.monotonic(), "photo")
        poses = self._estimate_poses(image)
        people = add_missing_people(self._detect(frame), poses).by_class("person")
        pixelate(image, face_regions([p.bbox for p in people], poses))
        ok, encoded = cv2.imencode(".jpg", image, [cv2.IMWRITE_JPEG_QUALITY, JPEG_QUALITY])
        if not ok:
            raise RuntimeError("Cannot encode the photo")
        return encoded.tobytes()
