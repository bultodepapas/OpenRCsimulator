"""Run with python3 -B research/performance/test_home_switch.py."""
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).with_name("home_switch.py").resolve()
SPEC = importlib.util.spec_from_file_location("home_switch", SCRIPT)
home = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(home)


class HomeSwitchTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.stock = home.catalog()

    def test_current_stock_snapshot(self):
        expected = [
            ("jensen-das-ugly-stik-60", 5), ("stik-electric-6s", 5),
            ("gp-extra-300s-60", 2), ("extra-300-electric", 2), ("big-gasser-123", 10), ("mega-stick", 1),
            ("guaro3d-twin-porter", 3), ("p51d-mustang-120", 2),
            ("f4u-corsair-250", 13), ("sebart-avanti-s-a200-p100rx", 9),
            ("turbo-lumber-evolution", 6), ("moonrunner-x99", 2),
            ("xcell-60-research", 7), ("openrc-fpv5-x1", 4),
            ("rc-blimp-5m", 10), ("mt8-bisonte", 4), ("monster-car-2", 4),
        ]
        self.assertEqual([(v, len(s)) for v, s in self.stock.items()], expected)
        rows = home.schedule(self.stock, "stock")
        self.assertEqual(len(rows), 89)
        self.assertEqual(len({(r["vehicle"], r["skin"]) for r in rows}), 89)
        self.assertEqual([r["seq"] for r in rows], list(range(89)))
        self.assertEqual(sum(r["action"] == "paint" for r in rows), 72)

    def test_delivery_ids(self):
        self.assertEqual(self.stock["moonrunner-x99"], ["", "bolido"])
        self.assertNotIn("midnight", self.stock["f4u-corsair-250"])
        self.assertIn("nacar_abisal", self.stock["xcell-60-research"])
        self.assertEqual(self.stock["rc-blimp-5m"], [
            "tiburon-blanco", "historico", "cromo-carbono-azul", "open_horizon", "lucid_leviathan", "tidal_bloom", "lotus_leap", "glasswater_garden",
            "prism_flutter", "critical_mass"])
        self.assertEqual(self.stock["openrc-fpv5-x1"], ["", "apex_solar", "copperline", "prism_venom"])

    def test_repeated_gallery_try_on(self):
        rows = home.schedule(self.stock, "paint")
        self.assertEqual([row["action"] for row in rows],
                         ["setup", "paint", "paint", "paint"] + ["row", "paint", "paint", "paint"] * 2)
        for start in (0, 4, 8):
            initial, alternate, restored, repeated = rows[start:start + 4]
            vehicle = initial["vehicle"]
            self.assertEqual({row["vehicle"] for row in rows[start:start + 4]}, {vehicle})
            self.assertEqual(initial["skin"], self.stock[vehicle][0])
            self.assertEqual(restored["skin"], initial["skin"])
            self.assertIn(alternate["skin"], self.stock[vehicle][1:])
            self.assertEqual(repeated["skin"], alternate["skin"])

    def test_variant_cards_stay_off_carousel(self):
        rows = home.schedule(self.stock, "variants")
        lap = ["mega-stick" + suffix for suffix in (
            "-low-wing", "-forward-sweep", "-aft-sweep", "-glider", "-biplane", "")]
        self.assertEqual(rows, [
            dict(seq=i, action="variant" if i else "setup", vehicle=vehicle, skin="")
            for i, vehicle in enumerate(["mega-stick"] + lap * 2)])
        self.assertEqual(set(lap).intersection(self.stock), {"mega-stick"})
        self.assertEqual(home.replay(rows, 6, self.stock)["root_hits"], 7)
        with self.assertRaisesRegex(ValueError, "variant family"):
            home.catalog(variant_family="stik-electric-6s")

    def test_wrap_and_reversal(self):
        ids = list(self.stock)
        for suite in ("forward", "reverse", "turn"):
            rows = home.schedule(self.stock, suite)
            self.assertEqual(len(rows), 35)
            for before, after in zip(rows, rows[1:]):
                delta = 1 if after["action"] == "next" else -1
                expected = ids[(ids.index(before["vehicle"]) + delta) % len(ids)]
                self.assertEqual(after["vehicle"], expected)
                self.assertEqual(after["skin"], self.stock[expected][0])
            self.assertEqual(rows[-1]["vehicle"], ids[0])
        self.assertEqual(home.schedule(self.stock, "reverse")[1]["vehicle"], ids[-1])

    def test_settled_reuse(self):
        for suite, hits, guesses, useful in [
                ("pair", 3, 0, 0), ("four", 0, 0, 0), ("forward", 0, 33, 33),
                ("reverse", 0, 33, 33), ("turn", 2, 33, 31), ("jump", 8, 0, 0),
                ("stock", 0, 0, 0), ("paint", 6, 0, 0)]:
            with self.subTest(suite=suite):
                rows = home.schedule(self.stock, suite)
                stats = home.replay(rows, 3, self.stock)
                self.assertEqual(stats["root_hits"], hits)
                self.assertEqual(stats["root_misses"], len(rows) - 1 - hits)
                self.assertEqual(stats["arrow_guesses"], guesses)
                self.assertEqual(stats["correct_on_miss"], useful)
        self.assertEqual(home.replay(home.schedule(self.stock, "four"), 4, self.stock)["root_hits"], 5)

    def test_prediction_requires_exact_next_key(self):
        rows = home.schedule(self.stock, "forward")[:3]
        self.assertEqual(home.replay(rows, 3, self.stock)["correct_on_miss"], 1)
        rows[2]["skin"] = "jumper_t15"
        self.assertEqual(home.replay(rows, 3, self.stock)["correct_on_miss"], 0)
        rows[2].update(vehicle="mt8-bisonte", skin="")
        self.assertEqual(home.replay(rows, 3, self.stock)["correct_on_miss"], 0)

    def test_jump_reproducible_without_repeats(self):
        rows = home.schedule(self.stock, "jump")
        self.assertEqual(rows, home.schedule(self.stock, "jump"))
        self.assertEqual(len(rows), 35)
        for a, b in zip(rows, rows[1:]):
            self.assertNotEqual(a["vehicle"], b["vehicle"])
            self.assertEqual(b["action"], "row")

    def test_catalog_drift_is_rejected(self):
        with tempfile.TemporaryDirectory() as tmp:
            app = Path(tmp)
            for folder in ("aircraft_models", "aircraft_model_overlays"):
                shutil.copytree(home.APP / "data" / folder, app / "data" / folder)
            (app / "app_state").mkdir()
            name = "app_state/aircraft_catalog.gd"
            shutil.copyfile(home.APP / name, app / name)
            path = "data/vehicle_paints.json"
            data = json.loads((home.APP / path).read_text(encoding="utf-8"))
            skins = data["vehicles"]["jensen-das-ugly-stik-60"]["skins"]
            skins.append(skins[0])
            (app / path).write_text(json.dumps(data), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "Ambiguous"):
                home.catalog(app)

            shutil.copyfile(home.APP / path, app / path)
            manifest = app / "data" / "aircraft_models" / "f4u-corsair-250.json"
            model = json.loads(manifest.read_text(encoding="utf-8"))
            del model["liveries"][0]["label"]
            manifest.write_text(json.dumps(model), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "malformed livery card"):
                home.catalog(app)

    def test_bad_inputs(self):
        with self.assertRaises(ValueError):
            home.replay([], 3, self.stock)
        with self.assertRaises(ValueError):
            home.replay(home.schedule(self.stock, "pair"), 0, self.stock)
        with self.assertRaises(ValueError):
            home.schedule(self.stock, "unknown")

    def test_cli_from_another_directory(self):
        with tempfile.TemporaryDirectory() as tmp:
            def run(*args):
                return subprocess.check_output(
                    [sys.executable, "-B", str(SCRIPT), *args], cwd=tmp, text=True)
            summary = json.loads(run())
            self.assertEqual(summary["root_capacity"], 3)
            self.assertEqual(summary["looks"], 89)
            prefs = json.loads(run("--favorites"))
            self.assertEqual(len(prefs), 16)
            self.assertEqual(prefs["openrc-fpv5-x1"], "")
            self.assertEqual(prefs["f4u-corsair-250"], "")
            self.assertEqual(prefs["rc-blimp-5m"], "tiburon-blanco")
            rows = [json.loads(line) for line in run("--suite", "stock").splitlines()]
            self.assertEqual(rows, home.schedule(self.stock, "stock"))


if __name__ == "__main__":
    unittest.main()
