from __future__ import annotations

from collections.abc import Iterable
from dataclasses import dataclass, replace

from obravision.computer_vision.core.config import AssociationConfig, ConfigError
from obravision.computer_vision.core.contracts.types import (
    BBox,
    Detection,
    FrameAssociation,
    FrameDetections,
    PersonObservation,
    PPEObservation,
    PPEStatus,
    UnknownReason,
)


@dataclass(frozen=True, slots=True)
class PPESpec:
    ppe_type: str
    region: str
    positive: str | None
    negative: str | None
    paired: bool = False  # one missing item is enough for ABSENT


ALL_SPECS: tuple[PPESpec, ...] = (
    PPESpec("helmet", "head", "hardhat", "no-hardhat"),
    PPESpec("vest", "torso", "safety vest", "no-safety vest"),
    PPESpec("goggles", "head", "goggles", "no-goggles"),
    PPESpec("gloves", "hands", "gloves", "no-gloves", paired=True),
    PPESpec("shoes", "feet", "safety shoes", "no-safety shoes", paired=True),
    PPESpec("mask", "head", "mask", "no-mask"),
)


def specs_for(class_names: Iterable[str]) -> tuple[PPESpec, ...]:
    names = set(class_names)
    return tuple(
        replace(
            s,
            positive=s.positive if s.positive in names else None,
            negative=s.negative if s.negative in names else None,
        )
        for s in ALL_SPECS
    )


def region_box(person: BBox, span: Iterable[float], side_margin: float) -> BBox:
    y0, y1 = span
    w, h = person.width, person.height
    return BBox(
        person.x1 - side_margin * w,
        person.y1 + y0 * h,
        person.x2 + side_margin * w,
        person.y1 + y1 * h,
    )


def decide(
    spec: PPESpec,
    positive: list[Detection],
    negative: list[Detection],
    ambiguous: bool = False,
) -> PPEObservation:
    pc = max((d.confidence for d in positive), default=0.0)
    nc = max((d.confidence for d in negative), default=0.0)

    def obs(status: PPEStatus, conf: float = 0.0, reason: UnknownReason | None = None):
        return PPEObservation(spec.ppe_type, status, conf, reason, tuple(positive), tuple(negative))

    if positive and negative:
        if spec.paired:
            return obs(PPEStatus.ABSENT, nc)
        return obs(PPEStatus.UNKNOWN, max(pc, nc), UnknownReason.CONFLICT)
    if negative:
        return obs(PPEStatus.ABSENT, nc)
    if positive:
        return obs(PPEStatus.PRESENT, pc)
    if ambiguous:
        return obs(PPEStatus.UNKNOWN, reason=UnknownReason.AMBIGUOUS)
    if spec.positive is None or spec.negative is None:
        return obs(PPEStatus.UNKNOWN, reason=UnknownReason.NOT_DETECTABLE)
    return obs(PPEStatus.UNKNOWN, reason=UnknownReason.NO_EVIDENCE)


class PPEAssociator:
    def __init__(
        self,
        config: AssociationConfig,
        specs: Iterable[PPESpec] = ALL_SPECS,
        person_class: str = "person",
    ) -> None:
        self.config = config
        self.specs = tuple(specs)
        self.person_class = person_class
        defaults = AssociationConfig()
        self.regions = {**defaults.regions, **config.regions}
        self.regions_close = {**defaults.regions_close, **config.regions_close}
        if set(self.regions) != set(self.regions_close):
            raise ConfigError("regions and regions_close must define the same regions")
        for name in self.regions:
            for span in (self.regions[name], self.regions_close[name]):
                if len(span) != 2 or span[0] >= span[1]:
                    raise ConfigError(f"Invalid region {name!r}: {span}")
        if not 0 < config.aspect_close < config.aspect_full:
            raise ConfigError("Expected 0 < aspect_close < aspect_full")
        self._by_class: dict[str, tuple[PPESpec, bool]] = {}
        for spec in self.specs:
            if spec.region not in self.regions:
                raise ConfigError(f"PPE {spec.ppe_type!r} uses unknown region {spec.region!r}")
            if spec.positive:
                self._by_class[spec.positive] = (spec, True)
            if spec.negative:
                self._by_class[spec.negative] = (spec, False)

    def framing(self, person: BBox) -> float:
        if person.width <= 0:
            return 1.0
        cfg = self.config
        w = (person.height / person.width - cfg.aspect_close) / (cfg.aspect_full - cfg.aspect_close)
        return min(1.0, max(0.0, w))

    def spans_for(self, person: BBox) -> dict[str, tuple[float, float]]:
        w = self.framing(person)
        return {
            r: (
                w * self.regions[r][0] + (1 - w) * self.regions_close[r][0],
                w * self.regions[r][1] + (1 - w) * self.regions_close[r][1],
            )
            for r in self.regions
        }

    @property
    def ppe_types(self) -> tuple[str, ...]:
        return tuple(s.ppe_type for s in self.specs)

    def associate(self, fd: FrameDetections) -> FrameAssociation:
        cfg = self.config
        persons = [d for d in fd.detections if d.class_name == self.person_class]
        n = len(persons)
        pos: list[dict[str, list[Detection]]] = [{} for _ in range(n)]
        neg: list[dict[str, list[Detection]]] = [{} for _ in range(n)]
        amb: list[set[str]] = [set() for _ in range(n)]
        unassigned: list[Detection] = []
        ambiguous: list[Detection] = []

        boxes = [
            {r: region_box(p.bbox, span, cfg.side_margin) for r, span in self.spans_for(p.bbox).items()}
            for p in persons
        ]

        for d in fd.detections:
            entry = self._by_class.get(d.class_name)
            if entry is None:
                continue
            spec, is_positive = entry
            scores = sorted(
                ((d.bbox.overlap_ratio(boxes[i][spec.region]), i) for i in range(n)),
                reverse=True,
            )
            cands = [(s, i) for s, i in scores if s >= cfg.min_overlap]
            if not cands:
                unassigned.append(d)
                continue
            best = cands[0][0]
            close = [i for s, i in cands if best - s < cfg.ambiguity_margin]
            if len(close) > 1:
                ambiguous.append(d)
                for i in close:
                    amb[i].add(spec.ppe_type)
                continue
            target = pos if is_positive else neg
            target[cands[0][1]].setdefault(spec.ppe_type, []).append(d)

        people = tuple(
            PersonObservation(
                person=p,
                ppe={
                    s.ppe_type: decide(
                        s, pos[i].get(s.ppe_type, []), neg[i].get(s.ppe_type, []), s.ppe_type in amb[i]
                    )
                    for s in self.specs
                },
            )
            for i, p in enumerate(persons)
        )
        return FrameAssociation(
            frame_id=fd.frame_id,
            timestamp_utc=fd.timestamp_utc,
            people=people,
            unassigned=tuple(unassigned),
            ambiguous=tuple(ambiguous),
        )
