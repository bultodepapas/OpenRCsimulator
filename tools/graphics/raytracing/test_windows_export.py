"""Exercise the queue boundary without starting an editor or a native build."""
from hashlib import sha256
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from tools.graphics.raytracing import windows_export as lane
from tools.graphics.raytracing import windows_menu_check as menu
from tools.graphics.raytracing import windows_package_check as device
from tools.testqueue import adapter


class ExportQueue(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.attempt = Path(temp.name).resolve()
        self.root = self.attempt / "source"
        self.inputs = self.attempt / "temp/rt-inputs"
        self.inputs.parent.mkdir()
        self.output = self.attempt / lane.PART
        self.stage = self.root / "stage"
        self.stage.mkdir(parents=True)
        self.request = {"preset": "suite", "options": {"headless": False, "argv": []},
                        "environment": {"OPENRC_TEST_PART": lane.PART}}
        self.save_request()
        for mock in (patch.object(lane, "ROOT", self.root), patch.object(lane, "STAGE", self.stage),
                     patch.object(lane, "DRIVES", {self.attempt.drive.upper()}),
                     patch.dict(os.environ, OPENRC_TESTQUEUE_ATTEMPT_DIR=str(self.attempt),
                                OPENRC_TESTQUEUE_CONTEXT="owned-test", OPENRC_TESTQUEUE_ROOT=str(self.attempt))):
            mock.start()
            self.addCleanup(mock.stop)

    def save_request(self):
        (self.attempt / "request.json").write_text(json.dumps(self.request))

    def test_fixed_partition_prepares_history_and_rejects_overrides(self):
        with patch.object(adapter, "inherited", return_value=True), patch.object(adapter, "prepare_history") as history, \
                patch.object(lane, "run_partition", return_value={"package": "test"}) as run:
            self.assertEqual(adapter.main(self.attempt), 0)
            history.assert_called_once_with("suite", self.attempt, self.request)
            run.assert_called_once_with(self.attempt)
            self.request["options"]["argv"].append("other.exe")
            self.save_request()
            self.assertEqual(adapter.main(self.attempt), 2)
            self.request["options"]["argv"].clear()
            self.request["environment"]["OPENRC_UNIT_SHARD"] = "1"
            self.save_request()
            self.assertEqual(adapter.main(self.attempt), 2)
            self.assertEqual(run.call_count, 1)

    def test_admission_and_output_are_bound_to_attempt(self):
        args = [self.attempt, self.output, self.inputs / lane.PAIR, self.inputs / "nk"]
        with patch.object(lane.sys, "platform", "win32"), patch.object(lane.common, "inherited") as owns:
            owns.side_effect = lambda name: name == "headless"
            with self.assertRaises(ValueError):
                lane.require_attempt(*args)
            owns.side_effect = lambda name: True
            lane.require_attempt(*args)
            for i in range(4):
                with self.assertRaises(ValueError):
                    lane.require_attempt(*[p / "wrong" if n == i else p for n, p in enumerate(args)])
            self.request["environment"]["OPENRC_TEST_PART"] = "rt-wing"
            self.save_request()
            with self.assertRaises(ValueError):
                lane.require_attempt(*args)

    def test_only_package_history_pins_lf_and_allows_a_cold_refresh(self):
        self.request.update(source="submission", manifest={"commit": "candidate"})
        with patch.object(adapter, "ROOT", self.root), patch.object(adapter.subprocess, "run") as run, \
                patch.object(adapter.shutil, "move"):
            for part in (lane.PART, "other"):
                self.request["environment"]["OPENRC_TEST_PART"] = part
                adapter.prepare_history("suite", self.attempt, self.request)
                clone, refresh = run.call_args_list[-2:]
                self.assertEqual("core.autocrlf=false" in clone.args[0], part == lane.PART)
                self.assertEqual(refresh.kwargs["timeout"], 600 if part == lane.PART else 60)

    def test_checked_child_keeps_only_queue_identity_and_explicit_build_settings(self):
        with patch.dict(os.environ, OPENRC_RT_ARGS="--rt=off", OPENRC_TESTQUEUE_OWNER="other",
                        GITHUB_REF="refs/tags/testing", OPENRC_TELEMETRY_DISABLE="0"):
            env = lane.rt.export_environment({"OPENRC_BUILD_DIRTY": "0"})
        self.assertEqual(env["OPENRC_TESTQUEUE_CONTEXT"], "owned-test")
        self.assertEqual(env["OPENRC_TESTQUEUE_ROOT"], str(self.attempt))
        self.assertEqual(env["OPENRC_TESTQUEUE_ATTEMPT_DIR"], str(self.attempt))
        self.assertEqual(env["OPENRC_TELEMETRY_DISABLE"], "1")
        self.assertEqual(env["OPENRC_BUILD_DIRTY"], "0")
        self.assertFalse({"OPENRC_TESTQUEUE_OWNER", "OPENRC_RT_ARGS", "GITHUB_REF"} & env.keys())

    def test_sync_needs_the_pinned_layer_and_positive_confirmation(self):
        archive = self.stage / "layer.zip"
        archive.write_bytes(b"substitute")
        with self.assertRaisesRegex(ValueError, "unexpected Windows"):
            device.check_layer(archive)
        banner = "Current Validation Enabled:\n  - Core Checks\n  - Synchronization\n"
        device.check_sync(banner)
        disabled = "Current Validation Enabled:\n  - Core Checks\nCurrent Validation Disabled:\n  - Synchronization\n"
        for log in ("VK_LAYER_VALIDATE_SYNC=1", banner + "SYNC-HAZARD-WRITE-AFTER-READ",
                    banner.replace("Synchronization", "Thread Safety"), disabled, banner + "VUID-example"):
            with self.assertRaises(ValueError):
                device.check_sync(log)

    def test_high_requires_a_live_full_scene(self):
        engine = dict(active=True, engine_scene=True, traced_instances=40, debug_flags=0, engine_error="",
                      samples=16, ambient_samples=4, specular_samples=1)
        draw = dict(admission=dict(effective_mode="full", effective_quality="high"), engine_status=engine,
                    state="ACTIVE", frames_submitted=5, scene_live=True, scene_confirmed=True,
                    owns_aircraft=True, engine_owns_casters=True, effect_error="")
        device.check_high(draw)
        for bad in (dict(scene_confirmed=False), dict(owns_aircraft=False), dict(frames_submitted=0),
                    dict(engine_status=dict(engine, ambient_samples=0)), dict(engine_status=dict(engine, debug_flags=1)),
                    dict(admission=dict(effective_mode="aircraft_shadows", effective_quality="high"))):
            with self.assertRaises(ValueError):
                device.check_high({**draw, **bad})

        # A live scene can be interrupted before the aircraft handoff. Only that claim may be pending.
        scene = dict(engine, enabled=True, engine_shadow_ownership=True)
        admission = dict(draw["admission"], self_test={"passed": True})
        ready = dict(draw, engine=scene, admission=admission, owns_aircraft=False)
        menu.check_full(ready, interrupted=True)
        with self.assertRaises(ValueError):
            menu.check_full(ready)
        for interrupted in (True, False):
            row = dict(ready, owns_aircraft=not interrupted)
            menu.check_full(row, interrupted=interrupted)
            for bad in (dict(engine=dict(scene, enabled=False)), dict(engine=dict(scene, engine_scene=False)),
                        dict(engine=dict(scene, engine_error="failure")), dict(effect_error="failure"),
                        dict(admission=dict(admission, effective_mode="aircraft_shadows")),
                        dict(admission=dict(admission, self_test={"passed": False}))):
                with self.assertRaises(ValueError):
                    menu.check_full({**row, **bad}, interrupted=interrupted)

    def test_blue_hour_needs_a_native_flight_end_and_clean_return(self):
        files = {lane.rt.EXE: {"sha256": "exe"}, f"{lane.rt.KERNEL}/{lane.rt.KERNEL_DLL}": {"sha256": "kernel"}}
        manifest = dict(files=files, source=dict(application_version="1", commit="abc"), variant=lane.rt.FEATURE)
        idle = dict(active=False, enabled=False, engine_scene=False, engine_shadow_ownership=False,
                    tlas_instances=0, traced_instances=0, debug_flags=0, engine_error="", light_count=0, lights_matched=0)
        home = dict(event="home", build="1|abc", variant=lane.rt.FEATURE, feature=lane.rt.FEATURE, pid=7, time=1,
                    window=[1920, 1080], gpu="NVIDIA", user_args=False, rt_args=False, guard_failed={}, high=True,
                    graphics_mode="high", renderer="forward_plus", driver="vulkan", executable_sha256="exe",
                    package_error="", request=dict(ray_tracing="full", ray_tracing_quality="high"),
                    latch_open=False, engine=idle)
        admission = dict(may_start=True, effective_mode="full", effective_quality="high",
                         self_test={"passed": True}, runtime_reason="shadow_suspended")
        scene = dict(idle, active=True, enabled=True, engine_scene=True, engine_shadow_ownership=True,
                     tlas_instances=300, traced_instances=40, light_count=16, lights_matched=18,
                     samples=1, ambient_samples=4, specular_samples=1, light_samples=4)
        for choice, aircraft in menu.DUSK_AIRCRAFT.items():
            ready = dict(home, event="flight_ready", aircraft=aircraft, route="menu", stock_visual=True,
                         physics=dict(identity=dict(backend="native", binary_sha256="kernel")),
                         landscape="club_field", home_preset="blue_hour", sun_elevation_deg=-4.001,
                         controller=True, latched=True, latch_open=True, admission=admission, lamps_confirmed=False,
                         tick=0, livery="stock")
            end = dict(ready, event="flight_end", engine=scene, seam="integrated", state="SUSPENDED",
                       reason="native_shadows_inactive", scene_live=True, scene_confirmed=False, lamps_confirmed=True,
                       engine_owns_casters=False, owns_aircraft=False, frames_submitted=0, effect_error="",
                       caster_scene={"effective": "engine"}, landing_selected=1, tick=480)
            rows = [home, ready, end, home]
            menu.check_events(rows, manifest, dusk=choice)
            off_home = dict(home, pid=8, time=2, request=dict(ray_tracing="off", ray_tracing_quality="high"))
            raster = dict(off_home, route="menu", aircraft=aircraft, stock_visual=True,
                          physics=ready["physics"], landscape="club_field", home_preset="blue_hour",
                          sun_elevation_deg=-4.001, livery="stock", state="NOT_STARTED",
                          controller=False, latched=False, owns_aircraft=False)
            off = [off_home, dict(raster, event="flight_ready", tick=0),
                   dict(raster, event="flight_end", tick=480), off_home]
            menu.check_events(rows, manifest, dusk=choice, off_control=off)
            for change in (dict(livery="other"), dict(gpu="NVIDIA other"), dict(time=1),
                           dict(engine=dict(idle, light_count=1)), dict(home_preset="night")):
                changed = [dict(event, **change) for event in off]
                with self.subTest(choice=choice, control=change), self.assertRaises(ValueError):
                    menu.check_events(rows, manifest, dusk=choice, off_control=changed)
            for control in (rows, off[:-1], [off_home, off[1], dict(off[2], controller=True), off_home]):
                with self.assertRaises(ValueError):
                    menu.check_events(rows, manifest, dusk=choice, off_control=control)
            with self.assertRaises(ValueError):
                menu.check_events(rows, manifest)  # Never stands in for C.3.
            for bad in (dict(lamps_confirmed=False), dict(home_preset="night"), dict(sun_elevation_deg=45),
                        dict(tick=0), dict(livery="changed"), dict(landing_selected=0),
                        dict(aircraft="other"), dict(scene_confirmed=True), dict(frames_submitted=1),
                        dict(engine=dict(scene, light_samples=1)), dict(engine=dict(scene, lights_matched=0)),
                        dict(physics=dict(identity={"backend": "gdscript_reference"}))):
                with self.subTest(choice=choice, bad=bad), self.assertRaises(ValueError):
                    menu.check_events([home, ready, dict(end, **bad), home], manifest, dusk=choice)
            with self.assertRaises(ValueError):
                menu.check_events([home, ready, end, dict(home, engine=dict(idle, light_count=1))], manifest, dusk=choice)
            if choice == "hx":
                with self.assertRaises(ValueError):
                    menu.check_events([home, ready, dict(end, stock_visual=False), home], manifest, dusk=choice)

    def test_standard_checks_capture_identity_and_actual_physics(self):
        folder = self.attempt / "standard"
        folder.mkdir()
        (folder / "club.png").write_bytes(b"shot")
        identity = {"backend": "native", "binary_sha256": "kernel"}
        scene = dict(camera=dict(viewport=[1920, 1080], mode="close-up"), route="physics-fixed", aircraft=device.STIK,
                     field_data=dict(id="default"), clock_s=0,
                     provenance=dict(build=dict(commit="candidate", variant=lane.rt.FEATURE)),
                     physics_backend=dict(identity=identity))
        report = dict(sha256=sha256(b"shot").hexdigest(), visual_evidence=scene,
                      renderer="gl_compatibility", adapter="NVIDIA")
        receipt = {"source": {"commit": "candidate"},
                   "files": {lane.rt.KERNEL + "/" + lane.rt.KERNEL_DLL: {"sha256": "kernel"}}}
        log = 'OpenGL API 3.3\nGraphics profile: {"active":"standard"}\n'
        with patch.object(device, "checked", return_value=log) as checked, \
                patch.object(device, "read_json", return_value=report):
            args = (self.attempt / "game.exe", folder, False, "NVIDIA", receipt)
            self.assertEqual(device.capture(*args), report["sha256"])
            for bad in (log.replace("standard", "high"), log + "ray_tracing {}", log.replace("OpenGL", "Vulkan")):
                checked.return_value = bad
                with self.assertRaises(ValueError):
                    device.capture(*args)
            checked.return_value = log
            identity["binary_sha256"] = "another kernel"
            with self.assertRaisesRegex(ValueError, "native Stik"):
                device.capture(*args)
            identity["binary_sha256"] = "kernel"
            identity["backend"] = "gdscript_reference"
            with self.assertRaisesRegex(ValueError, "native Stik"):
                device.capture(*args)

    def test_archive_excludes_unrequested_members_and_rechecks_notices(self):
        gate = dict(results="stage-1.json")
        receipt = {"platforms": {"windows": {"verification": {"stage": gate}}}}
        installed = self.root / "app/native/kernel/build-receipt-windows.json"
        installed.parent.mkdir(parents=True)
        installed.write_text(json.dumps(receipt))
        with ZipFile(self.stage / "inputs.zip", "x") as archive:
            for name in [lane.PAIR, *lane.BINARIES, *("godot/" + n for n in lane.rt.NOTICES),
                         "nk/" + lane.MUTANT, "nk/stage-1.json"]:
                archive.writestr(name, b"sample")
        lane.unpack(self.inputs)
        self.assertEqual((self.inputs / "nk" / lane.MUTANT).read_bytes(), b"sample")
        notice = "LICENSE.txt"
        with patch.dict(lane.rt.NOTICES, {notice: sha256(b"sample").hexdigest()}):
            self.assertEqual(lane.rt.engine_notice(self.inputs / lane.PAIR, notice), b"sample")
        with self.assertRaisesRegex(ValueError, "differs from pinned"):
            lane.rt.engine_notice(self.inputs / lane.PAIR, notice)
        with ZipFile(self.stage / "inputs.zip", "a") as archive:
            archive.writestr("../other", b"extra")
        with self.assertRaisesRegex(ValueError, "unexpected RT export"):
            lane.unpack(self.attempt / "other")
        gate["results"] = "../other.json"
        with self.assertRaises(ValueError):
            lane.evidence_files(receipt)

    def test_stale_source_stops_before_unpack_and_copy_must_pass_verify(self):
        lane.common.write_json(self.stage / "source.json", {"commit": "selected"})
        def export(output, *_):
            folder = output / "portable"
            folder.mkdir(parents=True)
            (folder / lane.rt.RECEIPT).write_text("{}")

        with patch.object(lane, "require_attempt"), patch.object(lane, "unpack") as unpack, \
                patch.object(lane.rt, "build_env"), patch.object(lane.rt.release, "source_identity") as identity, \
                patch.object(lane.rt, "export", side_effect=export), \
                patch.object(lane.rt, "verify", side_effect=ValueError("mixed copy")) as verify:
            identity.return_value = {"commit": "changed"}
            with self.assertRaisesRegex(ValueError, "checkout changed"):
                lane.run_partition(self.attempt)
            unpack.assert_not_called()
            identity.return_value = {"commit": "selected"}
            with self.assertRaisesRegex(ValueError, "mixed copy"):
                lane.run_partition(self.attempt)
            verify.assert_called_once_with(self.output / "copy-in-progress", self.inputs / lane.PAIR)
            self.assertFalse((self.output / "verified-copy").exists())


if __name__ == "__main__":
    unittest.main()
