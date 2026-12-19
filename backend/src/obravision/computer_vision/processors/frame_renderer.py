from __future__ import annotations

from collections.abc import Sequence

import cv2
import numpy as np

from obravision.computer_vision.core.contracts.types import BBox, FrameResult, PPEStatus, StablePerson

GREEN, RED, GRAY = (80, 200, 60), (50, 50, 230), (160, 160, 160)
COLORS = {PPEStatus.PRESENT: GREEN, PPEStatus.ABSENT: RED, PPEStatus.UNKNOWN: GRAY}
MARKS = {PPEStatus.PRESENT: "OK", PPEStatus.ABSENT: "NO", PPEStatus.UNKNOWN: "?"}
# OpenCV fonts only support ASCII.
LABELS = {
    "helmet": "casco",
    "vest": "chaleco",
    "goggles": "lentes",
    "gloves": "guantes",
    "shoes": "calzado",
    "mask": "mascarilla",
}


def overall_status(person: StablePerson, required: Sequence[str]) -> PPEStatus:
    statuses = [person.ppe[p].status if p in person.ppe else PPEStatus.UNKNOWN for p in required]
    if PPEStatus.ABSENT in statuses:
        return PPEStatus.ABSENT
    if statuses and all(s is PPEStatus.PRESENT for s in statuses):
        return PPEStatus.PRESENT
    return PPEStatus.UNKNOWN


class PpeRenderer:
    def __init__(self, display_ppe: Sequence[str], required_ppe: Sequence[str] | None) -> None:
        self._display = tuple(display_ppe)
        self._required = tuple(display_ppe if required_ppe is None else required_ppe)

    def render(self, image: np.ndarray, result: FrameResult) -> np.ndarray:
        if result.association is not None:
            for person in result.association.people:
                for ppe_type in self._display:
                    if (obs := person.ppe.get(ppe_type)) is not None:
                        for detection in (*obs.positive, *obs.negative):
                            self._box(image, detection.bbox, COLORS[obs.status], 1)
        for person in result.stable or ():
            color = COLORS[overall_status(person, self._required)]
            self._box(image, person.bbox, color, 2)
            lines = [f"#{person.track_id}"]
            for ppe_type in self._display:
                if (ppe := person.ppe.get(ppe_type)) is not None:
                    lines.append(f"{LABELS[ppe_type]}: {MARKS[ppe.status]}{'*' if ppe.stale else ''}")
            self._label(image, person.bbox, lines, color)
        return image

    @staticmethod
    def _box(image: np.ndarray, box: BBox, color: tuple[int, int, int], thickness: int) -> None:
        x1, y1, x2, y2 = box.as_int()
        cv2.rectangle(image, (x1, y1), (x2, y2), color, thickness)

    @staticmethod
    def _label(image: np.ndarray, box: BBox, lines: list[str], color: tuple[int, int, int]) -> None:
        scale = max(0.45, max(image.shape[:2]) / 1800)
        step = round(34 * scale)
        width = max(cv2.getTextSize(s, cv2.FONT_HERSHEY_SIMPLEX, scale, 1)[0][0] for s in lines) + 10
        x = max(0, min(int(box.x1), image.shape[1] - width))
        y = max(0, int(box.y1))
        cv2.rectangle(image, (x, y), (x + width, y + step * len(lines) + 6), (25, 25, 25), -1)
        for i, text in enumerate(lines, 1):
            cv2.putText(
                image, text, (x + 5, y + step * i - 3), cv2.FONT_HERSHEY_SIMPLEX, scale,
                color if i == 1 else (255, 255, 255), 1, cv2.LINE_AA,
            )
