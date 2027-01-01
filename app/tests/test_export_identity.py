"""Exercise release identity and native receipt gates using disposable fixtures."""
import hashlib
import importlib.util
import itertools
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock
import zipfile


def copy_checked_runner(repo: Path, root: Path):
    """Copy the real runner and its test-queue admission dependencies into a fixture."""
    for relative in ("tools/godot/run_checked.py", "tools/testqueue/__init__.py",
                     "tools/testqueue/common.py", "tools/testqueue/integration.py",
                     "tools/testqueue/presets.py", "tools/testqueue/snapshots.py"):
        target = root / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(repo / relative, target)


@unittest.skipUnless(sys.platform.startswith("linux"), "export requires a Linux host; use WSL on Windows")
class ExportIdentity(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="openrc-export-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.app = self.root / "app"
        self.app.mkdir()
        source = Path(__file__).parents[1] / "export.sh"
        (self.app / "export.sh").write_text(source.read_text(encoding="utf-8"),
                                             encoding="utf-8", newline="\n")
        tag_helper = self.root / "tools/release/tag_identity.py"
        tag_helper.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(Path(__file__).resolve().parents[2] / "tools/release/tag_identity.py", tag_helper)
        copy_checked_runner(Path(__file__).resolve().parents[2], self.root)
        qualifier = self.root / "tools/companions/qualify.py"
        qualifier.parent.mkdir(parents=True)
        qualifier.write_text('import os, sys\n'
                             'sys.exit(int(os.environ.get("PROBE_QUALIFICATION_STATUS", "0")))\n')
        mac_ground = self.root / "research/rc-monster-truck/native/build_macos.py"
        mac_ground.parent.mkdir(parents=True)
        mac_ground.write_text('import os, sys\n'
                              'assert sys.argv[1:] == ["--check-export"]\n'
                              'sys.exit(int(os.environ.get("PROBE_MAC_GROUND_STATUS", "0")))\n',
                              encoding="utf-8")
        (self.app / "project.godot").write_text('config/version="1.2.3"\n', encoding="utf-8")
        scripts = {
            "get-godot.sh": '#!/usr/bin/env bash\nprintf "%s/fake-engine.sh\\n" "$(cd "$(dirname "$0")" && pwd)"\n',
            "get-templates.sh": "#!/usr/bin/env bash\nexit 0\n",
            "fake-engine.sh": '''#!/usr/bin/env bash
python3 - <<'PY'
import json, os, time
from pathlib import Path
keys = ("DESCRIBE", "COMMIT", "DIRTY", "DATE")
Path(os.environ["PROBE_IDENTITY"]).write_text(json.dumps({key: os.environ["OPENRC_BUILD_" + key] for key in keys}))
if os.environ.get("PROBE_TELEMETRY"):
    fields = ("RELEASE_TAG", "ENDPOINT", "OPERATOR", "CONTACT")
    Path(os.environ["PROBE_TELEMETRY"]).write_text(json.dumps(
        [os.environ.get("OPENRC_TELEMETRY_" + key) for key in fields]))
if os.environ.get("PROBE_READY"):
    Path(os.environ["PROBE_READY"]).touch()
    deadline = time.monotonic() + 20
    while not Path(os.environ["PROBE_RELEASE"]).exists():
        if time.monotonic() > deadline:
            raise SystemExit("fixture release signal timed out")
        time.sleep(0.01)
PY
if [[ "${PROBE_IMPORT_ERROR:-}" == 1 ]]; then
  echo 'SCRIPT ERROR: simulated import failure'
  exit 0
fi
if [[ "${PROBE_IMPORT_UID:-}" == 1 ]]; then
  printf '%s\\n' 'uid://generatedfixture' > "$(dirname "$0")/test_generated.gd.uid"
  echo 'fake import completed'
  exit 0
fi
echo 'fake engine exited 23'
exit 23
''',
        }
        for name, content in scripts.items():
            path = self.app / name
            path.write_text(content, encoding="utf-8", newline="\n")
            path.chmod(0o755)
        self.git("init", "--quiet")
        self.git("config", "user.email", "export-test@example.invalid")
        self.git("config", "user.name", "Export test")
        self.git("config", "core.autocrlf", "false")
        self.git("add", ".")
        self.git("commit", "--quiet", "-m", "fixture")

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, text=True).strip()

    def export_env(self, **overrides):
        env = os.environ.copy()
        env.pop("GITHUB_REF", None)
        env.pop("GITHUB_OUTPUT", None)
        env.pop("GITHUB_ACTIONS", None)
        env.pop("OPENRC_EXPECTED_TAG_OBJECT", None)
        env.update(PROBE_IDENTITY=str(self.root / "identity.json"))
        env.update(overrides)
        return env

    def export(self, *args, **overrides):
        return subprocess.run([os.environ.get("OPENRC_TEST_BASH", "bash"), "app/export.sh", *args],
                              cwd=self.root, env=self.export_env(**overrides), text=True, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, timeout=30)

    def output_path(self, result):
        match = re.search(r"^== export output: (.+)$", result.stdout, re.MULTILINE)
        self.assertIsNotNone(match, result.stdout)
        return Path(match.group(1))

    def test_default_runs_preserve_previous_outputs_even_on_failure(self):
        dist = self.root / "dist"
        dist.mkdir()
        sentinel = dist / "previous-release.zip"
        sentinel.write_bytes(b"keep the prior verified release")
        runs = [self.export(), self.export()]
        outputs = [self.output_path(result) for result in runs]
        self.assertNotEqual(outputs[0], outputs[1])
        for result, output in zip(runs, outputs):
            self.assertNotEqual(result.returncode, 0, result.stdout)
            self.assertEqual(output.parent, dist)
            self.assertTrue((output / "linux").is_dir())
            self.assertIn("partial output retained", result.stdout)
        self.assertEqual(sentinel.read_bytes(), b"keep the prior verified release")

    def test_explicit_output_rejects_existing_paths_and_symlinks(self):
        existing = self.root / "existing"
        existing.mkdir()
        sentinel = existing / "previous.zip"
        sentinel.write_bytes(b"keep")
        existing_file = self.root / "existing-file"
        existing_file.write_bytes(b"keep file")
        dangling = self.root / "dangling"
        dangling.symlink_to(self.root / "absent-target", target_is_directory=True)
        for path in (existing, existing_file, dangling):
            with self.subTest(path=path.name):
                result = self.export("--output-dir", str(path))
                self.assertNotEqual(result.returncode, 0, result.stdout)
                self.assertIn("output already exists", result.stdout)
                self.assertFalse((self.root / "identity.json").exists())
        self.assertEqual(sentinel.read_bytes(), b"keep")
        self.assertEqual(existing_file.read_bytes(), b"keep file")
        self.assertTrue(dangling.is_symlink())
        self.assertFalse((self.root / "absent-target").exists())

    def test_explicit_spaced_output_is_retained_without_success_handoff(self):
        output = self.root / "new parent" / "export with spaces"
        handoff = self.root / "github-output"
        handoff.write_text("other_step=value\n", encoding="utf-8")
        result = self.export("--output-dir", str(output), GITHUB_OUTPUT=str(handoff))
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertEqual(self.output_path(result), output)
        self.assertTrue((output / "windows").is_dir())
        self.assertEqual(handoff.read_text(), "other_step=value\n")

    def test_output_cannot_become_a_project_resource_or_git_metadata(self):
        alias = self.root / "project-alias"
        alias.symlink_to(self.app, target_is_directory=True)
        for output in (self.app / "export", alias / "export", self.root / ".git" / "export"):
            with self.subTest(path=str(output)):
                result = self.export("--output-dir", str(output))
                self.assertNotEqual(result.returncode, 0, result.stdout)
                self.assertIn("outside app/ and Git metadata", result.stdout)
                self.assertFalse(output.exists())
                self.assertFalse((self.root / "identity.json").exists())

    def test_same_checkout_export_is_locked_before_engine_work(self):
        ready, release = self.root / "ready", self.root / "release"
        first = subprocess.Popen(
            [os.environ.get("OPENRC_TEST_BASH", "bash"), "app/export.sh"], cwd=self.root,
            env=self.export_env(PROBE_READY=str(ready), PROBE_RELEASE=str(release)),
            text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        )
        try:
            deadline = time.monotonic() + 10
            while not ready.exists() and first.poll() is None and time.monotonic() < deadline:
                time.sleep(0.01)
            self.assertTrue(ready.exists(), "first export did not enter the import fixture")
            second = self.export()
            self.assertNotEqual(second.returncode, 0, second.stdout)
            self.assertIn("another export is using this checkout", second.stdout)
            self.assertNotIn("== export output:", second.stdout)
        finally:
            release.touch()
            stdout, _ = first.communicate(timeout=25)
        self.assertNotEqual(first.returncode, 0, stdout)
        # The advisory lock releases after failure; a subsequent export reaches import.
        third = self.export()
        self.assertIn("== import", third.stdout)
        self.assertNotIn("another export", third.stdout)

    def test_symlinked_checkout_cannot_export_into_its_project(self):
        alias = self.root / "checkout-alias"
        alias.symlink_to(self.root, target_is_directory=True)
        output = self.app / "new-output"
        result = subprocess.run(
            [os.environ.get("OPENRC_TEST_BASH", "bash"), str(alias / "app/export.sh"),
             "--output-dir", str(output)], cwd=self.root, env=self.export_env(), text=True,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30,
        )
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("outside app/ and Git metadata", result.stdout)
        self.assertFalse(output.exists())
        self.assertFalse((self.root / "identity.json").exists())

    def test_worktree_cannot_export_into_shared_git_metadata(self):
        worktree = self.root / "worktree"
        self.git("worktree", "add", "--quiet", "--detach", str(worktree))
        output = self.root / ".git/refs/heads/new-output"
        result = subprocess.run(
            [os.environ.get("OPENRC_TEST_BASH", "bash"), str(worktree / "app/export.sh"),
             "--output-dir", str(output)], cwd=worktree, env=self.export_env(), text=True,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30,
        )
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("outside app/ and Git metadata", result.stdout)
        self.assertFalse(output.exists())

    def test_lock_path_preserves_existing_bytes_and_rejects_symlinks(self):
        lock = self.root / ".git/openrc-export.lock"
        lock.write_bytes(b"existing lock contents")
        result = self.export()
        self.assertIn("== import", result.stdout)
        self.assertEqual(lock.read_bytes(), b"existing lock contents")
        lock.unlink()
        sentinel = self.root / "sentinel"
        sentinel.write_bytes(b"do not truncate")
        lock.symlink_to(sentinel)
        result = self.export()
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("export lock must be a regular file", result.stdout)
        self.assertEqual(sentinel.read_bytes(), b"do not truncate")

    def test_help_does_not_prepare_an_export(self):
        result = self.export("--help")
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("--output-dir NEW_DIRECTORY", result.stdout)
        self.assertFalse((self.root / "dist").exists())
        self.assertFalse((self.root / "identity.json").exists())

    def test_triggering_tag_wins_over_another_annotated_tag(self):
        for tag, date in (("v1.2.3-rc1", "2026-01-02T00:00:00Z"), ("v1.2.3", "2026-01-01T00:00:00Z")):
            env = dict(os.environ, GIT_COMMITTER_DATE=date)
            subprocess.run(["git", "tag", "-a", tag, "-m", "annotated candidate"], cwd=self.root,
                           env=env, check=True, capture_output=True)
        self.assertEqual(self.git("describe", "--tags", "--always"), "v1.2.3-rc1")
        result = self.export(GITHUB_REF="refs/tags/v1.2.3")
        self.assertEqual(result.returncode, 1, result.stdout)  # fake import exits 23
        identity = json.loads((self.root / "identity.json").read_text())
        self.assertEqual(identity["DESCRIBE"], "v1.2.3")
        self.assertEqual(identity["COMMIT"], self.git("rev-parse", "HEAD"))
        self.assertEqual(identity["DIRTY"], "0")

    def test_prerelease_trigger_is_preserved(self):
        self.git("tag", "-a", "v1.2.3-rc.2", "-m", "candidate")
        result = self.export(GITHUB_REF="refs/tags/v1.2.3-rc.2")
        self.assertEqual(result.returncode, 1, result.stdout)
        identity = json.loads((self.root / "identity.json").read_text())
        self.assertEqual(identity["DESCRIBE"], "v1.2.3-rc.2")

    def test_branch_exports_retain_git_describe_identity(self):
        self.git("tag", "v1.2.3-rc1")
        (self.app / "project.godot").write_text('config/version="1.2.3"\n# development\n', encoding="utf-8")
        result = self.export(GITHUB_REF="refs/heads/main")
        self.assertEqual(result.returncode, 1, result.stdout)
        identity = json.loads((self.root / "identity.json").read_text())
        self.assertEqual(identity["DESCRIBE"], self.git("describe", "--tags", "--always", "--dirty"))
        self.assertEqual(identity["DIRTY"], "1")

    def test_branch_after_older_tag_accepts_next_project_version(self):
        self.git("tag", "v1.2.2")
        (self.app / "project.godot").write_text('config/version="1.2.3"\n# next version\n', encoding="utf-8")
        self.git("add", "app/project.godot")
        self.git("commit", "--quiet", "-m", "next version")
        describe = self.git("describe", "--tags", "--always", "--dirty")
        result = self.export(GITHUB_REF="refs/heads/main")
        self.assertIn("numeric 1.2.3", result.stdout)
        identity = json.loads((self.root / "identity.json").read_text())
        self.assertEqual(identity["DESCRIBE"], describe)
        self.assertTrue(describe.startswith("v1.2.2-1-g"), describe)
        self.assertEqual(identity["DIRTY"], "0")

    def test_ci_candidate_identity_ignores_exact_tags(self):
        expected = self.git("rev-parse", "HEAD")
        for tag in ("v9.8.7", "v1.2.3"):
            self.git("tag", "-a", tag, "-m", "unrelated")
            for ref in ("refs/heads/main", "refs/pull/42/merge"):
                result = self.export(GITHUB_REF=ref, GITHUB_ACTIONS="true")
                self.assertIn("numeric 1.2.3", result.stdout)
                identity = json.loads((self.root / "identity.json").read_text())
                self.assertEqual(identity["DESCRIBE"], expected)
                self.assertEqual(identity["DIRTY"], "0")
                (self.root / "identity.json").unlink()

    def test_only_official_tag_push_passes_telemetry_to_export_plugin(self):
        self.git("tag", "-a", "v1.2.3", "-m", "release")
        probe = self.root / "telemetry.json"
        config = dict(OPENRC_TELEMETRY_ENDPOINT="https://example.invalid/v1/batches",
                      OPENRC_TELEMETRY_OPERATOR="Test", OPENRC_TELEMETRY_CONTACT="test@example.invalid")
        ci = dict(GITHUB_ACTIONS="true", GITHUB_REPOSITORY="bultodepapas/OpenRCsimulator",
                  GITHUB_EVENT_NAME="push", GITHUB_REF="refs/tags/v1.2.3", OPENRC_PUBLIC_RELEASE="true",
                  OPENRC_EXPECTED_TAG_OBJECT=self.git("rev-parse", "refs/tags/v1.2.3"))
        for name, env in (("local", {}), ("manual", dict(ci, GITHUB_EVENT_NAME="workflow_dispatch")),
                          ("fork", dict(ci, GITHUB_REPOSITORY="example/fork")),
                          ("main", dict(ci, GITHUB_REF="refs/heads/main")),
                          ("trial", dict(ci, OPENRC_PUBLIC_RELEASE="false")), ("official", ci)):
            with self.subTest(name=name):
                result = self.export(**env, **config, OPENRC_TELEMETRY_RELEASE_TAG="v1.2.3",
                                     PROBE_TELEMETRY=str(probe))
                self.assertTrue(probe.exists(), result.stdout)
                expected = ["v1.2.3", *config.values()] if name == "official" else [None] * 4
                self.assertEqual(json.loads(probe.read_text()), expected)
                probe.unlink()

    def test_local_exact_tag_requires_matching_numeric_version(self):
        self.git("tag", "v1.2.3")
        result = self.export()
        self.assertIn("numeric 1.2.3", result.stdout)
        self.assertEqual(json.loads((self.root / "identity.json").read_text())["DESCRIBE"], "v1.2.3")
        (self.root / "identity.json").unlink()
        self.git("tag", "-d", "v1.2.3")
        self.git("tag", "v9.8.7")
        result = self.export()
        self.assertIn("does not match project.godot", result.stdout)
        self.assertFalse((self.root / "identity.json").exists())

    def test_exact_mismatched_prerelease_and_branch_tags_are_rejected(self):
        for tag, ref in (("v9.8.7-rc.1", "refs/tags/v9.8.7-rc.1"),
                         ("v9.8.7", "refs/heads/main")):
            with self.subTest(tag=tag, ref=ref):
                self.git("tag", "-a", tag, "-m", "candidate")
                result = self.export(GITHUB_REF=ref)
                self.assertIn("does not match project.godot", result.stdout)
                self.assertFalse((self.root / "identity.json").exists())
                self.git("tag", "-d", tag)

    def test_crlf_project_version_reaches_engine_setup(self):
        (self.app / "project.godot").write_bytes(b'config/version="1.2.3"\r\n')
        result = self.export()
        self.assertEqual(result.returncode, 1, result.stdout)  # fake import exits 23
        self.assertIn("numeric 1.2.3", result.stdout)
        self.assertTrue((self.root / "identity.json").is_file(), result.stdout)

    def test_tagged_release_rejects_untracked_project_resource(self):
        self.git("tag", "-a", "v1.2.3", "-m", "candidate")
        (self.app / "scratch scene.gd").write_text("extends Node\n", encoding="utf-8")
        result = self.export(GITHUB_REF="refs/tags/v1.2.3")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("requires a clean working tree", result.stdout)
        self.assertFalse((self.root / "identity.json").exists())

    def test_branch_export_marks_untracked_project_resource_dirty(self):
        self.git("tag", "v1.2.3")
        (self.app / "scratch.gd").write_text("extends Node\n", encoding="utf-8")
        result = self.export(GITHUB_REF="refs/heads/main")
        self.assertEqual(result.returncode, 1, result.stdout)
        identity = json.loads((self.root / "identity.json").read_text())
        self.assertEqual(identity["DESCRIBE"], "v1.2.3-dirty")
        self.assertEqual(identity["DIRTY"], "1")

    def test_ignored_generated_files_and_nonproject_notes_do_not_dirty_identity(self):
        (self.root / ".gitignore").write_text("/app/.godot/\n/app/native/ground_vehicle/\n", encoding="utf-8")
        self.git("add", ".gitignore")
        self.git("commit", "--quiet", "-m", "generated artifact exclusions")
        self.git("tag", "-a", "v1.2.3", "-m", "candidate")
        for relative in (".godot/cache", "native/ground_vehicle/build-receipt.json"):
            path = self.app / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("fixture", encoding="utf-8")
        (self.root / "local-notes.md").write_text("outside the project", encoding="utf-8")
        result = self.export(GITHUB_REF="refs/tags/v1.2.3")
        self.assertEqual(result.returncode, 1, result.stdout)  # fake import exits 23
        identity = json.loads((self.root / "identity.json").read_text())
        self.assertEqual(identity["DESCRIBE"], "v1.2.3")
        self.assertEqual(identity["DIRTY"], "0")

    def test_release_rejects_wrong_commit_dirty_tree_and_numeric_mismatch(self):
        self.git("tag", "-a", "v1.2.3", "-m", "candidate")
        self.git("tag", "-a", "v9.8.7", "-m", "candidate")
        result = self.export(GITHUB_REF="refs/tags/v9.8.7")
        self.assertIn("does not match project.godot", result.stdout)
        (self.app / "project.godot").write_text('config/version="1.2.3"\n# dirty\n', encoding="utf-8")
        result = self.export(GITHUB_REF="refs/tags/v1.2.3")
        self.assertIn("requires a clean working tree", result.stdout)
        self.git("add", ".")
        self.git("commit", "--quiet", "-m", "advance HEAD")
        result = self.export(GITHUB_REF="refs/tags/v1.2.3")
        self.assertIn("does not identify checked source commit", result.stdout)
        self.assertFalse((self.root / "identity.json").exists())

    def test_release_rejects_lightweight_and_wrong_named_tag_objects(self):
        self.git("tag", "v1.2.3")
        result = self.export(GITHUB_REF="refs/tags/v1.2.3")
        self.assertIn("expected an annotated tag", result.stdout)
        self.git("tag", "-d", "v1.2.3")
        self.git("tag", "-a", "v1.2.3-rc1", "-m", "candidate")
        self.git("update-ref", "refs/tags/v1.2.3", self.git("rev-parse", "refs/tags/v1.2.3-rc1"))
        result = self.export(GITHUB_REF="refs/tags/v1.2.3")
        self.assertIn("annotated tag name differs", result.stdout)
        self.assertFalse((self.root / "identity.json").exists())

    def test_ci_tag_export_requires_preflight_object_and_rejects_replacement(self):
        self.git("tag", "-a", "v1.2.3", "-m", "candidate")
        ref = "refs/tags/v1.2.3"
        expected = self.git("rev-parse", ref)
        result = self.export(GITHUB_REF=ref, GITHUB_ACTIONS="true")
        self.assertIn("requires the preflight tag object", result.stdout)
        self.git("tag", "-f", "-a", "v1.2.3", "-m", "changed annotation")
        result = self.export(GITHUB_REF=ref, GITHUB_ACTIONS="true", OPENRC_EXPECTED_TAG_OBJECT=expected)
        self.assertIn("annotation object changed", result.stdout)
        self.assertFalse((self.root / "identity.json").exists())
        new_object = self.git("rev-parse", ref)
        result = self.export(GITHUB_REF=ref, GITHUB_ACTIONS="true", OPENRC_EXPECTED_TAG_OBJECT=new_object)
        self.assertIn("numeric 1.2.3", result.stdout)
        self.assertEqual(json.loads((self.root / "identity.json").read_text())["DESCRIBE"], "v1.2.3")

    def test_malformed_release_tags_and_arguments_fail_before_engine_setup(self):
        for tag in ("vlatest", "v1.2.3garbage", "v1.2.3-", "v1.2.3-rc_2"):
            with self.subTest(tag=tag):
                self.git("tag", tag)
                result = self.export(GITHUB_REF="refs/tags/" + tag)
                self.assertEqual(result.returncode, 1, result.stdout)
                self.assertIn("release tag must be", result.stdout)
        result = self.export("1.2.3")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("takes no version argument", result.stdout)
        self.assertFalse((self.root / "identity.json").exists())

    def test_invalid_mac_ground_inputs_stop_before_import(self):
        result = self.export(PROBE_MAC_GROUND_STATUS="29")
        self.assertEqual(result.returncode, 29, result.stdout)
        self.assertNotIn("== import", result.stdout)
        self.assertFalse((self.root / "identity.json").exists())

    def test_zero_exit_import_error_stops_before_export(self):
        self.git("tag", "v1.2.3")
        result = self.export(PROBE_IMPORT_ERROR="1")
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("engine error while importing", result.stdout)
        self.assertNotIn("== export Linux", result.stdout)
        output = self.output_path(result)
        self.assertIn("SCRIPT ERROR: simulated import failure", (output / "export-failure.log").read_text())
        self.assertTrue((output / "export-source-status.txt").is_file())

    def test_enrolled_host_with_unavailable_worker_refuses_before_engine(self):
        queue = self.root / "unavailable-queue"
        queue.mkdir()
        (queue / "enrollment.json").write_text("{}", encoding="utf-8")
        result = self.export(OPENRC_TESTQUEUE_ROOT=str(queue), OPENRC_TESTQUEUE_CONTEXT="")
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("testqueue worker unavailable", result.stdout)
        self.assertNotIn("ModuleNotFoundError", result.stdout)
        self.assertFalse((self.root / "identity.json").exists())
        output = self.output_path(result)
        self.assertIn("testqueue worker unavailable", (output / "export-failure.log").read_text())

    def test_failed_companion_qualification_stops_before_metadata_capture(self):
        result = self.export(PROBE_IMPORT_UID="1", PROBE_QUALIFICATION_STATUS="39")
        self.assertEqual(result.returncode, 39, result.stdout)
        self.assertNotIn("== capture source, tool and native receipt identities", result.stdout)

    def test_import_generated_uid_is_reported_on_metadata_refusal(self):
        (self.app / "test_generated.gd").write_text("extends Node\n", encoding="utf-8")
        release = self.root / "tools/release"
        release.mkdir(parents=True, exist_ok=True)
        repo = Path(__file__).resolve().parents[2]
        for name in ("manifest.py", "elf_audit.py", "macos_reference_receipt.py", "legal_notices.py"):
            shutil.copyfile(repo / "tools/release" / name, release / name)
        documents = ("LICENSE", "LICENSING.md", "TRADEMARKS.md", "ASSET-LICENSES.md")
        for name in documents:
            shutil.copyfile(repo / name, self.root / name)
        self.git("add", "app/test_generated.gd", "tools/release", *documents)
        self.git("commit", "--quiet", "-m", "tracked script and metadata tools")
        handoff = self.root / "github-output"
        handoff.write_text("other_step=unchanged\n", encoding="utf-8")

        result = self.export(PROBE_IMPORT_UID="1", GITHUB_OUTPUT=str(handoff))
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("source cleanliness changed since export identity was selected", result.stdout)
        output = self.output_path(result)
        self.assertEqual((output / "export-failure.log").read_text(), "fake import completed\n")
        status = (output / "export-source-status.txt").read_text()
        self.assertIn("== tracked changes in all paths (names only) ==", status)
        self.assertIn("== untracked app paths (excluding ignored; names only) ==", status)
        self.assertIn("app/test_generated.gd.uid\n", status)
        self.assertNotIn("uid://generatedfixture", status)
        self.assertFalse((output / ".release-inputs.json").exists())
        self.assertFalse((output / "release-manifest.json").exists())
        self.assertFalse(list(output.glob("openrc-simulator-*.zip")))
        self.assertEqual(handoff.read_text(), "other_step=unchanged\n")

    def test_failure_status_lists_tracked_changes_and_only_untracked_app_paths(self):
        tracked = self.root / "tracked-note.txt"
        tracked.write_text("original\n", encoding="utf-8")
        self.git("add", "tracked-note.txt")
        self.git("commit", "--quiet", "-m", "tracked note")
        tracked.write_text("private tracked content\n", encoding="utf-8")
        (self.app / "untracked.gd").write_text("private app content\n", encoding="utf-8")
        (self.root / "untracked-note.txt").write_text("private outside content\n", encoding="utf-8")
        result = self.export()
        self.assertEqual(result.returncode, 1, result.stdout)
        output = self.output_path(result)
        failure_log = (output / "export-failure.log").read_text()
        self.assertIn("fake engine exited 23\n", failure_log)
        self.assertIn("Godot check failed: process_exit (process exit 23)", failure_log)
        raw_logs = list((self.root / "tmp").glob("nk3-export-*/checks/export-import-*/engine.log"))
        self.assertEqual(len(raw_logs), 1)
        self.assertEqual(raw_logs[0].read_bytes(), b"fake engine exited 23\n")
        self.assertIn(f"report: {raw_logs[0].parent / 'report.json'}", failure_log)
        status = (output / "export-source-status.txt").read_text()
        tracked_section, untracked_section = status.split("== untracked app paths (excluding ignored; names only) ==\n")
        self.assertIn("tracked-note.txt\n", tracked_section)
        self.assertIn("app/untracked.gd\n", untracked_section)
        self.assertNotIn("untracked-note.txt", status)
        self.assertNotIn("private ", status)

    def test_diagnostic_failures_do_not_replace_export_failure(self):
        fake_bin = self.root / "fake-bin"
        fake_bin.mkdir()
        git = fake_bin / "git"
        git.write_text('#!/usr/bin/env bash\n'
                       'for arg in "$@"; do [[ "$arg" != --name-only ]] || exit 42; done\n'
                       f'exec {shlex.quote(shutil.which("git"))} "$@"\n', encoding="utf-8")
        cp = fake_bin / "cp"
        cp.write_text("#!/usr/bin/env bash\nexit 43\n", encoding="utf-8")
        python = fake_bin / "python3"
        python.write_text('#!/usr/bin/env bash\n'
                          'if [[ "$1" == */tools/release/manifest.py && "$2" == capture ]]; then exit 37; fi\n'
                          f'exec {shlex.quote(shutil.which("python3"))} "$@"\n', encoding="utf-8")
        for executable in (git, cp, python):
            executable.chmod(0o755)
        result = self.export(PROBE_IMPORT_UID="1", PATH=str(fake_bin) + os.pathsep + os.environ["PATH"])
        self.assertEqual(result.returncode, 37, result.stdout)
        output = self.output_path(result)
        self.assertFalse((output / "export-failure.log").exists())
        status = (output / "export-source-status.txt").read_text()
        self.assertIn("[tracked changes unavailable or timed out]", status)
        self.assertIn("app/test_generated.gd.uid\n", status)

    def test_failure_after_reserving_output_keeps_status_before_engine_setup(self):
        fake_bin = self.root / "fake-bin"
        fake_bin.mkdir()
        mkdir = fake_bin / "mkdir"
        mkdir.write_text('#!/usr/bin/env bash\n'
                         'if [[ "$1" == -- && "$2" == */linux ]]; then exit 39; fi\n'
                         f'exec {shlex.quote(shutil.which("mkdir"))} "$@"\n', encoding="utf-8")
        mkdir.chmod(0o755)
        result = self.export(PATH=str(fake_bin) + os.pathsep + os.environ["PATH"])
        self.assertEqual(result.returncode, 39, result.stdout)
        output = self.output_path(result)
        self.assertTrue((output / "export-source-status.txt").is_file())
        self.assertFalse((output / "export-failure.log").exists())


