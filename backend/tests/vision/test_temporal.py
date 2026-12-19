import unittest
from datetime import datetime, timezone

from obravision.computer_vision.core.config import TemporalConfig
from obravision.computer_vision.core.contracts.types import (BBox, Detection, FrameAssociation, PersonObservation,
                                   PPEObservation, PPEStatus)
from obravision.computer_vision.core.analysis.temporal import PPEStabilizer

P, A, U = PPEStatus.PRESENT, PPEStatus.ABSENT, PPEStatus.UNKNOWN
FPS = 30


def fa(status, tid=1):
    person = Detection(0, "person", 0.9, BBox(0, 0, 10, 30), tid)
    return FrameAssociation(1, datetime.now(timezone.utc),
                            (PersonObservation(person, {"helmet": PPEObservation("helmet", status)}),))


class StabilizerTest(unittest.TestCase):
    def setUp(self):
        self.s = PPEStabilizer(TemporalConfig(min_seen_frames=1))
        self.t = 0.0

    def feed(self, statuses, tid=1):
        out = None
        for st in statuses:
            self.t += 1 / FPS
            out = self.s.update(fa(st, tid), self.t)
        return out

    def helmet(self, out):
        return out[0].ppe["helmet"]

    def test_starts_unknown_and_confirms(self):
        out = self.feed([A] * 3)
        self.assertEqual(self.helmet(out).status, U)
        out = self.feed([A] * 5)
        self.assertEqual(self.helmet(out).status, A)

    def test_noise_does_not_flip(self):
        self.feed([A] * 30)
        changes, last = 0, A
        for i in range(90):
            out = self.feed([P if i % 4 == 0 else (U if i % 4 == 1 else A)])
            st = self.helmet(out).status
            changes += st is not last
            last = st
        self.assertEqual((changes, last), (0, A))

    def test_sustained_change_switches(self):
        self.feed([A] * 30)
        out = self.feed([P] * 30)
        self.assertEqual(self.helmet(out).status, P)
        self.assertAlmostEqual(self.helmet(out).since, self.t, delta=1.0)

    def test_hold_then_unknown(self):
        self.feed([P] * 30)
        out = self.feed([U] * FPS)
        self.assertEqual((self.helmet(out).status, self.helmet(out).stale), (P, True))
        out = self.feed([U] * (3 * FPS))
        self.assertEqual((self.helmet(out).status, self.helmet(out).stale), (U, False))

    def test_unknown_never_becomes_present(self):
        out = self.feed([U] * 100)
        self.assertEqual(self.helmet(out).status, U)

    def test_people_without_id_are_skipped_and_forgotten(self):
        self.assertEqual(self.s.update(fa(A, tid=None), 0.1), ())
        self.feed([A] * 30, tid=1)
        self.feed([A] * (6 * FPS), tid=2)
        self.assertNotIn(1, self.s._last_seen)
        out = self.feed([P] * 2, tid=1)
        self.assertEqual(self.helmet(out).status, U)

    def test_ghost_ids_hidden_until_seen_enough(self):
        s = PPEStabilizer(TemporalConfig(min_seen_frames=10))
        outs = [s.update(fa(A, tid=9), i / FPS) for i in range(1, 11)]
        self.assertTrue(all(o == () for o in outs[:9]))
        self.assertEqual(outs[9][0].track_id, 9)
