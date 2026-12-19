import unittest
from datetime import datetime, timezone

from obravision.computer_vision.core.analysis.association import ALL_SPECS, PPEAssociator, decide, specs_for
from obravision.computer_vision.core.config import AssociationConfig, ConfigError
from obravision.computer_vision.core.contracts.types import BBox, Detection, FrameDetections, PPEStatus, UnknownReason

IDS = {"person": 0, "hardhat": 1, "no-hardhat": 2, "safety vest": 3, "no-safety vest": 4,
       "no-mask": 5, "gloves": 6, "safety shoes": 7, "goggles": 11, "no-goggles": 12, "no-gloves": 13}


def det(name, x1, y1, x2, y2, conf=0.8, tid=None):
    return Detection(IDS[name], name, conf, BBox(x1, y1, x2, y2), tid)


def person(x, tid=None, y=100, w=100, h=300):
    return det("person", x, y, x + w, y + h, 0.9, tid)


def helmet(x, name="hardhat", conf=0.8, y=85):
    return det(name, x + 25, y, x + 75, y + 40, conf)


def vest(x, name="safety vest"):
    return det(name, x + 10, 170, x + 90, 280)


def frame(*dets):
    return FrameDetections(1, datetime.now(timezone.utc), tuple(dets))


class AssociationTest(unittest.TestCase):
    def setUp(self):
        self.a = PPEAssociator(AssociationConfig(), specs_for(IDS))

    def status(self, fa, idx, ppe):
        return fa.people[idx].ppe[ppe]

    def test_helmet_present(self):
        fa = self.a.associate(frame(person(100), helmet(100)))
        o = self.status(fa, 0, "helmet")
        self.assertEqual(o.status, PPEStatus.PRESENT)
        self.assertEqual(o.confidence, 0.8)

    def test_duplicate_absence_counts_once(self):
        fa = self.a.associate(frame(
            person(100), helmet(100, "no-hardhat", 0.7), helmet(102, "no-hardhat", 0.6)))
        self.assertEqual(len(fa.people), 1)
        o = self.status(fa, 0, "helmet")
        self.assertEqual(o.status, PPEStatus.ABSENT)
        self.assertEqual(len(o.negative), 2)
        self.assertEqual(o.confidence, 0.7)

    def test_no_cross_assignment_between_neighbors(self):
        fa = self.a.associate(frame(
            person(100, 1), person(260, 2), helmet(100), helmet(260, "no-hardhat"),
            vest(100, "no-safety vest"), vest(260)))
        p1, p2 = fa.people
        self.assertEqual(p1.ppe["helmet"].status, PPEStatus.PRESENT)
        self.assertEqual(p1.ppe["vest"].status, PPEStatus.ABSENT)
        self.assertEqual(p2.ppe["helmet"].status, PPEStatus.ABSENT)
        self.assertEqual(p2.ppe["vest"].status, PPEStatus.PRESENT)
        self.assertEqual(fa.ambiguous, ())

    def test_overlapping_people_are_ambiguous(self):
        fa = self.a.associate(frame(person(100), person(130), helmet(115)))
        self.assertEqual(len(fa.ambiguous), 1)
        for p in fa.people:
            o = p.ppe["helmet"]
            self.assertEqual((o.status, o.reason), (PPEStatus.UNKNOWN, UnknownReason.AMBIGUOUS))

    def test_conflict_is_unknown(self):
        fa = self.a.associate(frame(person(100), helmet(100), helmet(100, "no-hardhat", 0.5)))
        o = self.status(fa, 0, "helmet")
        self.assertEqual((o.status, o.reason), (PPEStatus.UNKNOWN, UnknownReason.CONFLICT))

    def test_no_evidence_is_not_compliance(self):
        fa = self.a.associate(frame(person(100)))
        o = self.status(fa, 0, "helmet")
        self.assertEqual((o.status, o.reason), (PPEStatus.UNKNOWN, UnknownReason.NO_EVIDENCE))

    def test_classes_without_counterpart(self):
        fa = self.a.associate(frame(person(100)))
        for ppe in ("shoes", "mask"):
            self.assertEqual(self.status(fa, 0, ppe).reason, UnknownReason.NOT_DETECTABLE)
        fa = self.a.associate(frame(person(100), helmet(100, "no-mask")))
        self.assertEqual(self.status(fa, 0, "mask").status, PPEStatus.ABSENT)

    def test_paired_gloves(self):
        fa = self.a.associate(frame(
            person(100), det("gloves", 90, 250, 110, 270), det("no-gloves", 190, 250, 210, 270)))
        self.assertEqual(self.status(fa, 0, "gloves").status, PPEStatus.ABSENT)

    def test_wrong_region_not_assigned(self):
        fa = self.a.associate(frame(person(100), det("safety vest", 110, 360, 190, 400)))
        self.assertEqual(self.status(fa, 0, "vest").status, PPEStatus.UNKNOWN)
        self.assertEqual(len(fa.unassigned), 1)

    def test_ppe_without_person(self):
        fa = self.a.associate(frame(helmet(500)))
        self.assertEqual((fa.people, len(fa.unassigned)), ((), 1))

    def test_helmet_above_box_still_counts(self):
        fa = self.a.associate(frame(person(100), helmet(100, y=70)))
        self.assertEqual(self.status(fa, 0, "helmet").status, PPEStatus.PRESENT)

    def test_track_id_kept(self):
        fa = self.a.associate(frame(person(100, tid=7)))
        self.assertEqual(fa.people[0].track_id, 7)

    def test_all_types_reported(self):
        fa = self.a.associate(frame(person(100)))
        self.assertEqual(set(fa.people[0].ppe), {s.ppe_type for s in ALL_SPECS})

    def test_partial_region_override_and_validation(self):
        a = PPEAssociator(AssociationConfig(regions={"head": [-0.2, 0.25]}))
        self.assertIn("torso", a.regions)
        with self.assertRaises(ConfigError):
            PPEAssociator(AssociationConfig(regions={"head": [0.5, 0.1]}))

    def test_decide_present_only(self):
        o = decide(ALL_SPECS[0], [det("hardhat", 0, 0, 1, 1, 0.9)], [])
        self.assertEqual((o.status, o.reason), (PPEStatus.PRESENT, None))

    def test_close_up_framing(self):
        p = det("person", 400, 100, 800, 470)
        h = 370
        rel = lambda a, b, x1=450, x2=750, name="x": det(name, x1, 100 + a * h, x2, 100 + b * h)
        fa = self.a.associate(frame(
            p,
            rel(0.02, 0.60, name="no-hardhat"),
            rel(0.20, 0.35, 520, 680, name="no-goggles"),
            rel(0.42, 1.00, name="no-safety vest"),
            rel(0.66, 0.93, 500, 560, name="safety shoes"),
        ))
        ppe = fa.people[0].ppe
        self.assertEqual(ppe["helmet"].status, PPEStatus.ABSENT)
        self.assertEqual(ppe["goggles"].status, PPEStatus.ABSENT)
        self.assertEqual(ppe["vest"].status, PPEStatus.ABSENT)
        self.assertEqual(ppe["shoes"].status, PPEStatus.UNKNOWN)
        self.assertEqual([d.class_name for d in fa.unassigned], ["safety shoes"])

    def test_framing_interpolation(self):
        self.assertEqual(self.a.framing(BBox(0, 0, 100, 90)), 0.0)
        self.assertEqual(self.a.framing(BBox(0, 0, 100, 300)), 1.0)
        mid = self.a.spans_for(BBox(0, 0, 100, 160))["head"]
        self.assertAlmostEqual(mid[1], (0.30 + 0.70) / 2)


class RaisedHandTest(unittest.TestCase):
    def test_raised_hand_above_head_is_assigned_in_full_body(self):
        from datetime import datetime, timezone

        from obravision.computer_vision.core.analysis.association import PPEAssociator
        from obravision.computer_vision.core.config import AssociationConfig
        from obravision.computer_vision.core.contracts.types import BBox, Detection, FrameDetections, PPEStatus

        dets = (
            Detection(0, "person", 0.9, BBox(1000, 600, 2000, 3600), 1),
            Detection(13, "no-gloves", 0.5, BBox(910, 180, 1110, 450)),
        )
        fa = PPEAssociator(AssociationConfig()).associate(
            FrameDetections(1, datetime.now(timezone.utc), dets))
        self.assertEqual(fa.unassigned, ())
        self.assertIs(fa.people[0].ppe["gloves"].status, PPEStatus.ABSENT)
