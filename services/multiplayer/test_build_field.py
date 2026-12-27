"""MP-PUB-02. Stage a Linux trial using small fixtures without launching them."""
import json
from pathlib import Path
import runpy
import tempfile
import unittest

import build_field


class FieldStageTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        root = Path(temporary.name).resolve()
        self.field = root / "field.x86_64"
        self.output = root / "runtime"
        self.template = root / "linux_release.x86_64"
        self.kernel = root / "native/kernel"
        self.kernel.mkdir(parents=True)
        package = runpy.run_path(str(build_field.PACKAGE))
        self.descriptor = self.kernel / "openrc_native_kernel.gdextension"
        self.library = self.kernel / "libopenrc_native_kernel.so"
        self.receipt = self.kernel / "package-receipt.json"
        self.license = self.kernel / "LICENSE.godot-cpp.md"
        self.descriptor.write_text(package["DESCRIPTOR"])
        for path in self.field, self.library, self.template, self.license:
            path.write_bytes(path.name.encode())
        sha = package["sha"]
        self.receipt.write_text(json.dumps(dict(format=package["ARTIFACT_FORMAT"],
                                                executable_sha256=sha(self.field),
                                                native_binary_sha256=sha(self.library),
                                                template_sha256=sha(self.template))))

    def stage(self):
        build_field.stage_linux(self.field, self.output, self.template)

    def test_relocate(self):
        (self.kernel / "unrelated.so").touch()
        self.stage()
        executable = self.output / "godot"
        self.assertEqual(executable.read_bytes(), self.field.read_bytes())
        self.assertEqual(executable.stat().st_mode & 0o777, 0o700)
        kernel = self.output / "native/kernel"
        self.assertEqual({path.name for path in kernel.iterdir()},
                         {path.name for path in (self.descriptor, self.library, self.receipt, self.license)})

    def test_refuse_mismatches(self):
        for path in self.field, self.template, self.library, self.descriptor, self.receipt:
            with self.subTest(path=path.name):
                original = path.read_bytes()
                path.write_bytes(b"{}")
                with self.assertRaises(ValueError):
                    self.stage()
                self.assertFalse(self.output.exists())
                path.write_bytes(original)

    def test_refuse_missing_and_redirected_inputs(self):
        for path in self.license, self.library, self.field:
            with self.subTest(path=path.name):
                moved = path.rename(path.with_suffix(".moved"))
                with self.assertRaises(ValueError):
                    self.stage()
                path.symlink_to(moved)
                with self.assertRaises(ValueError):
                    self.stage()
                self.assertFalse(self.output.exists())
                path.unlink()
                moved.rename(path)


if __name__ == "__main__":
    unittest.main()
