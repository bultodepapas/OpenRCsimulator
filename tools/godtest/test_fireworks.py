import hashlib
import json
from pathlib import Path
import tempfile
import unittest

import brief
import catalog
import firework_evidence
import godtest


def plan(*options):
    return godtest.plan(godtest.parser().parse_args(options))


def release(kind):
    return dict(kind=kind, slot=0, launch_s=1, launch_tick=240, launch_m=[0, 19.66, 0], velocity_mps=[0, 0, -10],
                impact_s=3, impact_tick=720, impact_m=[0, .04, -20], surface="ground", surface_y_m=0,
                cleared_tick=1392, voice_freed=True, trail=60, confetti=128,
                cue="whistle.wav" if kind == "bomb" else "whoosh.wav", pop="pop.wav")


class FireworkTests(unittest.TestCase):
    def test_cli(self):
        case, = plan("run", "corsair-fireworks")
        self.assertEqual((case["aircraft"], case["fireworks"], case["salvo"], case["captures"]),
                         (catalog.CORSAIR, "both", False, False))
        high, = plan("run", "corsair-fireworks", "--salvo", "--fireworks", "rockets",
                     "--firework-vfx", "high", "--captures")
        self.assertEqual(high, dict(case, salvo=True, fireworks="rockets", firework_vfx="high", captures=True))
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "manifest.json"
            path.write_text(json.dumps(high))
            muted, = plan("run", "corsair-fireworks", "--manifest", str(path), "--headless", "--no-captures")
            self.assertEqual(muted, dict(high, headless=True, captures=False))
        club, display, smoke = plan("campaign", "stik-club", "corsair-fireworks", "smoke", "--captures")
        self.assertTrue(club["captures"] and display["captures"])
        self.assertNotIn("captures", smoke)

    def test_all_airplanes_and_variants(self):
        planes = catalog.FAMILIES["plane"]
        self.assertIn("mega-stick-biplane", planes)
        self.assertIn("moonrunner-x99", planes)
        for aircraft in planes:
            with self.subTest(aircraft=aircraft):
                case, = plan("run", "corsair-fireworks", "--vehicle", aircraft, "--salvo", "--headless")
                self.assertEqual((case["aircraft"], case["start"]), (aircraft, "airborne"))
                self.assertEqual(catalog.firework_sequence(case), ["bomb"] * 2 + ["rocket"] * 4)
        self.assertEqual([c["aircraft"] for c in plan("fleet", "--dry-run")], catalog.AIRCRAFT)

    def test_hover_and_blimp_use_their_own_flight_and_receipt(self):
        for vehicle, route, maneuver in ((catalog.HELICOPTER, "helicopter-hover", "rotor_hover"),
                                         (catalog.AIRSHIP, "blimp-cruise", "airship_cruise")):
            with self.subTest(vehicle=vehicle), tempfile.TemporaryDirectory() as tmp:
                case, = plan("run", "corsair-fireworks", "--vehicle", vehicle, "--fireworks", "bombs", "--headless")
                self.assertEqual(case, dict(catalog.scenario(route), id=catalog.FIREWORKS, headless=True,
                                            fireworks="bombs", firework_vfx="standard", salvo=False, captures=False))
                selection = dict(aircraft=vehicle, start=case["start"], fireworks="bombs")
                runtime = dict(identity=dict(selection=selection))
                data = dict(launches=[dict(release("bomb"), size_factor=1)], photos=[], cleared=True,
                            loadout="bombs", salvo=False, vfx="standard")
                phase = dict(name=maneuver, status="complete", start_sim_s=0, end_sim_s=6,
                             start_tick=0, end_tick=1440, fireworks=data)
                self.assertEqual(firework_evidence.check(Path(tmp), case, case, runtime, [phase])["impacts"], 1)
                with self.assertRaises(ValueError):
                    firework_evidence.check(Path(tmp), case, case, runtime, [dict(phase, name="recover")])

    def test_rejected_requests(self):
        for options in (("--captures", "--headless"), ("--captures", "--firework-vfx", "reduced"),
                        ("--captures", "--firework-vfx", "off"), ("--vehicle", catalog.HELICOPTER, "--start", "airborne"),
                        ("--vehicle", catalog.HELICOPTER, "--phase", "rotor_takeoff"),
                        ("--vehicle", catalog.DRONE), ("--vehicle", catalog.CARS[0]),
                        ("--vehicle", catalog.AIRSHIP, "--start", "runway"),
                        ("--vehicle", "moonrunner-x99", "--start", "hand_launch"),
                        ("--start", "runway"), ("--phase", "loading"), ("--cycles", "2")):
            with self.subTest(options=options), self.assertRaises(ValueError):
                plan("run", "corsair-fireworks", *options)
        for options in (("--fireworks", "both"), ("--salvo",), ("--firework-vfx", "off")):
            with self.subTest(options=options), self.assertRaises(ValueError):
                plan("run", "smoke", *options)

    def test_receipts(self):
        case, = plan("run", "corsair-fireworks", "--headless", "--fireworks", "bombs")
        runtime = dict(identity=dict(selection=dict(fireworks="bombs", aircraft=case["aircraft"], start=case["start"])))
        launch = release("bomb")
        data = dict(launches=[launch], photos=[], cleared=True, loadout="bombs", salvo=False, vfx="standard")
        phase = dict(name="recover", status="complete", start_sim_s=0, end_sim_s=6, start_tick=0, end_tick=1440)
        with tempfile.TemporaryDirectory() as tmp:
            def check(record, requested=case):
                return firework_evidence.check(Path(tmp), case, requested, runtime, [dict(phase, fireworks=record)])

            fx = check(data)
            self.assertEqual(fx["impacts"], 1)
            self.assertEqual(fx["cleared_tick"], 1392)
            self.assertEqual(fx["surfaces"], ["ground"])
            self.assertEqual(fx["visual"], "not_collected")
            self.assertIn("128 pieces", brief.flight_lines(dict(data="valid", coverage="complete", fireworks=fx))[0])
            for bad in (dict(cue="whoosh.wav"), dict(pop="whistle.wav"), dict(trail=0), dict(confetti=256),
                        dict(impact_s=.9), dict(impact_s=5.5), dict(kind="rocket"), dict(impact_s=1.001),
                        dict(impact_s=1.001, impact_tick=241, cleared_tick=913), dict(launch_s=1.01),
                        dict(impact_tick=719), dict(cleared_tick=1391), dict(cleared_tick=1430),
                        dict(voice_freed=False), dict(impact_m=[0, .04, -18]), dict(surface_y_m=-.45),
                        dict(velocity_mps=[0, 0, float("nan")]), dict(surface="timer"), dict(slot=3)):
                with self.subTest(bad=bad), self.assertRaises(ValueError):
                    check(dict(data, launches=[dict(launch, **bad)]))
            with self.assertRaises(ValueError):
                check(data, dict(case, salvo=True))
            with self.assertRaises(ValueError):
                check(dict(data, cleared=False))
            for key in ("impact_m", "cleared_tick", "voice_freed", "slot"):
                incomplete = launch.copy()
                del incomplete[key]
                with self.subTest(missing=key), self.assertRaises(KeyError):
                    check(dict(data, launches=[incomplete]))
            for mode in ("reduced", "off"):
                case.update(firework_vfx=mode, salvo=True)
                first = dict(launch, trail=0, confetti=0)
                salvo = dict(data, salvo=True, vfx=mode, launches=[first, dict(first, slot=1)])
                self.assertEqual(check(salvo)["impacts"], 2)
                with self.assertRaisesRegex(ValueError, "rack"):
                    check(dict(salvo, launches=[first, first]))
            Path(tmp, "firework-bomb-impact.jpg").touch()
            with self.assertRaisesRegex(ValueError, "image"):
                check(salvo)

    def test_scaled_receipts_require_correct_airplane_and_radius(self):
        case, = plan("run", "corsair-fireworks", "--vehicle", catalog.STIK, "--headless", "--fireworks", "bombs")
        selection = dict(aircraft=catalog.STIK, start="airborne", fireworks="bombs")
        runtime = dict(identity=dict(selection=selection))
        launch = dict(release("bomb"), launch_m=[0, 19.64, 0], impact_m=[0, .02, -20], size_factor=.5)
        data = dict(launches=[launch], photos=[], cleared=True, loadout="bombs", salvo=False, vfx="standard")
        phase = dict(name="recover", status="complete", start_sim_s=0, end_sim_s=6, start_tick=0, end_tick=1440,
                     fireworks=data)
        with tempfile.TemporaryDirectory() as tmp:
            def check():
                return firework_evidence.check(Path(tmp), case, case, runtime, [phase])

            self.assertEqual(check()["impacts"], 1)
            for key, value in (("aircraft", catalog.CORSAIR), ("start", "runway")):
                selection[key] = value
                with self.assertRaisesRegex(ValueError, "selection"):
                    check()
                selection[key] = case[key]
            for bad in (1, 0, -1, True, float("nan")):
                launch["size_factor"] = bad
                with self.assertRaises(ValueError):
                    check()
            del launch["size_factor"]
            with self.assertRaises(KeyError):
                check()

    def test_contact_geometry(self):
        phase = dict(start_sim_s=0, end_sim_s=6, start_tick=0, end_tick=1440)
        water = dict(release("rocket"), surface="water", surface_y_m=-.45, impact_m=[0, -.41, -20],
                     launch_m=[0, 19.21, 0])
        firework_evidence._contact(water, phase)
        for proxy in (dict(shape="box", sin_heading=1, cos_heading=0, half_x=.1, half_down=.5, half_z=.4),
                      dict(shape="capsule", half_length=.5, radius=.1)):
            proxy.update(id="post", north=20.14, east=0, down=-.04)
            hit = dict(release("rocket"), surface="obstacle", surface_y_m=-1, proxy=proxy)
            firework_evidence._contact(hit, phase)
            proxy["north"] = 20.12
            firework_evidence._contact(dict(hit, size_factor=.5), phase, catalog.STIK)
            proxy["north"] += .1
            with self.assertRaisesRegex(ValueError, "missed"):
                firework_evidence._contact(hit, phase)

    def test_photos_match_event_and_retained_jpeg(self):
        case = catalog.scenario(catalog.FIREWORKS, dict(fireworks="rockets", captures=True))
        runtime = dict(identity=dict(selection=dict(fireworks="rockets", aircraft=case["aircraft"], start=case["start"])))
        launch = release("rocket")
        data = dict(launches=[launch], photos=[], cleared=True, loadout="rockets", salvo=False, vfx="standard")
        phase = dict(name="recover", status="complete", start_sim_s=0, end_sim_s=6, start_usec=0, end_usec=1000,
                     start_tick=0, end_tick=1440, fireworks=data)
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            for stage, time_s in (("launch", 1.2), ("impact", 3.5)):
                path = directory / f"firework-rocket-{stage}.jpg"
                image = bytes.fromhex("ffd8 ffc0 0008 08 0438 0780 00") + stage.encode() + bytes.fromhex("ffd9")
                path.write_bytes(image)
                data["photos"].append(dict(file=path.name, time_s=time_s, slot=0, frame=len(data["photos"]), width=1920, height=1080,
                                           sha256=hashlib.sha256(image).hexdigest(),
                                           capture=dict(method="rd_worker", start_usec=100, submit_usec=1, ready_usec=110,
                                                        worker_start_usec=120, encode_usec=10, store_usec=5, bytes=len(image))))
            def check():
                return firework_evidence.check(directory, case, case, runtime, [phase])

            self.assertEqual(check()["visual"], "review_required")
            for bad in (dict(slot=1), dict(frame=0)):
                data["photos"][1].update(bad)
                with self.assertRaises(ValueError):
                    check()
                data["photos"][1].update(slot=0, frame=1)
            data["photos"][1]["time_s"] = 1.5
            with self.assertRaises(ValueError):
                check()
            data["photos"][1]["time_s"] = 3.5
            path.write_bytes(b"corrupted")
            with self.assertRaises(ValueError):
                check()
            path.unlink()
            with self.assertRaises(ValueError):
                check()
