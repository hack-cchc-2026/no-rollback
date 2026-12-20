import json
from datetime import datetime, timezone
from pathlib import Path

import cv2
import numpy as np
import pytest
from jsonschema import Draft202012Validator

from obravision.computer_vision.adapters.events.jsonl import JsonlEventPublisher
from obravision.computer_vision.core.analysis.incidents import IncidentMonitor, PpeTimeCounter
from obravision.computer_vision.core.config import IncidentConfig
from obravision.computer_vision.core.contracts.types import (
    BBox,
    Detection,
    Frame,
    FrameAssociation,
    FrameDetections,
    FrameResult,
    PersonObservation,
    PPEObservation,
    PPEStatus,
    StablePerson,
    StablePPE,
)
from obravision.computer_vision.processors.incident_processor import IncidentProcessor
from obravision.integrations.storage.local import LocalStorage

NOW = datetime.now(timezone.utc)
BOX = BBox(0, 0, 10, 30)
PRESENT, ABSENT, UNKNOWN = PPEStatus.PRESENT, PPEStatus.ABSENT, PPEStatus.UNKNOWN
DETECTED, ENDED = "INCIDENT_DETECTED", "INCIDENT_ENDED"
SCHEMA = json.loads((Path(__file__).parents[3] / "contracts/detection-event.schema.json").read_text())


def result(t, status=None, since=0.0, stale=False, track_id=1, confidence=0.8):
    detections = FrameDetections(1, NOW, ())
    if status is None:
        return FrameResult(detections, None, ())
    person = Detection(0, "person", 0.9, BOX, track_id)
    observation = PersonObservation(person, {"helmet": PPEObservation("helmet", status, confidence)})
    stable = StablePerson(track_id, BOX, t, 0.0, {"helmet": StablePPE("helmet", status, since, 1, 5, stale)})
    return FrameResult(detections, FrameAssociation(1, NOW, (observation,)), (stable,))


@pytest.fixture
def monitor():
    return IncidentMonitor(IncidentConfig(min_duration_s=3, close_after_s=5), ["helmet"])


def run(monitor, *steps):
    return [e for t, *args in steps for e in monitor.update(result(t, *args), t)]


def test_sustained_absence_creates_one_incident(monitor):
    events = run(monitor, *((i / 10, ABSENT) for i in range(100)))
    assert [e.type for e in events] == [DETECTED]
    assert (events[0].started, events[0].at, events[0].confidence) == (0.0, 3.0, 0.8)
    assert monitor.open_count == 1


def test_short_unknown_or_stale_absence_is_ignored(monitor):
    assert run(monitor, (0, ABSENT), (2.9, ABSENT), (3, PRESENT)) == []
    assert run(monitor, *((t, UNKNOWN) for t in range(4, 20))) == []
    assert run(monitor, *((t, ABSENT, 20, True) for t in range(20, 30))) == []


def test_interrupted_absence_restarts_the_count(monitor):
    assert run(monitor, (0, ABSENT, 0), (2, ABSENT, 0), (4, UNKNOWN, 4), (6, ABSENT, 6), (8, ABSENT, 6)) == []


def test_incident_ends_when_ppe_stays_on(monitor):
    events = run(monitor, (0, ABSENT), (3, ABSENT), (5, ABSENT), (5.5, PRESENT, 5.5), (10, PRESENT, 5.5))
    assert [e.type for e in events] == [DETECTED]
    events += run(monitor, (10.1, PRESENT, 5.5))
    assert [(e.type, e.at) for e in events] == [(DETECTED, 3), (ENDED, 5)]
    assert events[0].incident_id == events[1].incident_id


def test_incident_survives_short_gap_and_ends_after_losing_person(monitor):
    assert len(run(monitor, (3, ABSENT))) == 1
    assert run(monitor, (4,), (7, ABSENT, 6.5), (12,)) == []
    events = run(monitor, (12.1,))
    assert [(e.type, e.at) for e in events] == [(ENDED, 7)]


def test_absence_that_comes_back_soon_is_the_same_incident(monitor):
    events = run(monitor, (3, ABSENT), (4, PRESENT, 4), (7, ABSENT, 7), (11, ABSENT, 7), (12, PRESENT, 12))
    assert [e.type for e in events] == [DETECTED]
    events = run(monitor, (16.1, PRESENT, 12), (20, ABSENT, 20), (23, ABSENT, 20))
    assert [(e.type, e.started) for e in events] == [(ENDED, 0), (DETECTED, 20)]


