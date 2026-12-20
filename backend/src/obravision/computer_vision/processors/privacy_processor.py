from __future__ import annotations

import logging
from collections.abc import Iterable, Sequence
from math import dist

import cv2
import numpy as np

from obravision.computer_vision.core.analysis.pose import match_poses
from obravision.computer_vision.core.contracts.types import BBox, Frame, FrameResult, Pose

log = logging.getLogger(__name__)

FACE_POINTS = range(5)
SHOULDER_POINTS = (5, 6)
HEAD_FRACTION = 0.28
BLOCKS = 6


def face_box(pose: Pose, min_conf: float = 0.3) -> BBox | None:
    points = [pose.keypoints[i][:2] for i in FACE_POINTS if pose.keypoints[i][2] >= min_conf]
    if len(points) < 2:
        return None
    cx, cy = (sum(axis) / len(points) for axis in zip(*points))
    size = 1.3 * max(dist(a, b) for a in points for b in points)
    shoulders = [pose.keypoints[i][:2] for i in SHOULDER_POINTS if pose.keypoints[i][2] >= min_conf]
    if len(shoulders) == 2:
        size = max(size, 0.45 * dist(*shoulders))
        mx, my = (sum(axis) / 2 for axis in zip(*shoulders))
        if (d := dist((cx, cy), (mx, my))) > 0:
            # Shift towards the chin, whatever the body orientation.
            cx += 0.15 * size * (mx - cx) / d
            cy += 0.15 * size * (my - cy) / d
    half = 0.75 * size
    return BBox(cx - half, cy - half, cx + half, cy + half)


def face_regions(people: Sequence[BBox], poses: Sequence[Pose]) -> list[BBox]:
    matched = match_poses(people, poses)
    regions = []
    for i, box in enumerate(people):
        face = face_box(matched[i]) if i in matched else None
        # Without visible face points, cover the top of the person.
        regions.append(face or BBox(box.x1, box.y1, box.x2, box.y1 + HEAD_FRACTION * box.height))
    used = {id(p) for p in matched.values()}
    regions += [face for p in poses if id(p) not in used and (face := face_box(p)) is not None]
    return regions


def pixelate(image: np.ndarray, regions: Iterable[BBox]) -> None:
    h, w = image.shape[:2]
    for r in regions:
        x1, y1 = max(0, int(r.x1)), max(0, int(r.y1))
        x2, y2 = min(w, int(r.x2) + 1), min(h, int(r.y2) + 1)
        if x2 <= x1 or y2 <= y1:
            continue
        size = (x2 - x1, y2 - y1)
        small = cv2.resize(
            image[y1:y2, x1:x2], (min(BLOCKS, size[0]), min(BLOCKS, size[1])), interpolation=cv2.INTER_AREA
        )
        image[y1:y2, x1:x2] = cv2.resize(small, size, interpolation=cv2.INTER_NEAREST)


class FacePixelator:
    """Keeps each region for `hold_s` to cover brief detection gaps."""

    def __init__(self, hold_s: float = 0.5) -> None:
        self._hold_s = hold_s
        self._recent: list[tuple[float, BBox]] = []

    def reset(self) -> None:
        self._recent = []

    def protect(self, frame: Frame, result: FrameResult) -> np.ndarray:
        image = frame.image.copy()
        try:
            people = [d.bbox for d in result.detections.by_class("person")]
            current = face_regions(people, result.poses)
            t = frame.t_monotonic
            held = [
                (t0, r)
                for t0, r in self._recent
                if t - t0 <= self._hold_s and all(r.iou(c) < 0.3 for c in current)
            ]
            self._recent = [*((t, r) for r in current), *held]
            pixelate(image, (r for _, r in self._recent))
        except Exception:
            log.exception("Face protection failed; hiding the whole frame")
            return np.zeros_like(frame.image)
        return image
