from __future__ import annotations

from dataclasses import dataclass

import cv2
import numpy as np

from obravision.computer_vision.core.analysis.incidents import IncidentEvent
from obravision.computer_vision.core.analysis.pose import match_poses
from obravision.computer_vision.core.contracts.types import BBox, FrameResult, PPEStatus
from obravision.computer_vision.processors.privacy_processor import face_box

MARGIN = 0.2
MIN_SIDE = 640
MAX_SCALE = 4.0
HIGHLIGHT = (50, 50, 230)  # BGR
FORGET_S = 5.0


@dataclass(frozen=True, slots=True)
class Evidence:
    image: np.ndarray  # faces covered, nothing drawn
    bbox: BBox
    t: float
    # A head without face points is covered whole, which also hides the helmet.
    score: tuple[bool, float]

    def photos(self) -> list[np.ndarray]:
        """The person up close, and then the whole scene with only that person marked."""
        return [_crop(self.image, self.bbox), _scene(self.image, self.bbox)]


class EvidencePicker:
    """Keeps the clearest frame of every absence until it becomes an incident."""

    def __init__(self) -> None:
        self._best: dict[tuple[int, str], Evidence] = {}
        self._seen: dict[tuple[int, str], float] = {}

    def update(self, result: FrameResult, image: np.ndarray, t: float) -> None:
        since = {(p.track_id, name): ppe.since for p in result.stable or () for name, ppe in p.ppe.items()}
        for person in result.association.people if result.association else ():
            box = person.person.bbox
            face = None
            for name, observation in person.ppe.items():
                key = (person.track_id, name)
                if observation.status is not PPEStatus.ABSENT or key not in since:
                    continue
                if face is None:
                    pose = match_poses([box], result.poses).get(0)
                    face = pose is not None and face_box(pose) is not None
                evidence = Evidence(image, box, t, (face, observation.confidence))
                best = self._best.get(key)
                if best is None or best.t < since[key] or evidence.score > best.score:
                    self._best[key] = evidence
                self._seen[key] = t
        for key in [k for k, seen in self._seen.items() if t - seen > FORGET_S]:
            del self._seen[key], self._best[key]

    def pick(self, event: IncidentEvent, result: FrameResult, image: np.ndarray) -> Evidence | None:
        for ppe_type in event.ppe_types:
            best = self._best.get((event.track_id, ppe_type))
            if best is not None and best.t >= event.started:
                return best
        for person in result.stable or ():
            if person.track_id == event.track_id:
                return Evidence(image, person.bbox, event.at, (False, 0.0))
        return None


def _crop(image: np.ndarray, box: BBox) -> np.ndarray:
    height, width = image.shape[:2]
    dx, dy = MARGIN * box.width, MARGIN * box.height
    x1, y1 = max(0, int(box.x1 - dx)), max(0, int(box.y1 - dy))
    x2, y2 = min(width, int(box.x2 + dx) + 1), min(height, int(box.y2 + dy) + 1)
    if x2 <= x1 or y2 <= y1:
        return _enlarge(image)
    return _enlarge(image[y1:y2, x1:x2])


def _scene(image: np.ndarray, box: BBox) -> np.ndarray:
    scene = _enlarge(image).copy()
    scale = scene.shape[1] / image.shape[1]
    x1, y1, x2, y2 = (round(v * scale) for v in (box.x1, box.y1, box.x2, box.y2))
    cv2.rectangle(scene, (x1, y1), (x2, y2), HIGHLIGHT, 3)
    return scene


def _enlarge(image: np.ndarray) -> np.ndarray:
    """Small cameras give tiny photos. It adds size, not detail."""
    scale = min(MAX_SCALE, MIN_SIDE / max(image.shape[:2]))
    if scale <= 1:
        return image
    return cv2.resize(image, None, fx=scale, fy=scale, interpolation=cv2.INTER_CUBIC)
