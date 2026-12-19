import asyncio
from datetime import datetime, timezone

import numpy as np

from obravision.computer_vision.adapters.streaming.mjpeg import MjpegStreamingProvider
from obravision.computer_vision.core.contracts.types import (
    BBox,
    Detection,
    Frame,
    FrameDetections,
    FrameResult,
    PPEStatus,
    StablePerson,
    StablePPE,
)
from obravision.computer_vision.processors.frame_renderer import overall_status
from obravision.computer_vision.processors.privacy_processor import FacePixelator
from obravision.computer_vision.workers.latest_frame import LatestFrameBuffer

NOW = datetime.now(timezone.utc)


def make_frame(frame_id=1, t=0.0):
    image = np.random.default_rng(0).integers(0, 255, (200, 200, 3), np.uint8)
    return Frame(image, frame_id, NOW, t, "test")


def result_with(*people):
    detections = tuple(Detection(0, "person", 0.9, box) for box in people)
    return FrameResult(FrameDetections(1, NOW, detections))


def test_buffer_keeps_only_latest_frame():
    buffer = LatestFrameBuffer()
    for i in (1, 2, 3):
        buffer.put(make_frame(i))
    assert buffer.get(0).frame_id == 3
    assert buffer.dropped == 2
    assert buffer.get(0) is None


def test_privacy_covers_head_and_keeps_original():
    frame = make_frame()
    original = frame.image.copy()
    out = FacePixelator().protect(frame, result_with(BBox(50, 50, 100, 190)))
    assert np.array_equal(frame.image, original)
    assert not np.array_equal(out[50:85, 50:100], original[50:85, 50:100])
    assert np.array_equal(out[120:, :], original[120:, :])


def test_privacy_holds_region_after_losing_person():
    privacy = FacePixelator(hold_s=0.5)
    privacy.protect(make_frame(1, 0.0), result_with(BBox(50, 50, 100, 190)))
    frame = make_frame(2, 0.3)
    assert not np.array_equal(privacy.protect(frame, result_with()), frame.image)
    late = make_frame(3, 1.0)
    assert np.array_equal(privacy.protect(late, result_with()), late.image)


def test_privacy_failure_never_returns_original():
    assert not FacePixelator().protect(make_frame(), None).any()


def test_unknown_ppe_is_not_compliance():
    def person(**statuses):
        ppe = {k: StablePPE(k, s, 0, 1, 5) for k, s in statuses.items()}
        return StablePerson(1, BBox(0, 0, 1, 1), 0, 0, ppe)

    required = ["helmet", "vest"]
    present, absent, unknown = PPEStatus.PRESENT, PPEStatus.ABSENT, PPEStatus.UNKNOWN
    assert overall_status(person(helmet=present, vest=present), required) is present
    assert overall_status(person(helmet=present, vest=unknown), required) is unknown
    assert overall_status(person(helmet=present), required) is unknown
    assert overall_status(person(helmet=unknown, vest=absent), required) is absent


def test_stream_sends_latest_then_no_signal_then_closes():
    async def scenario():
        provider = MjpegStreamingProvider(stale_after_s=0.05)
        provider.publish(make_frame().image, make_frame(1))
        provider.publish(make_frame().image, make_frame(2))
        stream = provider.stream()
        assert await anext(stream) == b"--frame\r\n"
        assert b"X-Frame-Id: 2\r\n" in await anext(stream)
        assert b"X-Frame-Id: 0\r\n" in await anext(stream)
        provider.close()
        assert [part async for part in stream] == []

    asyncio.run(scenario())
