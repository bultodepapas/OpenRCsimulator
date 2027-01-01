"""Exercise the private pilot ZIP on a tiny embedded pack, without an XR runtime."""

from hashlib import sha256
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from tools.graphics.raytracing.test_package_windows import embedded
from tools.release import legal_notices
from tools.vr import pilot_kit as kit, pilot_source, windows_export, windows_simulator


class PilotKitTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.target = self.root / "trial.zip"
        self.sdk = self.root / "LICENSE.OpenXR-SDK"
        self.sdk.write_bytes(b"test license")
        self.source = dict(commit="a" * 40, commit_date="2026-01-01T00:00:00Z", version="v0.8.1-1-gaaaaaaa",
                           dirty=False, worktree_sha256=sha256(b"").hexdigest())
        self.pilot = dict(source=self.source, inputs_sha256="b" * 64)
        (self.root / pilot_source.RECEIPT).write_text(json.dumps(self.pilot))
        for name in legal_notices.DOCUMENTS:
            (self.root / name).write_text("Example " + name)
        with patch.object(legal_notices, "tracked_sources", return_value=legal_notices.DOCUMENTS):
            legal_notices.stage(self.root, self.root / "legal", self.source)
        self.folder = self.root / "vr-simulator/windows"
        self.folder.mkdir(parents=True)
        (self.folder / "openrc_vr_exit.dll").write_bytes(b"bridge")
        (self.folder / "LICENSE.godot-cpp.md").write_bytes(b"license")
        self.exe = self.folder / kit.EXE
        self.exe.write_bytes(embedded([
            (b"native/vr_exit/vr_exit.gdextension", b'res://openrc_vr_exit.dll'),
            (b"native/vr_exit/openrc_vr_exit.dll.sha256", sha256(b"bridge").hexdigest().encode()),
            (b"native/vr_exit/LICENSE.godot-cpp.md", b"license"),
            (b"build_info.json", json.dumps(pilot_source.build_info(self.pilot)).encode())
        ]))
        edges = [[281, 523], [115, 357]]
        export = dict(backend="gdscript_reference", xr_focus_hold_tick=24, paused_tick=60,
                      stereo=dict(arrival=edges, pilot=edges, both_eyes_changed=True))
        replay = dict(rows=1201, backend=export["backend"], source_sha256="1" * 64, solver_sha256="2" * 64)
        evidence = dict(partition="vr-simulator", failed=[], pilot=self.pilot, backend=export["backend"],
                        export=export, replay=replay, export_replay=replay, stereo=dict(vr=edges))
        verdict = self.root / "verdict.json"
        verdict.write_text(json.dumps(dict(ok=True, complete=True, evidence=evidence)))
        artifacts = {p.relative_to(self.root).as_posix(): sha256(p.read_bytes()).hexdigest()
                     for p in [verdict, *self.folder.iterdir()]}
        self.data = dict(output=str(self.root), artifacts=artifacts, runner_exit_code=0,
                         outcome="PASSED", evidence="COMPLETE", cleanup="CONFIRMED")
        self.job = dict(state="FINISHED", attempts=[dict(data=self.data)])

    def package(self):
        with patch.object(kit, "NOTICES", {self.sdk.name: sha256(b"test license").hexdigest()}):
            return kit.package(self.job, self.root, self.root, self.target)

    def test_linux_payload_excludes_windows_files_and_preserves_execute_bits(self):
        from tools.vr import linux_pilot
        if not (kit.HERE / "pilot/openrc-vr.sh").stat().st_mode & 0o111:
            self.skipTest("Needs POSIX file modes")
        elf = b"\x7fELF\x02\x01" + bytes(12) + b"\x3e\x00"
        exe = self.folder / linux_pilot.LINUX_EXE
        exe.write_bytes(elf)
        exe.chmod(0o700)
        library = self.folder / linux_pilot.LIBRARY
        library.write_bytes(b"wrong platform")
        with self.assertRaisesRegex(ValueError, "ELF"):
            linux_pilot.binaries(self.folder)
        library.write_bytes(elf)
        pins = linux_pilot.binaries(self.folder)
        with patch.object(kit, "NOTICES", {self.sdk.name: sha256(b"test license").hexdigest()}):
            build = kit.write_archive(self.root, self.root, self.target, self.pilot, self.folder, pins,
                                      "gdscript_reference", linux=True)
        self.assertEqual(build["executable"], exe.name)
        with ZipFile(self.target) as archive:
            legal_notices.verify_archive(archive, required=True)
            self.assertFalse(any(n.endswith((".exe", ".dll", ".cmd")) for n in archive.namelist()))
            for name in (exe.name, "openrc-vr.sh"):
                self.assertTrue(archive.getinfo(name).external_attr >> 16 & 0o100)
            self.assertIn(b"setup", archive.read("README-Linux.txt"))

    def test_private_archive_is_allowlisted_and_bound_to_the_tested_build(self):
        (self.folder / "private.log").write_text("private")
        (self.folder / "openxr_simulator.dll").touch()
        build = self.package()
        with ZipFile(self.target) as archive:
            legal_notices.verify_archive(archive, required=True)
            self.assertEqual(json.loads(archive.read("BUILD.json")), build)
            self.assertEqual(build["game"]["commit"], self.source["commit"])
            self.assertNotIn("private.log", archive.namelist())
            self.assertNotIn("openxr_simulator.dll", archive.namelist())
            self.assertEqual(build["game"]["variant"], "openrc_vr_experimental")
            self.assertEqual(build["executable"], "OpenRC Simulator VR.exe")
            self.assertEqual(build["user_data"], r"%APPDATA%\OpenRC Simulator VR")
            self.assertNotIn("Desktop.cmd", archive.namelist())
            self.assertNotIn("OpenRC Simulator.exe", archive.namelist())
            for name in ("VR Setup.cmd", "Experimental VR.cmd", "README.txt"):
                self.assertIn(b"\r\n", archive.read(name))
            self.assertIn(b"100 m", archive.read("PILOT-CARD.md"))
            for name, value in build["sha256"].items():
                self.assertEqual(sha256(archive.read(name)).hexdigest(), value)
        before = self.target.read_bytes()
        with self.assertRaises(FileExistsError):
            self.package()
        self.assertEqual(before, self.target.read_bytes())

    def test_cold_pass_cannot_authorize_a_pilot_kit(self):
        verdict = self.root / "verdict.json"
        result = json.loads(verdict.read_bytes())
        result["evidence"]["partition"] = "vr-cold"
        verdict.write_text(json.dumps(result))
        self.data["artifacts"]["verdict.json"] = sha256(verdict.read_bytes()).hexdigest()
        with self.assertRaisesRegex(ValueError, "matching pilot export"):
            self.package()
        self.assertFalse(self.target.exists())

    def test_no_kit_with_missing_or_mismatched_executable_replay(self):
        verdict = self.root / "verdict.json"
        saved = verdict.read_bytes()
        for key in ("missing", "null", "malformed", "source_sha256", "solver_sha256", "rows", "backend"):
            result = json.loads(saved)
            evidence = result["evidence"]
            if key == "missing":
                del evidence["export_replay"]
            elif key == "null":
                evidence["export_replay"] = None
            elif key == "malformed":
                for section in ("replay", "export_replay"):
                    evidence[section]["solver_sha256"] = "invalid"
            else:
                evidence["export_replay"][key] = "changed"
            verdict.write_text(json.dumps(result))
            self.data["artifacts"]["verdict.json"] = sha256(verdict.read_bytes()).hexdigest()
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, "executable replay"):
                self.package()
            self.assertFalse(self.target.exists())

    def test_no_kit_without_the_initial_and_recentered_stereo_checks(self):
        verdict = self.root / "verdict.json"
        saved = verdict.read_bytes()
        for stage, key in (("source", "vr"), ("export", "arrival"), ("export", "pilot"),
                           ("export", "both_eyes_changed")):
            result = json.loads(saved)
            data = result["evidence"]
            del (data if stage == "source" else data["export"])["stereo"][key]
            verdict.write_text(json.dumps(result))
            self.data["artifacts"]["verdict.json"] = sha256(verdict.read_bytes()).hexdigest()
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, "stereo"):
                self.package()
            self.assertFalse(self.target.exists())

    def test_no_kit_for_unconfirmed_or_modified_output(self):
        self.sdk.write_bytes(b"other notice")
        with self.assertRaisesRegex(ValueError, "dependency notice"):
            self.package()
        self.sdk.write_bytes(b"test license")
        self.data["evidence"] = "INCOMPLETE"
        with self.assertRaises(ValueError):
            self.package()
        self.data["evidence"] = "COMPLETE"
        self.data["artifacts"]["vr-simulator/windows/" + kit.EXE] = "f" * 64
        with self.assertRaisesRegex(ValueError, "Changed pilot file"):
            self.package()
        (self.root / "verdict.json").write_text("{}")
        with self.assertRaisesRegex(ValueError, "verdict changed"):
            self.package()
        self.assertFalse(self.target.exists())

    def test_separate_simulator_archive_omits_activation_tools(self):
        runtime = self.root / "OpenXR-Simulator-v1.7.1-windows.zip"
        names = ("openxr_simulator.dll", "openxr_simulator.json", "LICENSE")
        with ZipFile(runtime, "x") as archive:
            for name in (*names, "Activate Simulator.cmd"):
                archive.writestr(name, "fixture")
        with patch.multiple(windows_simulator, ARCHIVE=runtime, SHA256=sha256(runtime.read_bytes()).hexdigest()):
            kit.simulator_addon(self.target)
            with ZipFile(self.target) as archive:
                self.assertEqual(set(archive.namelist()), {"Simulated VR.cmd", "SIMULATOR.txt",
                                                           *(runtime.stem + "/" + name for name in names)})
                self.assertIn(runtime.stem.encode(), archive.read("Simulated VR.cmd"))
            runtime.write_bytes(b"changed")
            with self.assertRaisesRegex(ValueError, "digest"):
                kit.simulator_addon(self.root / "bad.zip")

    def test_refuse_wrong_commit_or_license_and_missing_proof(self):
        with self.assertRaises(ValueError):
            windows_export.validate(self.exe)
        self.source["commit"] = "f" * 40
        with self.assertRaisesRegex(ValueError, "identity"):
            windows_export.validate(self.exe, self.pilot)
        (self.folder / "LICENSE.godot-cpp.md").write_bytes(b"other")
        with self.assertRaisesRegex(ValueError, "license"):
            windows_export.validate(self.exe, self.pilot)


if __name__ == "__main__":
    unittest.main()
