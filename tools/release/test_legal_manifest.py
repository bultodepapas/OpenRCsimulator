"""Portable notice handoff integration; synthetic packages do not qualify platforms."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

if __package__:
    from . import manifest
    from .test_manifest import prepare_repository
    from .test_macos_reference_receipt import rewrite_zip, write_fixture_zip
else:
    import manifest
    from test_manifest import prepare_repository
    from test_macos_reference_receipt import rewrite_zip, write_fixture_zip


class LegalManifestTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="openrc legal handoff ")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        editor, templates, self.env = prepare_repository(self.root)
        source = manifest.source_identity(self.root, self.env)
        paths = {name: self.root / name for name in manifest.SOURCE_INPUTS}
        paths.update({"template/" + name: templates / name for name in manifest.TEMPLATES})
        paths.update(manifest.desktop_template_inputs(self.root, templates))
        paths["editor"] = editor
        for name in ("zip", "readelf"):
            tool = self.root / ".cache" / name
            tool.write_text("synthetic tool identity; never executed")
            paths["tool/" + name] = tool
        self.captured = {
            "format": "openrc-release-inputs-v1", "source": source, "engine_version": "fixture.engine",
            "inputs": {name: manifest.file_info(path) for name, path in paths.items()},
            "paths": {name: str(path.resolve()) for name, path in paths.items()},
            "build": {"host": "portable synthetic fixture", "python": "fixture",
                      "ci": {key: self.env.get(key) for key in manifest.CI_KEYS}},
        }
        self.output = self.root / "export with spaces"
        self.output.mkdir()
        self.snapshot = self.output / manifest.SNAPSHOT
        manifest.write_new(self.snapshot, manifest.json_text(self.captured))
        self.notices = self.output / "linux/legal"
        self.expected = manifest.legal_notices.stage(self.root, self.notices, source)
        self.names = manifest.artifact_names(source["version"])
        for name in self.names[:2]:
            with zipfile.ZipFile(self.output / name, "w") as archive:
                archive.writestr("synthetic-program", b"not a native executable")
                manifest.legal_notices.append_to_zip(archive, self.notices)
        original_mac = self.output / "macos/OpenRC Simulator.zip"
        original_mac.parent.mkdir()
        write_fixture_zip(original_mac)
        manifest.macos_reference_receipt.package_zip(
            original_mac, self.output / self.names[2], self.snapshot, self.root, self.notices)
        self.report = {"archive": {"path": self.names[0], **manifest.file_info(self.output / self.names[0])}}
        (self.output / manifest.ABI_REPORT).write_text(manifest.json_text(self.report))
        # Linux/Windows ABI and execution are deliberately outside this fixture.
        # The real Mac receipt/path/attribute checks and all notice checks run.
        for name in ("validate_linux_payload", "validate_windows_payload"):
            mocked = patch.object(manifest, name)
            mocked.start()
            self.addCleanup(mocked.stop)
        validator = patch.object(manifest, "validate_abi", side_effect=self.check_abi_binding)
        validator.start()
        self.addCleanup(validator.stop)

    def check_abi_binding(self, report, artifact):
        self.assertEqual(report["archive"], {"path": artifact["filename"],
                                           **{key: artifact[key] for key in ("sha256", "bytes")}})

    def test_all_three_notice_bundles_are_required_before_handoff_and_transfer_roundtrip(self):
        result = manifest.finalize(self.output, self.root, self.snapshot)
        self.assertIn("sbom_and_license_closure", result["qualification"]["pending"])
        for name in self.names:
            manifest.legal_notices.verify_archive(self.output / name, expected=self.expected, required=True)
        verified = manifest.verify(self.output, expected_commit=self.captured["source"]["commit"],
                                   expected_tag=self.captured["source"]["tag"], allow_staging=True)
        self.assertEqual(verified["format"], manifest.FORMAT)

    def test_each_platform_missing_or_changed_notice_prevents_metadata_handoff(self):
        for name in self.names:
            path = self.output / name
            original = path.read_bytes()
            for replacement in (None, b"changed permissions"):
                with self.subTest(platform=name, replacement=replacement):
                    rewrite_zip(path, lambda item, data: replacement if item == "legal/LICENSING.md" else data)
                    with self.assertRaisesRegex(ValueError, "legal bundle|legal bundle files"):
                        manifest.finalize(self.output, self.root, self.snapshot)
                    self.assertFalse((self.output / manifest.MANIFEST).exists())
                    self.assertFalse((self.output / manifest.CHECKSUMS).exists())
                    path.write_bytes(original)

    def test_changed_root_terms_after_snapshot_prevent_handoff(self):
        (self.root / "LICENSING.md").write_text("changed after reviewed source capture\n")
        with self.assertRaisesRegex(ValueError, "cleanliness changed|source changed"):
            manifest.finalize(self.output, self.root, self.snapshot)
        self.assertFalse((self.output / manifest.MANIFEST).exists())

    def test_untracked_notice_fails_capture_before_platform_tools_are_invoked(self):
        manifest.git(self.root, "rm", "--cached", "LICENSING.md")
        with self.assertRaisesRegex(ValueError, "Git-tracked.*LICENSING.md"):
            manifest.capture(self.root, self.root / "nonexistent-editor", self.root / "nonexistent-templates", self.env)


if __name__ == "__main__":
    unittest.main()
