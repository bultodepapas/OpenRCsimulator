"""Documentation-only kit refresh must preserve models, metadata and original grants."""
import json
from pathlib import Path
import tempfile
import unittest
import warnings
import zipfile

import build_guide


class GuideRefreshTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="openrc kit guide ")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.source = self.root / "original.zip"
        self.output = self.root / "updated.zip"
        self.model = b"unchanged binary Blender model\0" * 4096
        self.guide = b'<html data-aircraft-id="">review and permission required</html>'
        self.files = {"Aircraft.blend": self.model,
                      "kit.json": json.dumps({"format": "openrc-skin-kit-v1", "aircraft_id": "trainer"}).encode(),
                      "guide.html": b"old guide", "ASSET-LICENSE.txt": b"original author terms\r\n",
                      "Paint-01.png": b"original texture bytes"}

    def write(self, extra=None):
        with zipfile.ZipFile(self.source, "w", compression=zipfile.ZIP_DEFLATED) as archive:
            for name, data in (self.files | (extra or {})).items():
                archive.writestr(name, data)

    def test_only_stamped_guide_changes_and_source_archive_remains_intact(self):
        self.write()
        original = self.source.read_bytes()
        build_guide.refresh_kit_guide(self.source, self.output, "trainer", self.guide)
        self.assertEqual(self.source.read_bytes(), original)
        with zipfile.ZipFile(self.output) as archive:
            self.assertEqual(archive.read("guide.html"), self.guide.replace(b'=""', b'="trainer"'))
            for name, data in self.files.items():
                if name != "guide.html":
                    self.assertEqual(archive.read(name), data)
        with self.assertRaisesRegex(ValueError, "fresh output"):
            build_guide.refresh_kit_guide(self.source, self.output, "trainer", self.guide)

    def test_wrong_family_is_rejected_before_output(self):
        self.write()
        with self.assertRaisesRegex(ValueError, "family differs"):
            build_guide.refresh_kit_guide(self.source, self.output, "other", self.guide)
        self.assertFalse(self.output.exists())

    def test_notice_refresh_preserves_other_members_and_attributes(self):
        self.files["BETA-DISTRIBUTION.txt"] = b"previous permission notice"
        self.write()
        original = self.source.read_bytes()
        notice = b"current dated permission notice\n"
        build_guide.refresh_kit_member(self.source, self.output, "trainer", "BETA-DISTRIBUTION.txt", notice)
        self.assertEqual(self.source.read_bytes(), original)
        with zipfile.ZipFile(self.source) as before, zipfile.ZipFile(self.output) as after:
            self.assertEqual(before.namelist(), after.namelist())
            for name in self.files:
                self.assertEqual(after.read(name), notice if name == "BETA-DISTRIBUTION.txt" else before.read(name))
                for attr in ("external_attr", "date_time", "compress_type", "comment", "extra"):
                    self.assertEqual(getattr(before.getinfo(name), attr), getattr(after.getinfo(name), attr))
        with self.assertRaisesRegex(ValueError, "fresh output"):
            build_guide.refresh_kit_member(self.source, self.output, "trainer", "BETA-DISTRIBUTION.txt", notice)

    def test_missing_or_duplicate_notice_is_rejected_before_output(self):
        self.write()
        with self.assertRaisesRegex(ValueError, "inventory"):
            build_guide.refresh_kit_member(self.source, self.output, "trainer", "BETA-DISTRIBUTION.txt", b"new")
        self.assertFalse(self.output.exists())
        self.files["BETA-DISTRIBUTION.txt"] = b"old"
        self.write()
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            with zipfile.ZipFile(self.source, "a") as archive:
                archive.writestr("BETA-DISTRIBUTION.txt", b"duplicate")
        with self.assertRaisesRegex(ValueError, "inventory"):
            build_guide.refresh_kit_member(self.source, self.output, "trainer", "BETA-DISTRIBUTION.txt", b"new")
        self.assertFalse(self.output.exists())

    def test_unsafe_archive_path_is_rejected_before_output(self):
        self.write({"../outside": b"do not extract"})
        with self.assertRaisesRegex(ValueError, "Unsafe"):
            build_guide.refresh_kit_guide(self.source, self.output, "trainer", self.guide)
        self.assertFalse(self.output.exists())


if __name__ == "__main__":
    unittest.main()
