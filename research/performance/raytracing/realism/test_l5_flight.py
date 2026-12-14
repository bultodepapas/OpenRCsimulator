"""History and receiver guards for the offline transport replay."""
import unittest
from unittest.mock import patch
from copy import deepcopy

from l5_flight import analyze, compare


def frame(tick):
    cards = []
    contacts = []
    for i in range(8):
        sign = (-1) ** i
        contacts.append([0] * 8 if i < 4 else [0, sign * .05, 0, .4, 0, sign, 0, 3])
        cards.append([.6, .5, .14, 128, .5, .45, .2 if tick else 0, .1, .2,
                      .15 if tick else .2, .16, .17, .05, .55, .1, .4])
    return dict(tick=tick, epoch=1, sun=[0, 1, 0], guard=True, instances=20, reflection_only=1,
                generation=tick + 1, age=tick, resident=512, updates=128, invalidated=tick,
                pilot=[0, 1, 0], plane=[0, 0, 0], cards=cards, contacts=contacts)


class TransportTests(unittest.TestCase):
    def setUp(self):
        self.data = dict(matched=5, volume=[frame(0), frame(4)])

    def test_weighted_hit_coverage(self):
        report = analyze(self.data, True)
        self.assertEqual(report["updates"], 256)
        down = report["cards"]["aircraft_down_1m"]
        self.assertAlmostEqual(down["unresolved_hit_fraction"], .1)
        self.assertAlmostEqual(down["prior_fraction"], .2 / .9)

    def test_history(self):
        for change in (dict(generation=1), dict(epoch=2, sun=[1, 0, 0]), dict(sun=[1, 0, 0]),
                       dict(age=120), dict(updates=129), dict(guard=False), dict(reflection_only=0)):
            data = deepcopy(self.data)
            data["volume"][1].update(change)
            with self.subTest(change=change), self.assertRaises(ValueError):
                analyze(data, True)

    def test_measurements(self):
        for kind, index, value in (("cards", 0, float("nan")), ("cards", 1, .61), ("cards", 6, .1),
                                   ("contacts", 0, .2), ("contacts", 3, 0), ("contacts", 5, -1)):
            data = deepcopy(self.data)
            data["volume"][0][kind][4][index] = value
            with self.subTest(kind=kind, index=index), self.assertRaises(ValueError):
                analyze(data, True)

    def test_unresolved_contact(self):
        for i in (4, 6):
            self.data["volume"][0]["contacts"][i] = [0] * 8
            self.data["volume"][0]["cards"][i] = []
        report = analyze(self.data, True)
        self.assertEqual(report["cards"]["aircraft_up_2m"]["valid"], 1)
        self.assertEqual(report["cards"]["aircraft_down_2m"]["valid"], 2)

    def test_diagnosis_preserves_reference_failure(self):
        common = dict(samples=[], holds=[])
        arms = [common]
        for guarded, ground in ((False, False), (True, False), (True, True)):
            data = deepcopy(self.data)
            for row in data["volume"]:
                row.update(guard=guarded, ground_focus=ground, invalidated=int(guarded and row["tick"] > 0))
            arms.append({**common, **data})
        with patch("l5_flight.sha", return_value="tape"), patch("l5_flight.read_arm",
                side_effect=lambda i, source: ({}, arms[i], {})):
            self.assertTrue(compare(None, 0, 1, 2, 3)["comparison_valid"])
            card = arms[3]["volume"][0]["cards"][4]
            card[10] += .001
            with self.assertRaisesRegex(ValueError, "secondary"):
                compare(None, 0, 1, 2, 3)
            report = compare(None, 0, 1, 2, 3, diagnose=True)
            self.assertFalse(report["comparison_valid"])
            self.assertEqual(report["ground"]["secondary_drift"]["reference"]["count"], 1)
            card[1] += .001
            with self.assertRaisesRegex(ValueError, "primary"):
                compare(None, 0, 1, 2, 3, diagnose=True)
