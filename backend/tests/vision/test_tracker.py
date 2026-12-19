from datetime import datetime, timezone

import numpy as np

from obravision.computer_vision.adapters.trackers.botsort import BotSortTracker
from obravision.computer_vision.core.config import TrackerConfig
from obravision.computer_vision.core.contracts.types import BBox, Detection, FrameDetections

SCENE = np.random.default_rng(0).integers(0, 255, (60, 100, 3), np.uint8).repeat(8, 0).repeat(8, 1)


def test_person_keeps_the_id_when_the_camera_moves():
    tracker = BotSortTracker(TrackerConfig())
    ids = []
    for number in range(120):
        shift = min(number, 60) * 3
        seen = number < 20 or number > 60
        person = Detection(0, "person", 0.9, BBox(400 - shift, 150, 480 - shift, 350))
        frame = FrameDetections(number, datetime.now(timezone.utc), (person,) if seen else ())
        ids += [d.track_id for d in tracker.update(frame, SCENE[:, shift : shift + 600].copy()).detections]
    assert {i for i in ids if i is not None} == {1}
