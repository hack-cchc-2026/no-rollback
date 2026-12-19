from __future__ import annotations

import json
import logging
import uuid
from collections.abc import Sequence
from typing import Any

import cv2
import numpy as np

from obravision.computer_vision.core.analysis.incidents import (
    IncidentEvent,
    IncidentEventType,
    IncidentMonitor,
    PpeTimeCounter,
)
from obravision.computer_vision.core.contracts.ports import EventPublisher
from obravision.computer_vision.core.contracts.types import Frame, FrameResult
from obravision.computer_vision.workers.event_worker import EventWorker
from obravision.integrations.storage.local import LocalStorage, evidence_key, summary_key

log = logging.getLogger(__name__)

INCIDENT_TYPES = {"helmet": "POSSIBLE_MISSING_HELMET", "vest": "POSSIBLE_MISSING_VEST"}


class IncidentProcessor:
    def __init__(
        self,
        session_id: str,
        device_id: str,
        started_at: float,
        monitor: IncidentMonitor,
        counter: PpeTimeCounter,
        storage: LocalStorage,
        publishers: Sequence[EventPublisher],
    ) -> None:
        self._session_id = session_id
        self._device_id = device_id
        self._started_at = started_at
        self._monitor = monitor
        self._counter = counter
        self._storage = storage
        self._publishers = publishers
        self._worker = EventWorker()
        self._worker.start()
        self._last_frame_id = 0
        self._detected = 0

    def observe(self, frame: Frame, result: FrameResult, image: np.ndarray) -> None:
        self._last_frame_id = frame.frame_id
        self._counter.update(result.stable or (), frame.t_monotonic)
        for event in self._monitor.update(result, frame.t_monotonic):
            self._submit(event, image)

    def status(self) -> dict[str, Any]:
        return {
            "detectedIncidents": self._detected,
            "openIncidents": self._monitor.open_count,
            "failedEvents": self._worker.failed,
        }

    def close(self, metrics: dict[str, Any]) -> None:
        for event in self._monitor.finish():
            self._submit(event, None)
        summary = {**metrics, "status": "STOPPED", "openIncidents": 0, "ppeTime": self._counter.totals_ms()}
        data = json.dumps(summary, indent=2).encode()
        self._worker.submit(lambda: self._storage.save(summary_key(self._session_id), data))
        self._worker.close()

    def _submit(self, event: IncidentEvent, image: np.ndarray | None) -> None:
        photo = None
        if event.type is IncidentEventType.DETECTED:
            self._detected += 1
            photo = image
        payload = self._payload(event)
        self._worker.submit(lambda: self._store(payload, photo))

    def _store(self, payload: dict[str, Any], photo: np.ndarray | None) -> None:
        if photo is not None:
            try:
                payload["evidenceIds"] = [self._save_photo(photo)]
            except Exception:
                log.exception("Evidence photo failed; publishing the incident without it")
        for publisher in self._publishers:
            publisher.publish(payload)

    def _save_photo(self, image: np.ndarray) -> str:
        ok, data = cv2.imencode(".jpg", image, [cv2.IMWRITE_JPEG_QUALITY, 90])
        if not ok:
            raise RuntimeError("JPEG encoding failed")
        evidence_id = uuid.uuid4().hex
        self._storage.save(evidence_key(self._session_id, evidence_id), data.tobytes())
        return evidence_id

    def _payload(self, event: IncidentEvent) -> dict[str, Any]:
        elapsed_ms = max(0, round((event.at - self._started_at) * 1000))
        return {
            "schemaVersion": "1.0",
            "eventId": event.incident_id,
            "eventType": event.type.value,
            "sessionId": self._session_id,
            "deviceId": self._device_id,
            "elapsedMs": elapsed_ms,
            "frameId": self._last_frame_id,
            "trackId": event.track_id,
            "incident": {
                "type": INCIDENT_TYPES[event.ppe_type],
                "confidence": round(event.confidence, 3),
                "durationMs": min(elapsed_ms, round((event.at - event.started) * 1000)),
                "requiresHumanReview": True,
            },
            "evidenceIds": [],
        }
