from __future__ import annotations

from datetime import datetime, timezone
from pathlib import Path

import numpy as np

from obravision.computer_vision.adapters.detectors.yolo import YoloDetector, YoloPoseEstimator
from obravision.computer_vision.adapters.events.http import HttpEventPublisher
from obravision.computer_vision.adapters.events.jsonl import JsonlEventPublisher
from obravision.computer_vision.adapters.recording.ffmpeg import FfmpegRecorder
from obravision.computer_vision.adapters.sources.opencv_source import (
    NetworkCameraSource,
    SourceError,
    UsbCameraSource,
    VideoFileSource,
)
from obravision.computer_vision.adapters.sources.push_source import PushSource
from obravision.computer_vision.adapters.trackers.botsort import BotSortTracker
from obravision.computer_vision.core.analysis.association import PPEAssociator, specs_for
from obravision.computer_vision.core.analysis.incidents import IncidentMonitor, PpeTimeCounter
from obravision.computer_vision.core.analysis.temporal import PPEStabilizer
from obravision.computer_vision.core.config import VisionConfig
from obravision.computer_vision.core.contracts.ports import FrameObserver, FrameSource
from obravision.computer_vision.core.contracts.types import Frame
from obravision.computer_vision.core.pipeline import Pipeline
from obravision.computer_vision.engine import VisionEngine
from obravision.computer_vision.processors.frame_renderer import PpeRenderer
from obravision.computer_vision.processors.incident_processor import IncidentProcessor
from obravision.computer_vision.processors.photo_protector import PhotoProtector
from obravision.config.settings import BACKEND_ROOT, FrameSourceKind, RecordingMode, Settings
from obravision.integrations.storage.local import LocalStorage, events_key, recording_key

# Photos favor finding every face over speed.
PHOTO_IMGSZ = 1280
PHOTO_CONF = 0.15

# The helmet camera delivers few images per second and needs its own tuning.
SOURCE_CONFIGS = {
    FrameSourceKind.ESP32: Path("configs/vision/buildvision-lowfps.yaml"),
    FrameSourceKind.PUSH: Path("configs/vision/buildvision.yaml"),
}


def session_settings(kind: FrameSourceKind | None) -> Settings:
    """Read .env again, so a new camera address works without reloading the models."""
    settings = Settings()
    if kind is None:
        return settings
    config = SOURCE_CONFIGS.get(kind, settings.vision_config)
    return settings.model_copy(update={"frame_source": kind, "vision_config": config})


def build_source(settings: Settings) -> FrameSource:
    kind = settings.frame_source
    if kind is FrameSourceKind.USB:
        return UsbCameraSource(settings.usb_camera_index, settings.frame_max_side)
    if kind is FrameSourceKind.FILE:
        if settings.video_file is None:
            raise SourceError("FRAME_SOURCE=file requires VIDEO_FILE")
        return VideoFileSource(settings.video_file, settings.frame_max_side)
    if kind in (FrameSourceKind.ESP32, FrameSourceKind.PHONE):
        return NetworkCameraSource(settings.camera_url, settings.frame_max_side)
    if kind is FrameSourceKind.PUSH:
        return PushSource(settings.frame_max_side)
    raise SourceError(f"FRAME_SOURCE={kind.value} is not implemented yet")


def build_engine(settings: Settings) -> VisionEngine:
    if settings.recording_mode is RecordingMode.RAW:
        raise ValueError("RECORDING_MODE=raw is not implemented; use protected or off")
    config = VisionConfig.from_yaml(BACKEND_ROOT / settings.vision_config)
    detector = YoloDetector(config.detector, BACKEND_ROOT)
    pose = YoloPoseEstimator(config.pose, config.detector.device, BACKEND_ROOT)

    def build_pipeline(kind: FrameSourceKind | None) -> Pipeline:
        """Reuse the loaded models: only tracking and analysis settings change between cameras."""
        session = VisionConfig.from_yaml(BACKEND_ROOT / session_settings(kind).vision_config)
        return Pipeline(
            detector,
            pose,
            BotSortTracker(session.tracker),
            PPEAssociator(session.association, specs_for(detector.names.values())),
            PPEStabilizer(session.temporal),
        )

    # The first inference is slow; run it before any session starts.
    blank = np.zeros((720, 1280, 3), np.uint8)
    build_pipeline(None).process(Frame(blank, 0, datetime.now(timezone.utc), 0.0, "warmup"))
    renderer = PpeRenderer(config.association.display_ppe, config.association.required_ppe)
    storage = LocalStorage(settings.storage_path)
    api = HttpEventPublisher(f"http://127.0.0.1:{settings.api_port}")
    required = config.association.required_ppe or config.association.display_ppe

    def build_observers(session_id: str, started_at: float) -> list[FrameObserver]:
        incidents = IncidentProcessor(
            session_id,
            settings.camera_device_id,
            started_at,
            IncidentMonitor(config.incidents, required),
            PpeTimeCounter(required),
            storage,
            # The local log goes first so an API failure never loses an event.
            [JsonlEventPublisher(storage, events_key(session_id)), api],
        )
        if settings.recording_mode is RecordingMode.OFF:
            return [incidents]
        # The recorder closes first so summary.json includes its final status.
        return [FfmpegRecorder(storage.path(recording_key(session_id)), started_at), incidents]

    return VisionEngine(
        build_pipeline,
        renderer,
        lambda kind: build_source(session_settings(kind)),
        build_observers,
        settings.stream_max_fps,
        PhotoProtector(
            lambda frame: detector.detect(frame, imgsz=PHOTO_IMGSZ, conf=PHOTO_CONF),
            lambda image: pose.infer(image, imgsz=PHOTO_IMGSZ, conf=PHOTO_CONF),
        ).protect,
    )
