from __future__ import annotations

import uuid
from collections.abc import Sequence
from dataclasses import dataclass
from enum import StrEnum

from obravision.computer_vision.core.config import IncidentConfig
from obravision.computer_vision.core.contracts.types import FrameResult, PPEStatus, StablePerson

MAX_FRAME_GAP_S = 1.0


class IncidentEventType(StrEnum):
    DETECTED = "INCIDENT_DETECTED"
    ENDED = "INCIDENT_ENDED"


@dataclass(frozen=True, slots=True)
class IncidentEvent:
    type: IncidentEventType
    incident_id: str
    track_id: int
    ppe_type: str
    started: float
    at: float
    confidence: float


@dataclass(slots=True)
class _Absence:
    started: float
    last_seen: float
    confidence: float = 0.0
    incident_id: str | None = None


class IncidentMonitor:
    """Turns sustained PPE absence into one incident per person and PPE item, across short interruptions."""

    def __init__(self, config: IncidentConfig, ppe_types: Sequence[str]) -> None:
        self._config = config
        self._ppe_types = tuple(ppe_types)
        self._absences: dict[tuple[int, str], _Absence] = {}

    @property
    def open_count(self) -> int:
        return sum(a.incident_id is not None for a in self._absences.values())

    def update(self, result: FrameResult, t: float) -> list[IncidentEvent]:
        events = []
        confidences = self._absence_confidences(result)
        for person in result.stable or ():
            for ppe_type in self._ppe_types:
                state = person.ppe.get(ppe_type)
                if state is None:
                    continue
                key = (person.track_id, ppe_type)
                if state.status is PPEStatus.PRESENT:
                    # An open incident waits: the absence may come back, often because of a wrong detection.
                    if key in self._absences and self._absences[key].incident_id is None:
                        del self._absences[key]
                elif state.status is PPEStatus.ABSENT and not state.stale:
                    absence = self._absences.setdefault(key, _Absence(state.since, t))
                    absence.last_seen = t
                    absence.confidence = max(absence.confidence, confidences.get(key, 0.0))
                    if absence.incident_id is None:
                        absence.started = state.since
                        if t - absence.started >= self._config.min_duration_s:
                            absence.incident_id = uuid.uuid4().hex
                            events.append(self._event(IncidentEventType.DETECTED, key, absence, t))
        expired = [k for k, a in self._absences.items() if t - a.last_seen > self._config.close_after_s]
        for key in expired:
            events += self._end(key)
        return events

    def finish(self) -> list[IncidentEvent]:
        return [event for key in list(self._absences) for event in self._end(key)]

    def _end(self, key: tuple[int, str]) -> list[IncidentEvent]:
        absence = self._absences.pop(key, None)
        if absence is None or absence.incident_id is None:
            return []
        return [self._event(IncidentEventType.ENDED, key, absence, absence.last_seen)]

    @staticmethod
    def _event(kind: IncidentEventType, key: tuple[int, str], absence: _Absence, at: float) -> IncidentEvent:
        return IncidentEvent(kind, absence.incident_id, *key, absence.started, at, absence.confidence)

    @staticmethod
    def _absence_confidences(result: FrameResult) -> dict[tuple[int, str], float]:
        if result.association is None:
            return {}
        return {
            (person.track_id, ppe_type): obs.confidence
            for person in result.association.people
            if person.track_id is not None
            for ppe_type, obs in person.ppe.items()
            if obs.status is PPEStatus.ABSENT
        }


class PpeTimeCounter:
    """Person-time with, without and lacking evidence of each PPE item."""

    def __init__(self, ppe_types: Sequence[str]) -> None:
        self._seconds = {p: dict.fromkeys(PPEStatus, 0.0) for p in ppe_types}
        self._last_t: float | None = None

    def update(self, people: Sequence[StablePerson], t: float) -> None:
        elapsed = 0.0 if self._last_t is None else min(t - self._last_t, MAX_FRAME_GAP_S)
        self._last_t = t
        for person in people:
            for ppe_type, seconds in self._seconds.items():
                state = person.ppe.get(ppe_type)
                unknown = state is None or state.stale
                seconds[PPEStatus.UNKNOWN if unknown else state.status] += elapsed

    def totals_ms(self) -> dict[str, dict[str, int]]:
        return {
            ppe_type: {f"{status.value}Ms": round(s * 1000) for status, s in seconds.items()}
            for ppe_type, seconds in self._seconds.items()
        }
