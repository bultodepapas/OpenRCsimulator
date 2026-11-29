"""TQ-07-D4: reproducible bulk lives on its own volume; durable records stay in the state root."""
from __future__ import annotations

import json
import os
import re
from pathlib import Path
import sqlite3
import sys
import tempfile
import time
import unittest
from unittest import mock

from tools.testqueue import retention
from tools.testqueue.common import BULK_ROOT_FILE, attempt_dir, bulk_root, write_json
from tools.testqueue.pool import Pool
from tools.testqueue.store import Store
from tools.testqueue.worker import Worker

OLD = time.time() - 3 * 86400


def tree(path: Path) -> Path:
    path.mkdir(parents=True)
    (path / "file.txt").write_text("bytes", encoding="utf-8")
    os.utime(path, (OLD, OLD))
    return path


class BulkRootTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="openrc-bulk-")
        self.addCleanup(temporary.cleanup)
        self.base = Path(temporary.name).resolve()
        self.root, self.bulk = self.base / "durable", self.base / "bulk"
        self.root.mkdir()

    def worker(self, repo):
        worker = Worker(self.root, repo, Path(sys.executable), fixture=True)
        self.addCleanup(worker.singleton.close)
        self.addCleanup(worker.store.db.close)
        return worker

    def configure(self, path):
        write_json(self.root / BULK_ROOT_FILE, {"path": str(path)})

    def test_without_a_usable_setting_bulk_stays_in_the_state_root(self):
        self.assertEqual(bulk_root(self.root), self.root)
        (self.root / BULK_ROOT_FILE).write_text("{not json", encoding="utf-8")
        self.assertEqual(bulk_root(self.root), self.root)
        self.configure("relative/path")
        self.assertEqual(bulk_root(self.root), self.root)
        self.configure(self.bulk)
        self.assertEqual(bulk_root(self.root), self.bulk)

    @unittest.skipUnless(os.name == "nt", "drive letters")
    def test_an_absent_volume_keeps_testing_on_the_state_root(self):
        free = next((letter for letter in "BJKLMNOPQRSTVWXYZ" if not Path(f"{letter}:\\").exists()), None)
        if free is None:
            self.skipTest("no unused drive letter")
        self.configure(f"{free}:\\OpenRC\\bulk")
        self.assertEqual(bulk_root(self.root), self.root)

    def test_an_older_attempt_is_found_where_it_was_created(self):
        self.configure(self.bulk)
        legacy = tree(self.root / "attempts" / "A-old")
        self.assertEqual(attempt_dir(self.root, "A-old"), legacy)
        self.assertEqual(attempt_dir(self.root, "A-new"), self.bulk / "attempts" / "A-new")
        moved = tree(self.bulk / "attempts" / "A-moved")
        self.assertEqual(attempt_dir(self.root, "A-moved"), moved)

    def test_the_worker_measures_and_creates_attempts_on_the_bulk_volume(self):
        repo = self.base / "repo"
        (repo / "app").mkdir(parents=True)
        self.configure(self.bulk)
        worker = self.worker(repo)
        self.assertEqual(worker.bulk, self.bulk.resolve())
        self.assertTrue((self.bulk / "attempts").is_dir())
        self.assertEqual(Path(worker._observe_storage_capacity()["path"]), self.bulk / "attempts")
        self.assertTrue((self.root / "queue.sqlite3").exists())  # durable records stay
        self.assertFalse((self.bulk / "queue.sqlite3").exists())

    def test_a_bulk_root_inside_the_checkout_is_refused(self):
        repo = self.base / "repo"
        (repo / "app").mkdir(parents=True)
        self.configure(repo / "bulk")
        worker = self.worker(repo)
        self.assertEqual(worker.bulk, self.root.resolve())

    def test_a_snapshot_from_before_the_bulk_root_keeps_its_attempt_in_the_state_root(self):
        # D4 review: a shell preset writes its receipt with the snapshot's own entry.py;
        # an older one writes under the state root, so its attempt must stay there.
        snapshot = self.base / "snapshot"
        entry = snapshot / "source/tools/testqueue/entry.py"
        entry.parent.mkdir(parents=True)
        entry.write_text('write_json(state_root() / "attempts" / attempt / "shell-receipt.json")\n')
        self.assertFalse(Worker._snapshot_knows_bulk({"snapshot": str(snapshot)}))
        entry.write_bytes((Path(__file__).parent / "entry.py").read_bytes())  # this change's entry.py
        self.assertTrue(Worker._snapshot_knows_bulk({"snapshot": str(snapshot)}))
        self.assertFalse(Worker._snapshot_knows_bulk({"snapshot": str(self.base / "missing")}))

    def test_only_shell_presets_of_an_older_tree_keep_the_state_root(self):
        # TQ-07-R1.2 (M1): on 28 November an older worktree's checked runs and
        # sessions put 3.2 GB attempts on C:. Only the four shell presets write a
        # receipt with the snapshot's entry.py; every other preset is handed its
        # attempt directory, so it goes to the bulk volume whatever its tree.
        repo = self.base / "repo"
        (repo / "app").mkdir(parents=True)
        self.configure(self.bulk)
        worker = self.worker(repo)
        snapshot = self.base / "old-snapshot"
        entry = snapshot / "source/tools/testqueue/entry.py"
        entry.parent.mkdir(parents=True)
        entry.write_text('write_json(state_root() / "attempts" / attempt / "shell-receipt.json")\n')
        for preset in ("checked", "debug-session", "debug-smoke", "godtest", "aircraft-screenshot"):
            with self.subTest(preset=preset):
                self.assertFalse(worker._attempt_needs_state_root({"preset": preset, "snapshot": str(snapshot)}))
        for preset in ("suite", "capture", "landscape", "ci"):
            with self.subTest(preset=preset):
                self.assertTrue(worker._attempt_needs_state_root({"preset": preset, "snapshot": str(snapshot)}))
        self.assertTrue(worker._attempt_needs_state_root(None))  # unreadable payload: stay conservative
        entry.write_bytes((Path(__file__).parent / "entry.py").read_bytes())
        self.assertFalse(worker._attempt_needs_state_root({"preset": "suite", "snapshot": str(snapshot)}))

    def test_every_preset_is_classified_for_its_receipt(self):
        # Review finding: a new shell preset missing from SHELL_RECEIPT_PRESETS would
        # look for its receipt in the wrong root. Adding a preset must classify it.
        from tools.testqueue.presets import PRESETS
        handed_directory = {"checked", "debug-session", "debug-smoke", "godtest", "aircraft-screenshot"}
        self.assertEqual(set(PRESETS), set(Worker.SHELL_RECEIPT_PRESETS) | handed_directory)
        adapter = (Path(__file__).parent / "adapter.py").read_text(encoding="utf-8")
        for preset in Worker.SHELL_RECEIPT_PRESETS:
            self.assertRegex(adapter, rf'"{preset}": \["bash"')
        for preset in handed_directory:  # none of these may be a shell script
            self.assertNotRegex(adapter, rf'"{preset}": \["bash"')
        self.assertEqual(len(re.findall(r'": \["bash"', adapter)), len(Worker.SHELL_RECEIPT_PRESETS))

    def test_the_receipt_goes_where_the_authority_put_the_attempt(self):
        import runpy
        self.configure(self.bulk)
        pinned = self.bulk / "attempts" / "A-1"
        pinned.mkdir(parents=True)
        elsewhere = self.base / "other-bulk"
        write_json(self.root / BULK_ROOT_FILE, {"path": str(elsewhere)})  # edited after the authority started
        environment = {"OPENRC_TESTQUEUE_CONTEXT": "A-1:secret", "OPENRC_TESTQUEUE_ATTEMPT_DIR": str(pinned),
                       "OPENRC_TESTQUEUE_ROOT": str(self.root)}
        entry = Path(__file__).parent / "entry.py"
        with mock.patch.dict(os.environ, environment), mock.patch("tools.testqueue.common.inherited", return_value=True), \
                mock.patch.object(sys, "argv", [str(entry), "receipt", "suite", "0"]), \
                self.assertRaises(SystemExit) as exited:
            runpy.run_path(str(entry), run_name="__main__")
        self.assertEqual(exited.exception.code, 0)
        self.assertTrue((pinned / "shell-receipt.json").is_file())
        self.assertFalse((elsewhere / "attempts").exists())

    def test_pool_snapshots_and_archives_go_to_its_bulk_root(self):
        config = self.base / "pool.json"
        write_json(config, {"state_root": str(self.base / "pool"), "bulk_root": str(self.bulk / "pool"), "hosts": []})
        pool = Pool(config)
        self.assertEqual(pool.bulk, (self.bulk / "pool").resolve())
        with mock.patch("tools.testqueue.pool.capture", side_effect=lambda source, target, **_: target.mkdir()):
            snapshot = pool.snapshot(self.base)
        self.assertEqual(snapshot.parent, pool.bulk / "snapshots")
        pool._remember_archive_digest("s" * 64, "a" * 64)
        self.assertTrue((pool.bulk / "archives" / ("s" * 64 + ".tar.sha256")).exists())
        self.assertEqual(pool._archive_digests(), {"s" * 64: "a" * 64})
        write_json(config, {"state_root": str(self.base / "pool"), "hosts": []})
        self.assertEqual(Pool(config).bulk, (self.base / "pool").resolve())  # no setting: as before


class BulkRetentionTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="openrc-bulk-retention-")
        self.addCleanup(temporary.cleanup)
        base = Path(temporary.name).resolve()
        self.queue, self.pool, self.bulk, self.pool_bulk = base / "queue", base / "pool", base / "bulk", base / "pbulk"
        self.queue.mkdir()
        Store(self.queue).db.close()
        for name in ("jobs", "batches", "mcp"):
            (self.pool / name).mkdir(parents=True)
        write_json(self.queue / BULK_ROOT_FILE, {"path": str(self.bulk)})

    def test_both_the_old_root_and_the_bulk_volume_are_reclaimed(self):
        database = sqlite3.connect(self.queue / "queue.sqlite3")
        self.addCleanup(database.close)
        for job, attempt, where in (("J1", "A-old", self.queue), ("J2", "A-new", self.bulk)):
            database.execute("INSERT INTO jobs(id, request_id, payload, digest, capability, request_secret, state, submitted)"
                             " VALUES (?,?,?,?,?,?,?,?)", (job, "r" + job, json.dumps({"preset": "checked"}),
                                                           "d", "c", "s", "FINISHED", OLD))
            database.execute("INSERT INTO attempts(id, job, generation, state, data) VALUES (?,?,?,?,?)",
                             (attempt, job, 1, "FINISHED", json.dumps({"outcome": "TEST_FAILED"})))
            tree(where / "attempts" / attempt / "source")
        database.commit()
        for directory in (self.queue / "snapshots" / "old", self.bulk / "snapshots" / "new",
                          self.pool / "snapshots" / "pold", self.pool_bulk / "snapshots" / "pnew"):
            tree(directory)
        report = retention.plan(self.queue, self.pool, 24, pool_bulk=self.pool_bulk)
        found = {(row["kind"], Path(row["path"]).relative_to(Path(row["path"]).anchor).parts[-2:]) for row in
                 report["candidates"]}
        self.assertEqual({kind for kind, _ in found}, {"attempt-source", "local-snapshot", "pool-snapshot"})
        paths = {row["path"] for row in report["candidates"]}
        for expected in (self.queue / "attempts/A-old/source", self.bulk / "attempts/A-new/source",
                         self.queue / "snapshots/old", self.bulk / "snapshots/new",
                         self.pool / "snapshots/pold", self.pool_bulk / "snapshots/pnew"):
            self.assertIn(str(expected), paths)


if __name__ == "__main__":
    unittest.main()
