"""Offline course diagnostics never promote failed or corrupt observations."""
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

import course_evidence as evidence
from test_course_evidence import car, drone, evaluate_fixture, runway


class CourseDiagnosticsTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name)

    def _retained(self, fixture):
        # Reuse the exact fixture writer, retaining its arguments to corrupt
        # individual records or receipts *after* the fixture has been sealed.
        with mock.patch.object(evidence, "evaluate", side_effect=lambda *args: args):
            return evaluate_fixture(self.path, fixture)

    def _failure(self, result, code, verified):
        failure = result["first_failure"]
        self.assertEqual(result["summaries"], [])
        self.assertEqual(result["issues"], ["course evidence: " + failure["message"]])
        self.assertEqual(failure["code"], code)
        self.assertEqual(failure["file"], "course-evidence.jsonl")
        self.assertIs(failure["verified"], verified)
        self.assertEqual(failure["category"], "physical" if verified else "evidence")
        self.assertTrue(failure["next_step"])
        self.assertLess(len(json.dumps(failure, allow_nan=False)), 1200)
        return failure

    def test_first_car_damage_retains_only_the_first_observation(self):
        fixture = car()
        self.assertNotIn("first_failure", evaluate_fixture(self.path, fixture))
        fixture[-1][9]["damage"]["suspension_damage"] = .25
        fixture[-1][16]["wall_contact_count"] = 1
        failure = self._failure(evaluate_fixture(self.path, fixture), "course.car.damage", True)
        self.assertEqual((failure["phase_id"], failure["cycle"]), ("0-1-car_course", 0))
        self.assertEqual((failure["line"], failure["tick"]), (12, 10))
        self.assertEqual(failure["expected"]["suspension_damage"], 0)
        self.assertEqual(failure["observed"]["suspension_damage"], .25)

    def test_short_jump_explains_the_unreachable_settle_condition(self):
        fixture = car()
        for index in (242, 250, 258, 266):
            fixture[-1][index]["support"] = {"wheel_count": 4, "hull_count": 0, "airborne": False}
        failure = self._failure(evaluate_fixture(self.path, fixture), "course.car.jump", True)
        self.assertEqual(failure["expected"]["min_airborne_ticks"], 20)
        self.assertEqual(failure["observed"]["max_airborne_ticks"], 8)
        self.assertFalse(failure["observed"]["landed"])
        self.assertEqual((failure["line"], failure["tick"]), (503, 500))

    def test_runway_recontact_identifies_first_tick_after_confirmed_liftoff(self):
        fixture = runway()
        row = fixture[-1][249]
        row["support"] = {"wheel_count": 1, "airborne": False}
        row["contact_rows"] = [{"grounded": True, "position": row["position"], "normal_n": 1.}]
        failure = self._failure(evaluate_fixture(self.path, fixture), "course.runway.recontact", True)
        self.assertEqual((failure["line"], failure["tick"]), (252, 250))
        self.assertEqual(failure["observed"], {"wheel_count": 1, "clear_ticks": 129})

    def test_race_interruption_is_distinct_from_a_mismatched_gate(self):
        fixture = drone()
        rows = fixture[-1]
        index = next(i for i, row in enumerate(rows) if row.get("event", {}).get("type") == "race_gate")
        rows[index]["event"]["gate_id"] = "wrong"
        gate = self._failure(evaluate_fixture(self.path, fixture), "course.drone.gate_order", False)
        self.assertEqual((gate["line"], gate["tick"]), (index + 3, 723))
        rows[index]["event"]["gate_id"] = "g0"
        rows.insert(index, {"type": "event", "cycle": 0, "phase_index": 1,
                            "tick": 723, "event": {"type": "impact"}})
        event = self._failure(evaluate_fixture(self.path, fixture), "course.drone.interrupted", True)
        self.assertEqual(event["observed"]["event"], "impact")
        self.assertEqual((event["line"], event["tick"]), (index + 3, 723))

    def test_late_corruption_overrides_earlier_plausible_damage(self):
        fixture = car()
        fixture[-1][0]["damage"]["body_damage"] = .2
        args = self._retained(fixture)
        args[2]["identity"]["course_evidence"]["sha256"] = "0" * 64
        digest = self._failure(evidence.evaluate(*args), "course.digest", False)
        self.assertIsNone(digest["line"])
        self.assertIsNone(digest["tick"])
        target = self.path / evidence.FILENAME
        lines = target.read_bytes().splitlines(keepends=True)
        target.write_bytes(b"".join(lines[:-1]))
        self._failure(evidence.evaluate(*args), "course.truncated", False)
        for raw in (b"{", b"\xff", b"[" * 4000, b"NaN"):
            with self.subTest(prefix=raw[:4]):
                lines[5] = raw + b"\n"
                target.write_bytes(b"".join(lines))
                failure = self._failure(evidence.evaluate(*args), "course.invalid_json", False)
                self.assertEqual(failure["line"], 6)
                self.assertEqual(failure["last_sample_tick"], 3)
                self.assertIsNone(failure["tick"])
                self.assertNotIn("observed", failure)

    def test_invalid_tick_does_not_replace_last_good_sample(self):
        for invalid in (4, True, 10**800):
            with self.subTest(tick=invalid):
                fixture = car()
                fixture[-1][2]["tick"] = invalid
                failure = self._failure(evaluate_fixture(self.path, fixture), "course.tick_sequence", False)
                self.assertEqual(failure["last_sample_tick"], 2)
                self.assertEqual(failure["tick"], 4 if invalid == 4 else None)
                self.assertEqual(failure["line"], 5)

    def test_oversized_record_read_stops_at_one_byte_past_limit(self):
        args = self._retained(car())
        stream = io.BytesIO(b"X" * (evidence.MAX_LINE_BYTES * 2))
        with mock.patch.object(Path, "open", return_value=stream), mock.patch.object(stream, "close", return_value=None):
            failure = self._failure(evidence.evaluate(*args), "course.line_limit", False)
            self.assertEqual(stream.tell(), evidence.MAX_LINE_BYTES + 1)
        self.assertEqual(failure["line"], 1)
        self.assertIsNone(failure["phase_id"])

    def test_absent_and_unsealed_artifacts_have_no_invented_location(self):
        args = self._retained(car())
        args[2]["identity"]["course_evidence"]["complete"] = False
        missing = self._failure(evidence.evaluate(*args), "course.receipt", False)
        self.assertIsNone(missing["line"])
        (self.path / evidence.FILENAME).unlink()
        absent = self._failure(evidence.evaluate(*args), "course.file", False)
        self.assertIsNone(absent["tick"])