@unittest.skipUnless(sys.platform.startswith("linux"), "export shell checks require a Linux host")
class ExportDiagnostics(unittest.TestCase):
    """Exercise the real export sections with checked fake-engine processes."""

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="openrc export diagnostics ")
        self.addCleanup(self.temp.cleanup)
        self.repo = Path(__file__).resolve().parents[2]
        self.source = (self.repo / "app/export.sh").read_text(encoding="utf-8")
        self.counter = itertools.count()

    def run_section(self, section, phase="", target="", mode="", short_timeout=False):
        root = Path(self.temp.name) / f"case-{next(self.counter)}"
        app = root / "app"
        dist = root / "dist"
        for directory in (app / "data/fields", dist / "linux", dist / "windows", dist / "macos",
                          root / "tools/godot", root / "fake-bin", root / "evidence"):
            directory.mkdir(parents=True, exist_ok=True)
        if mode == "bad_runner_output":
            # The real checked runner will reject a file where its output directory should be.
            (root / "evidence/checks").write_text("not a directory", encoding="utf-8")
        (app / "data/fields/default.json").write_text(json.dumps({
            "objects": [{"positions": {"value": [[0, 0, 0], [1, 1, 1], [2, 2, 2]]}}],
        }), encoding="utf-8")
        (dist / "linux/openrc-simulator.x86_64").write_bytes(b"linux fixture")
        (dist / "windows/OpenRC Simulator.exe").write_bytes(b"windows fixture")
        with zipfile.ZipFile(dist / "macos/OpenRC Simulator.zip", "w") as archive:
            archive.writestr("OpenRC Simulator.app/Contents/Resources/game.pck", b"macOS fixture")
        copy_checked_runner(self.repo, root)
        # The actual native compilers run on their target hosts. Exercise
        # their export handoff here, including the directory passed to Godot.
        club = root / "services/multiplayer"
        club.mkdir(parents=True)
        for name in ("desktop_package.py", "build_quiche.py"):
            (club / name).write_text("# fixture\n")
        builder = club / "test_echo.sh"
        builder.write_text('#!/bin/sh\nmkdir "$4"\n')
        builder.chmod(0o755)
        for platform in ("windows", "macos"):
            (root / f"tmp/club-{platform}/experimental-club").mkdir(parents=True)
        if section == "smoke":
            (root / "evidence/club-linux").mkdir()
        python = root / "fake-bin/python3"
        python.write_text(
            '#!/usr/bin/env bash\n'
            'case "$1" in */tools/companions/qualify.py|*/tools/release/manifest.py|*/research/native-kernel/package.py) exit 0 ;; esac\n'
            f'exec {shlex.quote(sys.executable)} "$@"\n', encoding="utf-8")
        python.chmod(0o755)
        engine = root / "fake-engine.py"
        engine.write_text('''#!/usr/bin/env python3
import json
import os
from pathlib import Path
import sys
import time

args = sys.argv[1:]
def platform(path):
    if path.endswith("openrc-simulator.x86_64"):
        return "Linux"
    if path.endswith("OpenRC Simulator.exe"):
        return "Windows"
    return "macOS"

if "--import" in args:
    phase, target = "import", ""
elif "--export-release" in args:
    index = args.index("--export-release")
    phase, target = "export", args[index + 1]
    directory = Path(os.environ["OPENRC_CLUB_DIRECTORY"])
    assert directory.is_dir() and "club-" + target.lower() in directory.parts
    Path(args[index + 2]).write_bytes(b"nonempty fixture export")
elif "OPENRC_CLUB_PACKAGE_CHECK" in os.environ:
    phase, target = "club", os.environ["OPENRC_CLUB_PACKAGE_CHECK"]
else:
    script = Path(args[args.index("--script") + 1]).name
    phase = {"check_mac_ground_pack.gd": "mac-ground",
             "check_field_pack.gd": "field", "rotorcraft_package_smoke.gd": "rotorcraft",
             "check_native_pack.gd": "native", "check_scene_textures.gd": "textures"}[script]
    if phase == "textures":
        target = ""
    elif phase in ("mac-ground", "field"):
        target = platform(args[-2])
    else:
        target = platform(args[args.index("--main-pack") + 1])

with Path(os.environ["PROBE_CALLS"]).open("a", encoding="utf-8") as stream:
    stream.write(f"{phase}:{target}\\n")
selected = phase == os.environ["PROBE_PHASE"] and target == os.environ["PROBE_TARGET"]
mode = os.environ["PROBE_MODE"] if selected else ""
if mode == "timeout":
    print("fixture before timeout", flush=True)
    time.sleep(4)
if mode == "overflow":
    sys.stdout.buffer.write(b"x" * (8 * 1024 * 1024 + 1024))
    sys.stdout.buffer.flush()
    sys.exit(0)
diagnostics = {
    "bare": "ERROR: fixture diagnostic",
    "plain": "SCRIPT ERROR: fixture diagnostic",
    "shader": "SHADER ERROR: fixture diagnostic",
    "indented": "    SCRIPT ERROR: fixture diagnostic",
    "ansi": "\\x1b[31mSCRIPT ERROR: fixture diagnostic\\x1b[0m",
}
if mode in diagnostics:
    print(diagnostics[mode])
if mode == "warning":
    print("WARNING: expected fixture warning")
if mode == "missing":
    print("fixture stopped before its completion marker")
    sys.exit(0)
if phase in ("mac-ground", "field", "rotorcraft"):
    if phase == "mac-ground":
        marker = "Mac ground release resources verified"
    elif phase == "field":
        count = 2 if mode == "wrong_count" else 3
        marker = f"Pack tree catalog, imported atlas, license and {count}-tree field validated"
    else:
        count = 0 if mode == "zero_checks" else 7 if mode == "wrong_count" else 8
        marker = f"Rotorcraft package smoke: {count} checks, 0 failures"
    if mode == "prefixed":
        marker = "did not reach: " + marker
    elif mode == "suffixed":
        marker += " (not completed)"
    elif mode == "colored":
        marker = "\\x1b[32m" + marker + "\\x1b[0m"
    print(marker)
    if mode == "duplicate":
        print(marker)
elif phase == "native":
    passed = mode not in ("false_native", "spoof_native")
    schema = "wrong" if mode == "wrong_format" else "openrc-r11-host-native-package-smoke-v1"
    line = "R11_NATIVE_PACKAGE_SMOKE " + json.dumps({"format": schema, "passed": passed}, separators=(",", ":"))
    print(line)
    if mode == "spoof_native":
        print('{"passed":true}')
    if mode == "duplicate_native":
        print(line)
elif phase == "textures":
    print("Scene textures: 3 scenes, 0 with repeated textures")
elif phase == "club":
    installed = (Path(__file__).parent / "dist/linux/experimental-club").is_dir()
    print("MP-PUB package installed=" + str(installed).lower() + " home_return=true")
else:
    print(f"fixture {phase} completed")
sys.exit(23 if mode == "nonzero" else 0)
''', encoding="utf-8")
        engine.chmod(0o755)
        cleanup = self.source.split("cleanup() {\n", 1)[1].split("\n}\ntrap cleanup EXIT\n", 1)[0]
        checked = self.source.split("run_checked() {\n", 1)[1].split("\n}\n", 1)[0]
        completion = self.source.split("require_completion_line() {\n", 1)[1].split("\n}\n", 1)[0]
        if short_timeout:
            # Keep the actual checked runner; shorten the budget only in this disposable fixture.
            checked = checked.replace('--timeout "$budget"', '--timeout 2')
        if section == "export":
            block = self.source.split('echo "== import (a fresh clone has no .godot cache)"\n', 1)[1]
            block = 'echo "== import (a fresh clone has no .godot cache)"\n' + block.split(
                '\necho "== native package artifacts:', 1)[0]
        else:
            block = self.source.split('echo "== default field and compiled loader', 1)[1]
            block = 'echo "== default field and compiled loader' + block.split('\necho "== packages"\n', 1)[0]
        handoff = self.source.split('# CI consumes only this successful run;', 1)[1]
        handoff = handoff.split("\n", 1)[1]
        shell = root / "exercise.sh"
        variables = {
            "ROOT": root, "HERE": app, "DIST": dist, "GODOT": engine, "HOST_GODOT": engine, "LINUX_EXE": engine,
            "OPENRC_BUILD_COMMIT": "a" * 40,
            "NK3_EVIDENCE": root / "evidence", "TEMPLATE_DIR": root / "templates", "VERSION": "v1.2.3",
        }
        setup = "\n".join(f"{name}={shlex.quote(str(value))}" for name, value in variables.items())
        shell.write_text(
            '#!/usr/bin/env bash\nset -euo pipefail\n' + setup + '\n'
            'LOG="$(mktemp)"\nPACK_PROBE="$(mktemp -d)"\nHOST_PROBE="$(mktemp -d)"\n'
            'cleanup() {\n' + cleanup + '\n}\ntrap cleanup EXIT\n'
            'run_checked() {\n' + checked + '\n}\n'
            'require_completion_line() {\n' + completion + '\n}\n' + block + '\n' + handoff,
            encoding="utf-8")
        handoff_file = root / "github-output"
        handoff_file.write_text("other_step=unchanged\n", encoding="utf-8")
        env = {**os.environ, "PATH": str(root / "fake-bin") + os.pathsep + os.environ["PATH"],
               "PROBE_CALLS": str(root / "calls"), "PROBE_PHASE": phase, "PROBE_TARGET": target,
               "PROBE_MODE": mode, "GITHUB_OUTPUT": str(handoff_file)}
        result = subprocess.run(["bash", str(shell)], cwd=root, env=env, text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30)
        return result, root, handoff_file

    def assert_failed(self, result, root, handoff):
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertEqual(handoff.read_text(), "other_step=unchanged\n")
        self.assertTrue((root / "dist/export-failure.log").is_file(), result.stdout)
        self.assertTrue((root / "dist/export-source-status.txt").is_file(), result.stdout)
        return (root / "dist/export-failure.log").read_text(encoding="utf-8")

    def test_clean_and_warning_only_sections_complete(self):
        for section, phase, target in (("export", "import", ""), ("smoke", "field", "Windows")):
            for mode in ("", "warning"):
                with self.subTest(section=section, mode=mode):
                    result, root, handoff = self.run_section(section, phase, target, mode)
                    self.assertEqual(result.returncode, 0, result.stdout)
                    self.assertIn("package_dir=", handoff.read_text())
                    self.assertFalse((root / "dist/export-failure.log").exists())
                    reports = list((root / "evidence/checks").rglob("report.json"))
                    self.assertEqual(len(reports), 5 if section == "export" else 10)
                    self.assertTrue(all(json.loads(path.read_text())["ok"] for path in reports))
                    if mode == "warning":
                        self.assertEqual(sum(json.loads(path.read_text())["counts"]["warning"]
                                             for path in reports), 1)

    def test_zero_exit_engine_diagnostics_fail_every_branch(self):
        branches = [("export", "import", ""), ("export", "textures", "")]
        branches += [("export", "export", target) for target in ("Linux", "Windows", "macOS")]
        branches += [("smoke", "mac-ground", "macOS"), ("smoke", "field", "Linux"), ("smoke", "rotorcraft", "Windows"),
                     ("smoke", "native", "Linux")]
        for section, phase, target in branches:
            for mode in ("bare", "plain", "shader", "indented", "ansi"):
                with self.subTest(phase=phase, target=target, mode=mode):
                    result, root, handoff = self.run_section(section, phase, target, mode)
                    log = self.assert_failed(result, root, handoff)
                    self.assertIn("ERROR: fixture diagnostic", log)
                    self.assertIn("Godot check failed: engine_error", log)

    def test_each_platform_smoke_requires_its_terminal_marker(self):
        branches = [(phase, target) for phase in ("field", "rotorcraft")
                    for target in ("Linux", "Windows", "macOS")]
        branches.extend([("mac-ground", "macOS"), ("native", "Linux"), ("club", "offline"), ("club", "installed")])
        for phase, target in branches:
            with self.subTest(phase=phase, target=target):
                result, root, handoff = self.run_section("smoke", phase, target, "missing")
                log = self.assert_failed(result, root, handoff)
                self.assertIn("fixture stopped before its completion marker", log)
                self.assertIn("missing_required_text", result.stdout)
                calls = (root / "calls").read_text().splitlines()
                self.assertEqual(calls[-1], f"{phase}:{target}")

    def test_completion_requires_expected_counts_and_successful_native_report(self):
        controls = (("field", "wrong_count"), ("rotorcraft", "zero_checks"),
                    ("rotorcraft", "wrong_count"), ("native", "false_native"),
                    ("native", "spoof_native"), ("native", "wrong_format"),
                    ("native", "duplicate_native"))
        for phase, mode in controls:
            with self.subTest(phase=phase, mode=mode):
                result, root, handoff = self.run_section("smoke", phase, "Linux", mode)
                log = self.assert_failed(result, root, handoff)
                self.assertTrue(log, result.stdout)
                if mode in ("spoof_native", "wrong_format", "duplicate_native"):
                    self.assertIn("native package identity check failed", result.stdout)

    def test_completion_marker_must_be_one_whole_line(self):
        labels = {"Linux": "openrc-simulator.x86_64", "Windows": "OpenRC Simulator.exe", "macOS": "macos.pck"}
        for phase in ("field", "rotorcraft", "mac-ground"):
            for mode, platform in (("prefixed", "Linux"), ("suffixed", "Windows"), ("duplicate", "macOS")):
                target = "macOS" if phase == "mac-ground" else platform
                with self.subTest(phase=phase, mode=mode, target=target):
                    result, root, handoff = self.run_section("smoke", phase, target, mode)
                    log = self.assert_failed(result, root, handoff)
                    self.assertIn("expected exactly one complete marker line", log)
                    self.assertIn("found 2" if mode == "duplicate" else "found 0", log)
                    self.assertEqual((root / "calls").read_text().splitlines()[-1], f"{phase}:{target}")
                    reports = [json.loads(path.read_text()) for path in (root / "evidence/checks").rglob("report.json")]
                    label = "export-mac-ground" if phase == "mac-ground" else f"export-{phase}-{labels[target]}"
                    matches = [item for item in reports if item["label"] == label]
                    self.assertEqual(len(matches), 1)
                    self.assertTrue(matches[0]["ok"], "the substring-only runner check must pass this control")

    def test_colorized_completion_marker_is_accepted(self):
        for phase, target in (("field", "Windows"), ("rotorcraft", "Windows"), ("mac-ground", "macOS")):
            with self.subTest(phase=phase):
                result, _root, handoff = self.run_section("smoke", phase, target, "colored")
                self.assertEqual(result.returncode, 0, result.stdout)
                self.assertIn("package_dir=", handoff.read_text())

    def test_nonzero_and_timeout_fail_and_keep_the_partial_log(self):
        branches = (("export", "import", ""), ("export", "textures", ""), ("export", "export", "Windows"),
                    ("smoke", "field", "macOS"), ("smoke", "rotorcraft", "Windows"),
                    ("smoke", "mac-ground", "macOS"), ("smoke", "native", "Linux"))
        for section, phase, target in branches:
            for mode in ("nonzero", "timeout"):
                with self.subTest(phase=phase, target=target, mode=mode):
                    result, root, handoff = self.run_section(section, phase, target, mode, short_timeout=True)
                    log = self.assert_failed(result, root, handoff)
                    self.assertIn("Godot check failed: " + ("timeout" if mode == "timeout" else "process_exit"), log)
                    if mode == "timeout":
                        self.assertIn("fixture before timeout", log)

    def test_runner_configuration_error_is_retained_without_launching_engine(self):
        result, root, handoff = self.run_section("export", "import", "", "bad_runner_output")
        log = self.assert_failed(result, root, handoff)
        self.assertEqual(result.returncode, 1)
        self.assertIn("Godot check configuration/output error:", log)
        self.assertIn("evidence/checks", log)
        self.assertFalse((root / "calls").exists())

    def test_output_limit_fails_without_losing_the_bounded_log(self):
        result, root, handoff = self.run_section("export", "import", "", "overflow")
        log = self.assert_failed(result, root, handoff)
        self.assertIn("Godot check failed: log_limit", log)
        raw_logs = list((root / "evidence/checks").rglob("engine.log"))
        self.assertEqual(len(raw_logs), 1)
        raw = raw_logs[0].read_bytes()
        self.assertEqual(raw, b"x" * (8 * 1024 * 1024))
        self.assertIn(raw.decode("ascii"), log)
        self.assertGreater(len(log), len(raw))
        self.assertLessEqual(len(log) - len(raw), 4096)


