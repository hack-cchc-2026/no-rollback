from dataclasses import replace
from datetime import datetime, timezone

import numpy as np

from obravision.computer_vision.core.analysis.incidents import IncidentEvent, IncidentEventType
from obravision.computer_vision.core.contracts.types import (
    BBox,
    Detection,
    FrameAssociation,
    FrameDetections,
    FrameResult,
    PersonObservation,
    Pose,
    PPEObservation,
    PPEStatus,
    StablePerson,
    StablePPE,
)
from obravision.computer_vision.processors.evidence import Evidence, EvidencePicker

NOW = datetime.now(timezone.utc)
BOX = BBox(20, 20, 40, 80)
ABSENT = PPEStatus.ABSENT
NO_POINT = (0.0, 0.0, 0.0)
FACE = Pose(BOX, 0.9, ((30, 25, 0.9), (28, 24, 0.9), (32, 24, 0.9), *[NO_POINT] * 14))


def result(confidence, since=0.0, poses=()):
    person = Detection(0, "person", 0.9, BOX, 1)
    observation = PersonObservation(person, {"helmet": PPEObservation("helmet", ABSENT, confidence)})
    stable = StablePerson(1, BOX, 0.0, 0.0, {"helmet": StablePPE("helmet", ABSENT, since, 1, 5)})
    return FrameResult(FrameDetections(1, NOW, ()), FrameAssociation(1, NOW, (observation,)), (stable,), poses)


def picked(*steps, started=0.0):
    """Each step is (time, result). Returns the time of the chosen frame."""
    picker = EvidencePicker()
    image = np.zeros((100, 100, 3), np.uint8)
    for t, value in steps:
        picker.update(value, image, t)
    event = IncidentEvent(IncidentEventType.DETECTED, "a", 1, ("helmet",), started, t, 0.9)
    return picker.pick(event, value, image).t


def test_prefers_the_highest_confidence():
    assert picked((1, result(0.6)), (2, result(0.9)), (3, result(0.7))) == 2


def test_prefers_a_face_because_only_then_the_helmet_area_is_visible():
    assert picked((1, result(0.6, poses=(FACE,))), (2, result(0.9))) == 1


def test_ignores_frames_of_a_previous_absence():
    assert picked((1, result(0.9)), (6, result(0.5, since=5)), (8, result(0.4, since=5)), started=5) == 6


def test_uses_the_current_frame_without_observations():
    empty = replace(result(0.9), association=None)
    assert picked((3, empty)) == 3


def test_photos_do_not_change_the_shared_image():
    image = np.full((240, 320, 3), 90, np.uint8)
    crop, scene = Evidence(image, BBox(250, 10, 330, 230), 0.0, (True, 0.9)).photos()
    assert image.std() == 0
    assert max(crop.shape) == max(scene.shape) == 640
    assert crop.std() == 0 and scene.std() > 0
