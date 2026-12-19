from __future__ import annotations

from dataclasses import asdict, replace
from types import SimpleNamespace

import numpy as np

from obravision.computer_vision.core.config import TrackerConfig
from obravision.computer_vision.core.contracts.types import Detection, FrameDetections


class _Boxes:
    """Subset of the Ultralytics `Boxes` interface that BOTSORT reads."""

    def __init__(self, xywh: np.ndarray, conf: np.ndarray, cls: np.ndarray) -> None:
        self.xywh, self.conf, self.cls = xywh, conf, cls

    def __len__(self) -> int:
        return len(self.conf)

    def __getitem__(self, index) -> _Boxes:
        return _Boxes(self.xywh[index], self.conf[index], self.cls[index])

    @property
    def xyxy(self) -> np.ndarray:
        centers, half = self.xywh[:, :2], self.xywh[:, 2:] / 2
        return np.concatenate([centers - half, centers + half], axis=1)

    @classmethod
    def from_detections(cls, detections: list[Detection]) -> _Boxes:
        xywh = [(*d.bbox.center, d.bbox.width, d.bbox.height) for d in detections]
        return cls(
            np.array(xywh, np.float32).reshape(-1, 4),
            np.array([d.confidence for d in detections], np.float32),
            np.array([d.class_id for d in detections], np.float32),
        )


class BotSortTracker:
    """Uses position and camera movement only, never the appearance of people."""

    def __init__(self, config: TrackerConfig) -> None:
        from ultralytics.trackers.bot_sort import BOTSORT

        self._classes = frozenset(config.track_classes)
        args = {"with_reid": False, "proximity_thresh": 0.5, "appearance_thresh": 0.8}
        self._tracker = BOTSORT(SimpleNamespace(tracker_type="botsort", **asdict(config), **args))

    def reset(self) -> None:
        self._tracker.reset()

    def update(self, detections: FrameDetections, image: np.ndarray) -> FrameDetections:
        items = list(detections.detections)
        tracked = [i for i, d in enumerate(items) if d.class_name in self._classes]
        # Must run on empty frames too, so lost tracks expire.
        rows = self._tracker.update(_Boxes.from_detections([items[i] for i in tracked]), image)
        for row in rows:
            track_id, source = int(row[4]), int(row[-1])
            if 0 <= source < len(tracked):
                index = tracked[source]
                items[index] = replace(items[index], track_id=track_id)
        return replace(detections, detections=tuple(items))
