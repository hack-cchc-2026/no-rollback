import shutil
import time

import cv2
import numpy as np
import pytest

from obravision.computer_vision.adapters.recording import ffmpeg
from obravision.computer_vision.adapters.recording.ffmpeg import FPS, FfmpegRecorder
from obravision.computer_vision.factory import build_engine
from obravision.config.settings import RecordingMode, Settings


def read(path):
    video = cv2.VideoCapture(str(path))
    frames = []
    while (item := video.read())[0]:
        frames.append(item[1])
    return frames


@pytest.mark.skipif(shutil.which("ffmpeg") is None, reason="ffmpeg is not installed")
def test_video_matches_the_session_clock(tmp_path, monkeypatch):
    monkeypatch.setattr(ffmpeg, "STALE_AFTER_S", 0.3)
    path = tmp_path / "S1" / "recording.mp4"
    started_at = time.monotonic() - 1
    recorder = FfmpegRecorder(path, started_at)
    image = np.full((121, 161, 3), 255, np.uint8)
    recorder.observe(None, None, image, image)
    time.sleep(1)
    recorder.close({})
    elapsed = time.monotonic() - started_at

    assert recorder.status()["recording"] == "READY"
    frames = read(path)
    assert len(frames) == pytest.approx(elapsed * FPS, abs=4)
    assert recorder.status()["recordedMs"] == round(len(frames) * 1000 / FPS)
    # One second before the first image, the image, and black again once it is stale.
    brightness = [frames[i][:100, :100].mean() for i in (FPS // 2, FPS + 2, -1)]
    assert brightness[0] < 20 and brightness[1] > 230 and brightness[2] < 20
    assert [item.name for item in path.parent.iterdir()] == ["recording.mp4"]


def test_failures_do_not_reach_the_session(tmp_path, monkeypatch):
    empty = FfmpegRecorder(tmp_path / "a.mp4", time.monotonic())
    empty.close({})
    assert empty.status()["recording"] == "FAILED"

    monkeypatch.setattr(ffmpeg, "_command", lambda *_: ["missing-ffmpeg"])
    recorder = FfmpegRecorder(tmp_path / "b.mp4", time.monotonic())
    image = np.zeros((48, 64, 3), np.uint8)
    recorder.observe(None, None, image, image)
    recorder.close({})
    assert recorder.status()["recording"] == "FAILED"


def test_raw_recording_is_rejected():
    with pytest.raises(ValueError, match="raw"):
        build_engine(Settings(recording_mode=RecordingMode.RAW))
