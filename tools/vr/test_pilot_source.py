"""Offline checks for clean pilot inputs in a Git-free staging directory."""

from hashlib import sha256
from pathlib import Path
import subprocess
import tempfile
import unittest

from tools.vr import pilot_source


FILES = {
    "app/project.godot": b"demo\n",
    "app/scenes/start.gd": b"hello\n",
    "tools/vr/session_exit.cpp": b"bridge\n",
    "tools/vr/windows_exit.py": b"tool\n",
}
# Fixed digest of the paths, Git blob IDs and byte counts above.
DIGEST = "691cf2cf154f81b5a494682cac57af61a80d49ce1bb757f79e29eedab73b2378"


class PilotSourceTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        for name, data in FILES.items():
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
        self.source = dict(commit="c" * 40, commit_date="2026-12-29T12:00:00Z", version="v0.8.1",
                           dirty=False, worktree_sha256=sha256(b"").hexdigest())
        self.receipt = dict(source=self.source, inputs_sha256=DIGEST)

    def test_snapshot_binds_content_paths_and_both_bridge_sources(self):
        pilot_source.check_inputs(self.root, self.receipt)
        for name, data in FILES.items():
            with self.subTest(name=name):
                path = self.root / name
                path.write_bytes(data.upper())  # Same size.
                with self.assertRaises(ValueError):
                    pilot_source.check_inputs(self.root, self.receipt, imported=True)
                path.write_bytes(data)
        scene = self.root / "app/scenes/start.gd"
        moved = scene.rename(scene.with_name("other.gd"))
        with self.assertRaises(ValueError):
            pilot_source.check_inputs(self.root, self.receipt)
        moved.unlink()
        with self.assertRaises(ValueError):
            pilot_source.check_inputs(self.root, self.receipt)

    def test_stage_reads_committed_bytes_despite_checkout_conversions(self):
        def git(*args):
            return subprocess.check_output(["git", "-C", str(self.root), *args])

        (self.root / ".gitattributes").write_bytes(b"*.json text eol=crlf\n")
        plane = self.root / "app/data/aircraft/plane.json"
        plane.parent.mkdir(parents=True)
        plane.write_bytes(b"{}\r\n")
        binding = self.root / "assets/aircraft/model-bindings.json"
        binding.parent.mkdir(parents=True)
        binding.write_bytes(b"[]\r\n")
        git("init", "-q")
        git("add", ".")
        tree = git("write-tree").decode().strip()
        receipt = dict(source=dict(self.source, commit=tree), inputs_sha256=pilot_source.committed_inputs(self.root, tree))
        plane.write_bytes(b"uncommitted edit")
        target = self.root / "staging"
        pilot_source.stage(self.root, receipt, target)
        self.assertEqual((target / plane.relative_to(self.root)).read_bytes(), b"{}\n")
        self.assertEqual((target / binding.relative_to(self.root)).read_bytes(), b"[]\n")
        self.assertEqual(plane.read_bytes(), b"uncommitted edit")
        self.assertFalse((target / ".git").exists())
        with self.assertRaises(FileExistsError):
            pilot_source.stage(self.root, receipt, target)

    def test_only_expected_generated_files_are_allowed_after_import(self):
        for name in ("app/.godot/imported/demo.ctex", "app/native/vr_exit/.gdignore",
                     "app/native/vr_exit/openrc_vr_exit.dll", "app/native/vr_exit/LICENSE.godot-cpp.md",
                     "app/native/vr_exit/vr_exit.gdextension"):
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b"generated")
        with self.assertRaises(ValueError):
            pilot_source.check_inputs(self.root, self.receipt)
        pilot_source.check_inputs(self.root, self.receipt, imported=True)
        for name in ("app/override.cfg", "app/native/vr_exit/other.dll", "app/.godot-extra"):
            with self.subTest(name=name):
                extra = self.root / name
                extra.touch()
                with self.assertRaises(ValueError):
                    pilot_source.check_inputs(self.root, self.receipt, imported=True)
                extra.unlink()

    def test_linux_receipt_binds_linux_builder_and_rejects_windows_outputs(self):
        from hashlib import sha1
        script = "tools/vr/build_exit.sh"
        (self.root / script).write_bytes(b"linux")
        files = {name: data for name, data in FILES.items() if name != "tools/vr/windows_exit.py"}
        files[script] = b"linux"
        blobs = {name: [sha1(f"blob {len(data)}\0".encode() + data, usedforsecurity=False).hexdigest(), len(data)]
                 for name, data in files.items()}
        receipt = dict(self.receipt, inputs_sha256=pilot_source.inputs_digest(blobs))
        pilot_source.check_inputs(self.root, receipt, linux=True)
        with self.assertRaises(ValueError):
            pilot_source.check_inputs(self.root, receipt)
        library = self.root / "app/native/vr_exit/libopenrc_vr_exit.so"
        library.parent.mkdir(parents=True)
        library.touch()
        pilot_source.check_inputs(self.root, receipt, imported=True, linux=True)
        library.with_name("openrc_vr_exit.dll").touch()
        with self.assertRaises(ValueError):
            pilot_source.check_inputs(self.root, receipt, imported=True, linux=True)

    def test_only_missing_sidecars_can_be_generated_during_import(self):
        missing = pilot_source.check_inputs(self.root, self.receipt)
        self.assertEqual(missing, {"app/scenes/start.gd.uid"})
        uid = self.root / "app/scenes/start.gd.uid"
        uid.write_text("uid://ab17\n")
        pilot_source.check_inputs(self.root, self.receipt, imported=True, missing_uids=missing)
        with self.assertRaises(ValueError):
            pilot_source.check_inputs(self.root, self.receipt)
        uid.write_text("not a UID")
        with self.assertRaises(ValueError):
            pilot_source.check_inputs(self.root, self.receipt, imported=True, missing_uids=missing)

    def test_import_cache_does_not_hide_links(self):
        cache = self.root / "app/.godot"
        cache.mkdir()
        try:
            (cache / "linked").symlink_to(self.root / "app/project.godot")
        except OSError as error:
            self.skipTest(f"File links unavailable on this host ({error.errno})")
        with self.assertRaisesRegex(ValueError, "Unexpected link"):
            pilot_source.check_inputs(self.root, self.receipt, imported=True)

    def test_incomplete_or_dirty_receipts_are_rejected(self):
        for receipt in ({}, {"source": self.source}, {"inputs_sha256": DIGEST}):
            with self.subTest(keys=receipt.keys()), self.assertRaises((KeyError, ValueError)):
                pilot_source.check_inputs(self.root, receipt)
        for change in (dict(dirty=True), dict(version="v0.8.1-dirty"), dict(commit=""),
                       dict(commit_date=""), dict(worktree_sha256="f" * 64)):
            receipt = dict(self.receipt, source=dict(self.source, **change))
            with self.subTest(change=change), self.assertRaises(ValueError):
                pilot_source.check_inputs(self.root, receipt)
