"""Exercise the VR publisher against disposable archives and an in-memory GitHub release."""

from hashlib import sha256
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from tools.vr import desktop_kit as kit, portable_kit, publish as vr


class PublishTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.tag, self.commit, self.object = "v2.3.4", "a" * 40, "b" * 40
        self.desktop = dict(tag_name=self.tag, draft=False, prerelease=False, assets=[])
        self.xr = None
        self.remote = ""
        self.writes = []
        for platform in kit.LIBRARIES:
            original = f"openrc-simulator-{self.tag}-{platform}-x86_64.zip"
            digest = sha256(original.encode()).hexdigest()
            self.desktop["assets"].append(dict(name=original, state="uploaded", digest="sha256:" + digest))
            with ZipFile(self.root / kit.filename(self.tag, platform), "x") as archive:
                archive.writestr("VR-BUILD.json", json.dumps(dict(format="openrc-vr-companion v1",
                    version=self.tag, platform=platform, desktop=original, commit=self.commit, desktop_sha256=digest)))
        content = kit.checksums(self.root, self.tag).encode("ascii")
        (self.root / kit.CHECKSUMS).write_bytes(content)
        self.sums = sha256(content).hexdigest()

    def listing(self, root, repository, tag):
        self.assertEqual(repository, vr.REPOSITORY)
        if tag == self.tag:
            return self.desktop
        self.assertEqual(tag, "xr-" + self.tag)
        return self.xr

    def command(self, args, *, root):
        if args[:2] == ["git", "ls-remote"]:
            self.assertEqual(args[-1], "refs/tags/xr-" + self.tag)
            return (self.remote + "\tref").encode() if self.remote else b""
        self.writes.append(args)
        if args[:3] == ["gh", "release", "create"]:
            self.assertEqual(args[3], "xr-" + self.tag)
            for flag in ("--draft", "--prerelease", "--latest=false"):
                self.assertIn(flag, args)
            files = []
            for path in map(Path, args[-3:]):
                files.append(dict(name=path.name, state="uploaded", digest="sha256:" + portable_kit.digest(path)))
            self.xr = dict(id=123, tag_name=args[3], target_commitish=args[args.index("--target") + 1],
                           name=args[args.index("--title") + 1], body=args[args.index("--notes") + 1],
                           draft=True, prerelease=True, assets=files)
        else:
            self.assertEqual(args[:5], ["gh", "api", "--method", "PATCH", f"repos/{vr.REPOSITORY}/releases/123"])
            for flag in ("draft=false", "prerelease=true", "make_latest=false"):
                self.assertIn(flag, args)
            self.xr["draft"] = False
            self.remote = self.xr["target_commitish"]

    def publish(self):
        with patch.object(vr.github, "list_matching", self.listing), patch.object(vr.github, "check_tag") as check, \
                patch.object(vr.github, "run", self.command), patch.object(vr.manifest, "git", return_value=self.commit.encode()):
            vr.publish(self.root, self.root, self.tag, self.commit, self.object, self.sums)
            check.assert_called_with(self.root, self.tag, self.commit, vr.REPOSITORY, self.object)

    def test_draft_pair_and_no_write_on_retry(self):
        self.publish()
        self.assertEqual(len(self.writes), 2)
        self.assertEqual(self.remote, self.commit)
        self.publish()
        self.assertEqual(len(self.writes), 2)
        self.xr["assets"].pop()
        with self.assertRaisesRegex(ValueError, "incomplete"):
            self.publish()
        self.assertEqual(len(self.writes), 2)

    def test_draft_recovery_requires_exact_commit_and_complete_assets(self):
        self.publish()
        self.xr.update(draft=True, target_commitish="c" * 40)
        self.remote = ""
        self.writes.clear()
        with self.assertRaisesRegex(ValueError, "different commit"):
            self.publish()
        self.assertFalse(self.writes)
        self.xr.update(target_commitish=self.commit)
        self.publish()
        self.assertEqual(len(self.writes), 1)

    def test_mismatched_source_or_modified_artifact_never_publishes(self):
        self.desktop["assets"][0]["digest"] = "sha256:" + "0" * 64
        with self.assertRaisesRegex(ValueError, "published desktop ZIP"):
            self.publish()
        with (self.root / kit.filename(self.tag, "windows")).open("ab") as stream:
            stream.write(b"changed")
        with self.assertRaisesRegex(ValueError, "changed after qualification"):
            self.publish()
        self.assertFalse(self.writes)

    def test_existing_unrelated_tag_is_never_reused(self):
        self.remote = "c" * 40
        with self.assertRaisesRegex(ValueError, "Existing XR tag"):
            self.publish()
        self.assertFalse(self.writes)
