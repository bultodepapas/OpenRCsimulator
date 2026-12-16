"""GOD-14d: verified snapshot reuse, pruning and the output-root rule."""
import contextlib
import hashlib
import io
import os
from pathlib import Path, PureWindowsPath
import shutil
import tempfile
import time
from types import SimpleNamespace
import unittest
from unittest import mock

import runner
import godtest


def _write(root: Path, files: dict, age_s: float = 10.0) -> dict:
    """Write fixture files dated `age_s` ago so stat caches may trust them (Git's racy rule)."""
    identity = {}
    stamp = time.time() - age_s
    for relative, raw in files.items():
        path = root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(raw)
        os.utime(path, (stamp, stamp))
        identity[relative] = hashlib.sha256(raw).hexdigest()
    return identity


class SnapshotCacheTests(unittest.TestCase):
    def _fixture(self, root: Path):
        files = _write(root, {"app/project.godot": b'config/name="OpenRC Simulator"\n', "app/main.gd": b"extends Node\n"})
        _write(root, {"app/.godot/imported/model.ctex": b"texture", "app/.godot/uid_cache.bin": b"uids"})
        engine = root / "godot"
        engine.write_bytes(b"pinned engine")
        return {"files": files}, engine, {str(engine): hashlib.sha256(b"pinned engine").hexdigest()}

    def _acquire(self, root, identity, engine, engine_files, run_name, keep_lease=False, **kwargs):
        run_dir = root / "runs" / run_name
        run_dir.mkdir(parents=True)
        printed = io.StringIO()
        with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner.sys, "platform", "linux"), \
                mock.patch("tools.testqueue.common.enabled", return_value=False), contextlib.redirect_stdout(printed):
            receipt, reuse = runner.acquire_snapshot(run_dir, identity, engine=engine, engine_files=engine_files,
                                                     cache_root=root / "cache", **kwargs)
        if not keep_lease:  # run() releases it after execution.json; these tests have no run()
            runner.release_lease(Path(reuse["lease"]) if reuse.get("lease") else None)
        return receipt, reuse, printed.getvalue(), run_dir

    @staticmethod
    def _key(root, identity, engine_files):
        with mock.patch.object(runner, "ROOT", root):
            return runner.snapshot_key(identity, engine_files)

    def test_first_run_freezes_into_the_cache_and_later_runs_reuse_by_stat(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            identity, engine, engine_files = self._fixture(root)
            receipt, reuse, printed, run_dir = self._acquire(root, identity, engine, engine_files, "one", keep_lease=True)
            key = self._key(root, identity, engine_files)
            entry = root / "cache" / key
            lease = Path(reuse.pop("lease"))
            self.assertEqual(reuse, {"cache_entry": str(entry), "key": key, "reused": False, "verification": "frozen"})
            self.assertEqual(lease.parent, entry / "leases")
            self.assertEqual(runner.read_json(lease)["pid"], os.getpid())
            self.assertEqual(len(runner.live_leases(entry)), 1)
            runner.release_lease(lease)
            self.assertEqual(runner.live_leases(entry), [])
            self.assertEqual(Path(receipt["root"]), entry / "source")
            self.assertEqual(runner.read_json(entry / "snapshot.json"), receipt)
            self.assertEqual(runner.read_json(run_dir / "snapshot.json"), receipt)
            self.assertFalse((run_dir / "source").exists())
            stats = runner.read_json(entry / "snapshot-stats.json")
            self.assertEqual(set(stats), set(receipt["files"]) | set(receipt["imports"]))
            self.assertEqual(runner.check_frozen(receipt), [])
            self.assertIn("freezing current source and imports into", printed)
            self.assertFalse(list((root / "cache").glob("*.tmp-*")))
            # A developer edit after the first run changes the identity, not the cached entry.
            (root / "app/main.gd").write_bytes(b"extends Node  # edited live\n")
            with mock.patch.object(runner, "freeze_inputs") as freeze:
                again, reuse, printed, run_two = self._acquire(root, identity, engine, engine_files, "two")
            freeze.assert_not_called()
            self.assertEqual(again, receipt)
            self.assertEqual((reuse["reused"], reuse["verification"]), (True, "stat"))
            self.assertIn("reusing verified snapshot (stat check, 4 files)", printed)
            self.assertEqual(runner.read_json(run_two / "snapshot.json"), receipt)

    def test_touched_entry_is_rehashed_and_edited_entry_is_discarded(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            identity, engine, engine_files = self._fixture(root)
            receipt, *_ = self._acquire(root, identity, engine, engine_files, "one")
            frozen_file = Path(receipt["root"]) / "app/main.gd"
            os.utime(frozen_file, ns=(1, 1))
            _, reuse, printed, _ = self._acquire(root, identity, engine, engine_files, "two")
            self.assertEqual((reuse["reused"], reuse["verification"]), (True, "hash"))
            self.assertIn("hash check", printed)
            frozen_file.write_bytes(b"tampered frozen copy\n")
            with mock.patch.object(runner, "freeze_inputs", wraps=runner.freeze_inputs) as freeze:
                fresh, reuse, printed, _ = self._acquire(root, identity, engine, engine_files, "three")
            freeze.assert_called_once()
            self.assertEqual((reuse["reused"], reuse["verification"]), (False, "frozen"))
            self.assertIn("stale snapshot", printed)
            self.assertNotIn("private copy", printed)
            self.assertEqual(runner.check_frozen(fresh), [])
            self.assertEqual((Path(fresh["root"]) / "app/main.gd").read_bytes(), b"extends Node\n")

    def test_corrupt_receipt_foreign_entry_and_fresh_request_refreeze(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            identity, engine, engine_files = self._fixture(root)
            receipt, *_ = self._acquire(root, identity, engine, engine_files, "one")
            entry = Path(receipt["root"]).parent
            runner.write_json(entry / "snapshot.json", dict(receipt, source_digest="0" * 64))
            _, reuse, printed, _ = self._acquire(root, identity, engine, engine_files, "two")
            self.assertEqual(reuse["verification"], "frozen")
            self.assertIn("source_digest does not match", printed)
            other = dict(receipt, files={"app/project.godot": receipt["files"]["app/project.godot"]})
            other["source_digest"] = hashlib.sha256(__import__("json").dumps(other["files"], sort_keys=True).encode()).hexdigest()
            runner.write_json(entry / "snapshot.json", other)
            _, reuse, printed, _ = self._acquire(root, identity, engine, engine_files, "three")
            self.assertEqual(reuse["verification"], "frozen")
            self.assertIn("does not describe the current source identity", printed)
            before = (entry / "snapshot.json").stat().st_mtime_ns
            time.sleep(0.01)
            _, reuse, _, _ = self._acquire(root, identity, engine, engine_files, "four", fresh=True)
            self.assertEqual(reuse["verification"], "frozen")
            self.assertNotEqual((entry / "snapshot.json").stat().st_mtime_ns, before)
            self.assertEqual(runner.check_frozen(runner.read_json(entry / "snapshot.json")), [])

    def test_engine_change_selects_another_entry_and_failed_freeze_leaves_no_entry(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            identity, engine, engine_files = self._fixture(root)
            self._acquire(root, identity, engine, engine_files, "one")
            other_engine = {str(engine): "f" * 64}
            self.assertNotEqual(self._key(root, identity, engine_files), self._key(root, identity, other_engine))
            key = self._key(root, identity, engine_files)
            (root / "app/.godot/imported/model.ctex").write_bytes(b"re-imported texture")
            self.assertNotEqual(self._key(root, identity, engine_files), key)
            identity["files"]["app/main.gd"] = "0" * 64
            with self.assertRaisesRegex(ValueError, "source changed after identity collection"):
                self._acquire(root, identity, engine, other_engine, "two")
            self.assertEqual(sorted(child.name for child in (root / "cache").iterdir()), [key])

    def test_shared_snapshot_runs_use_the_quick_check_and_refuse_changed_inputs(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            identity, engine, engine_files = self._fixture(root)
            receipt, *_ = self._acquire(root, identity, engine, engine_files, "one")
            self.assertEqual(runner.verify_frozen(receipt)["method"], "stat")
            (Path(receipt["root"]) / "app/project.godot").write_bytes(b"changed")
            verification = runner.verify_frozen(receipt)
            self.assertEqual((verification["method"], verification["changed"]), ("hash", ["app/project.godot"]))
            with self.assertRaisesRegex(ValueError, "source_digest does not match"):
                runner.check_receipt_digests(dict(receipt, files={"app/project.godot": "a" * 64}))

    def test_prune_keeps_the_newest_entries_and_recent_partial_work(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            cache = root / "cache"
            names = ["aaaa-1111", "bbbb-2222", "cccc-3333", "dddd-4444.tmp-ab12", "eeee-5555.tmp-cd34"]
            now = time.time()
            for index, name in enumerate(names):
                entry = cache / name
                (entry / "source/app").mkdir(parents=True)
                (entry / "source/app/project.godot").write_bytes(b"x" * (index + 1))
                if ".tmp-" not in name:
                    runner.write_json(entry / "snapshot.json", {"root": str(entry / "source")})
                os.utime(entry, (now - index * 3600, now - index * 3600))
            listed = runner.list_snapshots(cache)
            self.assertEqual([item["key"] for item in listed], names)
            self.assertEqual([item["partial"] for item in listed], [False, False, False, True, True])
            # Entries used within the last two hours stay even beyond the keep count; old partial work goes.
            removed = runner.prune_snapshots(cache, 1, dry_run=True, recent_s=2 * 3600 + 1)
            self.assertEqual([item["key"] for item in removed], ["dddd-4444.tmp-ab12", "eeee-5555.tmp-cd34"])
            self.assertTrue((cache / "dddd-4444.tmp-ab12").exists())
            removed = runner.prune_snapshots(cache, 1)
            self.assertEqual([item["key"] for item in removed], ["bbbb-2222", "cccc-3333", "dddd-4444.tmp-ab12", "eeee-5555.tmp-cd34"])
            self.assertEqual([child.name for child in cache.iterdir()], ["aaaa-1111"])
            self.assertEqual(runner.prune_snapshots(root / "absent", 1), [])

    def test_leased_entries_survive_pruning_and_dead_leases_do_not(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            cache = root / "cache"
            for name in ["aaaa-1111", "bbbb-2222", "cccc-3333"]:
                entry = cache / name
                (entry / "source").mkdir(parents=True)
                (entry / "source/project.godot").write_bytes(b"x")
                runner.write_json(entry / "snapshot.json", {"root": str(entry / "source")})
            live = runner.lease_snapshot(cache / "cccc-3333", root / "run")
            (cache / "bbbb-2222/leases").mkdir()
            runner.write_json(cache / "bbbb-2222/leases/dead.json", {"pid": 2 ** 22 + 12345, "run_dir": "gone"})
            # Creating leases/ updates the parent mtime. Age every entry afterwards
            # so filesystem clock skew cannot protect an entry instead of its lease.
            past = time.time() - 3600
            for entry in cache.iterdir():
                os.utime(entry, (past, past))
            self.assertIsNone(runner.lease_snapshot(cache / "absent", root / "run"))
            removed = runner.prune_snapshots(cache, 0)
            self.assertCountEqual([item["key"] for item in removed], ["aaaa-1111", "bbbb-2222"])
            self.assertTrue((cache / "cccc-3333").exists())
            self.assertFalse((cache / "bbbb-2222").exists())
            runner.release_lease(live)
            self.assertEqual([item["key"] for item in runner.prune_snapshots(cache, 0)], ["cccc-3333"])

    def test_freeze_makes_room_by_removing_the_oldest_unleased_entries(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            cache = root / "cache"
            now = time.time()
            for index, name in enumerate(["aaaa-1111", "bbbb-2222"]):
                entry = cache / name
                (entry / "source").mkdir(parents=True)
                (entry / "source/project.godot").write_bytes(b"x" * 100)
                runner.write_json(entry / "snapshot.json", {"root": str(entry / "source")})
                os.utime(entry, (now - index, now - index))
            free = shutil.disk_usage(cache).free
            usage = SimpleNamespace(free=free)
            # Nothing removed while the volume has room; the oldest goes when it does not.
            self.assertEqual(runner.prune_snapshots(cache, 2, recent_s=3600, free_bytes=free // 2), [])
            with mock.patch.object(runner.shutil, "disk_usage", return_value=SimpleNamespace(free=10)):
                removed = runner.prune_snapshots(cache, 2, recent_s=3600, free_bytes=1000, dry_run=True)
            self.assertEqual([item["key"] for item in removed], ["bbbb-2222", "aaaa-1111"])
            self.assertTrue((cache / "aaaa-1111").exists())
            del usage

    def test_prune_runs_removes_only_old_runs_and_suites(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            old_run, new_run, suite, other = root / "smoke-old", root / "smoke-new", root / "suite-old", root / "notes"
            for directory in (old_run, new_run, suite, other, root / "snapshots"):
                directory.mkdir()
            runner.write_json(old_run / "manifest.requested.json", {})
            runner.write_json(new_run / "manifest.requested.json", {})
            runner.write_json(suite / "suite.json", {})
            past = time.time() - 10 * 86400
            for directory in (old_run, suite, other, root / "snapshots"):
                os.utime(directory, (past, past))
            removed = runner.prune_runs(root, 7, dry_run=True)
            self.assertEqual(sorted(Path(item["path"]).name for item in removed), ["smoke-old", "suite-old"])
            self.assertTrue(old_run.exists())
            runner.prune_runs(root, 7)
            self.assertEqual(sorted(child.name for child in root.iterdir()), ["notes", "smoke-new", "snapshots"])

    def test_clean_command_reports_and_removes_through_the_output_root(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            entry = root / "snapshots" / "aaaa-1111"
            (entry / "source").mkdir(parents=True)
            (entry / "source/big.bin").write_bytes(b"z" * 2048)
            runner.write_json(entry / "snapshot.json", {"root": str(entry / "source")})
            old_run = root / "smoke-old"
            old_run.mkdir()
            runner.write_json(old_run / "manifest.requested.json", {})
            past = time.time() - 3 * 86400
            os.utime(old_run, (past, past))
            printed = io.StringIO()
            with contextlib.redirect_stdout(printed):
                self.assertEqual(godtest.main(["clean", "--root", str(root), "--keep-snapshots", "0", "--runs-older-than", "2", "--dry-run"]), 0)
            self.assertIn("would remove snapshot aaaa-1111", printed.getvalue())
            self.assertIn("would remove 1 run(s) older than 2 days", printed.getvalue())
            self.assertTrue(entry.exists() and old_run.exists())
            printed = io.StringIO()
            with contextlib.redirect_stdout(printed):
                self.assertEqual(godtest.main(["clean", "--root", str(root), "--keep-snapshots", "0", "--runs-older-than", "2"]), 0)
            self.assertIn("removed snapshot aaaa-1111", printed.getvalue())
            self.assertFalse(entry.exists())
            self.assertFalse(old_run.exists())

    def test_fresh_snapshot_flag_reaches_the_runner(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            from tools.testqueue import common
            seen = {}

            def fake_run(manifest, output, *, godot, resources, snapshot, fresh_snapshot=False):
                seen["fresh"] = fresh_snapshot
                raise ValueError("stop here")

            with mock.patch.object(common, "enabled", return_value=False), mock.patch.object(godtest, "run", side_effect=fake_run), \
                    contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(godtest.main(["run", "startup", "--headless", "--fresh-snapshot", "--out", str(root / "run")]), 2)
            self.assertTrue(seen["fresh"])

    def test_windows_system_drive_checkout_refuses_the_default_root_without_scratch(self):
        checkout = PureWindowsPath("C:/Development/OpenRCsimulator")
        with mock.patch.object(runner.os, "name", "nt"), mock.patch.object(runner, "ROOT", checkout), \
                mock.patch.dict(os.environ, {"SystemDrive": "C:"}), mock.patch.dict(os.environ, {}, clear=False):
            os.environ.pop("OPENRC_GODTEST_OUTPUT_ROOT", None)
            with mock.patch.object(runner, "_windows_output_root", return_value=None):
                with self.assertRaisesRegex(ValueError, "refuses to write runs and snapshots under the Windows system drive"):
                    runner.default_output_root()
            with mock.patch.object(runner, "_windows_output_root", return_value=PureWindowsPath("F:/OpenRC/godtest")):
                self.assertEqual(runner.default_output_root(), PureWindowsPath("F:/OpenRC/godtest"))
        with mock.patch.object(runner.os, "name", "nt"), mock.patch.object(runner, "ROOT", PureWindowsPath("D:/checkout")), \
                mock.patch.dict(os.environ, {"SystemDrive": "C:"}):
            os.environ.pop("OPENRC_GODTEST_OUTPUT_ROOT", None)
            self.assertEqual(runner.default_output_root(), PureWindowsPath("D:/checkout/tmp/godtest"))


class IdentityHashCacheTests(unittest.TestCase):
    def test_unchanged_files_reuse_cached_hashes_and_changed_files_are_rehashed(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            self.enterContext(mock.patch.dict(os.environ, {"OPENRC_GODTEST_OUTPUT_ROOT": str(root / "tmp/godtest")}))
            _write(root, {"app/project.godot": b"project", "app/main.gd": b"code"})
            responses = lambda: [b"fixture-commit\n", b"", b"app/project.godot\0app/main.gd\0"]
            calls = []

            def counted(path):
                calls.append(Path(path).name)
                return hashlib.sha256(Path(path).read_bytes()).hexdigest()

            with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner, "file_hash", side_effect=counted), \
                    mock.patch.object(runner.subprocess, "check_output", side_effect=responses()):
                first = runner.source_identity()
            self.assertEqual(first["hash_cache"], {"hits": 0, "misses": 2, "path": str(root / "tmp/godtest/identity-cache.json")})
            self.assertEqual(sorted(calls), ["main.gd", "project.godot"])
            calls.clear()
            (root / "app/main.gd").write_bytes(b"code2")
            with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner, "file_hash", side_effect=counted), \
                    mock.patch.object(runner.subprocess, "check_output", side_effect=responses()):
                second = runner.source_identity()
            self.assertEqual(calls, ["main.gd"])
            self.assertEqual(second["files"]["app/main.gd"], hashlib.sha256(b"code2").hexdigest())
            self.assertEqual(second["files"]["app/project.godot"], first["files"]["app/project.godot"])
            self.assertEqual((second["hash_cache"]["hits"], second["hash_cache"]["misses"]), (1, 1))
            self.assertNotEqual(first["digest"], second["digest"])

    def test_corrupt_cache_and_refused_output_root_fall_back_to_hashing(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            self.enterContext(mock.patch.dict(os.environ, {"OPENRC_GODTEST_OUTPUT_ROOT": str(root / "tmp/godtest")}))
            _write(root, {"app/project.godot": b"project", "tmp/godtest/identity-cache.json": b"{not json"})
            responses = [b"fixture-commit\n", b"", b"app/project.godot\0"]
            with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner.subprocess, "check_output", side_effect=responses):
                identity = runner.source_identity()
            self.assertEqual(identity["files"]["app/project.godot"], hashlib.sha256(b"project").hexdigest())
            self.assertEqual(identity["hash_cache"]["misses"], 1)
            cached = runner.read_json(root / "tmp/godtest/identity-cache.json")
            self.assertEqual(cached["entries"]["app/project.godot"][2], identity["files"]["app/project.godot"])
            with mock.patch.object(runner, "default_output_root", side_effect=ValueError("refused")):
                self.assertIsNone(runner._identity_cache_path())


if __name__ == "__main__":
    unittest.main()


class ConcurrencyTests(unittest.TestCase):
    def _fixture(self, root):
        return SnapshotCacheTests._fixture(self, root)

    def test_leased_stale_or_replaced_entries_stay_and_the_run_keeps_a_private_copy(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            identity, engine, engine_files = self._fixture(root)
            acquire = SnapshotCacheTests._acquire.__get__(self)
            receipt, reuse, _, _ = acquire(root, identity, engine, engine_files, "one", keep_lease=True)
            entry = Path(receipt["root"]).parent
            # Another run holds the entry (this process's live lease): --fresh-snapshot must not remove it.
            fresh, reuse2, printed, _ = acquire(root, identity, engine, engine_files, "two", fresh=True)
            self.assertTrue(entry.exists())
            self.assertIn("private copy", printed)
            private = Path(fresh["root"]).parent
            self.assertNotEqual(private, entry)
            self.assertIn(".tmp-", private.name)
            self.assertEqual(runner.check_frozen(fresh), [])
            self.assertEqual(runner.read_json(private / "snapshot.json")["root"], fresh["root"])
            self.assertEqual(runner.verify_frozen(fresh)["method"], "stat")
            # Tampering with the leased entry: it is reported, kept, and the new run again goes private.
            (entry / "source/app/main.gd").write_bytes(b"tampered")
            _, reuse3, printed, _ = acquire(root, identity, engine, engine_files, "three")
            self.assertIn("keeping stale snapshot", printed)
            self.assertTrue(entry.exists())
            runner.release_lease(Path(reuse["lease"]))
            # Once released, the complete entry goes; fresh private copies are reaped only after an hour.
            self.assertEqual([item["key"] for item in runner.prune_snapshots(root / "cache", 0, recent_s=0)], [entry.name])
            for child in (root / "cache").iterdir():
                os.utime(child, (1, 1))
            self.assertEqual(len(runner.prune_snapshots(root / "cache", 0)), 2)
            self.assertEqual(list((root / "cache").iterdir()), [])

    def test_publish_handles_a_same_key_race_and_a_missing_root_reads_clearly(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            staging, entry = root / "key.tmp-1", root / "key"
            (staging / "source").mkdir(parents=True)
            self.assertEqual(runner._publish(staging, entry), entry)
            loser = root / "key.tmp-2"
            (loser / "source").mkdir(parents=True)
            self.assertEqual(runner._publish(loser, entry), loser)
            self.assertTrue(loser.exists() and entry.exists())
            receipt = {"format": runner.SNAPSHOT_FORMAT, "root": str(root / "gone/source"),
                       "files": {"app/project.godot": "0" * 64}, "imports": {}}
            with self.assertRaisesRegex(ValueError, "no longer exists .*pruned"):
                runner.check_frozen(receipt)

    def test_added_files_in_a_cached_entry_fail_verification(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            identity, engine, engine_files = self._fixture(root)
            acquire = SnapshotCacheTests._acquire.__get__(self)
            receipt, *_ = acquire(root, identity, engine, engine_files, "one")
            (Path(receipt["root"]) / "app/.godot/shader_cache.bin").write_bytes(b"written by the app")
            verification = runner.verify_frozen(receipt)
            self.assertEqual(verification["changed"], ["added: app/.godot/shader_cache.bin"])
            stats = runner.stats_path(receipt)
            stats.write_text("{corrupt", encoding="utf-8")
            (Path(receipt["root"]) / "app/.godot/shader_cache.bin").unlink()
            self.assertEqual(runner.verify_frozen(receipt), {"method": "hash", "changed": [], "files": 4})
            self.assertEqual(runner.verify_frozen(receipt)["method"], "stat")  # stats rewritten after the proof