@unittest.skipUnless(sys.platform.startswith("linux"), "package shell checks require a Linux host")
class ExportPackaging(unittest.TestCase):
    """Run the real final packaging/handoff commands on disposable payloads."""

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="openrc package fixture ")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.dist = self.root / "export with spaces"
        for platform in ("linux", "windows", "macos"):
            (self.dist / platform).mkdir(parents=True)
        self.linux = self.dist / "linux/openrc-simulator.x86_64"
        shutil.copyfile("/bin/true", self.linux)  # Real ELF; it is inventoried, never executed here.
        self.linux.chmod(0o755)
        sidecar = self.dist / "linux/native/kernel/libopenrc_native_kernel.so"
        sidecar.parent.mkdir(parents=True)
        sidecar.write_bytes(self.linux.read_bytes())
        (self.dist / "linux/libopenrc_ground_vehicle.so").write_bytes(self.linux.read_bytes())
        (self.dist / "windows/OpenRC Simulator.exe").write_bytes(b"fixture exe")
        # NK-4: the Windows package carries its qualified native kernel beside the executable.
        windows_kernel = self.dist / "windows/native/kernel"
        windows_kernel.mkdir(parents=True)
        (windows_kernel / "openrc_native_kernel.dll").write_bytes(b"fixture native kernel dll")
        (windows_kernel / "openrc_native_kernel.gdextension").write_text("[configuration]\n", encoding="utf-8")
        (windows_kernel / "LICENSE.godot-cpp.md").write_text("MIT\n", encoding="utf-8")
        self.handoff = self.root / "github output"
        self.version = "v1.2.3-rc.2"
        repo = Path(__file__).resolve().parents[2]
        sys.path.insert(0, str(repo / "tools/release"))
        self.addCleanup(sys.path.remove, str(repo / "tools/release"))
        from test_manifest import prepare_repository
        from test_macos_reference_receipt import stage_club, write_fixture_zip
        import manifest
        self.mac_payload = write_fixture_zip(self.dist / "macos/OpenRC Simulator.zip")
        editor, templates, env = prepare_repository(self.root, self.version,
            hashlib.sha256(self.linux.read_bytes()).hexdigest(),
            hashlib.sha256((windows_kernel / "openrc_native_kernel.dll").read_bytes()).hexdigest())
        self.captured = manifest.capture(self.root, editor, templates, env)
        self.mac_club = self.root / "tmp/club-macos/experimental-club"
        stage_club(self.mac_club, self.captured["source"]["commit"])
        windows_club = self.root / "tmp/club-windows/experimental-club"
        windows_club.mkdir(parents=True)
        (windows_club / "codec.dll").write_bytes(b"fixture client")
        verifier = self.root / "services/multiplayer/check_release.py"
        verifier.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(repo / "services/multiplayer/check_release.py", verifier)
        runtime = self.dist / "linux/experimental-club"
        (runtime / "quiche").mkdir(parents=True)
        dependency = self.root / "tmp/evidence/club-quic"
        dependency.mkdir(parents=True)
        for directory in (dependency, runtime / "quiche"):
            (directory / "receipt.json").write_text('{"files":{}}')
        for name in ("club", "openrc-club", "serve_lan.sh", "trial_credentials.sh"):
            shutil.copy(self.linux, runtime / name)
        for name in ("codec.so", "codec.gdextension", "PLAY.md", "LICENSE", "LICENSE.godot-cpp.md"):
            (runtime / name).write_bytes(b"fixture")
        manifest.write_new(self.dist / manifest.SNAPSHOT, manifest.json_text(self.captured))
        embedded_manifest = self.root / "app/native/kernel/package.json"
        embedded_manifest.write_text('{"fixture": true}\n')
        receipt = {
            "format": "openrc-native-kernel-package-artifact v1",
            "executable_sha256": manifest.file_info(self.linux)["sha256"],
            "native_binary_sha256": manifest.file_info(sidecar)["sha256"],
            "editor_sha256": self.captured["inputs"]["editor"]["sha256"],
            "template_sha256": self.captured["inputs"]["template/linux_release.x86_64"]["sha256"],
            "manifest_sha256": manifest.file_info(embedded_manifest)["sha256"],
        }
        (self.dist / "linux/native/kernel/package-receipt.json").write_text(manifest.json_text(receipt))
        windows_manifest = self.root / "app/native/kernel/package-windows.json"
        windows_manifest.write_text('{"fixture": true, "platform": "windows"}\n')
        windows_receipt = {
            "format": "openrc-native-kernel-package-artifact v1", "platform": "windows",
            "executable_sha256": manifest.file_info(self.dist / "windows/OpenRC Simulator.exe")["sha256"],
            "native_binary_sha256": manifest.file_info(windows_kernel / "openrc_native_kernel.dll")["sha256"],
            "editor_sha256": "e" * 64,
            "template_sha256": self.captured["inputs"]["template/windows_release_x86_64.exe"]["sha256"],
            "manifest_sha256": manifest.file_info(windows_manifest)["sha256"],
        }
        (windows_kernel / "package-receipt.json").write_text(manifest.json_text(windows_receipt))
        self.names = [f"openrc-simulator-{self.version}-{suffix}.zip" for suffix in
                      ("linux-x86_64", "windows-x86_64", "macos-universal")]
        source = (Path(__file__).parents[1] / "export.sh").read_text(encoding="utf-8")
        cleanup = source.split("cleanup() {\n", 1)[1].split("\n}\ntrap cleanup EXIT\n", 1)[0]
        self.commands = "cleanup() {\n" + cleanup + "\n}\ntrap cleanup EXIT\n" \
            + source.split('echo "== packages"\n', 1)[1]
        self.engine_log = self.root / "fake-engine.log"
        self.engine_log.write_text("last engine output\n", encoding="utf-8")

    def package(self, **overrides):
        env = os.environ.copy()
        env.update(ROOT=str(self.root), HERE=str(self.root / "app"), DIST=str(self.dist), VERSION=self.version, GITHUB_OUTPUT=str(self.handoff),
                   LOG=str(self.engine_log), PACK_PROBE="", HOST_PROBE="", NK3_EVIDENCE=str(self.root / "tmp/evidence"))
        env.update(overrides)
        return subprocess.run([os.environ.get("OPENRC_TEST_BASH", "bash"), "-euc", self.commands],
                              cwd=self.root, env=env, text=True, stdout=subprocess.PIPE,
                              stderr=subprocess.STDOUT, timeout=30)

    def test_success_handoff_identifies_exact_checked_package_set(self):
        result = self.package()
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertEqual(self.handoff.read_text(), f"package_dir={self.dist}\nversion={self.version}\n")
        self.assertFalse(self.engine_log.exists()) # The real success cleanup ran.
        self.assertEqual({path.name for path in self.dist.iterdir() if path.is_file()},
                         set(self.names + ["linux-abi.json", "release-manifest.json", "SHA256SUMS", ".release-inputs.json"]))
        sums = (self.dist / "SHA256SUMS").read_text().splitlines()
        self.assertEqual(len(sums), 5)
        for name, line in zip(self.names + ["linux-abi.json", "release-manifest.json"], sums):
            self.assertEqual(line, f"{hashlib.sha256((self.dist / name).read_bytes()).hexdigest()}  {name}")
        with zipfile.ZipFile(self.dist / self.names[0]) as archive:
            self.assertEqual(archive.read("openrc-simulator.x86_64"), self.linux.read_bytes())
            self.assertEqual(archive.read("native/kernel/libopenrc_native_kernel.so"), self.linux.read_bytes())
            self.assertEqual((archive.getinfo("openrc-simulator.x86_64").external_attr >> 16) & 0o777, 0o755)
        with zipfile.ZipFile(self.dist / self.names[1]) as archive:
            self.assertEqual(archive.read("experimental-club/codec.dll"), b"fixture client")
        with zipfile.ZipFile(self.dist / self.names[2]) as archive:
            receipt_name = "OpenRC Simulator.app.openrc-reference-receipt"
            from legal_notices import FILENAMES
            self.assertEqual(set(archive.namelist()), set(self.mac_payload) | {receipt_name}
                             | {"experimental-club/" + path.relative_to(self.mac_club).as_posix()
                                for path in self.mac_club.rglob("*") if path.is_file()}
                             | {"legal/" + name for name in FILENAMES})
            for name, payload in self.mac_payload.items():
                self.assertEqual(archive.read(name), payload)
        import legal_notices
        expected = legal_notices.build_bundle(self.root, self.captured["source"])
        for name in self.names:
            legal_notices.verify_archive(self.dist / name, expected=expected, required=True)
        # Exercise the actual transfer gate with only the six public deliverables.
        transferred = self.root / "downloaded"
        transferred.mkdir()
        for name in self.names + ["linux-abi.json", "release-manifest.json", "SHA256SUMS"]:
            shutil.copyfile(self.dist / name, transferred / name)
        checked = subprocess.run([sys.executable, str(self.root / "tools/release/manifest.py"), "verify",
                                  "--directory", str(transferred), "--expected-tag", self.version,
                                  "--expected-commit", self.captured["source"]["commit"],
                                  "--expected-run-id", "123", "--expected-repository", "owner/project"],
                                 text=True, capture_output=True, timeout=30)
        self.assertEqual(checked.returncode, 0, checked.stdout + checked.stderr)

    def test_success_cleanup_failure_still_fails_the_export(self):
        fake_bin = self.root / "fake-bin"
        fake_bin.mkdir()
        remove = fake_bin / "rm"
        remove.write_text("#!/usr/bin/env bash\nexit 38\n", encoding="utf-8")
        remove.chmod(0o755)
        result = self.package(PATH=str(fake_bin) + os.pathsep + os.environ["PATH"])
        self.assertEqual(result.returncode, 38, result.stdout)

    def test_failed_packaging_never_emits_a_success_handle(self):
        (self.dist / "macos/OpenRC Simulator.zip").unlink()
        result = self.package()
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertFalse(self.handoff.exists())
        self.assertFalse((self.dist / "SHA256SUMS").exists())
        self.assertTrue(self.linux.exists())

    def test_changed_qualified_executable_rejects_final_manifest_and_handoff(self):
        # ELF stays valid, but its bytes no longer match the prior package qualification receipt.
        with self.linux.open("ab") as output:
            output.write(b"changed after qualification")
        result = self.package()
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("qualified native package receipt", result.stdout)
        self.assertFalse(self.handoff.exists())
        self.assertFalse((self.dist / "release-manifest.json").exists())

    def test_invalid_elf_rejects_final_manifest_and_handoff(self):
        self.linux.write_bytes(b"\x7fELFbroken")
        result = self.package()
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertFalse(self.handoff.exists())
        self.assertFalse((self.dist / "release-manifest.json").exists())

    def test_ci_uploads_only_the_run_and_version_returned_by_export(self):
        workflow = (Path(__file__).parents[2] / ".github/workflows/ci.yml").read_text(encoding="utf-8")
        self.assertIn("      - id: packages\n        run: app/export.sh", workflow)
        artifact = workflow.split("          name: release-builds\n", 1)[1].split("\n  release:", 1)[0]
        for suffix in ("linux-x86_64", "windows-x86_64", "macos-universal"):
            self.assertIn("${{ steps.packages.outputs.package_dir }}/openrc-simulator-"
                          "${{ steps.packages.outputs.version }}-" + suffix + ".zip", artifact)
        self.assertIn("${{ steps.packages.outputs.package_dir }}/SHA256SUMS", artifact)
        for name in ("release-manifest.json", "linux-abi.json"):
            self.assertIn("${{ steps.packages.outputs.package_dir }}/" + name, artifact)
        self.assertIn("if-no-files-found: error", artifact)
        self.assertNotIn("*.zip", artifact)
        # Publication verification and identical-retry behavior now live in the
        # tested helper; the workflow must pass independent producer identities.
        release = workflow.split("\n  release:\n", 1)[1].split("\n  itch:\n", 1)[0]
        stage, publish = release.split("python3 tools/release/publish.py --directory publish-dist ", 1)
        self.assertIn("name: windows-setup-${{ needs.native-kernel-windows-package.outputs.attempt }}", stage)
        self.assertIn("python3 tools/release/windows_release.py stage --directory dist "
                      "--installer windows-setup --output publish-dist", stage)
        self.assertIn('--expected-attempt "$SETUP_ATTEMPT"', stage)
        for step in (stage, publish):
            self.assertIn('--expected-record-sha256 "$SETUP_RECORD_SHA256"', step)
            self.assertIn('--expected-commit "$GITHUB_SHA" --expected-tag "$GITHUB_REF_NAME"', step)
            self.assertIn('--expected-run-id "$GITHUB_RUN_ID" --expected-repository "$GITHUB_REPOSITORY"', step)
        self.assertIn('--notes "docs/releases/$GITHUB_REF_NAME.md"', publish)
        # Require both target-platform checks on the transferred packages.
        self.assertIn('--expected-tag-object "$TAG_OBJECT"', publish)
        self.assertIn('needs: [scope, required, export, native-kernel-windows-package, macos-package]', workflow)
        self.assertIn("needs.required.result == 'success' && needs.macos-package.result == 'success'"
                      " && needs.export.result == 'success'"
                      " && needs.native-kernel-windows-package.result == 'success'", workflow)
        self.assertNotIn("dist/openrc-simulator-*.zip", workflow)


