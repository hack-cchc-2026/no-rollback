from __future__ import annotations

from dataclasses import dataclass, field
from datetime import datetime
from enum import Enum

import numpy as np


@dataclass(frozen=True, slots=True)
class BBox:
    """Pixel coordinates in xyxy format."""

    x1: float
    y1: float
    x2: float
    y2: float

    def __post_init__(self) -> None:
        if self.x2 < self.x1 or self.y2 < self.y1:
            raise ValueError(f"Invalid BBox: {self}")

    @property
    def width(self) -> float:
        return self.x2 - self.x1

    @property
    def height(self) -> float:
        return self.y2 - self.y1

    @property
    def area(self) -> float:
        return self.width * self.height

    @property
    def center(self) -> tuple[float, float]:
        return ((self.x1 + self.x2) / 2, (self.y1 + self.y2) / 2)

    def intersection(self, other: BBox) -> float:
        w = min(self.x2, other.x2) - max(self.x1, other.x1)
        h = min(self.y2, other.y2) - max(self.y1, other.y1)
        return w * h if w > 0 and h > 0 else 0.0

    def iou(self, other: BBox) -> float:
        inter = self.intersection(other)
        union = self.area + other.area - inter
        return inter / union if union > 0 else 0.0

    def overlap_ratio(self, other: BBox) -> float:
        return self.intersection(other) / self.area if self.area > 0 else 0.0

    def as_int(self) -> tuple[int, int, int, int]:
        return (int(self.x1), int(self.y1), int(self.x2), int(self.y2))


@dataclass(frozen=True, slots=True)
class Detection:
    class_id: int
    class_name: str
    confidence: float
    bbox: BBox
    track_id: int | None = None  # session-scoped, not a personal identity


@dataclass(frozen=True, slots=True, eq=False)
class Frame:
    image: np.ndarray  # BGR
    frame_id: int
    timestamp_utc: datetime
    t_monotonic: float
    source: str


@dataclass(frozen=True, slots=True)
class FrameDetections:
    frame_id: int
    timestamp_utc: datetime
    detections: tuple[Detection, ...]
    model_speed_ms: dict[str, float] = field(default_factory=dict)

    def by_class(self, *names: str) -> tuple[Detection, ...]:
        return tuple(d for d in self.detections if d.class_name in names)


class PPEStatus(str, Enum):
    PRESENT = "present"
    ABSENT = "absent"
    UNKNOWN = "unknown"  # never counts as compliance


class UnknownReason(str, Enum):
    NO_EVIDENCE = "no_evidence"
    CONFLICT = "conflict"
    AMBIGUOUS = "ambiguous"
    NOT_DETECTABLE = "not_detectable"


@dataclass(frozen=True, slots=True)
class PPEObservation:
    ppe_type: str
    status: PPEStatus
    confidence: float = 0.0
    reason: UnknownReason | None = None
    positive: tuple[Detection, ...] = ()
    negative: tuple[Detection, ...] = ()


@dataclass(frozen=True, slots=True)
class PersonObservation:
    person: Detection
    ppe: dict[str, PPEObservation]

    @property
    def track_id(self) -> int | None:
        return self.person.track_id


@dataclass(frozen=True, slots=True)
class FrameAssociation:
    frame_id: int
    timestamp_utc: datetime
    people: tuple[PersonObservation, ...]
    unassigned: tuple[Detection, ...] = ()
    ambiguous: tuple[Detection, ...] = ()


@dataclass(frozen=True, slots=True)
class StablePPE:
    ppe_type: str
    status: PPEStatus
    since: float
    support: float
    votes: int
    stale: bool = False  # held without recent evidence


@dataclass(frozen=True, slots=True)
class StablePerson:
    track_id: int
    bbox: BBox
    t: float
    first_seen: float
    ppe: dict[str, StablePPE] = field(default_factory=dict)


@dataclass(frozen=True, slots=True)
class Pose:
    bbox: BBox
    confidence: float
    keypoints: tuple[tuple[float, float, float], ...]  # 17 COCO points: (x, y, confidence)


@dataclass(frozen=True, slots=True)
class FrameResult:
    detections: FrameDetections
    association: FrameAssociation | None = None
    stable: tuple[StablePerson, ...] | None = None
    poses: tuple[Pose, ...] = ()
