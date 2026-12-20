from __future__ import annotations

from collections import deque

from obravision.computer_vision.core.config import TemporalConfig
from obravision.computer_vision.core.contracts.types import FrameAssociation, PPEStatus, StablePerson, StablePPE


class _History:
    __slots__ = ("votes", "state", "since", "last_confirmed")

    def __init__(self, t: float) -> None:
        self.votes: deque[tuple[float, PPEStatus | None]] = deque()
        self.state = PPEStatus.UNKNOWN
        self.since = t
        self.last_confirmed = t

    def step(self, ppe_type: str, t: float, status: PPEStatus, cfg: TemporalConfig) -> StablePPE:
        self.votes.append((t, status if status is not PPEStatus.UNKNOWN else None))
        while self.votes and self.votes[0][0] < t - cfg.window_s:
            self.votes.popleft()

        decided = [s for _, s in self.votes if s is not None]
        n = len(decided)
        if n >= cfg.min_votes:
            present = sum(1 for s in decided if s is PPEStatus.PRESENT)
            lead, count = (
                (PPEStatus.PRESENT, present) if present >= n - present else (PPEStatus.ABSENT, n - present)
            )
            ratio = count / n
            # Hysteresis: switching state needs more support than keeping it.
            needed = cfg.stay_ratio if lead is self.state else cfg.enter_ratio
            if ratio >= needed:
                if lead is not self.state:
                    self.state, self.since = lead, t
                self.last_confirmed = t
                return StablePPE(ppe_type, self.state, self.since, ratio, n)

        if self.state is not PPEStatus.UNKNOWN and t - self.last_confirmed > cfg.hold_s:
            self.state, self.since = PPEStatus.UNKNOWN, t
        stale = self.state is not PPEStatus.UNKNOWN
        return StablePPE(ppe_type, self.state, self.since, 0.0, n, stale)


class PPEStabilizer:
    def __init__(self, config: TemporalConfig) -> None:
        self.config = config
        self._hist: dict[tuple[int, str], _History] = {}
        self._first_seen: dict[int, float] = {}
        self._last_seen: dict[int, float] = {}
        self._seen: dict[int, int] = {}

    def reset(self) -> None:
        self._hist.clear()
        self._first_seen.clear()
        self._last_seen.clear()
        self._seen.clear()

    def update(self, fa: FrameAssociation, t: float) -> tuple[StablePerson, ...]:
        out = []
        for person in fa.people:
            tid = person.track_id
            if tid is None:
                continue
            self._first_seen.setdefault(tid, t)
            self._last_seen[tid] = t
            self._seen[tid] = self._seen.get(tid, 0) + 1
            ppe = {}
            for ppe_type, obs in person.ppe.items():
                hist = self._hist.get((tid, ppe_type))
                if hist is None:
                    hist = self._hist[(tid, ppe_type)] = _History(t)
                ppe[ppe_type] = hist.step(ppe_type, t, obs.status, self.config)
            if self._seen[tid] >= self.config.min_seen_frames:
                out.append(StablePerson(tid, person.person.bbox, t, self._first_seen[tid], ppe))
        self._forget(t)
        return tuple(out)

    def _forget(self, t: float) -> None:
        gone = [tid for tid, last in self._last_seen.items() if t - last > self.config.forget_s]
        for tid in gone:
            del self._last_seen[tid]
            del self._first_seen[tid]
            del self._seen[tid]
            for key in [k for k in self._hist if k[0] == tid]:
                del self._hist[key]
