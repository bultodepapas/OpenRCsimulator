"""Synthetic algebra and evidence-boundary tests. No flight data."""
import copy
import json
import math
import unittest

import compare as c


def encode(doc):
    return json.dumps(doc).encode()


def example():
    def q(value, u, unit="m/s"):
        return dict(value=value, u=u, unit=unit, kind="synthetic", source="invented test case")

    return dict(format="openrc-trainer-glides v1", evidence="synthetic",
                configuration="engineering-trainer-v1 / synthetic", receipt="unit test",
                runs=[dict(flight="A", group="day1", split="calibration",
                           tas=q(10.0, .1), density=q(1.225, .01, "kg/m3"),
                           ground_down=q(.4, .03), air_down=q(-.2, .04))])


class Comparison(unittest.TestCase):
    def test_quadrature(self):
        box = dict(id="block", mass=dict(value=3), position=dict(value=[1, 2, 3]),
                   size=dict(value=[2, 4, 6]))
        mass, cg, tensor, _ = c.integrate([box])
        self.assertEqual(mass, 3)
        for actual, expected in zip(cg, (1, 2, 3)):
            self.assertAlmostEqual(actual, expected)
        for actual, expected in zip(tensor, (13, 10, 5, 0, 0, 0)):
            self.assertAlmostEqual(actual, expected)

    def test_existing_reducers_and_axes(self):
        model = dict(mass_kg=.9, cg_le_m=[.08, .01, 0], inertia_kg_m2=[1, 2, 3, 0, 0, 0])
        scale = json.loads((c.VALIDATION / "weighing/example.synthetic.json").read_bytes())
        swing = json.loads((c.VALIDATION / "inertia/synthetic.json").read_bytes())
        with self.assertRaisesRegex(ValueError, "datum"):
            c.bench(model, encode(scale), None)
        with self.assertRaisesRegex(ValueError, "plank|qualification"):
            c.bench(model, None, encode(swing))
        scale.update(aircraft="glider_trainer", datum=c.DATUM)
        for exp in swing["experiments"]:
            del exp["plank"]
        result = c.bench(model, encode(scale), encode(swing))
        observed = result["weighing"]["results"]
        diff = result["weighing"]["model_minus_observation"]
        self.assertAlmostEqual(diff["cg_x"] + observed["cg_x"]["value"], -.08)
        self.assertAlmostEqual(diff["cg_y"] + observed["cg_y"]["value"], .01)
        for exp in result["swing"]["experiments"]:
            self.assertAlmostEqual(exp["model_minus_effective_kg_m2"] + exp["effective_cg_inertia"]["value"],
                                   {"Iyy": 2, "Izz": 3}[exp["axis"]])

    def test_vertical_air_and_uncertainty(self):
        doc, conditions = c.observations(encode(example()))
        self.assertEqual(conditions[0], (10, 1.225))
        predictions = [dict(ok=True, sink_m_s=.65 + .2*(v-10) + (d-1.225)) for v, d in conditions]
        c.compare_flights(doc, predictions)
        run = doc["runs"][0]
        self.assertAlmostEqual(run["observed_sink_m_s"], .6)
        self.assertAlmostEqual(run["model_minus_observation_m_s"], .05)
        self.assertAlmostEqual(run["input_u_m_s"], math.hypot(.03, .04, .02, .01))

    def test_failed_probe_preserved(self):
        doc, _ = c.observations(encode(example()))
        c.compare_flights(doc, [dict(ok=True, sink_m_s=.7)] * 4 + [dict(ok=False)])
        self.assertNotIn("input_u_m_s", doc["runs"][0])
        self.assertFalse(doc["runs"][0]["predictions"][-1]["ok"])

    def test_identity(self):
        first, other = example(), example()
        raw = c.TRAINER.read_bytes()
        c.check_configuration({"glides": encode(first)}, raw)
        for key, value in (("configuration", "other"), ("evidence", "measured")):
            with self.assertRaisesRegex(ValueError, "mixed"):
                c.check_configuration({"glides": encode(first), "swing": encode({**other, key: value})}, raw)

    def test_no_leakage_or_missing_wind(self):
        doc = example()
        for row in ({}, {"flight": "B", "split": "validation"}):
            run = doc["runs"][0]
            with self.assertRaisesRegex(ValueError, "repeated|leaks"):
                c.observations(encode({**doc, "runs": [run, {**run, **row}]}))
        with self.assertRaisesRegex(ValueError, "kind"):
            c.observations(encode({**doc, "evidence": "measured"}))
        for invalid in (None, math.nan, 0, -1):
            invalid_doc = copy.deepcopy(doc)
            invalid_doc["runs"][0]["air_down"]["u"] = invalid
            with self.assertRaises(ValueError):
                c.observations(encode(invalid_doc))
        del doc["runs"][0]["air_down"]
        with self.assertRaisesRegex(ValueError, "air_down"):
            c.observations(encode(doc))