def test_people_have_separate_incidents(monitor):
    first = monitor.update(result(3, ABSENT, track_id=1), 3)
    second = monitor.update(result(3, ABSENT, track_id=2), 3)
    assert first[0].incident_id != second[0].incident_id
    assert len(monitor.finish()) == 2


def both(helmet_since, vest_since):
    ppe = {n: StablePPE(n, ABSENT, s, 1, 5) for n, s in (("helmet", helmet_since), ("vest", vest_since)) if s is not None}
    return FrameResult(FrameDetections(1, NOW, ()), None, (StablePerson(1, BOX, 0.0, 0.0, ppe),))


def run_both(*steps):
    monitor = IncidentMonitor(IncidentConfig(min_duration_s=3, close_after_s=5), ["helmet", "vest"])
    return [e for t, *since in steps for e in monitor.update(both(*since), t)] + monitor.finish()


def test_person_without_helmet_and_vest_is_one_incident():
    events = run_both((3, 0, 0.5), (3.5, 0, 0.5), (6, 0, 0.5))
    assert [(e.type, e.ppe_types, e.at) for e in events] == [
        (DETECTED, ("helmet", "vest"), 3.5), (ENDED, ("helmet", "vest"), 6)
    ]


def test_item_missing_later_joins_the_open_incident():
    events = run_both((3, 0, None), (5, 0, 5), (8, 0, 5))
    assert [(e.type, e.ppe_types) for e in events] == [(DETECTED, ("helmet",)), (ENDED, ("helmet", "vest"))]


def test_waits_only_a_moment_for_the_second_item():
    events = run_both((3, 0, 2.5), (4, 0, 2.5))
    assert [(e.type, e.ppe_types, e.at) for e in events][0] == (DETECTED, ("helmet",), 4)


def test_ppe_time_counts_stale_as_unknown():
    counter = PpeTimeCounter(["helmet"])
    steps = [(0, PRESENT, False), (0.5, PRESENT, False), (1.0, ABSENT, False), (1.2, ABSENT, True)]
    for t, status, stale in steps:
        counter.update(result(t, status, stale=stale).stable, t)
    counter.update((), 60)
    assert counter.totals_ms() == {"helmet": {"presentMs": 500, "absentMs": 500, "unknownMs": 200}}


def test_processor_stores_valid_events_and_photo(tmp_path, monitor):
    storage = LocalStorage(tmp_path)
    publisher = JsonlEventPublisher(storage, "S1/events.jsonl")
    processor = IncidentProcessor("S1", "CAM", 100.0, monitor, PpeTimeCounter(["helmet"]), storage, [publisher])
    image = np.full((40, 60, 3), 127, np.uint8)
    for t in (101.0, 104.0, 104.5):
        processor.observe(Frame(image, int(t), NOW, t, "test"), result(t, ABSENT, since=101.0), image, image)
    assert processor.status() == {"detectedIncidents": 1, "openIncidents": 1, "failedEvents": 0}
    processor.close({"sessionId": "S1", "openIncidents": 1})

    detected, ended = map(json.loads, (tmp_path / "S1/events.jsonl").read_text().splitlines())
    for event in (detected, ended):
        Draft202012Validator(SCHEMA).validate(event)
    assert (detected["elapsedMs"], detected["incident"]["durationMs"]) == (4000, 3000)
    assert (ended["eventType"], ended["elapsedMs"], ended["incident"]["durationMs"]) == (ENDED, 4500, 3500)
    assert detected["eventId"] == ended["eventId"]
    assert detected["evidenceIds"] == [f"{detected['eventId']}-1", f"{detected['eventId']}-2"]
    crop, scene = (cv2.imread(str(tmp_path / f"S1/evidence/{i}.jpg")) for i in detected["evidenceIds"])
    assert crop.shape == (148, 52, 3) and scene.shape == (160, 240, 3)
    assert crop.std() < 2 < scene.std()
    assert json.loads((tmp_path / "S1/summary.json").read_text())["openIncidents"] == 0


def test_storage_rejects_paths_outside_root(tmp_path):
    with pytest.raises(ValueError):
        LocalStorage(tmp_path / "data").save("../outside", b"x")
