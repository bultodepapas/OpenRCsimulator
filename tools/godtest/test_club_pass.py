import hashlib
import json
from pathlib import Path
import tempfile
import unittest

import catalog
import godtest
from club_evidence import CUTS, LEGS, SHOTS, club_problem


class ClubTests(unittest.TestCase):
    def test_manifest(self):
        def scenario(*args):
            return godtest.plan(godtest.parser().parse_args(["run", "stik-club", *args]))[0]

        self.assertEqual(scenario()["views"], "club")
        self.assertIs(scenario()["captures"], False)
        self.assertEqual(scenario("--no-captures"), scenario())
        self.assertEqual(scenario("--captures"), dict(scenario(), captures=True))
        for options in (("--camera", "fpv"), ("--headless",), ("--phase", "loading")):
            with self.subTest(options=options), self.assertRaisesRegex(ValueError, "--captures"):
                scenario("--captures", *options)
        with self.assertRaises(ValueError):
            catalog.scenario("stik-club", {"captures": 1})
        self.assertEqual(scenario("--phase", "club_pass"), scenario())
        for phase in ("startup", "selection", "loading"):
            self.assertNotIn("club_pass", scenario("--phase", phase)["phases"])
        for view in ("fpv", "pilot", "chase", "flyby", "orbit", "closeup"):
            case = scenario("--camera", view)
            self.assertEqual(case["camera"], view)
            self.assertNotIn("views", case)
            self.assertNotIn("captures", case)
        for flag, value in (("--weather", "gusty"), ("--start", "airborne"), ("--vehicle", catalog.JET),
                            ("--landscape", "green_paradise"), ("--cycles", "2"), ("--entry", "isolated")):
            with self.subTest(flag=flag), self.assertRaises(ValueError):
                scenario(flag, value)
        with self.assertRaises(ValueError):
            catalog.scenario("smoke", {"views": "club"})

    def test_capture_switch_for_campaign_and_saved_manifests(self):
        def plan(*args):
            return godtest.plan(godtest.parser().parse_args(args))

        club, car = plan("campaign", "stik-club", "bisonte-ramp", "--captures")
        self.assertTrue(catalog.club_captures(club))
        self.assertNotIn("captures", car)
        with self.assertRaisesRegex(ValueError, "--captures"):
            plan("run", "smoke", "--captures")
        path = self.directory / "manifest.json"
        args = ("run", "stik-club", "--manifest", str(path))
        for saved in (True, False, None):
            if saved is None:
                del club["captures"]
            else:
                club["captures"] = saved
            path.write_text(json.dumps(club))
            self.assertIs(catalog.club_captures(plan(*args)[0]), saved is not False)
            self.assertFalse(catalog.club_captures(plan(*args, "--no-captures")[0]))
            self.assertTrue(catalog.club_captures(plan(*args, "--captures")[0]))
            self.assertNotIn("captures", plan(*args, "--camera", "fpv")[0])

    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.directory = Path(work.name)
        self.manifest = catalog.scenario("stik-club", {"headless": True})
        self.gates = [dict(leg=leg, tick=tick, east_m=east, north_m=north, agl_m=38) for leg, tick, east, north in
                      zip(LEGS, [2200, 2500, 5200, 7400, 7880, 8240, 9680], [74, 110, 150, 32, 0, -24, -114],
                          [37, 38, -79, 0, 2, 0, 0])]
        self.club = dict(leg="complete", gates=self.gates, profile="experimental-god-stik-club-v1",
                         support_tick=0, separation_tick=1400, max_range_m=200, stable_ticks=1440, turn_rad=3.14)
        self.phase = dict(name="club_pass", start_tick=0, end_tick=9700, status="complete",
                          pilot=dict(done=True, failed=False, club=self.club))

        # Piecewise path sampled at 12 Hz, with an eastward apex midway through the right turn.
        nodes = [(0, 15, -47, 0), (1400, 15, -5, 0)]
        nodes += [(g["tick"], g["north_m"] - 22, g["east_m"], g["agl_m"]) for g in self.gates]
        nodes.insert(4, (4200, -56, 192, 38))
        self.csv = self.directory / "trajectory.csv"
        with self.csv.open("w") as out:
            print("phase,cycle,tick,north_m,east_m,down_m,paused,crashed", file=out)
            for a, b in zip(nodes, nodes[1:]):
                for t in range(a[0], b[0], 20):
                    n, e, h = [x + (y - x) * (t - a[0]) / (b[0] - a[0]) for x, y in zip(a[1:], b[1:])]
                    print(f"club_pass,0,{t},{n},{e},{-h},0,0", file=out)

    def problem(self):
        return club_problem(self.directory, self.manifest, [self.phase], [])

    def test_route(self):
        self.assertIsNone(self.problem())
        for target, key, value in ((self.club, "turn_rad", -3.14), (self.club, "max_range_m", 221),
                                   (self.club, "separation_tick", 0), (self.gates[4], "north_m", 3.6),
                                   (self.gates[4], "agl_m", 29.9), (self.gates[4], "tick", 7396),
                                   (self.gates[4], "east_m", float("nan")), (self.club, "stable_ticks", 1)):
            with self.subTest(key=key):
                old = target[key]
                target[key] = value
                self.assertTrue(self.problem())
                target[key] = old

    def test_independent_path(self):
        rows = self.csv.read_text().splitlines()
        for changes in (rows[:-30], rows[:60] + rows[80:], rows[:70] + rows[69:]):
            self.csv.write_text("\n".join(changes))
            self.assertIn("trajectory", self.problem())
        self.csv.write_text("\n".join(rows))
        self.gates[4]["north_m"] = -2
        self.assertIn("overhead", self.problem())

    def test_automatic_cameras_without_images(self):
        self.manifest["headless"] = False
        self.assertTrue(self.problem())
        views = dict(cuts=CUTS, samples=[], captures=False, visual="not_collected")
        self.phase["club_views"] = views
        self.assertIsNone(self.problem())
        for changes in (dict(cuts=CUTS[:-1]), dict(samples=[{}]), dict(captures=True), dict(visual="review_required")):
            self.phase["club_views"] = dict(views, **changes)
            self.assertTrue(self.problem())
        self.phase["club_views"] = views
        (self.directory / "club-left.jpg").touch()
        self.assertTrue(self.problem())

    def test_shots(self):
        self.manifest.update(headless=False, captures=True)
        self.assertTrue(self.problem())
        shots = []
        for label, view in SHOTS.items():
            path = self.directory / f"club-{label}.jpg"
            header = bytes.fromhex("ffd8 ffc0 0008 08 0438 0780 00")
            path.write_bytes(header + label.encode() + bytes.fromhex("ffd9"))
            tick = [1440, 2700, 5400, 7100, 7460, 7870, 8160, 8800, 9050, 9590][len(shots)]
            shots.append(dict(shot=label, fixed_look=label in ("club", "left", "center", "right"), view=view, tick=tick,
                              frame=len(shots), camera_pose=[0] * 9, width=1920, height=1080, fov_deg=50, in_frame=True,
                              x={"left": .2, "right": .8}.get(label, .5), y=.5, file=path.name,
                              sha256=hashlib.sha256(path.read_bytes()).hexdigest()))
        self.phase["club_views"] = dict(samples=shots, detail_ticks=480)
        self.assertTrue(self.problem())
        del self.manifest["captures"]  # Legacy manifests and receipts still require images.
        self.assertIsNone(self.problem())
        self.manifest["captures"] = True
        self.phase["club_views"].update(captures=True, cuts=CUTS, visual="review_required")
        self.assertIsNone(self.problem())
        self.phase.update(start_usec=100, end_usec=1000)
        for shot in shots:
            shot["capture"] = dict(method="rd_worker", start_usec=200, submit_usec=1, ready_usec=300,
                                   worker_start_usec=400, encode_usec=20, store_usec=2,
                                   bytes=(self.directory / shot["file"]).stat().st_size)
        self.assertIsNone(self.problem())
        timing = shots[0]["capture"]
        for key, bad in (("store_usec", 600), ("bytes", 4), ("ready_usec", 200), ("encode_usec", True),
                         ("worker_start_usec", 250), ("method", "unknown"), ("submit_usec", -1)):
            with self.subTest(key=key):
                shots[0]["capture"] = dict(timing, **{key: bad})
                self.assertIn("invalid capture timing", self.problem())
        del shots[0]["capture"]
        self.assertIn("invalid capture timing", self.problem())
        shots[0]["capture"] = dict(timing, method="image_worker", submit_usec=110, fallback="no_device")
        self.assertIsNone(self.problem())
        for key, bad in (("frame", 1), ("camera_pose", [1]*9), ("width", 320), ("tick", 7300)):
            old = shots[4][key]
            shots[4][key] = bad
            self.assertTrue(self.problem())
            shots[4][key] = old
        shots[4]["x"] = .85
        self.assertTrue(self.problem())
        shots[4]["x"] = .2
        (self.directory / "club-detail.jpg").unlink()
        self.assertTrue(self.problem())
