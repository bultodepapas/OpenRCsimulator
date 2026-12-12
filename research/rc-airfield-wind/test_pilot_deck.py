import csv
from collections import Counter
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from pilot_deck import CONDITIONS, fly, prepare


class PilotDeckTests(unittest.TestCase):
    def test_order_and_wind_at_both_ends(self):
        with TemporaryDirectory() as scratch:
            pairs = Counter()
            by_position = Counter()
            for participant in range(8):
                directory = Path(scratch) / str(participant)
                prepare(directory, participant, 3000 + participant)
                with (directory / "operator-key.csv").open(newline="") as key:
                    rows = list(csv.DictReader(key))
                with (directory / "pilot-ratings.csv").open(newline="") as ratings:
                    self.assertNotIn("condition", next(csv.reader(ratings)))
                for start in (0, 6):
                    block = rows[start:start + 4]
                    direction = block[0]["direction"]
                    self.assertEqual([row["direction"] for row in block], [direction] * 4)
                    names = [row["condition"] for row in block]
                    self.assertCountEqual(names, CONDITIONS)
                    pairs.update((direction, a, b) for a, b in zip(names, names[1:]))
                    by_position.update((direction, i, name) for i, name in enumerate(names))
                    retry, transfer = rows[start + 4:start + 6]
                    original = next(row for row in block if row["condition"] == retry["condition"])
                    self.assertEqual(original["weather_sha256"], retry["weather_sha256"])
                    self.assertNotEqual(transfer["weather_sha256"], retry["weather_sha256"])
                    self.assertEqual(transfer["direction"], retry["direction"])
                    self.assertEqual(transfer["condition"], retry["condition"])
                    if retry["condition"] == "traveling band":
                        def origin(row):
                            cfg = json.loads((directory / f"trial-{int(row['trial']):02}.json").read_text())
                            return cfg["spatial_wind"]["traveling_band"]["origin_normal_m"]
                        self.assertGreaterEqual(abs(origin(transfer) - origin(retry)), 24.0)
                self.assertNotEqual(rows[0]["direction"], rows[6]["direction"])
                self.assertNotEqual(rows[0]["seed"], rows[6]["seed"])
                for row in rows:
                    raw = json.loads((directory / f"trial-{int(row['trial']):02}.json").read_text())["spatial_wind"]
                    self.assertEqual(raw["identity"]["seed_u32"], int(row["seed"]))
                    self.assertEqual("traveling_band" in raw, row["condition"] == "traveling band")
                    self.assertEqual(bool(raw["gusts"]["events"]), row["condition"] == "turbulent gusts")
                    if row["condition"] == "no wind":
                        self.assertEqual(raw["profile"]["free_air_wind_ned_mps"], [0.0] * 3)
                        self.assertEqual(raw["profile"]["reference_speed_mps"], 0.0)
                        self.assertEqual(raw["turbulence"]["rms_mps"], 0.0)
            self.assertEqual(len(pairs), 2 * 4 * 3)
            self.assertEqual(set(pairs.values()), {2})
            self.assertEqual(len(by_position), 2 * 4 * 4)
            self.assertEqual(set(by_position.values()), {2})

    def test_recording_and_weather_identity(self):
        with TemporaryDirectory() as scratch:
            directory = Path(scratch) / "pilot"
            prepare(directory, 0, 377)
            with self.assertRaises(FileExistsError):
                prepare(directory, 0, 377)
            with patch("pilot_deck.subprocess.run") as runner:
                runner.return_value.returncode = 0
                self.assertEqual(fly(directory, 1, Path("/sample/godot")), 0)
                args = runner.call_args.args[0]
                self.assertIn("--approach=east", args)
                self.assertIn("--flight-log=" + str(directory / "trial-01.orfl"), args)
                self.assertIn("--weather-file=" + str(directory / "trial-01.json"), args)
                (directory / "trial-01.orfl").touch()
                with self.assertRaises(FileExistsError):
                    fly(directory, 1, Path("/sample/godot"))
                (directory / "trial-02.json").write_text("{}")
                with self.assertRaises(ValueError):
                    fly(directory, 2, Path("/sample/godot"))
                self.assertEqual(runner.call_count, 1)


if __name__ == "__main__":
    unittest.main()
