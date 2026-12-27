"""Checks for the native-to-export artifact transfer."""
import hashlib
import json
from pathlib import Path
import tempfile
import unittest
import zipfile

from desktop_package import WINDOWS_FILES, check


class DesktopPackageTest(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.root = Path(work.name)

    def windows(self):
        for name in WINDOWS_FILES - {"build.json", "quiche-notices.zip"}:
            (self.root / name).write_bytes(b"runtime")
        digest = hashlib.sha256(b"runtime").hexdigest()
        with zipfile.ZipFile(self.root / "quiche-notices.zip", "w") as archive:
            archive.writestr("quiche/receipt.json", json.dumps({
                "target": "x86_64-pc-windows-msvc", "files": {"lib/openrc_quiche.dll": digest}}))

    def test_exact_checkout_and_inventory(self):
        self.windows()
        check(self.root, "windows", "a" * 40, seal=True)
        check(self.root, "windows", "a" * 40)
        with self.assertRaises(ValueError):
            check(self.root, "windows", "b" * 40)
        (self.root / "codec.dll").write_bytes(b"replacement")
        with self.assertRaises(ValueError):
            check(self.root, "windows", "a" * 40)

    def test_refuse_extra_files_and_wrong_library_before_sealing(self):
        self.windows()
        key = self.root / "pilot.key"
        key.write_bytes(b"fixture")
        with self.assertRaises(ValueError):
            check(self.root, "windows", "a" * 40, seal=True)
        key.unlink()
        (self.root / "openrc_quiche.dll").write_bytes(b"other")
        with self.assertRaises(ValueError):
            check(self.root, "windows", "a" * 40, seal=True)

    def test_mac_nested_files(self):
        (self.root / "codec.dylib").write_bytes(b"runtime")
        notices = self.root / "quiche/notices"
        notices.mkdir(parents=True)
        notice = notices / "LICENSE"
        notice.write_bytes(b"license")
        check(self.root, "macos", "a" * 40, seal=True)
        check(self.root, "macos", "a" * 40)
        notice.unlink()
        with self.assertRaises(ValueError):
            check(self.root, "macos", "a" * 40)
