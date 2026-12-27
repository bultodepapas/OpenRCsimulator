"""DT-INS-11 Windows archive and exact installed inventory checks using tiny fixtures."""
import hashlib
import json
import os
from pathlib import Path
import stat
import tempfile
import unittest
import warnings
import zipfile

if __package__:
    from . import payload
else:
    import payload

from tools.release import legal_notices, manifest


def write_fixture(path: Path) -> dict[str, bytes]:
    files = {name: name.encode("ascii") for name in payload.FILES}
    receipt = {"format": "openrc-native-kernel-package-artifact v1", "platform": "windows",
               "executable_sha256": hashlib.sha256(files[manifest.WINDOWS_EXECUTABLE]).hexdigest(),
               "native_binary_sha256": hashlib.sha256(files[manifest.WINDOWS_KERNEL]).hexdigest()}
    files[payload.RECEIPT] = json.dumps(receipt).encode()
    notices = {name: legal_notices.identity(files["legal/" + name])
               for name in legal_notices.FILENAMES if name != "manifest.json"}
    files["legal/manifest.json"] = json.dumps({
        "format": legal_notices.FORMAT, "source_commit": "a" * 40, "source_worktree_sha256": "b" * 64,
        "files": notices, "source_notices": {name: notices[name] for name in legal_notices.DOCUMENTS},
    }).encode()
    with zipfile.ZipFile(path, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for directory in payload.DIRECTORIES:
            archive.writestr(directory + "/", b"")
        for name, data in files.items():
            archive.writestr(name, data)
    return files


class PayloadTests(unittest.TestCase):
    def setUp(self):
        workspace = tempfile.TemporaryDirectory(prefix="OpenRC instalación ")
        self.addCleanup(workspace.cleanup)
        self.root = Path(workspace.name)
        self.archive = self.root / "portable.zip"
        self.tree = self.root / "game"
        self.include = self.root / "files.iss"
        self.files = write_fixture(self.archive)

    def test_explicit_inno_inventory_and_installed_comparison(self):
        payload.extract(self.archive, self.tree)
        digests = payload.verify(self.archive, self.tree, self.include)
        self.assertEqual(digests, {name: hashlib.sha256(data).hexdigest() for name, data in self.files.items()})
        lines = self.include.read_text(encoding="utf-8-sig").splitlines()
        self.assertEqual(len(lines), len(self.files))
        for name, line in zip(sorted(self.files), lines):
            self.assertIn(f'Source: "{self.tree.resolve() / name}";', line)
            self.assertIn(f"AfterInstall: VerifyPayload('{digests[name]}')", line)
            self.assertIn("Flags: ignoreversion uninsneveruninstall;", line)
            self.assertNotIn("*", line)
        self.assertTrue(any(r'DestDir: "{app}\incoming";' in line for line in lines))
        self.assertTrue(any(r'DestDir: "{app}\incoming\native\kernel";' in line for line in lines))
        self.assertTrue(any(r'DestDir: "{app}\incoming\legal";' in line for line in lines))
        self.assertEqual(sum(r'DestDir: "{app}\incoming\experimental-club";' in line for line in lines), 8)
        self.assertIn("experimental-club/codec.dll", digests)
        self.assertEqual(payload.verify(self.archive, self.tree), digests)
        with self.assertRaises(FileExistsError):
            payload.extract(self.archive, self.tree)
        with self.assertRaises(FileExistsError):
            payload.verify(self.archive, self.tree, self.include)

    def test_reject_before_extracting(self):
        link = zipfile.ZipInfo("legal/link")
        link.external_attr = stat.S_IFLNK << 16
        for extra in ("../escape", "CON", "native/KERNEL/payload.dll", "other/", "other.dll",
                      "native/kernel/hack:stream", "native\\kernel\\file", "OPENRC SIMULATOR.EXE",
                      "OpenRC Simulator.exe.", manifest.WINDOWS_KERNEL, "native/", link):
            with self.subTest(extra=extra):
                write_fixture(self.archive)
                with warnings.catch_warnings(), zipfile.ZipFile(self.archive, "a") as archive:
                    warnings.simplefilter("ignore", UserWarning)
                    archive.writestr(extra, b"malformed")
                with self.assertRaises(ValueError):
                    payload.extract(self.archive, self.tree)
                self.assertFalse(self.tree.exists())

    def test_omitted_native_library_and_corrupt_notices(self):
        for key in (manifest.WINDOWS_KERNEL, "openrc_ground_vehicle.dll", "legal/LICENSE", "legal/README.txt"):
            with self.subTest(key=key):
                files = self.files.copy()
                if key.startswith("legal/"):
                    files[key] += b"modified"
                else:
                    del files[key]
                with zipfile.ZipFile(self.archive, "w") as archive:
                    for name, data in files.items():
                        archive.writestr(name, data)
                with self.assertRaises(ValueError):
                    payload.extract(self.archive, self.tree)
                self.assertFalse(self.tree.exists())

    def test_reject_mismatched_native_receipt_even_when_extraction_matches(self):
        self.files[manifest.WINDOWS_EXECUTABLE] = b"different release"
        with zipfile.ZipFile(self.archive, "w") as archive:
            for name, data in self.files.items():
                archive.writestr(name, data)
        payload.extract(self.archive, self.tree)
        with self.assertRaisesRegex(ValueError, "native receipt"):
            payload.verify(self.archive, self.tree, self.include)
        self.assertFalse(self.include.exists())

    def test_reject_changed_missing_or_added_game_files(self):
        payload.extract(self.archive, self.tree)
        for name in ("run.log", manifest.WINDOWS_KERNEL, "legal/LICENSE"):
            with self.subTest(name=name):
                target = self.tree / name
                target.write_bytes(b"x" * len(self.files.get(name, b"extra")))
                with self.assertRaises(ValueError):
                    payload.verify(self.archive, self.tree, self.include)
                target.unlink()
                if name in self.files:
                    with self.assertRaises(ValueError):
                        payload.verify(self.archive, self.tree, self.include)
                    target.write_bytes(self.files[name])
                self.assertFalse(self.include.exists())

    def test_reject_hardlinked_file(self):
        payload.extract(self.archive, self.tree)
        os.link(self.tree / manifest.WINDOWS_KERNEL, self.root / "other.dll")
        with self.assertRaisesRegex(ValueError, "unsafe game file"):
            payload.verify(self.archive, self.tree)

    @unittest.skipIf(os.name == "nt", "Windows symlink creation requires privileges")
    def test_reject_redirected_directory(self):
        payload.extract(self.archive, self.tree)
        (self.tree / "native").rename(self.root / "other")
        (self.tree / "native").symlink_to(self.root / "other", target_is_directory=True)
        with self.assertRaisesRegex(ValueError, "unsafe game directory"):
            payload.verify(self.archive, self.tree)

    def test_reject_inno_injection_and_include_inside_tree(self):
        payload.extract(self.archive, self.tree)
        with self.assertRaisesRegex(ValueError, "outside"):
            payload.verify(self.archive, self.tree, self.tree / "unexpected.iss")
        bad = self.tree.rename(self.root / "{#unsafe}")
        with self.assertRaisesRegex(ValueError, "Inno source path"):
            payload.verify(self.archive, bad, self.include)
        self.assertFalse(self.include.exists())


if __name__ == "__main__":
    unittest.main()