class NativeReceiptIdentity(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.repo = Path(__file__).resolve().parents[2]
        cls.builder_path = cls.repo / "research/rc-monster-truck/native/build.py"
        spec = importlib.util.spec_from_file_location("native_receipt_test_builder", cls.builder_path)
        if spec is None or spec.loader is None:
            raise RuntimeError("Could not load native receipt builder")
        cls.builder = importlib.util.module_from_spec(spec)
        with mock.patch.object(sys, "dont_write_bytecode", True):
            spec.loader.exec_module(cls.builder)
        cls.lock = cls.builder.locked.load_lock()
        cls.source_hash = cls.builder.source_digest()
        export_source = (cls.repo / "app/export.sh").read_text(encoding="utf-8")
        cls.export_validator = export_source.split("<<'PYRECEIPT'\n", 1)[1].split("\nPYRECEIPT", 1)[0]

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="openrc-native-receipt-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.cache = self.root / "native-cache"
        self.cache.mkdir()
        self.dependency = self.root / "dependency"
        self.dependency.mkdir()
        (self.dependency / "LICENSE.md").write_text("fixture", encoding="utf-8")
        self.binaries = {}
        for platform in ("linux", "windows"):
            binary = self.cache / self.builder.expected_library_name(platform)
            binary.write_bytes((platform + " fixture binary").encode())
            self.binaries[platform] = binary

    def record(self, platform, lock_crlf=False, builder_crlf=False):
        # Independently construct the existing on-disk receipt format.
        lock = self.lock
        section = lock[platform]
        compiler = ({"compiler_version": section["compiler_version"]} if platform == "linux" else {
            key: section[key] for key in ("visual_studio_version", "compiler_toolset", "sdk_version")
        })

        def text_hash(path, crlf):
            data = path.read_bytes().replace(b"\r\n", b"\n")
            if crlf:
                data = data.replace(b"\n", b"\r\n")
            return hashlib.sha256(data).hexdigest()

        toolchain = {
            "lock_sha256": text_hash(self.builder.HERE / "toolchain-lock.json", lock_crlf),
            "platform": platform,
            "architecture": "x86_64",
            "compiler": compiler,
            "floating_point_flags": section["floating_point_flags"],
            "exception_flags": section["exception_flags"],
            "scons_builder_sha256": text_hash(self.builder.SHARED_BUILDER, builder_crlf),
            "godot_cpp_commit": lock["godot_cpp"]["commit"],
        }
        digest = hashlib.sha256(
            (json.dumps(toolchain, sort_keys=True, separators=(",", ":")) + "\n").encode()
        ).hexdigest()
        return {
            "platform": platform,
            "architecture": "x86_64",
            "backend": "native",
            "backend_version": lock["backend_version"],
            "abi_version": lock["native_abi_version"],
            "solver_version": lock["solver_version"],
            "source_sha256": self.source_hash,
            "toolchain_sha256": digest,
            "binary_sha256": hashlib.sha256(self.binaries[platform].read_bytes()).hexdigest(),
            "toolchain": compiler,
            "floating_point_flags": list(section["floating_point_flags"]),
            "exception_flags": list(section["exception_flags"]),
        }

    def write_records(self, records):
        for platform, record in records.items():
            (self.cache / f"build-receipt.{platform}.json").write_text(json.dumps(record), encoding="utf-8")
        receipt = {
            "format": "openrc-ground-vehicle-native-receipt",
            "backend": "native",
            "backend_version": self.lock["backend_version"],
            "abi_version": self.lock["native_abi_version"],
            "solver_version": self.lock["solver_version"],
            "platforms": records,
        }
        path = self.root / "build-receipt.json"
        path.write_text(json.dumps(receipt), encoding="utf-8")
        return path

    def stage(self):
        with mock.patch.object(self.builder, "ROOT", self.root), \
                mock.patch.object(self.builder.locked, "TOOL_ROOT", self.cache), \
                mock.patch.object(self.builder.locked, "ensure_godot_cpp", return_value=self.dependency):
            self.builder.stage_app_native(self.lock)

    def validate_export(self, receipt):
        return subprocess.run(
            [sys.executable, "-B", "-c", self.export_validator, str(receipt), str(self.binaries["linux"]),
             str(self.binaries["windows"]), str(self.builder_path)],
            text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=30,
        )

    def test_install_and_export_accept_linux_windows_newline_variants(self):
        variants = list(itertools.product((False, True), repeat=2))
        for index, linux_style in enumerate(variants):
            windows_style = variants[-index - 1]
            with self.subTest(linux=linux_style, windows=windows_style):
                records = {"linux": self.record("linux", *linux_style),
                           "windows": self.record("windows", *windows_style)}
                receipt = self.write_records(records)
                self.stage()
                result = self.validate_export(receipt)
                self.assertEqual(result.returncode, 0, result.stdout)

    def test_install_and_export_reject_wrong_receipt_fields(self):
        invalid = {
            "platform": "other", "architecture": "arm64", "backend": "reference",
            "backend_version": "wrong", "abi_version": True, "solver_version": "wrong",
            "source_sha256": "0" * 64, "toolchain_sha256": "0" * 64,
            "toolchain": {"compiler_version": "wrong"}, "floating_point_flags": ["wrong"],
            "exception_flags": ["wrong"], "binary_sha256": "0" * 64,
        }
        for platform, (key, value) in itertools.product(("linux", "windows"), invalid.items()):
            with self.subTest(platform=platform, field=key):
                records = {name: self.record(name) for name in ("linux", "windows")}
                records[platform][key] = value
                receipt = self.write_records(records)
                with self.assertRaises(SystemExit):
                    self.stage()
                result = self.validate_export(receipt)
                self.assertNotEqual(result.returncode, 0, result.stdout)

    def test_generated_receipts_keep_raw_checkout_digest(self):
        for platform in ("linux", "windows"):
            with self.subTest(platform=platform), mock.patch.object(self.builder.locked, "TOOL_ROOT", self.cache):
                record = self.builder.refresh_receipt(platform, self.binaries[platform], self.lock[platform], self.lock)
                expected = self.builder.toolchain_digest(
                    platform, self.lock[platform], self.lock,
                    self.builder.sha256_file(self.builder.HERE / "toolchain-lock.json"),
                    self.builder.sha256_file(self.builder.SHARED_BUILDER),
                )
                self.assertEqual(record["toolchain_sha256"], expected)
                self.builder.validate_platform_receipt(platform, record, self.lock, self.source_hash)


if __name__ == "__main__":
    unittest.main()
