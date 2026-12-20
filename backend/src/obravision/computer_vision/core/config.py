from __future__ import annotations

from dataclasses import dataclass, field, fields
from pathlib import Path
from typing import Any

import yaml


class ConfigError(ValueError):
    pass


@dataclass
class DetectorConfig:
    model_path: str = "models/buildvision-hazards-v0.3.pt"
    device: str = "auto"
    imgsz: int = 640
    conf: float = 0.40
    iou: float | None = None
    classes: list[int] | None = None
    # Model class name -> pipeline class name. Unlisted classes keep their name.
    class_map: dict[str, str] = field(default_factory=dict)


@dataclass
class TrackerConfig:
    enabled: bool = True
    track_classes: list[str] = field(default_factory=lambda: ["person"])
    track_high_thresh: float = 0.25
    track_low_thresh: float = 0.1
    new_track_thresh: float = 0.25
    track_buffer: int = 150  # frames that a lost person is remembered: about 5 s at 30 FPS
    match_thresh: float = 0.8
    fuse_score: bool = True
    gmc_method: str = "sparseOptFlow"  # follows the movement of the camera


@dataclass
class AssociationConfig:
    enabled: bool = True
    # Vertical fractions of the person box (0 = top, 1 = bottom), interpolated by
    # height/width between close-up (`regions_close`) and full body (`regions`).
    regions: dict[str, list[float]] = field(default_factory=lambda: {
        "head": [-0.15, 0.30],
        "torso": [0.15, 0.70],
        "hands": [-0.20, 0.95],
        "feet": [0.80, 1.10],
    })
    regions_close: dict[str, list[float]] = field(default_factory=lambda: {
        "head": [-0.15, 0.70],
        "torso": [0.30, 1.05],
        "hands": [0.15, 1.05],
        "feet": [1.00, 1.15],
    })
    aspect_close: float = 1.0
    aspect_full: float = 2.2
    side_margin: float = 0.15
    min_overlap: float = 0.5
    ambiguity_margin: float = 0.15
    display_ppe: list[str] = field(default_factory=lambda: ["helmet", "vest", "goggles"])
    required_ppe: list[str] | None = None  # None = same as display_ppe


@dataclass
class TemporalConfig:
    enabled: bool = True
    window_s: float = 1.0
    min_votes: int = 5
    enter_ratio: float = 0.7
    stay_ratio: float = 0.55
    hold_s: float = 2.0
    forget_s: float = 5.0
    min_seen_frames: int = 10


@dataclass
class PoseConfig:
    model_path: str = "models/yolo26n-pose.pt"
    imgsz: int = 640
    conf: float = 0.30
    every_n: int = 3


@dataclass
class IncidentConfig:
    min_duration_s: float = 3.0
    close_after_s: float = 30.0  # a new absence before this time continues the same incident


_SECTIONS = {
    "detector": DetectorConfig,
    "tracker": TrackerConfig,
    "association": AssociationConfig,
    "temporal": TemporalConfig,
    "pose": PoseConfig,
    "incidents": IncidentConfig,
}


@dataclass
class VisionConfig:
    detector: DetectorConfig = field(default_factory=DetectorConfig)
    tracker: TrackerConfig = field(default_factory=TrackerConfig)
    association: AssociationConfig = field(default_factory=AssociationConfig)
    temporal: TemporalConfig = field(default_factory=TemporalConfig)
    pose: PoseConfig = field(default_factory=PoseConfig)
    incidents: IncidentConfig = field(default_factory=IncidentConfig)

    @classmethod
    def from_yaml(cls, path: str | Path) -> VisionConfig:
        data = yaml.safe_load(Path(path).read_text(encoding="utf-8")) or {}
        if not isinstance(data, dict):
            raise ConfigError(f"{path}: expected a mapping at the root")
        if unknown := set(data) - set(_SECTIONS):
            raise ConfigError(f"Unknown sections: {sorted(unknown)}")
        return cls(**{name: _build(sc, data.get(name)) for name, sc in _SECTIONS.items()})


def _build(section_cls: type, data: Any) -> Any:
    if data is None:
        return section_cls()
    if not isinstance(data, dict):
        raise ConfigError(f"{section_cls.__name__}: expected a mapping")
    unknown = set(data) - {f.name for f in fields(section_cls)}
    if unknown:
        raise ConfigError(f"{section_cls.__name__}: unknown keys {sorted(unknown)}")
    return section_cls(**data)
