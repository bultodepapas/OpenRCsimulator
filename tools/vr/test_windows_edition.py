"""Check the real Windows preset and the lifetime of the VR-only settings."""

from configparser import ConfigParser
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from tools.vr import flight_match, windows_edition as edition


class WindowsEditionTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.app = Path(temp.name) / "app"
        self.app.mkdir()
        source = Path(__file__).resolve().parents[2] / "app"
        self.project = self.app / "project.godot"
        self.presets = self.app / "export_presets.cfg"
        self.originals = {file: (source / file.name).read_bytes() for file in (self.project, self.presets)}
        for path, data in self.originals.items():
            path.write_bytes(data)

    def assert_restored(self):
        for path, data in self.originals.items():
            self.assertEqual(path.read_bytes(), data)

    def test_vr_is_a_separate_export_with_its_own_boot_and_profile(self):
        original = ConfigParser(interpolation=None)
        original.read(self.presets, encoding="utf-8")
        desktop, = (original[s] for s in original if original[s].get("name") == '"Windows"')
        with edition.staged(self.app):
            presets = ConfigParser(interpolation=None)
            presets.read(self.presets, encoding="utf-8")
            self.assertEqual(presets.sections(), ["preset.0", "preset.0.options"])
            base = presets["preset.0"]
            options = presets["preset.0.options"]
            self.assertEqual(base["name"], '"Windows VR Experimental"')
            self.assertEqual(base["custom_features"], '"openrc_vr_experimental"')
            self.assertEqual(base["export_path"], '""')
            self.assertEqual(base["script_export_mode"], "0")
            self.assertIn("tests/*", base["exclude_filter"])
            for key in ("export_filter", "include_filter", "exclude_filter"):
                self.assertEqual(base[key], desktop[key])
            self.assertEqual(options["application/product_name"], '"OpenRC Simulator VR"')
            self.assertEqual(options["binary_format/embed_pck"], "true")
            self.assertEqual(options["binary_format/architecture"], '"x86_64"')
            settings = self.project.read_text(encoding="utf-8")
            for line in ('config/name="OpenRC Simulator VR"', "config/use_custom_user_dir=true",
                         'config/custom_user_dir_name="OpenRC Simulator VR"', 'renderer/rendering_method="mobile"',
                         'rendering_device/driver.windows="vulkan"', "[xr]", "openxr/enabled=true",
                         "openxr/startup_alert=false", "openxr/reference_space=1", "shaders/enabled=true"):
                self.assertIn(line, settings.splitlines())
            self.assertNotIn("user://renderer.cfg", settings)
            project = ConfigParser()
            project.read_string(settings[settings.index("[xr]"):])
            self.assertTrue(project.getboolean("xr", "shaders/enabled"))
        self.assert_restored()

    def test_linux_keeps_its_own_preset_and_uses_the_same_vr_profile(self):
        original = ConfigParser(interpolation=None)
        original.read(self.presets, encoding="utf-8")
        desktop, = (s for s in original if original[s].get("name") == '"Linux"')
        with edition.staged(self.app, linux=True):
            cfg = ConfigParser(interpolation=None)
            cfg.read(self.presets, encoding="utf-8")
            self.assertEqual(cfg.sections(), ["preset.0", "preset.0.options"])
            self.assertEqual(dict(cfg["preset.0.options"]), dict(original[desktop + ".options"]))
            self.assertEqual(dict(cfg["preset.0"]), dict(original[desktop], name='"Linux VR Experimental"',
                             custom_features='"openrc_vr_experimental"', script_export_mode="0", export_path='""'))
            self.assertIn('config/custom_user_dir_name="OpenRC Simulator VR"', self.project.read_text())
        self.assert_restored()

    def test_failed_export_also_restores_both_files(self):
        with self.assertRaisesRegex(RuntimeError, "simulated failure"):
            with edition.staged(self.app):
                raise RuntimeError("simulated failure")
        self.assert_restored()

    def test_rejects_checkout_and_stale_overrides_before_writing(self):
        for path in (self.app.parent / ".git", self.app / "override.cfg", self.app / "project.binary"):
            with self.subTest(path=path):
                path.touch()
                with self.assertRaisesRegex(ValueError, "private export copy"), edition.staged(self.app):
                    self.fail("invalid staging directory")
                self.assert_restored()
                path.unlink()

    def test_different_pack_and_source_flights_stop_before_replay(self):
        root = self.app.parent
        test = Path("app/tests/test_vr_flight.gd")
        (root / test).parent.mkdir()
        (root / test).write_bytes((Path(__file__).resolve().parents[2] / test).read_bytes())
        pack = root / edition.EXE
        pack.touch()

        def run(command, folder, *, label, **kwargs):
            log = root / (label + ".log")
            self.assertIn(label, ("pack", "source"))
            if label == "pack":
                self.assertIn("--main-pack", command)
                self.assert_restored()
            else:
                self.assertIn("--path", command)
                self.assertIn("shaders/enabled=true", self.project.read_text())
            digest = ("a" if label == "pack" else "b") * 64
            log.write_text("".join(f"VR={flag} backend=native ticks=1200 final NED=[]\n"
                                   f"VR_FLIGHT numeric_sha256={digest}\n" for flag in ("false", "true")))
            return dict(ok=True, complete=True, log=str(log))

        argv = ["flight_match", "--godot", __file__, "--source", str(root), "--pack", str(pack)]
        with patch("sys.platform", "linux"), patch("sys.argv", argv), \
                patch.object(flight_match.tempfile, "mkdtemp", return_value=str(root)), \
                patch.object(flight_match, "run_checked", side_effect=run), \
                self.assertRaisesRegex(ValueError, "differs"):
            flight_match.main()
        self.assert_restored()

    def test_linux_replays_the_same_recording_with_both_readers(self):
        root = self.app.parent
        test = Path("app/tests/test_vr_flight.gd")
        (root / test).parent.mkdir()
        (root / test).write_bytes((Path(__file__).resolve().parents[2] / test).read_bytes())
        pack = root / edition.LINUX_EXE
        pack.touch(mode=0o700)
        commands = {}
        recording = root / "XDG_DATA_HOME" / edition.PRODUCT / "test.orfl"

        def run(command, folder, *, label, **kwargs):
            commands[label] = command
            log = root / (label + ".log")
            if label == "source":
                recording.parent.mkdir()
                recording.touch()
            log.write_text("".join(f"VR={flag} backend=native ticks=1200 final NED=[]\n"
                                   f"VR_FLIGHT numeric_sha256={'a' * 64}\n" for flag in ("false", "true")))
            return dict(ok=True, complete=True, log=str(log))

        argv = ["flight_match", "--godot", __file__, "--source", str(root), "--pack", str(pack),
                "--replay-pack", "--replay-linux"]
        with patch("sys.platform", "linux"), patch("sys.argv", argv), \
                patch.object(flight_match.tempfile, "mkdtemp", return_value=str(root)), \
                patch.object(flight_match, "run_checked", side_effect=run), \
                patch.object(flight_match, "verify_replay", return_value={"rows": 1201}) as source, \
                patch.object(flight_match, "verify_export_replay") as verify:
            flight_match.main()
        self.assertEqual(commands["pack-replay"][1:3], ["--main-pack", str(pack)])
        self.assertEqual(commands["linux-replay"], [str(pack), *flight_match.replay_args(recording, root / "linux-replay")])
        self.assertEqual([c.args for c in verify.call_args_list],
                         [(root / name, recording, source.return_value) for name in ("pack-replay", "linux-replay")])
        self.assert_restored()

    def test_changed_desktop_settings_fail_closed(self):
        with self.assertRaisesRegex(ValueError, "desktop project setting"):
            edition._project(self.project.read_text(encoding="utf-8").replace("gl_compatibility", "forward_plus"))
        with self.assertRaisesRegex(ValueError, "standard embedded"):
            edition._preset(self.presets.read_text(encoding="utf-8").replace('custom_features=""', 'custom_features="rt"'))


if __name__ == "__main__":
    unittest.main()
