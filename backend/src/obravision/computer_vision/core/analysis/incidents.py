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
    ppe_types: tuple[str, ...]
    started: float
    at: float
    confidence: float


@dataclass(slots=True)
class _Absence:
    started: float
    last_seen: float
    confidence: float


@dataclass(slots=True)
class _Incident:
    incident_id: str
    ppe_types: set[str]
    started: float
    last_seen: float
    confidence: float


# Helmet and vest rarely reach the minimum in the same frame.
SECOND_ITEM_WAIT_S = 1.0


class IncidentMonitor:
    """Turns sustained PPE absence into one incident per person, across short interruptions."""

    def __init__(self, config: IncidentConfig, ppe_types: Sequence[str]) -> None:
        self._config = config
        self._ppe_types = tuple(ppe_types)
        self._absences: dict[tuple[int, str], _Absence] = {}
        self._open: dict[int, _Incident] = {}

    @property
    def open_count(self) -> int:
        return len(self._open)

    def update(self, result: FrameResult, t: float) -> list[IncidentEvent]:
        events = []
        confidences = self._absence_confidences(result)
        for person in result.stable or ():
            absences = self._update_absences(person, confidences, t)
            incident = self._open.get(person.track_id)
            if incident is None:
                if (types := self._sustained(absences, t)) is None:
                    continue
                started = min(absences[p].started for p in types)
                incident = _Incident(uuid.uuid4().hex, set(types), started, t, 0.0)
                self._open[person.track_id] = incident
                detected = True
            else:
                detected = False
                incident.ppe_types |= {
                    p for p, a in absences.items() if t - a.started >= self._config.min_duration_s
                }
            for ppe_type in absences.keys() & incident.ppe_types:
                incident.last_seen = t
                incident.confidence = max(incident.confidence, absences[ppe_type].confidence)
            if detected:
                events.append(self._event(IncidentEventType.DETECTED, person.track_id, incident, t))
        # An open incident waits: the absence may come back, often because of a wrong detection.
        for track_id in [k for k, i in self._open.items() if t - i.last_seen > self._config.close_after_s]:
            events.append(self._end(track_id))
        for key in [k for k, a in self._absences.items() if t - a.last_seen > self._config.close_after_s]:
            del self._absences[key]
        return events

    def finish(self) -> list[IncidentEvent]:
        return [self._end(track_id) for track_id in list(self._open)]

    def _update_absences(
        self, person: StablePerson, confidences: dict[tuple[int, str], float], t: float
    ) -> dict[str, _Absence]:
        """What the person is missing right now."""
        current = {}
        for ppe_type in self._ppe_types:
            state = person.ppe.get(ppe_type)
            key = (person.track_id, ppe_type)
            if state is None or state.status is PPEStatus.UNKNOWN or state.stale:
                continue
            if state.status is PPEStatus.PRESENT:
                self._absences.pop(key, None)
                continue
            absence = self._absences.setdefault(key, _Absence(state.since, t, 0.0))
            absence.started, absence.last_seen = state.since, t
            absence.confidence = max(absence.confidence, confidences.get(key, 0.0))
            current[ppe_type] = absence
        return current

    def _sustained(self, absences: dict[str, _Absence], t: float) -> list[str] | None:
        """None until there is an incident. Waits for a second item that went missing a moment later."""
        ages = {p: t - a.started for p, a in absences.items()}
        sustained = [p for p, age in ages.items() if age >= self._config.min_duration_s]
        if not sustained:
            return None
        waiting = len(sustained) < len(ages) and max(ages.values()) < self._config.min_duration_s + SECOND_ITEM_WAIT_S
        return None if waiting else sustained

    def _end(self, track_id: int) -> IncidentEvent:
        incident = self._open.pop(track_id)
        return self._event(IncidentEventType.ENDED, track_id, incident, incident.last_seen)

    def _event(self, kind: IncidentEventType, track_id: int, incident: _Incident, at: float) -> IncidentEvent:
        types = tuple(p for p in self._ppe_types if p in incident.ppe_types)
        return IncidentEvent(
            kind, incident.incident_id, track_id, types, incident.started, at, incident.confidence
        )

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
