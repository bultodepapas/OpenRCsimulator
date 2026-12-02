"""Readable release terms, hostile archive members and unchanged signed payloads."""
import copy
import json
from pathlib import Path
import stat
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import warnings
import zipfile

if __package__:
    from . import legal_notices as notices, macos_reference_receipt as mac
    from .test_macos_reference_receipt import write_fixture_zip
else:
    import legal_notices as notices
    import macos_reference_receipt as mac
    from test_macos_reference_receipt import write_fixture_zip


class LegalNoticeTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="openrc legal notices ")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        for name in (*notices.DOCUMENTS, notices.HELPER,
                     "app/assets/model/LICENSE.txt", "app/assets/other/SOURCE.txt"):
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(("fixture " + name + "\r\n").encode())
        self.git("init", "--quiet")
        self.git("config", "user.name", "Legal fixture")
        self.git("config", "user.email", "fixture@example.invalid")
        self.git("config", "core.autocrlf", "false")
        self.git("add", ".")
        self.git("commit", "--quiet", "-m", "fixture")
        self.source = {"commit": self.git("rev-parse", "HEAD"), "tree": self.git("rev-parse", "HEAD^{tree}"),
                       "worktree_sha256": "b" * 64}
        self.bundle = notices.build_bundle(self.root, self.source)

    def git(self, *args):
        return subprocess.check_output(["git", "-C", str(self.root), *args], stderr=subprocess.PIPE,
                                       text=True).strip()

    def archive(self, files=None, extra=()):
        path = self.root / "fixture.zip"
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("program", b"unchanged executable")
            archive.writestr("legal/", b"")
            for name, data in (self.bundle if files is None else files).items():
                archive.writestr("legal/" + name, data)
            for name, data in extra:
                archive.writestr(name, data)
        return path

    def test_original_notice_bytes_and_only_tracked_application_text_are_collected(self):
        untracked = self.root / "app/private-notice.txt"
        untracked.write_text("not for publication")
        bundle = notices.build_bundle(self.root, self.source)
        self.assertEqual(bundle["LICENSE"], (self.root / "LICENSE").read_bytes())
        self.assertIn((self.root / "app/assets/model/LICENSE.txt").read_bytes(), bundle["THIRD-PARTY-NOTICES.txt"])
        self.assertIn((self.root / "app/assets/other/SOURCE.txt").read_bytes(), bundle["THIRD-PARTY-NOTICES.txt"])
        self.assertNotIn(b"not for publication", bundle["THIRD-PARTY-NOTICES.txt"])
        info = notices.verify_archive(self.archive(bundle), expected=bundle, required=True)
        self.assertEqual(info["source_commit"], self.source["commit"])

    def test_new_untracked_root_notice_cannot_hide_behind_a_tagged_source_identity(self):
        self.git("rm", "--cached", "LICENSING.md")
        with self.assertRaisesRegex(ValueError, "Git-tracked.*LICENSING.md"):
            notices.build_bundle(self.root, self.source)

    def test_license_directory_notes_and_reviewed_legacy_encoding_are_collected(self):
        path = self.root / next(iter(notices.SOURCE_ENCODINGS))
        path.parent.mkdir(parents=True)
        original = b"Creator\x91s original notice\r\n"
        path.write_bytes(original)
        slot = self.root / "app/assets/landscape/trees/licenses/CommonTree_1.txt"
        slot.parent.mkdir(parents=True)
        slot.write_text("required per-slot attribution", encoding="utf-8")
        self.git("add", "app")
        bundle = notices.build_bundle(self.root, self.source)
        self.assertIn("Creator‘s original notice".encode(), bundle["THIRD-PARTY-NOTICES.txt"])
        self.assertIn(b"required per-slot attribution", bundle["THIRD-PARTY-NOTICES.txt"])
        self.assertIn(b"Source encoding: cp1252", bundle["THIRD-PARTY-NOTICES.txt"])
        info = notices.validate_bundle(bundle)
        self.assertEqual(info["source_notices"][path.relative_to(self.root).as_posix()], notices.identity(original))
        slot.write_bytes(b"unreviewed encoding \xff")
        with self.assertRaises(UnicodeDecodeError):
            notices.build_bundle(self.root, self.source)

    def test_source_change_is_detected_against_the_expected_build(self):
        (self.root / "LICENSING.md").write_text("changed terms\n")
        changed = notices.build_bundle(self.root, self.source)
        with self.assertRaisesRegex(ValueError, "differ from the reviewed source"):
            notices.verify_archive(self.archive(changed), expected=self.bundle, required=True)

    def test_stage_is_exclusive_and_mac_append_preserves_every_app_member(self):
        staged = self.root / "staged"
        notices.stage(self.root, staged, self.source)
        with self.assertRaises(FileExistsError):
            notices.stage(self.root, staged, self.source)
        source_zip = self.root / "signed-fixture.zip"
        original = write_fixture_zip(source_zip)
        with zipfile.ZipFile(source_zip) as archive:
            attributes = {i.filename: i.external_attr for i in archive.infolist()}
        snapshot = self.root / "inputs.json"
        snapshot.write_text("fixture input snapshot")
        probe = self.root / "research/performance/session_probe.gd"
        probe.parent.mkdir(parents=True)
        probe.write_text("fixture probe")
        output = self.root / "final.zip"
        with patch.object(mac, "_source_snapshot", return_value=self.source):
            mac.package_zip(source_zip, output, snapshot, self.root, staged)
        with zipfile.ZipFile(output) as archive:
            for name, payload in original.items():
                self.assertEqual(archive.read(name), payload)
                self.assertEqual(archive.getinfo(name).external_attr, attributes[name])
        notices.verify_archive(output, expected=self.bundle, required=True)
        with zipfile.ZipFile(source_zip) as archive:
            self.assertEqual(set(original), set(archive.namelist()))

    def test_historical_archive_without_notices_remains_readable_but_new_export_requires_them(self):
        path = self.root / "historical.zip"
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("program", b"historical")
        self.assertIsNone(notices.verify_archive(path))
        with self.assertRaisesRegex(ValueError, "missing legal notices"):
            notices.verify_archive(path, required=True)

    def test_missing_notice_and_tampered_content_are_rejected(self):
        missing = {name: data for name, data in self.bundle.items() if name != "LICENSE"}
        with self.assertRaisesRegex(ValueError, "incomplete"):
            notices.verify_archive(self.archive(missing), required=True)
        changed = dict(self.bundle, **{"LICENSING.md": b"forged terms"})
        with self.assertRaisesRegex(ValueError, "digest or size mismatch"):
            notices.verify_archive(self.archive(changed), required=True)

    def test_nested_traversal_code_and_case_alias_members_are_rejected(self):
        for name in ("legal/../LICENSE", "legal/new.txt", "legal/evil.py", "legal/LICENSE/child", "Legal/LICENSE",
                     "./legal/LICENSE", "legal\\LICENSE", "folder/../legal/LICENSE", "legal./LICENSE"):
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, "legal|ZIP"):
                notices.verify_archive(self.archive(extra=[(name, b"unexpected")]), required=True)

    def test_duplicate_members_manifest_keys_and_links_are_rejected(self):
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            path = self.archive(extra=[("legal/LICENSE", b"duplicate")])
        with self.assertRaisesRegex(ValueError, "duplicate"):
            notices.verify_archive(path, required=True)
        files = dict(self.bundle)
        files["manifest.json"] = files["manifest.json"].replace(b'{\n', b'{"format":"forged",\n', 1)
        with self.assertRaisesRegex(ValueError, "duplicate legal manifest key"):
            notices.verify_archive(self.archive(files), required=True)
        files = {name: data for name, data in self.bundle.items() if name != "LICENSE"}
        link = zipfile.ZipInfo("legal/LICENSE")
        link.create_system = 3
        link.external_attr = (stat.S_IFLNK | 0o777) << 16
        with self.assertRaisesRegex(ValueError, "ZIP link"):
            notices.verify_archive(self.archive(files, [(link, b"outside")]), required=True)

    def test_extra_staged_file_and_existing_legal_zip_prefix_are_rejected(self):
        staged = self.root / "stage-extra"
        notices.stage(self.root, staged, self.source)
        (staged / "private.txt").write_text("do not package")
        with self.assertRaisesRegex(ValueError, "unexpected staged"):
            notices.staged_files(staged)
        (staged / "private.txt").unlink()
        with zipfile.ZipFile(self.archive(), "a") as archive:
            with self.assertRaisesRegex(ValueError, "already contains"):
                notices.append_to_zip(archive, staged)

    def test_invalid_source_paths_and_oversized_payload_are_rejected(self):
        files = copy.deepcopy(self.bundle)
        data = json.loads(files["manifest.json"])
        data["source_notices"]["../private.txt"] = {"sha256": "a" * 64, "bytes": 12}
        files["manifest.json"] = json.dumps(data).encode()
        with self.assertRaisesRegex(ValueError, "unexpected legal source path"):
            notices.verify_archive(self.archive(files), required=True)
        files = dict(self.bundle)
        files["THIRD-PARTY-NOTICES.txt"] = b"x" * (notices.MAX_FILE + 1)
        with self.assertRaisesRegex(ValueError, "unsafe legal ZIP"):
            notices.verify_archive(self.archive(files), required=True)


if __name__ == "__main__":
    unittest.main()
