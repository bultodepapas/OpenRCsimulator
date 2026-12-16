"""Portable fixtures: profile isolation and requested renderer are hard gates."""
from __future__ import annotations

import hashlib
from pathlib import Path
import tempfile
import unittest

import catalog
from godtest import parser, plan
from runner import audio_output, check_frozen, rendering_options
from tools.godtest.isolation import prepare_macos_launch


class PlatformTests(unittest.TestCase):
    def test_platform_renderer_defaults_and_explicit_apis(self):
        manifest = catalog.scenario("runway-menus")
        self.assertEqual(rendering_options(manifest, "darwin"), {"rendering_method": "mobile", "rendering_driver": "metal"})
        for host in ("linux", "win32"):
            self.assertEqual(rendering_options(manifest, host), {"rendering_method": "forward_plus", "rendering_driver": "vulkan"})
        with self.assertRaisesRegex(ValueError, "Metal"):
            rendering_options(dict(manifest, rendering_driver="metal"), "linux")
        with self.assertRaisesRegex(ValueError, "Compatibility"):
            rendering_options(dict(manifest, rendering_method="gl_compatibility", rendering_driver="vulkan"), "win32")

    def test_render_thread_override_is_optional_and_retained_across_the_tour(self):
        self.assertNotIn("render_thread", catalog.scenario("runway-menus"))
        for mode in ("safe", "separate"):
            cases = plan(parser().parse_args(["performance-tour", "--render-thread", mode, "--dry-run"]))
            self.assertEqual({case["render_thread"] for case in cases}, {mode})
        with self.assertRaisesRegex(ValueError, "render_thread"):
            catalog.scenario("runway-menus", {"render_thread": "auto"})

    def test_linux_without_playback_device_uses_paced_dummy_audio(self):
        with tempfile.TemporaryDirectory() as raw:
            sound = Path(raw)
            self.assertEqual(audio_output("linux", sound / "absent")["driver"], "dummy")
            (sound / "controlC0").touch()
            (sound / "pcmC0D0c").touch()  # capture only
            self.assertEqual(audio_output("linux", sound)["driver"], "dummy")
            (sound / "pcmC0D0p").touch()
            self.assertEqual(audio_output("linux", sound)["driver"], "platform_default")
        for host in ("win32", "darwin"):
            self.assertEqual(audio_output(host, Path("/nonexistent"))["driver"], "platform_default")

    def test_graphics_profile_option_is_validated_and_kept_for_every_tour_case(self):
        cases = plan(parser().parse_args(["performance-tour", "--repeats", "1", "--graphics", "automatic", "--dry-run"]))
        self.assertEqual({case["graphics"] for case in cases}, {"automatic"})
        self.assertNotIn("graphics", catalog.scenario("runway-menus"))
        with self.assertRaisesRegex(ValueError, "graphics"):
            catalog.scenario("runway-menus", {"graphics": "minimal"})
        with self.assertRaises(SystemExit):
            parser().parse_args(["performance-tour", "--graphics", "minimal"])

    def test_three_aircraft_roster_cannot_be_reduced(self):
        cases = plan(parser().parse_args(["performance-tour", "--repeats", "2", "--dry-run"]))
        self.assertEqual([item["aircraft"] for item in cases], list(catalog.TOUR_AIRCRAFT) * 2)
        for case in cases:
            self.assertEqual(case["phases"], catalog.TOUR_PHASES)
            self.assertTrue(case["watch_frames"] and case["require_native"] and case["monitor_hardware"])
        for options in ({"monitor_hardware": False}, {"aircraft": catalog.STIK}, {"start": "runway"}):
            with self.assertRaises(ValueError):
                catalog.performance_tour(options)

    def test_fixed_render_scale_reaches_every_tour_case_and_rejects_invalid_values(self):
        args = parser().parse_args(["performance-tour", "--render-scale", "75", "--graphics", "automatic", "--dry-run"])
        self.assertEqual({case["render_scale"] for case in plan(args)}, {75})
        self.assertNotIn("render_scale", catalog.scenario("runway-menus"))
        for value in (True, 75.0, 74, "75"):
            with self.subTest(value=value), self.assertRaisesRegex(ValueError, "render_scale"):
                catalog.scenario("runway-menus", {"render_scale": value})

    def test_dynamic_resolution_reaches_every_tour_case_and_needs_rendered_flight(self):
        cases = plan(parser().parse_args(["performance-tour", "--dynamic-resolution-fps", "60", "--dry-run"]))
        self.assertEqual({case["dynamic_resolution_fps"] for case in cases}, {60})
        self.assertTrue(all(case["require_native"] for case in cases))
        for overrides in ({"headless": True}, {"render_scale": 75}, {"max_fps": 30},
                          {"rendering_method": "gl_compatibility"}, {"phases": ["startup", "shutdown"]},
                          {"graphics": "automatic"}, {"dynamic_resolution_fps": True}):
            with self.subTest(overrides=overrides), self.assertRaisesRegex(ValueError, "dynamic resolution|dynamic_resolution_fps"):
                catalog.scenario("runway-menus", {"dynamic_resolution_fps": 60, **overrides})

    def test_cadence_requires_explicit_gl_and_keeps_fixed_controls(self):
        args = ["performance-tour", "--rendering-method", "gl_compatibility", "--rendering-driver", "opengl3",
                "--dynamic-resolution-source", "rendered_frame_interval", "--dry-run"]
        with self.assertRaisesRegex(ValueError, "explicit target"):
            plan(parser().parse_args(args))
        for target, scale in ((30, 75), (0, 67)):
            cases = plan(parser().parse_args(args + ["--dynamic-resolution-fps", str(target), "--render-scale", str(scale)]))
            self.assertEqual({case["dynamic_resolution_source"] for case in cases}, {"rendered_frame_interval"})
        for overrides in ({"headless": True}, {"rendering_method": "mobile"}, {"rendering_driver": "vulkan"},
                          {"render_scale": 67}, {"max_fps": 30}, {"dynamic_resolution_source": "unknown"}):
            with self.subTest(overrides=overrides), self.assertRaisesRegex(ValueError, "dynamic resolution"):
                catalog.validate({**cases[0], "render_scale": 75, "dynamic_resolution_fps": 60, **overrides})

    def test_car_and_airship_accept_rendered_cadence_pairs_only(self):
        options = dict(rendering_method="gl_compatibility", rendering_driver="opengl3", render_scale=75,
                       dynamic_resolution_source="rendered_frame_interval")
        for name in ("bisonte-drive", "nitro-drive", "blimp-cruise"):
            for fps in (0, 30):
                case = catalog.scenario(name, dict(options, dynamic_resolution_fps=fps))
                self.assertEqual(case["dynamic_resolution_fps"], fps)
                with self.assertRaises(ValueError):
                    catalog.validate(dict(case, headless=True))
                with self.assertRaises(ValueError):
                    catalog.scenario(name, {"dynamic_resolution_fps": fps})
        with self.assertRaises(ValueError):
            catalog.scenario("blimp-cruise", dict(options, dynamic_resolution_fps=30, require_native=True))

    def test_cadence_campaign_expands_adjacent_fixed_adaptive_pairs(self):
        args = ["campaign", "bisonte-drive", "nitro-drive", "blimp-cruise", "--cadence-pair", "30"]
        cases = plan(parser().parse_args(args + ["--sample-s", "8", "--repeats", "2"]))
        self.assertEqual([c["id"] for c in cases], [name for name in args[1:4] for _ in range(2)] * 2)
        for fixed, adaptive in zip(cases[::2], cases[1::2]):
            self.assertEqual(fixed["dynamic_resolution_fps"], 0)
            self.assertEqual(fixed["render_scale"], 75)
            self.assertEqual((fixed["graphics"], fixed["scene_detail"], fixed["sky"]), ("automatic", "low", "classic"))
            self.assertEqual(fixed["require_native"], fixed["aircraft"] != catalog.AIRSHIP)
            self.assertEqual(fixed["dynamic_resolution_source"], "rendered_frame_interval")
            self.assertEqual(adaptive, dict(fixed, dynamic_resolution_fps=30))
        fixed, adaptive = plan(parser().parse_args(["campaign", "bisonte-drive", "--cadence-pair", "60",
                                                   "--render-scale", "85", "--graphics", "fixed"]))
        self.assertTrue(fixed["require_native"])
        self.assertEqual(fixed["graphics"], "fixed")
        self.assertEqual((adaptive["render_scale"], adaptive["dynamic_resolution_fps"]), (85, 60))
        with self.assertRaises(ValueError):
            plan(parser().parse_args(args[:-1] + ["60", "--max-fps", "30"]))
        for flags in (["--headless"], ["--render-scale", "67"], ["--rendering-method", "mobile"],
                      ["--rendering-driver", "vulkan"], ["--dynamic-resolution-fps", "0"],
                      ["--dynamic-resolution-source", "completed_gpu"], ["--phase", "loading"]):
            with self.subTest(flags=flags), self.assertRaises(ValueError):
                plan(parser().parse_args(args + flags))
        with self.assertRaises(ValueError):
            plan(parser().parse_args(["campaign", "stik-club", "--cadence-pair", "30", "--captures"]))

    def test_native_panel_requires_borderless_and_product_vsync_values(self):
        with self.assertRaisesRegex(ValueError, "borderless"):
            catalog.scenario("runway-menus", {"resolution": [3024, 1964]})
        self.assertEqual(catalog.scenario("runway-menus", {"resolution": [3024, 1964], "window_mode": "borderless"})["resolution"], [3024, 1964])
        for value in ("adaptive", "mailbox", [], True):
            with self.assertRaises(ValueError):
                catalog.scenario("runway-menus", {"vsync_mode": value})

    def _snapshot(self, root, extra=""):
        source = root / "source"
        (source / "app/.godot/imported").mkdir(parents=True)
        files = {"app/project.godot": '[application]\nconfig/name="OpenRC Simulator"\n' + extra + '\n[rendering]\nrendering_method="mobile"\n',
                 "app/main.gd": "# immutable runtime fixture\n"}
        imports = {"app/.godot/imported/a.ctex": "immutable cache"}
        for name, data in {**files, **imports}.items():
            (source / name).write_text(data, encoding="utf-8")
        digest = lambda name: hashlib.sha256((source / name).read_bytes()).hexdigest()
        return {"format": "openrc-godtest-source-v1", "root": str(source),
                "files": {name: digest(name) for name in files}, "imports": {name: digest(name) for name in imports},
                "source_digest": "canonical", "project_mutated": False}

    def test_mac_isolation_changes_only_launch_name_and_preserves_shared_snapshot(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            snapshot = self._snapshot(root)
            run = root / "run"
            run.mkdir()
            launched = prepare_macos_launch(snapshot, run, user_home=root / "home")
            self.assertEqual(check_frozen(snapshot), [])
            self.assertEqual(check_frozen(launched), [])
            changed = [name for name in snapshot["files"] if snapshot["files"][name] != launched["files"][name]]
            self.assertEqual(changed, ["app/project.godot"])
            self.assertEqual(snapshot["imports"], launched["imports"])
            receipt = launched["profile_isolation"]
            self.assertTrue(Path(receipt["user_dir"]).is_dir())
            self.assertIn("OpenRC-GodTest-", receipt["project_name"])
            self.assertFalse(receipt["player_profile_touched"])
            canonical = (Path(snapshot["root"]) / "app/project.godot").read_text()
            actual = (Path(launched["root"]) / "app/project.godot").read_text()
            self.assertEqual(actual.replace(receipt["project_name"], "OpenRC Simulator"), canonical)

    def test_mac_refuses_name_overrides_and_custom_player_paths(self):
        for extra in ('config/name.macos="OpenRC Simulator"\n', 'config/use_custom_user_dir=true\n',
                      'config/project_settings_override="user://override.cfg"\n'):
            with self.subTest(extra=extra), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary)
                snapshot = self._snapshot(root, extra)
                run = root / "run"
                run.mkdir()
                with self.assertRaises(ValueError):
                    prepare_macos_launch(snapshot, run, user_home=root / "home")
                self.assertFalse((run / "mac-source").exists())
                self.assertEqual(check_frozen(snapshot), [])

    def test_user_manifest_cannot_choose_the_macos_profile(self):
        with self.assertRaisesRegex(ValueError, "unknown manifest"):
            catalog.scenario("runway-menus", {"isolated_user_dir": "/Users/player/Library/Application Support/Godot/app_userdata/OpenRC Simulator"})


if __name__ == "__main__":
    unittest.main()
