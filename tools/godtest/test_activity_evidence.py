"""Activity reports must bind real movement and the prepared vehicle to each requested cycle."""
from pathlib import Path
import math
import tempfile
import unittest

import catalog
from analysis import report
from activity_evidence import DRIVE_PROFILE, boat_energy_label, _identity_problem, _motion_receipt_valid, _verify_trajectory
from runner import read_json, write_json
from test_godtest import artifacts


def fixture(directory, scenario):
    artifacts(directory, rendered=False)
    car = scenario != "blimp-cruise"
    name = "car_drive" if car else "airship_cruise"
    manifest = catalog.scenario(scenario, {"phases": [name], "headless": True, "sample_s": 2})
    write_json(directory / "manifest.requested.json", manifest)
    write_json(directory / "manifest.resolved.json", dict(manifest, output_dir=str(directory)))
    runtime = read_json(directory / "runtime.json")
    vehicle = manifest["aircraft"]
    model = "mt8-bisonte-electric-4wd-estimate-v1" if scenario == "bisonte-drive" else vehicle
    backend = {"backend": "gdscript_reference"}
    digest = "c" * 64
    spawn = "track_start" if manifest["start"] == "track" else "start"
    physics = (dict(vehicle_id=vehicle, model=dict(id=model, sha256=digest), spawn_id=spawn,
                    solver={"backend_identity": dict(backend)}) if car else
               dict(start="air", wind_ned=[0, 0, 0], data_sha256=digest))
    runtime["identity"].update(backend=backend, physics=physics, initial_state=[0]*6 + [1] + [0]*6,
                               camera={"view": manifest["camera"]}, flight_aircraft={
        "requested": vehicle, "flight": vehicle, "model": model, "data_sha256": digest})
    runtime["flight"] = "completed"
    phase = runtime["phases"][0]
    if car:
        phase["damage_stage_end"] = "intact"
    phase.update(name=name, id=f"0-0-{name}", start_tick=0, end_tick=600, sim_seconds=2.5,
                 end_usec=3500000, wall_seconds=2.5, pilot=dict(
        profile="experimental-god-activity-v1", phase=name, family="car" if car else "airship",
        phase_start_tick=0, phase_end_tick=600, tick=600, required_motion_ticks=480, motion_ticks=480,
        pilot_updates=601, done=True, failed=False, brake_ticks=20 if car else 0, min_agl_m=None if car else 5.7,
        forward_displacement_m=2.0, speed_mps=0.2 if car else 0.8, peak_speed_mps=0.8))
    write_json(directory / "runtime.json", runtime)
    rows = ["wall_usec,cycle,phase,tick,sim_s,north_m,east_m,down_m,u_mps,v_mps,w_mps,paused,crashed"]
    for tick in range(0, 601, 24):
        rows.append(f"{1000000 + tick*1000000//240},0,{name},{tick},{tick/240},{tick/300},0,-2,0.8,0,0,0,0")
    (directory / "trajectory.csv").write_text("\n".join(rows) + "\n", encoding="utf-8")
    return runtime


