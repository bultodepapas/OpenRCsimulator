"""Check the Windows RT partition boundary and editor provenance without running an engine."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from tools.graphics.raytracing import windows_wing as wing
from tools.graphics.raytracing import windows_club as club
from tools.graphics.raytracing.test_package_windows import pe
from tools.testqueue import adapter


class WingTests(unittest.TestCase):
    def test_build_log_binds_pin_and_ordered_patches(self):
        files = sorted((wing.HERE / "patches").glob("*.patch"))
        files += [wing.REALISM / n for n in (wing.REALISM / "series").read_text().splitlines()]
        hashes = [p.name + ":" + wing.file_info(p)["sha256"] for p in files]
        log = (f"start now pin={wing.PIN} target=editor jobs=12\npatches: {' '.join(hashes)}\n"
               "options: platform=windows arch=x86_64 vulkan=yes module_openrc_fireflies_enabled=no\nexit=0 end now\n")
        with tempfile.TemporaryDirectory() as temp:
            engine = Path(temp) / wing.ENGINE
            engine.write_bytes(pe(b"editor"))
            with self.assertRaisesRegex(ValueError, "missing build digest"):
                wing.identity(engine, log)
            log += "editor_sha256=" + wing.file_info(engine)["sha256"] + "\n"
            receipt = wing.identity(engine, log)
            self.assertEqual(receipt["patches"], hashes)
            regular = [record for record in hashes if record[0].isdigit()]
            regular_log = log.replace(" ".join(hashes), " ".join(regular))
            self.assertEqual(wing.identity(engine, regular_log, wing.CLUB)["patches"], regular)
            self.assertEqual(wing.identity(engine, regular_log, wing.CLUB_TIMING)["patches"], regular)
            self.assertEqual(wing.identity(engine, regular_log, wing.CLUB_SHADOWS)["patches"], regular)
            self.assertEqual(wing.identity(engine, regular_log, wing.CLUB_LIGHT)["patches"], regular)
            self.assertEqual(wing.identity(engine, regular_log, wing.CLUB_LIGHT_COST)["patches"], regular)
            self.assertEqual(wing.identity(engine, regular_log, wing.CLUB_AMBIENT)["patches"], regular)
            self.assertEqual(wing.identity(engine, regular_log, wing.CLUB_BANK)["patches"], regular)
            with self.assertRaises(ValueError):
                wing.identity(engine, log, wing.CLUB)
            with self.assertRaises(ValueError):
                wing.identity(engine, regular_log, wing.VEHICLES)
            with patch.object(wing, "STAGE", Path(temp)):
                (wing.STAGE / "receipt.json").write_text(json.dumps({"log": log, "identity": receipt}))
                with ZipFile(wing.STAGE / "editor.zip", "x") as archive:
                    archive.write(engine, wing.ENGINE)
                self.assertEqual(wing.unpack_editor(Path(temp) / "verified.exe"), receipt)
                with self.assertRaises(FileExistsError):
                    wing.unpack_editor(engine)
                with ZipFile(wing.STAGE / "editor.zip", "w") as archive:
                    archive.writestr(wing.ENGINE, pe(b"different editor"))
                with self.assertRaisesRegex(ValueError, "editor changed since build"):
                    wing.unpack_editor(Path(temp) / "different.exe")
                with ZipFile(wing.STAGE / "editor.zip", "a") as archive:
                    archive.writestr("unexpected", b"")
                with self.assertRaisesRegex(ValueError, "unexpected editor archive"):
                    wing.unpack_editor(Path(temp) / "unexpected.exe")
            for bad in (log.replace("exit=0", "exit=1"), log.replace(wing.PIN, "old"), log.replace(hashes[-1], ""),
                        log.replace("vulkan=yes", "vulkan=no"), log.replace(hashes[-1], hashes[0])):
                with self.assertRaises(ValueError):
                    wing.identity(engine, bad)
            engine.write_bytes(pe(b"other"))
            with self.assertRaisesRegex(ValueError, "editor changed since build"):
                wing.identity(engine, log)

    def test_fails_closed_without_attempt(self):
        with self.assertRaises(ValueError), patch.object(wing, "run_checked") as check:
            wing.run_partition(Path.cwd())
        check.assert_not_called()

    def test_heli_pair_needs_matching_poses_and_original_images(self):
        with tempfile.TemporaryDirectory() as temp:
            for enabled, arm in ((False, "helicopter-off"), (True, "helicopter-on")):
                folder = Path(temp) / arm
                folder.mkdir()
                photo = folder / "helicopter.png"
                photo.write_bytes(arm.encode())
                count = 7 if enabled else 0
                report = dict(ok=True, rt_lights=enabled, aircraft="hx", lighting={"hour": 21}, pose="A",
                              scene_live=True, lights={"count": count},
                              engine=dict(enabled=True, active=True, engine_scene=True, debug_flags=1,
                                          tlas_instances=318, lights_matched=count),
                              image_sha256=wing.file_info(photo)["sha256"])
                (folder / "result.json").write_text(json.dumps(report))
            self.assertTrue(wing.matched_helicopter_views(Path(temp)))
            control = Path(temp) / "helicopter-off/result.json"
            off = json.loads(control.read_text())
            for change in (dict(enabled=False), dict(active=False), dict(engine_scene=False), dict(debug_flags=0),
                           dict(tlas_instances=0), dict(tlas_instances=317), dict(lights_matched=1)):
                with self.subTest(change=change):
                    control.write_text(json.dumps(dict(off, engine={**off["engine"], **change})))
                    self.assertFalse(wing.matched_helicopter_views(Path(temp)))
            control.write_text(json.dumps(off))
            (folder / "result.json").write_text(json.dumps(dict(report, pose="B")))
            self.assertFalse(wing.matched_helicopter_views(Path(temp)))
            (folder / "result.json").write_text(json.dumps(report))
            photo.write_bytes(b"other")
            self.assertFalse(wing.matched_helicopter_views(Path(temp)))

    def test_fixed_suite_dispatch(self):
        incoming = {"preset": "suite", "options": {"headless": False, "argv": []},
                    "environment": {"OPENRC_TEST_PART": wing.PART}}
        attempt = Path("owned")
        with patch.object(Path, "read_text", side_effect=lambda **kwargs: json.dumps(incoming)), \
                patch.object(adapter, "inherited", return_value=True), patch.object(adapter, "write_json") as save, \
                patch.object(wing, "run_partition", return_value={"editor": "test", "failed": []}) as runner:
            self.assertEqual(adapter.main(attempt), 0)
            runner.assert_called_once_with(attempt, wing.PART)
            self.assertEqual(save.call_args.args[1]["evidence"], runner.return_value)
            incoming["environment"]["OPENRC_TEST_PART"] = wing.VEHICLES
            self.assertEqual(adapter.main(attempt), 0)
            runner.assert_called_with(attempt, wing.VEHICLES)
            incoming["environment"]["OPENRC_TEST_PART"] = wing.CLUB
            self.assertEqual(adapter.main(attempt), 0)
            runner.assert_called_with(attempt, wing.CLUB)
            incoming["environment"]["OPENRC_TEST_PART"] = wing.CLUB_TIMING
            self.assertEqual(adapter.main(attempt), 0)
            runner.assert_called_with(attempt, wing.CLUB_TIMING)
            incoming["environment"]["OPENRC_TEST_PART"] = wing.CLUB_SHADOWS
            self.assertEqual(adapter.main(attempt), 0)
            runner.assert_called_with(attempt, wing.CLUB_SHADOWS)
            incoming["environment"]["OPENRC_TEST_PART"] = wing.CLUB_LIGHT
            self.assertEqual(adapter.main(attempt), 0)
            runner.assert_called_with(attempt, wing.CLUB_LIGHT)
            incoming["environment"]["OPENRC_TEST_PART"] = wing.CLUB_LIGHT_COST
            self.assertEqual(adapter.main(attempt), 0)
            runner.assert_called_with(attempt, wing.CLUB_LIGHT_COST)
            incoming["environment"]["OPENRC_TEST_PART"] = wing.CLUB_AMBIENT
            self.assertEqual(adapter.main(attempt), 0)
            runner.assert_called_with(attempt, wing.CLUB_AMBIENT)
            incoming["environment"]["OPENRC_TEST_PART"] = wing.CLUB_BANK
            self.assertEqual(adapter.main(attempt), 0)
            runner.assert_called_with(attempt, wing.CLUB_BANK)
            runner.return_value["failed"] = ["strike"]
            self.assertEqual(adapter.main(attempt), 1)
            self.assertFalse(save.call_args.args[1]["ok"])
            runner.reset_mock()
            incoming["environment"]["OPENRC_RT_ARM"] = "override"
            self.assertEqual(adapter.main(attempt), 2)
            incoming["environment"].pop("OPENRC_RT_ARM")
            incoming["options"]["argv"] = ["other.exe"]
            self.assertEqual(adapter.main(attempt), 2)
            runner.assert_not_called()

    def test_club_receipt_binds_checked_launch_and_device(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            engine = folder / wing.ENGINE
            engine.write_bytes(pe(b"regular"))
            script = wing.REALISM / "club_flight_probe.gd"
            checked = folder / "checked"
            checked.mkdir()
            command = [str(engine), "--single-window", "--disable-vsync", "--max-fps", "60", "--script",
                       script.as_posix(), "--", "--out=" + (folder / "result.json").as_posix()]
            data = dict(format="openrc-godot-check v1", command=command, complete=True, ok=True, process_exit=0,
                        reason="passed", required_text=[club.MARKER], elapsed_seconds=33.5, capture_id="test",
                        started_utc="2026-12-27T22:00:00.123456+00:00")
            path = checked / "report.json"
            path.write_text(json.dumps(data))
            gpu = folder / "gpu.csv"
            gpu.write_text("RTX, 621.40, 45\nRTX, 621.40, 49\n")
            result = club.receipt(folder, engine, script, timing=True)
            self.assertEqual(result["engine_sha256"], wing.file_info(engine)["sha256"])
            self.assertEqual(result["gpu_temp_peak_c"], 49)
            self.assertEqual(result["extra_arguments"], "--single-window --disable-vsync --max-fps 60")
            gpu.write_text("RTX, 621.40, 43.50\nRTX, 621.40, 45.97\nRTX, 621.40, 45\n")
            self.assertEqual(club.receipt(folder, engine, script, timing=True)["gpu_temp_peak_c"], 45.97)
            for missing in ("N/A", "NaN", "inf"):
                gpu.write_text(f"RTX, 621.40, 45\nRTX, 621.40, {missing}\n")
                with self.assertRaises(ValueError):
                    club.receipt(folder, engine, script, timing=True)
            gpu.write_text("RTX, 621.40, 45\nOther, 621.40, 49\n")
            with self.assertRaises(ValueError):
                club.receipt(folder, engine, script, timing=True)
            for change in (dict(complete=False), dict(ok=False), dict(process_exit=2), dict(required_text=[]),
                           dict(command=["another.exe", *command[1:]]), dict(command=[*command[:-1], "--out=other"])):
                path.write_text(json.dumps(dict(data, **change)))
                with self.assertRaises(ValueError):
                    club.receipt(folder, engine, script, timing=False)

    def test_combined_timing_requires_matched_images_and_records_a_new_tape(self):
        for matched in (True, False):
            with self.subTest(matched=matched), tempfile.TemporaryDirectory() as temp:
                out = Path(temp)
                official = out / "official.exe"
                official.write_bytes(pe(b"official"))
                launches = []

                def run(name, script, args, *, extra, **kwargs):
                    (out / name).mkdir(parents=True)
                    launches.append(name)
                    view, arm = name.split("/")
                    tape = None if arm == "flat_off" else (out / view / "flat_off/flight.orfl").as_posix()
                    self.assertEqual(extra.get("OPENRC_RT_TAPE"), tape)
                    self.assertEqual(extra.get("OPENRC_RT_TIMING"), "1" if view == "ambient" else None)
                    if view == "ambient":
                        (out / f"{arm}.csv").touch()
                    return True

                with patch.dict(club.os.environ, OPENRC_GODOT=str(official)), patch.object(club, "receipt", return_value={}), \
                        patch.object(club, "gpu_log"), patch.object(club.subprocess, "run") as compare:
                    compare.return_value.returncode = 0 if matched else 1
                    if not matched:
                        with self.assertRaisesRegex(ValueError, "comparison failed"):
                            club.run_club(out, run, out / wing.ENGINE, wing.REALISM, wing.DISPLAY, light=True, ambient=True)
                        self.assertEqual(len(launches), 6)
                        continue
                    club.run_club(out, run, out / wing.ENGINE, wing.REALISM, wing.DISPLAY, light=True, ambient=True)
                    self.assertEqual(len(launches), 9)
                    self.assertEqual(launches[6:], ["ambient/flat_off", "ambient/flat_high", "ambient/flat_half"])
                    self.assertEqual([c.args[0][3] for c in compare.call_args_list], ["--light", "--ambient"])

    def test_lighting_replays_one_tape_on_regular_editor(self):
        for mode in ("light", "ambient", "green"):
            with self.subTest(mode=mode):
                self._check_lighting(mode)

    def _check_lighting(self, mode):
        timed = mode == "ambient"
        bank = mode == "green"
        with tempfile.TemporaryDirectory() as temp:
            out = Path(temp)
            official, editor = out / "official.exe", out / wing.ENGINE
            official.write_bytes(pe(b"official"))
            labels = []

            def run(name, script, args, *, extra, binary, **kwargs):
                (out / name).mkdir(parents=True)
                held = bank and len(labels) == 6
                label = "held" if held else extra["OPENRC_RT_LIGHT_TRIAL"]
                self.assertEqual(extra.get("OPENRC_RT_BANK_TERMS"), "1" if held else None)
                self.assertEqual(extra.get("OPENRC_RT_APPROACH"), None if bank else "1")
                self.assertEqual(kwargs["required"], [club.BANK_MARKER if bank else club.MARKER])
                if held:
                    self.assertEqual(extra["OPENRC_RT_LIGHT_TRIAL"], "flat_high")
                if bank:
                    self.assertEqual(args, club.BANK)
                self.assertEqual(name, mode + "/" + label)
                self.assertEqual(binary, editor)
                self.assertEqual(extra["OPENRC_RT_ARM"], "patched_off" if label.endswith("_off") else "full")
                self.assertEqual(extra["OPENRC_RT_DIRECTIONAL_FILL"], "1" if label.startswith("directional_") else "0")
                self.assertEqual(extra.get("OPENRC_RT_TAPE"), (out / mode / "flat_off/flight.orfl").as_posix() if labels else None)
                self.assertEqual(extra.get("OPENRC_RT_TIMING"), "1" if timed else None)
                self.assertEqual("--disable-vsync" in kwargs.get("display", []), timed)
                if timed:
                    (out / f"{label}.csv").touch()
                labels.append(label)
                return True

            with patch.dict(club.os.environ, OPENRC_GODOT=str(official)), patch.object(club, "receipt", return_value={}), \
                    patch.object(club, "gpu_log"), patch.object(club.subprocess, "run") as compare:
                compare.return_value.returncode = 0
                club.run_club(out, run, editor, wing.REALISM, wing.DISPLAY, light=mode == "light", ambient=timed, bank=bank)
                command = compare.call_args.args[0]
                self.assertIn("--ambient" if timed else "--light", command)
                if bank:
                    self.assertEqual(command[-8:], ["--bank-terms", str(out / "green/held"),
                                                    *[str(out / "green" / name) for name in labels[:-1]]])
            self.assertEqual(labels, ["flat_off", "flat_high", "flat_half"] +
                             ([] if timed else ["directional_off", "directional_high", "directional_half"]) +
                             (["held"] if bank else []))

    def test_timing_subset_requires_a_fresh_matching_pilot_comparison(self):
        for matched in (True, False):
            with self.subTest(matched=matched), tempfile.TemporaryDirectory() as temp:
                out = Path(temp)
                engine = out / wing.ENGINE
                engine.write_bytes(pe(b"regular"))
                names = []

                def run(name, script, args, *, extra, **kwargs):
                    (out / name).mkdir(parents=True)
                    names.append(name)
                    if name.startswith("timing/"):
                        self.assertEqual(extra["OPENRC_RT_TAPE"], (out / "pilot/official_off/flight.orfl").as_posix())
                        self.assertEqual(extra["OPENRC_RT_TIMING"], "1")
                        (out / (extra["OPENRC_RT_ARM"] + ".csv")).touch()
                    return True

                with patch.dict(club.os.environ, OPENRC_GODOT=str(engine)), patch.object(club, "gpu_log"), \
                        patch.object(club, "receipt", return_value={}), patch.object(club.subprocess, "run") as compare:
                    compare.return_value.returncode = 0 if matched else 1
                    if matched:
                        club.run_club(out, run, engine, wing.REALISM, wing.DISPLAY, timing_only=True)
                    else:
                        with self.assertRaisesRegex(ValueError, "comparison failed"):
                            club.run_club(out, run, engine, wing.REALISM, wing.DISPLAY, timing_only=True)
                self.assertEqual(names, ["pilot/" + arm for arm in club.ARMS]
                                 + (["timing/patched_off", "timing/full"] if matched else []))


if __name__ == "__main__":
    unittest.main()
