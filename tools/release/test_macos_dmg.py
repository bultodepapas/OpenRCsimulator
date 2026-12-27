"""Portable controls for DT-INS-22. Apple tools and Finder still need a Mac."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest import mock

from tools.release import macos_dmg as dmg


@unittest.skipIf(os.name == "nt", "Finder layout requires POSIX symlinks and permissions")
class DiskImageTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        self.guide = root / dmg.GUIDE
        self.guide.write_text("First open")
        self.folder = root / dmg.FOLDER
        self.executable = Path("OpenRC Simulator.app/Contents/MacOS/OpenRC Simulator")
        self.receipt = Path("OpenRC Simulator.app.openrc-reference-receipt")
        for file in (self.executable, self.receipt, Path("legal/LICENSE")):
            path = self.folder / file
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"fixture")
        (self.folder / self.executable).chmod(0o755)
        self.expected = dmg.inventory(self.folder)
        self.mount = root / "mount"
        self.mount.mkdir()
        options = dmg.layout(self.folder, self.guide)
        for name in options["files"]:
            if Path(name).is_dir():
                shutil.copytree(name, self.mount / Path(name).name)
            else:
                shutil.copy(name, self.mount)
        for name, target in options["symlinks"].items():
            (self.mount / name).symlink_to(target)

    def check_image(self):
        return dmg.check_mount(self.mount, self.expected, self.guide)

    def test_writable_image_reserves_space_for_partition_and_journal(self):
        # Sparse fixture for the 3.1 GB v0.6.14 payload that overflowed automatic sizing.
        with (self.folder / "pack").open("wb") as pack:
            pack.truncate(3_109_875_031)
        size = dmg.layout(self.folder, self.guide)["size"]
        self.assertTrue(size.endswith("m"))
        self.assertGreaterEqual(int(size[:-1]) * 1024**2, 3_109_875_031 + 512 * 1024**2)

    @mock.patch.object(shutil, "which", return_value="/usr/bin/syspolicy_check")
    @mock.patch.object(subprocess, "run")
    def test_distribution_reason_survives_a_nonzero_exit(self, run, which):
        run.side_effect = [subprocess.CompletedProcess([], 0),
                           subprocess.CompletedProcess([], 3, "", "rejected"),
                           subprocess.CompletedProcess([], 70, '{"output":["Notary Ticket Missing"]}', "note")]
        result = self.check_image()
        self.assertEqual(result["exit"], 3)
        self.assertEqual(result["distribution"]["exit"], 70)
        self.assertIn("Notary Ticket Missing", result["distribution"]["output"])
        self.assertEqual(run.call_args.args[0][1], "distribution")

    @mock.patch.object(shutil, "which", return_value=None)
    @mock.patch.object(subprocess, "run")
    def test_assessment_rejection_is_recorded_separately(self, run, which):
        run.return_value = subprocess.CompletedProcess([], 3, "", "rejected")
        self.assertEqual(self.check_image(), {"exit": 3, "output": "rejected"})
        self.assertEqual(run.call_args_list[0].args[0][0], "codesign")
        self.assertTrue(run.call_args_list[0].kwargs["check"])
        self.assertEqual(run.call_args_list[1].args[0][0], "spctl")

    @mock.patch.object(dmg.smoke, "verify_club_signatures", side_effect=ValueError("bad signature"))
    @mock.patch.object(subprocess, "run")
    def test_mounted_club_requires_its_own_signatures(self, run, signatures):
        mounted = self.mount / dmg.FOLDER
        for directory in (self.folder, mounted):
            club = directory / "experimental-club"
            club.mkdir()
            (club / "codec.dylib").write_bytes(b"fixture")
        self.expected = dmg.inventory(self.folder)
        with self.assertRaisesRegex(ValueError, "bad signature"):
            self.check_image()
        signatures.assert_called_once_with(mounted)

    def test_missing_receipt(self):
        (self.mount / dmg.FOLDER / self.receipt).unlink()
        with self.assertRaisesRegex(ValueError, "mounted files"):
            self.check_image()

    def test_changed_notices(self):
        (self.mount / dmg.FOLDER / "legal/LICENSE").write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError, "mounted files"):
            self.check_image()

    def test_executable_bit(self):
        (self.mount / dmg.FOLDER / self.executable).chmod(0o644)
        with self.assertRaisesRegex(ValueError, "permissions"):
            self.check_image()

    def test_injected_link(self):
        (self.mount / dmg.FOLDER / "extra").symlink_to(self.folder)
        with self.assertRaisesRegex(ValueError, "unexpected payload link"):
            self.check_image()

    def test_bad_destination(self):
        link = self.mount / "Applications"
        link.unlink()
        link.symlink_to(self.folder)
        with self.assertRaisesRegex(ValueError, "Applications link"):
            self.check_image()

    @mock.patch.object(subprocess, "run")
    def test_detach_after_failed_verification(self, run):
        mount = self.mount.parent / "new mount"
        image = mount.with_suffix(".dmg")
        with mock.patch.object(dmg, "check_mount", side_effect=ValueError("rejected")):
            with self.assertRaisesRegex(ValueError, "rejected"):
                dmg.verify_image(image, mount, self.expected, self.guide)
        self.assertEqual(run.call_args_list[-1], mock.call(["hdiutil", "detach", mount], check=True))

    @mock.patch.object(subprocess, "run")
    def test_failed_attachment_does_not_detach_another_volume(self, run):
        mount = self.mount.parent / "new mount"
        run.side_effect = [None, subprocess.CalledProcessError(1, "attach")]
        with self.assertRaises(subprocess.CalledProcessError):
            dmg.verify_image(mount.with_suffix(".dmg"), mount, self.expected, self.guide)
        self.assertEqual(run.call_count, 2)