class ActivityEvidenceTests(unittest.TestCase):
    def test_boat_paint_requires_installed_and_returned_finish(self):
        manifest = catalog.scenario("manta-electric-waves", {"paint": "arrecife"})
        vehicle = manifest["aircraft"]
        flight = dict(requested=vehicle, flight=vehicle, model=vehicle, data_sha256="a"*64, paint="arrecife")
        identity = dict(camera={"view": "chase"}, backend={"backend": "native"}, flight_aircraft=flight,
                        returned_paint="arrecife", physics=dict(vehicle=vehicle, hull="native", data="a"*64,
                        lake="b"*64, course="club-oval-v2", effects=True, waves=True, pack_ah=5))
        self.assertEqual(_identity_problem(manifest, identity), "")
        for other in (None, "", "pulso_boreal"):
            self.assertIn("paint", _identity_problem(manifest, dict(identity, returned_paint=other)))
            self.assertIn("paint", _identity_problem(manifest, dict(identity, flight_aircraft=dict(flight, paint=other))))

    def test_sprint_oval_checks_lake_hull_and_bend(self):
        manifest = catalog.scenario("sprint-waves", {"sample_s": 6, "require_native": True})
        vehicle = catalog.BOAT
        physics = dict(vehicle=vehicle, hull="native", data="a"*64, lake="b"*64, course="club-oval-v2",
                       effects=True, waves=True)
        identity = dict(camera={"view": "chase"}, backend={"backend": "native"}, physics=physics,
                        flight_aircraft=dict(requested=vehicle, flight=vehicle, model=vehicle, data_sha256="a"*64))
        self.assertEqual(_identity_problem(manifest, identity), "")
        for change in (dict(waves=False), dict(lake=None), dict(course="club-oval-v1"), dict(hull="reference")):
            self.assertTrue(_identity_problem(manifest, dict(identity, physics=dict(physics, **change))))
        pilot = dict(profile="experimental-god-activity-v1", phase="boat_oval", family="boat", gates=3,
                     charge=0.997, phase_start_tick=0, phase_end_tick=1440, tick=1440, required_motion_ticks=1440,
                     motion_ticks=1440, pilot_updates=1441, done=True, failed=False, brake_ticks=0,
                     forward_displacement_m=28, speed_mps=6, peak_speed_mps=6.4)
        phase = dict(name="boat_oval", start_tick=0, end_tick=1440, start_usec=0, end_usec=6000000, pilot=pilot)
        self.assertTrue(_motion_receipt_valid(phase, manifest))
        for change in (dict(gates=2), dict(charge=-1), dict(tick=1441)):
            self.assertFalse(_motion_receipt_valid(dict(phase, pilot=dict(pilot, **change)), manifest))
        with tempfile.TemporaryDirectory() as work:
            path = Path(work) / "trajectory.csv"
            rows = ["wall_usec,cycle,phase,tick,sim_s,north_m,east_m,down_m,paused,crashed"]
            for tick in range(0, 1441, 24):
                angle = max(0, tick - 960) * math.pi / 960
                n = 110 - 8 * math.cos(angle)
                e = 119 + min(tick / 48, 20) + 8 * math.sin(angle)
                rows.append(f"{tick*1000000//240},0,boat_oval,{tick},{tick/240},{n},{e},0,0,0")
            state = [102, 119, 0, 0, 0, 0, math.sqrt(.5), 0, 0, math.sqrt(.5), 0, 0, 0]
            path.write_text("\n".join(rows), encoding="utf8")
            _verify_trajectory(path, {(0, "boat_oval"): phase}, state)
            path.write_text("\n".join(rows).replace(",102.0,", ",114.0,"), encoding="utf8")
            with self.assertRaises(ValueError):
                _verify_trajectory(path, {(0, "boat_oval"): phase}, state)

    def test_manta_drives_and_signed_return_leg(self):
        state = [102, 119, 0, 0, 0, 0, math.sqrt(.5), 0, 0, math.sqrt(.5), 0, 0, 0]
        rows = ["wall_usec,cycle,phase,tick,sim_s,north_m,east_m,down_m,paused,crashed"]
        for tick in range(0, 1921, 24):
            angle = min(math.pi, max(0, tick - 480) * math.pi / 720)
            n = 110 - 8 * math.cos(angle)
            e = 119 + min(tick / 24, 20) + 8 * math.sin(angle) - max(0, tick - 1200) / 30
            rows.append(f"{tick*1000000//240},0,boat_oval,{tick},{tick/240},{n},{e},0,0,0")
        cases = (("manta-electric-oval", dict(pack_ah=5), dict(charge=0.992), "charge 99.2%"),
                 ("manta-nitro-waves", dict(tank_ml=300), dict(fuel_ml=292.4), "fuel 292.4 mL"))
        for route, capacity, energy, label in cases:
            manifest = catalog.scenario(route, {"sample_s": 8})
            vehicle = manifest["aircraft"]
            physics = dict(vehicle=vehicle, hull="reference", data="a"*64, lake="b"*64, course="club-oval-v2",
                           effects=True, waves=route.endswith("-waves"), **capacity)
            identity = dict(camera={"view": "chase"}, backend={"backend": "gdscript_reference"}, physics=physics,
                            flight_aircraft=dict(requested=vehicle, flight=vehicle, model=vehicle, data_sha256="a"*64))
            self.assertEqual(_identity_problem(manifest, identity), "")
            for change in (dict(waves=not physics["waves"]), dict(vehicle=catalog.BOAT), dict(tank_ml=0, pack_ah=0)):
                self.assertTrue(_identity_problem(manifest, dict(identity, physics=dict(physics, **change))))
            pilot = dict(profile="experimental-god-activity-v1", phase="boat_oval", family="boat", gates=4,
                         phase_start_tick=0, phase_end_tick=1920, tick=1920, required_motion_ticks=1920,
                         motion_ticks=1920, pilot_updates=1921, done=True, failed=False, brake_ticks=0,
                         forward_displacement_m=-4, speed_mps=8, peak_speed_mps=10, **energy)
            phase = dict(name="boat_oval", start_tick=0, end_tick=1920, start_usec=0, end_usec=8000000, pilot=pilot)
            self.assertTrue(_motion_receipt_valid(phase, manifest))
            self.assertEqual(boat_energy_label(pilot), label)
            for change in (dict(gates=3), dict(charge=0.9, fuel_ml=290), dict.fromkeys(energy, 0)):
                self.assertFalse(_motion_receipt_valid(dict(phase, pilot=dict(pilot, **change)), manifest))
            with tempfile.TemporaryDirectory() as work:
                path = Path(work) / "trajectory.csv"
                path.write_text("\n".join(rows), encoding="utf8")
                _verify_trajectory(path, {(0, "boat_oval"): phase}, state)
                pilot["forward_displacement_m"] = 4
                with self.assertRaisesRegex(ValueError, "forward displacement"):
                    _verify_trajectory(path, {(0, "boat_oval"): phase}, state)

    def test_glider_and_floatplane_bind_model_start_and_motion(self):
        cases = (("glider-glide", "glider_glide", "glider", "airborne", dict(min_agl_m=80.0), dict(min_agl_m=0.5)),
                 ("heron-taxi", "floatplane_taxi", "floatplane", "lake", dict(max_rise_m=0.02), dict(max_rise_m=0.4)))
        for scenario, name, family, start, evidence, bad in cases:
            with self.subTest(scenario=scenario):
                manifest = catalog.scenario(scenario, {"sample_s": 2})
                vehicle, backend = manifest["aircraft"], {"backend": "gdscript_reference"}
                flight = dict(requested=vehicle, flight=vehicle, model=vehicle, data_sha256="a"*64)
                identity = dict(camera={"view": manifest["camera"]}, backend=backend, flight_aircraft=flight,
                                physics=dict(identity=backend, start=start))
                self.assertEqual(_identity_problem(manifest, identity), "")
                self.assertTrue(_identity_problem(manifest, dict(identity, physics=dict(identity=backend, start="runway"))))
                self.assertTrue(_identity_problem(manifest, dict(identity, backend={"backend": "native"})))
                self.assertTrue(_identity_problem(manifest, dict(identity, flight_aircraft=dict(flight, model="other"))))
                pilot = dict(profile="experimental-god-activity-v1", phase=name, family=family, phase_start_tick=0,
                             phase_end_tick=600, tick=600, required_motion_ticks=480, motion_ticks=480, pilot_updates=601,
                             done=True, failed=False, brake_ticks=0, forward_displacement_m=3, speed_mps=1.5,
                             peak_speed_mps=1.6, **evidence)
                phase = dict(name=name, start_tick=0, end_tick=600, pilot=pilot)
                self.assertTrue(_motion_receipt_valid(phase, manifest))
                for change in (bad, dict(family="airship"), dict(speed_mps=0.1), dict(motion_ticks=100), dict(done=False)):
                    self.assertFalse(_motion_receipt_valid(dict(phase, pilot=dict(pilot, **change)), manifest))

    def test_ramp_requires_sampled_height_and_braking(self):
        with tempfile.TemporaryDirectory() as work:
            phase = dict(name="car_drive", start_tick=0, end_tick=3600, start_usec=0, end_usec=15000000,
                         pilot=dict(phase_start_tick=0, phase_end_tick=3600, brake_ticks=240,
                                    motion_ticks=3120, peak_speed_mps=4, forward_displacement_m=27.6,
                                    maneuver=dict(id="bisonte-ramp", launch_tick=540, landing_tick=720,
                                                  entry_tick=2520, stopped_ticks=60,
                                                  launch_east_m=-4.5, landing_east_m=-3)))
            path = Path(work) / "trajectory.csv"
            rows = ["wall_usec,cycle,phase,tick,sim_s,north_m,east_m,down_m,paused,crashed"]
            reversed_bend = rows.copy()
            for tick in range(0, 3601, 24):
                turn = min(1, max(0, (tick - 2520) / 840))
                n = 33.6 + min(12.7, tick * 12.7 / 2520) - 7 * turn
                e = -9 + min(21, tick / 120) + 6.6 * turn
                down = -0.9 if 480 < tick < 720 else -0.2
                for target, north in ((rows, n), (reversed_bend, 39.3 + 7 * turn)):
                    target.append(f"{tick*1000000//240},0,car_drive,{tick},{tick/240},{north},{e},{down},0,0")
            def check(data):
                path.write_text(data, encoding="utf-8")
                _verify_trajectory(path, {(0, "car_drive"): phase}, [0]*6 + [2**-.5, 0, 0, 2**-.5] + [0]*3)
            data = "\n".join(rows)
            check(data)
            with self.assertRaisesRegex(ValueError, "eastern bend"):
                check("\n".join(reversed_bend))
            with self.assertRaisesRegex(ValueError, "airtime"):
                check(data.replace(",-0.9,", ",-0.2,"))
            with self.assertRaisesRegex(ValueError, "samples during stop"):
                check("\n".join(rows[:-2]))

    def test_dynamic_profiles_cannot_claim_straight_controls(self):
        with tempfile.TemporaryDirectory() as work:
            for scenario in catalog.MANEUVERS:
                car = scenario != "blimp-turn"
                with self.assertRaises(ValueError):
                    catalog.scenario(scenario, {"start": "runway"})
                manifest = catalog.scenario(scenario, {"sample_s": 2})
                phase = fixture(Path(work) / scenario, "bisonte-drive" if car else "blimp-cruise")["phases"][0]
                self.assertFalse(_motion_receipt_valid(phase, manifest))
                route = dict(id=scenario, steer_ticks=80, entry_tick=340)
                if car:
                    route.update(launch_tick=100, landing_tick=200, launch_east_m=-4.5, landing_east_m=-2,
                                 full_ticks=100, stopped_ticks=60, settled=True)
                    phase["pilot"]["brake_ticks"] = 80
                else:
                    route["abeam_tick"] = 400
                phase["pilot"]["maneuver"] = route
                self.assertTrue(_motion_receipt_valid(phase, manifest))
                for key, bad in ([("settled", False), ("stopped_ticks", 99), ("landing_tick", 105), ("launch_east_m", 1)] if car
                                 else [("abeam_tick", 20)]) + [("steer_ticks", 0)]:
                    old = route[key]
                    route[key] = bad
                    self.assertFalse(_motion_receipt_valid(phase, manifest))
                    route[key] = old
                if scenario == "bisonte-ramp-full":
                    route["full_ticks"] -= 1
                    self.assertFalse(_motion_receipt_valid(phase, manifest))

    def test_all_cars_and_airship_require_verified_motion(self):
        with tempfile.TemporaryDirectory() as work:
            for name in ("bisonte-drive", "nitro-drive", "sendero-drive", "neve-drive", "blimp-cruise"):
                directory = Path(work) / name
                runtime = fixture(directory, name)
                result = report(directory)
                self.assertEqual((result["data"], result["coverage"]), ("valid", "complete"), result["issues"])
                outcome = "Minimum clearance" if name == "blimp-cruise" else "Braked to"
                self.assertIn(outcome, (directory / "report.html").read_text(encoding="utf-8"))
                pilot = runtime["phases"][0]["pilot"]
                pilot["min_agl_m" if name == "blimp-cruise" else "brake_ticks"] = 0
                write_json(directory / "runtime.json", runtime)
                result = report(directory, write=False)
                self.assertEqual((result["data"], result["coverage"]), ("ineligible", "partial"))

    def test_sustained_car_stop_and_braking_path(self):
        with tempfile.TemporaryDirectory() as work:
            directory = Path(work) / "car"
            runtime = fixture(directory, "sendero-drive")
            runtime["identity"]["pilot"] = {"profile": {"profile": DRIVE_PROFILE}}
            phase = runtime["phases"][0]
            pilot = phase["pilot"]
            pilot.update(profile=DRIVE_PROFILE, brake_ticks=120, stopped_ticks=61,
                         brake_entry_mps=0.8, braking_distance_m=0.2)
            manifest = read_json(directory / "manifest.requested.json")
            write_json(directory / "runtime.json", runtime)
            self.assertIn("sustained stop", " ".join(report(directory, write=False)["issues"]))
            pilot["forward_displacement_m"] = 1.8
            write_json(directory / "runtime.json", runtime)
            path = directory / "trajectory.csv"
            rows = path.read_text().splitlines()
            for i in range(1, len(rows)):
                fields = rows[i].split(",")
                fields[5] = str(min(int(fields[3]), 540) / 300)
                rows[i] = ",".join(fields)
            path.write_text("\n".join(rows) + "\n", encoding="utf-8")
            result = report(directory)
            self.assertEqual(result["data"], "valid", result["issues"])
            self.assertIn("over 0.200 m", (directory / "report.html").read_text(encoding="utf-8"))
            for key, bad in (("stopped_ticks", 60), ("stopped_ticks", 121), ("braking_distance_m", 1.0),
                             ("brake_entry_mps", 0.9), ("brake_entry_mps", float("nan"))):
                self.assertFalse(_motion_receipt_valid(dict(phase, pilot=dict(pilot, **{key: bad})), manifest))
            pilot["braking_distance_m"] = 0.01
            write_json(directory / "runtime.json", runtime)
            self.assertIn("braking distance", " ".join(report(directory, write=False)["issues"]))
            pilot["profile"] = "experimental-god-activity-v1"
            write_json(directory / "runtime.json", runtime)
            self.assertIn("configured pilot", " ".join(report(directory, write=False)["issues"]))

    def test_substituted_model_backend_and_duration_are_rejected(self):
        with tempfile.TemporaryDirectory() as work:
            directory = Path(work) / "car"
            runtime = fixture(directory, "bisonte-drive")
            runtime["identity"]["flight_aircraft"]["model"] = "mt8-bisonte"
            write_json(directory / "runtime.json", runtime)
            self.assertIn("selected activity", " ".join(report(directory, write=False)["issues"]))
            runtime["identity"]["flight_aircraft"]["model"] = runtime["identity"]["physics"]["model"]["id"]
            runtime["identity"]["backend"]["backend"] = "native"
            write_json(directory / "runtime.json", runtime)
            self.assertIn("backend differs", " ".join(report(directory, write=False)["issues"]))
            requested = read_json(directory / "manifest.requested.json")
            requested["sample_s"] = 4
            write_json(directory / "manifest.requested.json", requested)
            self.assertIn("resolved workload differ", " ".join(report(directory, write=False)["issues"]))

    def test_missing_replayed_or_damaged_trajectory_is_ineligible(self):
        with tempfile.TemporaryDirectory() as work:
            directory = Path(work) / "blimp"
            fixture(directory, "blimp-cruise")
            path = directory / "trajectory.csv"
            original = path.read_text()
            path.unlink()
            self.assertIn("trajectory evidence", " ".join(report(directory, write=False)["issues"]))
            for old, new in (("360,1.5,1.2,0", "360,1.5,1.12,0"), ("360,1.5", "360,9"),
                             ("1.2,0,-2", "nan,0,-2"), (",0,airship_cruise", ",1,airship_cruise"),
                             ("0.8,0,0,0,0\n", "0.8,0,0,0,1\n")):
                with self.subTest(old=old):
                    path.write_text(original.replace(old, new), encoding="utf-8")
                    self.assertIn("trajectory evidence", " ".join(report(directory, write=False)["issues"]))

    def test_duration_displacement_and_direction_are_checked_against_positions(self):
        with tempfile.TemporaryDirectory() as work:
            directory = Path(work) / "blimp"
            runtime = fixture(directory, "blimp-cruise")
            phase = runtime["phases"][0]
            # A complete-looking 8 s receipt attached to two samples 1 tick and 1.1 cm apart.
            phase.update(end_tick=2020, end_usec=10_000_000)
            phase["pilot"].update(phase_end_tick=2020, tick=2020, required_motion_ticks=1920, motion_ticks=1920,
                                  pilot_updates=2021, forward_displacement_m=10, peak_speed_mps=3)
            for name in ("manifest.resolved.json", "manifest.requested.json"):
                m = read_json(directory / name)
                m["sample_s"] = 8
                write_json(directory / name, m)
            write_json(directory / "runtime.json", runtime)
            path = directory / "trajectory.csv"
            header = path.read_text().splitlines()[0]
            path.write_text(header + "\n" + "1000000,0,airship_cruise,0,0,0,0,-2,1,0,0,0,0\n"
                            + "1004200,0,airship_cruise,1,0.004166667,0.011,0,-2,1,0,0,0,0\n",
                            encoding="utf-8")
            self.assertIn("both ends", " ".join(report(directory, write=False)["issues"]))
            for direction in (1, -1):
                with path.open("w", encoding="utf-8") as out:
                    print(header, file=out)
                    for t in range(0, 2021, 24):
                        # Valid cadence, but only 6.72 m of travel (or in reverse).
                        print(f"{1000000+t*1000000//240},0,airship_cruise,{t},{t/240},"
                              f"{direction*t/300},0,-2,0.8,0,0,0,0", file=out)
                self.assertIn("sampled forward displacement", " ".join(report(directory, write=False)["issues"]))


if __name__ == "__main__":
    unittest.main()
