"""Disposable Git fixtures for the cheap CI release preflight."""
from pathlib import Path
import json
import os
import shutil
import subprocess
import tempfile
import unittest

import release_preflight as preflight

REPO = Path(__file__).resolve().parents[2]
TAG = "v1.2.3-rc.2"


class PreflightTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="openrc preflight ")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        for name in preflight.REQUIRED_FILES:
            target = self.root / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPO / name, target)
        (self.root / "app/project.godot").write_text('config/version="1.2.3"\n', encoding="utf-8")
        self.git("init", "--quiet")
        self.git("config", "user.email", "fixture@example.invalid")
        self.git("config", "user.name", "Release fixture")
        self.git("config", "core.autocrlf", "false")

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, stderr=subprocess.PIPE).decode().strip()

    def commit(self, *, notes=b"Release notes\n", tag=TAG):
        if notes is not None:
            path = self.root / "docs/releases" / f"{tag}.md"
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(notes)
        self.git("add", ".")
        self.git("commit", "--quiet", "-m", "fixture", "--allow-empty")
        if tag:
            self.git("tag", "-f", "-a", tag, "-m", "fixture")
        return self.git("rev-parse", "HEAD")

    def test_release_and_untagged_candidate_events(self):
        sha = self.commit()
        result = preflight.preflight(self.root, "push", f"refs/tags/{TAG}", sha)
        self.assertEqual(result["tag"], TAG)
        self.assertEqual(result["tag_object"], self.git("rev-parse", f"refs/tags/{TAG}"))
        manual = preflight.preflight(self.root, "workflow_dispatch", f"refs/tags/{TAG}", sha)
        self.assertEqual(manual["tag_object"], result["tag_object"])
        for event, ref in (("push", "refs/heads/main"), ("workflow_dispatch", "refs/heads/feature"),
                           ("pull_request", "refs/pull/42/merge")):
            with self.subTest(event=event):
                self.assertIsNone(preflight.preflight(self.root, event, ref, sha)["tag"])

    def test_branch_candidate_does_not_need_release_notes_or_tag(self):
        sha = self.commit(notes=None, tag=None)
        self.assertIsNone(preflight.preflight(self.root, "workflow_dispatch", "refs/heads/feature", sha)["tag"])

    def test_rejects_wrong_sha_and_invalid_ref(self):
        sha = self.commit()
        with self.assertRaisesRegex(ValueError, "event SHA"):
            preflight.preflight(self.root, "push", "refs/heads/main", "0" * 40)
        with self.assertRaisesRegex(ValueError, "PR merge"):
            preflight.preflight(self.root, "pull_request", "refs/heads/main", sha)
        with self.assertRaisesRegex(ValueError, "full lowercase"):
            preflight.preflight(self.root, "push", "refs/heads/main", sha[:8])

    def test_rejects_dirty_tracked_input_and_untracked_app(self):
        sha = self.commit()
        script = self.root / "app/get-templates.sh"
        original = script.read_bytes()
        script.write_bytes(original + b"\n# changed\n")
        with self.assertRaisesRegex(ValueError, "tracked source changed"):
            preflight.preflight(self.root, "push", f"refs/tags/{TAG}", sha)
        script.write_bytes(original)
        (self.root / "app/untracked.gd").write_text("fixture")
        with self.assertRaisesRegex(ValueError, "untracked application"):
            preflight.preflight(self.root, "push", f"refs/tags/{TAG}", sha)

    def test_rejects_missing_empty_and_untracked_notes(self):
        sha = self.commit(notes=None)
        for content in (None, b"", b"untracked"):
            path = self.root / "docs/releases" / f"{TAG}.md"
            path.parent.mkdir(parents=True, exist_ok=True)
            if content is not None:
                path.write_bytes(content)
            with self.subTest(content=content), self.assertRaises(ValueError):
                preflight.preflight(self.root, "push", f"refs/tags/{TAG}", sha)

    def test_rejects_mismatched_version_bad_tag_and_moved_tag(self):
        (self.root / "app/project.godot").write_text('config/version="1.2.4"\n')
        sha = self.commit()
        with self.assertRaisesRegex(ValueError, "version mismatch"):
            preflight.preflight(self.root, "push", f"refs/tags/{TAG}", sha)
        with self.assertRaisesRegex(ValueError, "invalid release tag"):
            preflight.preflight(self.root, "push", "refs/tags/v1.2.3-rc_2", sha)
        (self.root / "app/project.godot").write_text('config/version="1.2.3"\n')
        new_sha = self.commit(notes=None, tag=None)
        with self.assertRaisesRegex(ValueError, "does not identify"):
            preflight.preflight(self.root, "push", f"refs/tags/{TAG}", new_sha)

    def test_release_tag_length_matches_manifest_boundary(self):
        prefix = "v1.2.3-"
        valid = prefix + "a" * (160 - len(prefix))
        invalid = valid + "a"
        notes = self.root / "docs/releases"
        notes.mkdir(parents=True)
        for tag in (valid, invalid):
            (notes / f"{tag}.md").write_text("Release notes\n", encoding="utf-8")
        sha = self.commit(notes=None, tag=None)
        for tag in (valid, invalid):
            self.git("tag", "-a", tag, "-m", "fixture")
        self.assertEqual(preflight.preflight(self.root, "push", f"refs/tags/{valid}", sha)["tag"], valid)
        with self.assertRaisesRegex(ValueError, "invalid release tag"):
            preflight.preflight(self.root, "push", f"refs/tags/{invalid}", sha)

    def test_rejects_committed_inconsistent_pin(self):
        script = self.root / "app/get-templates.sh"
        script.write_text(script.read_text().replace("VERSION=4.8-beta2", "VERSION=9.9-stable", 1))
        sha = self.commit()
        with self.assertRaisesRegex(ValueError, "versions differ"):
            preflight.preflight(self.root, "push", f"refs/tags/{TAG}", sha)

    def test_requires_committed_uid_sidecars_before_import(self):
        names = ("shadow policy á.gd", "shadow.gdshader", "shared.gdshaderinc")
        for name in names:
            (self.root / "app" / name).write_text("# source\n", encoding="utf-8")
        sha = self.commit(notes=None, tag=None)
        with self.assertRaisesRegex(ValueError, "tracked Godot UID sidecars") as failure:
            preflight.preflight(self.root, "push", "refs/heads/main", sha)
        self.assertIn("shadow.gdshader.uid", str(failure.exception))
        self.assertIn("shared.gdshaderinc.uid", str(failure.exception))
        for index, name in enumerate(names):
            (self.root / "app" / (name + ".uid")).write_text(f"uid://b{index + 1}2345\n", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "untracked application source"):
            preflight.preflight(self.root, "push", "refs/heads/main", sha)
        sha = self.commit(notes=None, tag=None)
        self.assertEqual(preflight.preflight(self.root, "push", "refs/heads/main", sha)["source"], sha)

    def test_rejects_empty_committed_uid_sidecar(self):
        (self.root / "app/new.gd").write_text("# source\n", encoding="utf-8")
        (self.root / "app/new.gd.uid").touch()
        sha = self.commit(notes=None, tag=None)
        with self.assertRaisesRegex(ValueError, "new.gd.uid"):
            preflight.preflight(self.root, "push", "refs/heads/main", sha)

    def test_tag_chain_requires_annotation_name_and_commit(self):
        sha = self.commit()
        ref = f"refs/tags/{TAG}"
        self.git("tag", "-d", TAG)
        self.git("tag", TAG)
        with self.assertRaisesRegex(ValueError, "annotated"):
            preflight.preflight(self.root, "push", ref, sha)
        self.git("tag", "-d", TAG)
        self.git("tag", "-a", "v1.2.3-inner", "-m", "inner")
        self.git("tag", "-a", TAG, "v1.2.3-inner", "-m", "outer")
        self.assertEqual(preflight.preflight(self.root, "push", ref, sha)["tag_object"],
                         self.git("rev-parse", ref))
        self.git("tag", "-d", TAG)
        self.git("update-ref", ref, self.git("rev-parse", "refs/tags/v1.2.3-inner"))
        with self.assertRaisesRegex(ValueError, "name differs"):
            preflight.preflight(self.root, "push", ref, sha)

    def test_branch_preflight_ignores_unrelated_exact_version_tags(self):
        sha = self.commit(tag=None, notes=None)
        for tag in ("v9.8.7", "v1.2.3"):
            self.git("tag", "-a", tag, "-m", tag)
        self.assertIsNone(preflight.preflight(self.root, "push", "refs/heads/main", sha)["tag_object"])

    def test_nested_tag_depth_matches_watcher_limit(self):
        sha = self.commit()
        target = sha
        for depth in range(1, 6):
            inner = f"v1.2.3-inner{depth}"
            self.git("tag", "-a", inner, target, "-m", "nested fixture")
            target = inner
            if depth == 4:
                self.git("tag", "-f", "-a", TAG, target, "-m", "outer")
                self.assertIsNotNone(preflight.preflight(self.root, "push", f"refs/tags/{TAG}", sha)["tag_object"])
        self.git("tag", "-f", "-a", TAG, target, "-m", "outer")
        with self.assertRaisesRegex(ValueError, "nesting exceeds limit"):
            preflight.preflight(self.root, "push", f"refs/tags/{TAG}", sha)

    def test_tag_push_event_accepts_matching_object_or_peeled_commit(self):
        sha = self.commit()
        ref = f"refs/tags/{TAG}"
        object_id = self.git("rev-parse", ref)
        payload = {"ref": ref, "after": object_id, "deleted": False}
        self.assertEqual(preflight.preflight(self.root, "push", ref, sha, payload)["tag_object"], object_id)
        self.assertEqual(preflight.preflight(self.root, "push", ref, sha, dict(payload, after=sha))
                         ["tag_event_binding"], "commit")
        for changed in ({"after": "0" * 40}, {"after": ""},
                        {"ref": "refs/tags/v1.2.3"}, {"deleted": True}):
            with self.subTest(changed=changed), self.assertRaises(ValueError):
                preflight.preflight(self.root, "push", ref, sha, dict(payload, **changed))
        self.git("tag", "-f", "-a", TAG, "-m", "different annotation on same commit")
        with self.assertRaisesRegex(ValueError, "event object differs"):
            preflight.preflight(self.root, "push", ref, sha, payload)
        # Manual dispatch validates the live tag but has no qualifying push object.
        preflight.preflight(self.root, "workflow_dispatch", ref, sha, payload)

    def test_windows_setup_is_an_explicit_source_choice(self):
        path = self.root / "tools/installer/windows/enabled.txt"
        path.write_text("no\n")
        sha = self.commit()
        result = preflight.preflight(self.root, "push", f"refs/tags/{TAG}", sha)
        self.assertEqual(result["windows_setup"], "no")
        path.write_text("auto\n")
        sha = self.commit()
        with self.assertRaisesRegex(ValueError, "invalid Windows Setup selection"):
            preflight.preflight(self.root, "push", f"refs/tags/{TAG}", sha)

    def test_cli_handoff_only_after_success(self):
        sha = self.commit()
        handoff = self.root / "output"
        event_path = self.root / "event.json"
        payload = {"ref": f"refs/tags/{TAG}", "after": self.git("rev-parse", f"refs/tags/{TAG}"),
                   "deleted": False}
        event_path.write_text(json.dumps(payload))
        env = dict(os.environ, GITHUB_OUTPUT=str(handoff), GITHUB_ACTIONS="true", GITHUB_EVENT_PATH=str(event_path))
        command = ["python3", str(REPO / "tools/ci/release_preflight.py"), "--root", str(self.root),
                   "--event", "push", "--ref", f"refs/tags/{TAG}", "--sha", sha]
        subprocess.run(command, env=env, check=True, capture_output=True)
        choice = (self.root / "tools/installer/windows/enabled.txt").read_text().strip()
        self.assertEqual(handoff.read_text(), f"windows_setup={choice}\ntag_object={self.git('rev-parse', f'refs/tags/{TAG}')}\n")
        event_path.write_text(json.dumps(dict(payload, after=sha)))
        peeled = subprocess.run(command, env=env, check=True, capture_output=True, text=True)
        self.assertIn("annotation identity is protected only from preflight onward", peeled.stderr)
        event_path.unlink()
        self.assertNotEqual(subprocess.run(command, env=env, capture_output=True).returncode, 0)
        self.git("tag", "-d", TAG)
        self.git("tag", TAG)
        self.assertNotEqual(subprocess.run(command, env=env, capture_output=True).returncode, 0)
        self.assertEqual(len(handoff.read_text().splitlines()), 4)


if __name__ == "__main__":
    unittest.main()
