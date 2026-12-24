"""Verify Apple Silicon source and release installations without a target host."""

import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch


SPEC = importlib.util.spec_from_file_location("ground_macos", Path(__file__).with_name("build_macos.py"))
builder = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(builder)


class MacSourceInstall(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        patch_root = patch.object(builder.ground, "ROOT", self.root)
        patch_root.start()
        self.addCleanup(patch_root.stop)
        self.binary = self.root / builder.LIBRARY
        self.binary.write_bytes(b"qualified bytes")
        self.license = self.root / "LICENSE.md"
        self.license.write_text("dependency license")
        self.row = {"source_sha256": builder.ground.source_digest(),
                    "binary_sha256": builder.ground.sha256_file(self.binary)}
        self.receipt = {"development_host_only": True, "platforms": {"macos": self.row}}
        self.install_root = self.root / "app" / builder.SUBDIR

    def test_stages_manual_descriptor_and_verified_dylib_beside_desktop_release(self):
        self.install_root.parent.mkdir(parents=True)
        desktop_receipt = self.install_root.parent / "build-receipt.json"
        desktop_receipt.write_text("desktop receipt")
        builder.install(self.binary, self.receipt, self.license)
        self.assertEqual(desktop_receipt.read_text(), "desktop receipt")
        self.assertTrue((self.install_root / ".gdignore").is_file())
        self.assertEqual((self.install_root / builder.LIBRARY).read_bytes(), self.binary.read_bytes())
        descriptor = (self.install_root / f"{builder.NAME}.gdextension").read_text()
        self.assertEqual(descriptor.split("[libraries]\n")[1].splitlines(),
                         [f'macos.arm64 = "res://{builder.SUBDIR}/{builder.LIBRARY}"'])
        self.assertEqual(json.loads((self.install_root / "build-receipt.json").read_text()), self.receipt)

    def test_release_does_not_replace_source_install_and_rechecks_inputs(self):
        builder.install(self.binary, self.receipt, self.license)
        stage = self.install_root.with_name("macos-release")
        lock = builder.ground.locked.load_lock()
        fields = dict(backend="native", backend_version=lock["backend_version"],
                      solver_version=lock["solver_version"], abi_version=lock["native_abi_version"])
        self.row.update(fields, platform="macos", architecture="arm64",
                        toolchain={"profile": builder.mac.DEFAULT_TOOLCHAIN_PROFILE},
                        engine_sha256=builder.mac.engine_policy.OFFICIAL_ARM64_SHA256,
                        toolchain_sha256="a" * 64)
        self.receipt.update(fields, format="openrc-ground-vehicle-native-receipt")
        builder.install(self.binary, self.receipt, self.license, release=True)
        (stage.parent / "LICENSE.godot-cpp.md").write_bytes(self.license.read_bytes())
        builder.check_release(stage)
        self.assertTrue(json.loads((self.install_root / "build-receipt.json").read_text())["development_host_only"])
        for filename in ("openrc_ground_vehicle.gdextension", builder.LIBRARY, "LICENSE.godot-cpp.md"):
            path = stage / filename
            original = path.read_bytes()
            with self.subTest(filename=filename), self.assertRaises(ValueError):
                path.write_bytes(b"other")
                builder.check_release(stage)
            path.write_bytes(original)
        (stage / "build-receipt.json").write_text(json.dumps(self.receipt))
        with self.assertRaises(ValueError):
            builder.check_release(stage)

    def test_source_and_binary_must_still_match_qualification_before_install(self):
        for key in ("source_sha256", "binary_sha256"):
            with self.subTest(key=key), patch.dict(self.row, {key: "0" * 64}):
                with self.assertRaisesRegex(ValueError, "changed after parity"):
                    builder.install(self.binary, self.receipt, self.license)
                self.assertFalse(self.install_root.exists())


if __name__ == "__main__":
    unittest.main()
