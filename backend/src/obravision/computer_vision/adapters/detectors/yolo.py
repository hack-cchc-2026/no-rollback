from __future__ import annotations

import threading
from collections.abc import Mapping
from pathlib import Path
from typing import Any

import numpy as np

from obravision.computer_vision.core.config import ConfigError, DetectorConfig, PoseConfig
from obravision.computer_vision.core.contracts.types import BBox, Detection, Frame, FrameDetections, Pose


# Photos and live video share the loaded models, which are not thread-safe.
_INFERENCE = threading.Lock()


def resolve_device(requested: str) -> str:
    import torch

    if requested != "auto":
        return requested
    if torch.backends.mps.is_available():
        return "mps"
    return "cuda" if torch.cuda.is_available() else "cpu"


def map_names(names: Mapping[int, str], class_map: Mapping[str, str]) -> dict[int, str]:
    if unknown := set(class_map) - set(names.values()):
        raise ConfigError(f"class_map: classes not in model {sorted(unknown)}")
    return {i: class_map.get(name, name) for i, name in names.items()}


def _load(path: Path):
    from ultralytics import YOLO

    if not path.exists():
        raise FileNotFoundError(f"Model not found: {path}. See models/README.md")
    return YOLO(str(path))


class YoloDetector:
    def __init__(self, config: DetectorConfig, base_dir: Path) -> None:
        self._model = _load(base_dir / config.model_path)
        self._options = {
            "imgsz": config.imgsz,
            "conf": config.conf,
            "device": resolve_device(config.device),
            "verbose": False,
        }
        if config.iou is not None:
            self._options["iou"] = config.iou
        if config.classes is not None:
            self._options["classes"] = config.classes
        self.names = map_names(self._model.names, config.class_map)

    def detect(self, frame: Frame, **overrides: Any) -> FrameDetections:
        with _INFERENCE:
            result = self._model.predict(frame.image, **self._options | overrides)[0]
        boxes = result.boxes.cpu().numpy()
        detections = tuple(
            Detection(int(c), self.names[int(c)], float(s), BBox(*map(float, box)))
            for box, s, c in zip(boxes.xyxy, boxes.conf, boxes.cls)
        )
        return FrameDetections(frame.frame_id, frame.timestamp_utc, detections, dict(result.speed))


class YoloPoseEstimator:
    """Runs every `every_n` frames and reuses the last poses in between."""

    def __init__(self, config: PoseConfig, device: str, base_dir: Path) -> None:
        self._model = _load(base_dir / config.model_path)
        self._options = {
            "imgsz": config.imgsz,
            "conf": config.conf,
            "device": resolve_device(device),
            "verbose": False,
        }
        self._every_n = max(1, config.every_n)
        self.reset()

    def reset(self) -> None:
        self._count = 0
        self._last: tuple[Pose, ...] = ()

    def estimate(self, frame: Frame) -> tuple[Pose, ...]:
        if self._count % self._every_n == 0:
            self._last = self.infer(frame.image)
        self._count += 1
        return self._last

    def infer(self, image: np.ndarray, **overrides: Any) -> tuple[Pose, ...]:
        with _INFERENCE:
            result = self._model.predict(image, **self._options | overrides)[0]
        if result.keypoints is None or not len(result.boxes):
            return ()
        boxes = result.boxes.cpu().numpy()
        keypoints = result.keypoints.data.cpu().numpy()
        return tuple(
            Pose(BBox(*map(float, box)), float(conf), tuple(tuple(map(float, p)) for p in points))
            for box, conf, points in zip(boxes.xyxy, boxes.conf, keypoints)
        )
