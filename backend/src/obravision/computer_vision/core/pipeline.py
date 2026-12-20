from __future__ import annotations

from obravision.computer_vision.core.analysis.association import PPEAssociator
from obravision.computer_vision.core.analysis.pose import add_missing_people
from obravision.computer_vision.core.analysis.temporal import PPEStabilizer
from obravision.computer_vision.core.contracts.ports import Detector, PoseEstimator, Tracker
from obravision.computer_vision.core.contracts.types import Frame, FrameResult


class Pipeline:
    def __init__(
        self,
        detector: Detector,
        pose: PoseEstimator,
        tracker: Tracker,
        associator: PPEAssociator,
        stabilizer: PPEStabilizer,
    ) -> None:
        self._detector = detector
        self._pose = pose
        self._tracker = tracker
        self._associator = associator
        self._stabilizer = stabilizer

    def reset(self) -> None:
        self._pose.reset()
        self._tracker.reset()
        self._stabilizer.reset()

    def process(self, frame: Frame) -> FrameResult:
        poses = self._pose.estimate(frame)
        detections = add_missing_people(self._detector.detect(frame), poses)
        detections = self._tracker.update(detections, frame.image)
        association = self._associator.associate(detections)
        stable = self._stabilizer.update(association, frame.t_monotonic)
        return FrameResult(detections, association, stable, poses)
