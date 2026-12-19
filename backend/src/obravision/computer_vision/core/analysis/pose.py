from __future__ import annotations

from collections.abc import Sequence
from dataclasses import replace

from obravision.computer_vision.core.contracts.types import BBox, Detection, FrameDetections, Pose


def match_poses(boxes: Sequence[BBox], poses: Sequence[Pose], min_iou: float = 0.3) -> dict[int, Pose]:
    """Map each box index to at most one pose, best IoU first."""
    pairs = sorted(
        ((b.iou(p.bbox), i, j) for i, b in enumerate(boxes) for j, p in enumerate(poses)), reverse=True
    )
    matched: dict[int, Pose] = {}
    used: set[int] = set()
    for iou, i, j in pairs:
        if iou >= min_iou and i not in matched and j not in used:
            matched[i] = poses[j]
            used.add(j)
    return matched


def add_missing_people(
    detections: FrameDetections, poses: Sequence[Pose], min_conf: float = 0.5
) -> FrameDetections:
    """Add people seen only by the pose model, such as someone lying down."""
    people = [d.bbox for d in detections.by_class("person")]
    extra = tuple(
        Detection(-1, "person", p.confidence, p.bbox)
        for p in poses
        if p.confidence >= min_conf
        and all(
            p.bbox.iou(b) < 0.3 and p.bbox.overlap_ratio(b) < 0.6 and b.overlap_ratio(p.bbox) < 0.6
            for b in people
        )
    )
    return replace(detections, detections=detections.detections + extra) if extra else detections
