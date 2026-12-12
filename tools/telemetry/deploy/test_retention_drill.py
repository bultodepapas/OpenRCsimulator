"""Disposable local checks. The real UTC-duration acceptance receipt comes from the guest timer."""
import json
from pathlib import Path
import sys
import tempfile
import time
import unittest

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parents[2] / "services" / "telemetry")]

import retention_drill as drill
from openrc_telemetry.cli import purge_margin_s


class DrillTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.run_dir = self.base / "test"
        self.at = 1_000_000
        drill.arm(self.base, "test", self.now)

    def now(self):
        return self.at

    def tick(self, **options):
        return drill.tick(self.base, "test", now=self.now, **options)

    def receipt(self):
        return json.loads((self.run_dir / "receipt.json").read_text())

    def test_simulated_scheduler_observes_both_sides_and_cleans(self):
        self.assertEqual(self.tick(start=lambda path, now: int(now())), "waiting")
        with self.assertRaises(FileExistsError):
            drill.arm(self.base, "test", self.now)
        self.at += drill.RAW_TTL - 361
        self.assertEqual(self.tick(probe=lambda *_: self.fail("early probe")), "waiting")
        self.at += 1
        (self.run_dir / "raw.sqlite").write_bytes(b"synthetic store")
        self.assertEqual(self.tick(probe=lambda path, now: int(now())), "erased")
        self.at += 359
        self.assertEqual(self.tick(absent=lambda *_: self.fail("early pass")), "erased")
        self.at += 1
        self.assertEqual(self.tick(absent=lambda *_: True), "pass")
        self.assertEqual(self.tick(), "pass")
        self.assertEqual(set(p.name for p in self.run_dir.iterdir()), {".lock", "receipt.json"})
        self.assertEqual(self.receipt()["checked_at"] - self.receipt()["received_at"], drill.RAW_TTL)

    def test_missed_window_fails_without_backdating(self):
        self.tick(start=lambda path, now: int(now()))
        self.at += drill.RAW_TTL + 3
        self.assertEqual(self.tick(probe=lambda *_: self.fail("late probe")), "fail")
        self.assertEqual(self.receipt()["check"], "missed_deadline")

    def test_crash_during_probe_cannot_certify_erasure(self):
        drill.save(self.run_dir, "state.json", {"phase": "probing", "received_at": self.at})
        (self.run_dir / "raw.sqlite").write_bytes(b"synthetic store")
        self.assertEqual(self.tick(), "fail")
        self.assertEqual(self.receipt()["check"], "interrupted")
        self.assertFalse((self.run_dir / "raw.sqlite").exists())

    def test_partial_arm_and_interrupted_cleanup_recover(self):
        (self.run_dir / "state.json").unlink()
        self.assertEqual(self.tick(), "fail")
        (self.run_dir / "raw.sqlite-wal").touch()
        self.assertEqual(self.tick(), "fail")
        self.assertFalse((self.run_dir / "raw.sqlite-wal").exists())

    def test_unexpected_file_or_symlink_prevents_cleanup(self):
        other = self.base / "preserve"
        other.write_text("keep")
        (self.run_dir / "raw.sqlite").symlink_to(other)
        with self.assertRaises(ValueError):
            self.tick()
        self.assertEqual(other.read_text(), "keep")
        with self.assertRaises(ValueError):
            drill.arm(self.base, "../unsafe")

    def test_real_receiver_restart_busy_reader_and_retry_on_accelerated_clock(self):
        # This schedules the production purge immediately. Only the guest run uses 48 real hours.
        received = int(time.time()) - drill.RAW_TTL + purge_margin_s(drill.Config()) - 2
        self.assertEqual(drill.seed(self.run_dir, lambda: received), received)
        self.assertTrue(drill.marker_present(self.run_dir))
        self.assertEqual(drill.rows(self.run_dir), (1, 1))
        self.assertLess(drill.exercise(self.run_dir, time.time), received + drill.RAW_TTL)
        self.assertTrue(drill.verified_absence(self.run_dir))


if __name__ == "__main__":
    unittest.main()
