"""TQ-07-A2: a remote request is either fenced and never launched, or launched and reported.

Agent-side fixtures drive the real ``fence`` and ``launch`` functions on a
private store; pool-side fixtures drive settlement through ``status`` and
``reconcile`` with a scripted transport. No real host is needed.
"""
from __future__ import annotations

import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tarfile
import tempfile
import time
import unittest
from unittest import mock

from tools.testqueue import remote_agent as agent
from tools.testqueue._test_support import drain_observability_after_test
from tools.testqueue.common import write_json
from tools.testqueue.pool import Pool, RemoteRefusal


class AgentFenceTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="openrc-fence-")
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name).resolve()
        (self.root / "incoming").mkdir()
        (self.root / "jobs").mkdir()
        self.engine = self.root / "engine-fixture"
        self.engine.write_bytes(b"#!/bin/sh\nexit 0\n")
        self.engine.chmod(0o755)
        archive = self.root / "incoming" / "source.tar"
        with tarfile.open(archive, "w") as bundle:
            data = b"extends SceneTree\n"
            info = tarfile.TarInfo("app/tests/test_sample.gd")
            info.size = len(data)
            bundle.addfile(info, io.BytesIO(data))
        self.archive = archive

    def request(self, identifier):
        return {"request_id": identifier, "preset": "checked",
                "archive": {"path": str(self.archive), "sha256": agent.digest(self.archive)},
                "engine_path": str(self.engine),
                "options": {"script": "res://tests/test_sample.gd", "require": ["0 failed"], "timeout": 90}}

    def launch(self, identifier):
        with mock.patch.object(agent, "authority_enrolled", return_value=False), \
                mock.patch.object(agent.subprocess, "Popen") as spawn:
            return agent.launch(self.root, self.request(identifier)), spawn

    def test_fence_first_means_the_request_never_launches(self):
        result = agent.fence(self.root, {"request_id": "late1"})
        self.assertEqual(result["state"], "FENCED")
        self.assertEqual(result["identity"], agent.host_identity(self.root))
        with mock.patch.object(agent, "authority_enrolled", return_value=False), \
                mock.patch.object(agent.subprocess, "Popen") as spawn, \
                self.assertRaises(agent.Refused) as refused:
            agent.launch(self.root, self.request("late1"))
        self.assertEqual(refused.exception.code, "FENCED")
        spawn.assert_not_called()
        self.assertFalse(agent.job_path(self.root, "late1").exists())
        self.assertEqual(agent.fence(self.root, {"request_id": "late1"})["state"], "FENCED")  # idempotent

    def test_a_bound_store_takes_job_changes_only_from_its_coordinator(self):
        # TQ-07-R1.5 (M4): a second coordinator with its own state root drove three hosts.
        mine, other = "a" * 32, "b" * 32
        unbound = agent.admit_coordinator(self.root, "run", {"request_id": "x1", "coordinator_id": other})
        self.assertEqual(unbound, {"request_id": "x1"})  # unbound: accepted as before, field stripped
        self.assertEqual(agent.bind_coordinator(self.root, {"coordinator_id": mine}), {"coordinator_id": mine})
        self.assertEqual(agent.bind_coordinator(self.root, {"coordinator_id": mine}), {"coordinator_id": mine})
        with self.assertRaises(agent.Refused) as rebind:
            agent.bind_coordinator(self.root, {"coordinator_id": other})
        self.assertEqual(rebind.exception.code, "FOREIGN_COORDINATOR")
        for action in ("run", "fence", "gc"):
            for caller in (other, None):
                with self.subTest(action=action, caller=caller):
                    request = {"request_id": "x2", **({"coordinator_id": caller} if caller else {})}
                    with self.assertRaises(agent.Refused) as refused:
                        agent.admit_coordinator(self.root, action, request)
                    self.assertEqual(refused.exception.code, "FOREIGN_COORDINATOR")
            self.assertEqual(agent.admit_coordinator(self.root, action, {"request_id": "x3", "coordinator_id": mine}),
                             {"request_id": "x3"})
        for action in ("probe", "status", "recover-boot", "gc-incoming", "reconcile", "reclaim-input"):
            # reads, proofs and the operator's input reclaim stay open
            self.assertEqual(agent.admit_coordinator(self.root, action, {"request_id": "x4"}), {"request_id": "x4"})
        self.assertFalse(agent.job_path(self.root, "x2").exists())
        (self.root / agent.COORDINATOR_FILE).write_text("{not json", encoding="utf-8")
        with self.assertRaises(agent.Refused) as damaged:
            agent.admit_coordinator(self.root, "run", {"request_id": "x5", "coordinator_id": mine})
        self.assertEqual(damaged.exception.code, "CONFLICT")

    def test_a_foreign_run_is_refused_before_any_job_exists(self):
        agent.bind_coordinator(self.root, {"coordinator_id": "a" * 32})
        command = [sys.executable, str(Path(agent.__file__)), "run", "--root", str(self.root)]
        request = {**self.request("foreign1"), "coordinator_id": "b" * 32}
        result = subprocess.run(command, input=json.dumps(request), capture_output=True, text=True, timeout=60)
        reply = json.loads(result.stdout)
        self.assertEqual((reply["ok"], reply["code"], reply["request_id"]), (False, "FOREIGN_COORDINATOR", "foreign1"))
        self.assertFalse(agent.job_path(self.root, "foreign1").exists())

    def test_launched_request_is_known_and_never_fenced(self):
        accepted, spawn = self.launch("ran1")
        spawn.assert_called_once()
        result = agent.fence(self.root, {"request_id": "ran1"})
        self.assertEqual(result["state"], "KNOWN")
        self.assertEqual(result["status"]["payload_sha256"], accepted["payload_sha256"])
        self.assertFalse(agent.fence_path(self.root, "ran1").exists())

    def test_tombstone_written_after_mkdir_makes_the_launch_refuse(self):
        # Interleaving: the launch creates its directory, then fence writes its
        # tombstone before the launch checks for one. The launch must back out.
        original = Path.mkdir

        def mkdir_then_fence(path, *args, **kwargs):
            original(path, *args, **kwargs)
            if path == agent.job_path(self.root, "race1"):
                tombstone = agent.fence_path(self.root, "race1")
                tombstone.parent.mkdir(exist_ok=True)
                tombstone.write_text("{}")

        with mock.patch.object(agent, "authority_enrolled", return_value=False), \
                mock.patch.object(agent.subprocess, "Popen") as spawn, \
                mock.patch.object(Path, "mkdir", mkdir_then_fence), \
                self.assertRaises(agent.Refused) as refused:
            agent.launch(self.root, self.request("race1"))
        self.assertEqual(refused.exception.code, "FENCED")
        spawn.assert_not_called()
        self.assertFalse(agent.job_path(self.root, "race1").exists())

    def test_directory_seen_while_a_launch_may_be_in_flight_settles_nothing(self):
        # Interleaving: a launch created its directory and holds the host lock.
        directory = agent.job_path(self.root, "race2")
        directory.mkdir()
        lock = agent.Lock(self.root / "pool.lock")
        try:
            with self.assertRaises(agent.Refused) as refused:
                agent.fence(self.root, {"request_id": "race2"})
        finally:
            lock.close()
        self.assertEqual(refused.exception.code, "BUSY")  # the coordinator settles nothing on BUSY
        self.assertTrue(directory.exists())
        # The tombstone stays: if that launch had not yet checked, it must back out.
        self.assertTrue(agent.fence_path(self.root, "race2").exists())
        self.assertEqual(agent.fence(self.root, {"request_id": "race2"})["state"], "FENCED")  # launch died
        self.assertFalse(directory.exists())

    def test_a_second_fencer_never_withdraws_the_first_ones_promise(self):
        # Review finding F1. Fencer B creates the tombstone and pauses; fencer A
        # finds it, sees no job directory and answers FENCED; a launch then
        # creates the directory and holds the host lock; B resumes, sees the
        # directory and a busy lock. If B withdrew the tombstone it created, the
        # launch's own check would pass and A's FENCED would be false.
        original_sync = agent._sync_directory
        held = {}

        def pause_after_tombstone(path):
            original_sync(path)
            if held:
                return
            held["paused"] = True  # fencer A's own sync passes straight through
            held["answer"] = agent.fence(self.root, {"request_id": "two1"})  # fencer A
            agent.job_path(self.root, "two1").mkdir()  # the launch got past mkdir...
            held["lock"] = agent.Lock(self.root / "pool.lock")  # ...and still holds the lock

        try:
            with mock.patch.object(agent, "_sync_directory", side_effect=pause_after_tombstone), \
                    self.assertRaises(agent.Refused) as busy:
                agent.fence(self.root, {"request_id": "two1"})  # fencer B
        finally:
            if "lock" in held:
                held["lock"].close()
        self.assertEqual(held["answer"]["state"], "FENCED")
        self.assertEqual(busy.exception.code, "BUSY")
        # The launch now checks for a tombstone after its mkdir: it must find one.
        self.assertTrue(agent.fence_path(self.root, "two1").exists())

    def test_unjournaled_directory_of_a_dead_launch_is_cleared(self):
        # TQ-07-A9a: a launch that died between mkdir and its journal.
        directory = agent.job_path(self.root, "dead1")
        directory.mkdir()
        (directory / "state.json.pending").write_text("{")
        self.assertEqual(agent.fence(self.root, {"request_id": "dead1"})["state"], "FENCED")
        self.assertFalse(directory.exists())
        directory = agent.job_path(self.root, "dead2")
        directory.mkdir()
        accepted, spawn = self.launch("dead2")  # the same ID launches instead of failing forever
        self.assertEqual(accepted["state"], "STARTING")
        spawn.assert_called_once()

    def test_unexpected_contents_are_kept_for_inspection(self):
        directory = agent.job_path(self.root, "odd1")
        directory.mkdir()
        (directory / "supervisor.log").write_text("evidence")
        with self.assertRaises(agent.Refused) as refused:
            agent.fence(self.root, {"request_id": "odd1"})
        self.assertEqual(refused.exception.code, "CONFLICT")
        self.assertTrue((directory / "supervisor.log").exists())
        # Not settled, and still never launchable: an operator inspects it.
        self.assertTrue(agent.fence_path(self.root, "odd1").exists())

    def test_store_identity_is_stable_and_changes_with_a_new_store(self):
        first = agent.host_identity(self.root)
        self.assertEqual(agent.host_identity(self.root), first)
        self.assertRegex(first["store_id"], r"^[0-9a-f]{32}$")
        other = self.root / "other-store"
        other.mkdir()
        self.assertNotEqual(agent.host_identity(other)["store_id"], first["store_id"])

    def test_cli_wires_fence_and_reports_identity_and_features(self):
        command = [sys.executable, str(Path(agent.__file__).resolve()), "fence", "--root", str(self.root)]
        result = subprocess.run(command, input=json.dumps({"request_id": "cli1"}),
                                capture_output=True, text=True, timeout=30)
        self.assertEqual(result.returncode, 0, result.stderr)
        response = json.loads(result.stdout)
        self.assertEqual((response["ok"], response["result"]["state"]), (True, "FENCED"))
        probe = subprocess.run([sys.executable, str(Path(agent.__file__).resolve()), "probe", "--root", str(self.root)],
                               input=json.dumps({"engine_path": None}), capture_output=True, text=True, timeout=30)
        value = json.loads(probe.stdout)["result"]
        self.assertIn("fence", value["features"])
        self.assertEqual(value["identity"]["store_id"], response["result"]["identity"]["store_id"])


class PoolFenceTests(unittest.TestCase):
    IDENTITY = {"machine_id": "m" * 32, "store_id": "s" * 32}

    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix="openrc-pool-fence-")
        self.addCleanup(temporary.cleanup)
        drain_observability_after_test(self)
        root = Path(temporary.name)
        self.config = root / "config.json"
        self.host = {"id": "mac", "ssh": "mac", "python": "python3", "root": "/r", "agent": "/a", "engine": "/e"}
        write_json(self.config, {"state_root": str(root / "pool"), "hosts": [self.host]})
        self.pool = Pool(self.config)
        (self.pool.root / "jobs").mkdir(parents=True, exist_ok=True)

    def unconfirmed(self, identifier, *, age=3600, identity=IDENTITY, **extra):
        destination = {"host": "mac", "local": False, "root": "/r", "ssh": "mac"}
        if identity is not None:
            destination["identity"] = identity
        value = {"request_id": identifier, "host": "mac", "state": "SUBMISSION_UNCONFIRMED",
                 "created": time.time() - age, "submitted_at": time.time() - age,
                 "request": {"request_id": identifier}, "destination": destination,
                 "error": "ssh: connection reset", **extra}
        write_json(self.pool.root / "jobs" / (identifier + ".json"), value)

    def stored(self, identifier):
        return json.loads((self.pool.root / "jobs" / (identifier + ".json")).read_text())

    def reserved(self):
        return self.pool._reserve([{"id": "mac", "busy": False}])[0]["busy"]

    def transport(self, fence_reply=None, fence_error=None):
        calls = []

        def remote(host, action, payload, timeout=45):
            calls.append(action)
            if action == "status":
                raise RemoteRefusal("request not found", "NOT_FOUND")
            if action == "fence":
                if fence_error is not None:
                    raise fence_error
                return fence_reply
            raise AssertionError("unexpected remote action " + action)
        return remote, calls

    def fenced_reply(self, identifier, identity=IDENTITY):
        return {"request_id": identifier, "state": "FENCED", "identity": identity}

    def test_overdue_unconfirmed_submission_is_fenced_and_releases_the_host(self):
        self.unconfirmed("late1")
        self.assertTrue(self.reserved())
        remote, calls = self.transport(self.fenced_reply("late1"))
        with mock.patch.object(self.pool, "remote", side_effect=remote):
            result = self.pool.status("late1")
        self.assertEqual(calls, ["status", "fence"])
        self.assertEqual((result["state"], result["outcome"], result["reason_code"]),
                         ("FINISHED", "NOT_DISPATCHED", "REMOTE_FENCED"))
        self.assertEqual(self.stored("late1")["state"], "CANCELED_BEFORE_DISPATCH")
        self.assertFalse(self.reserved())
        with mock.patch.object(self.pool, "remote", side_effect=AssertionError("no further call")):
            self.assertEqual(self.pool.status("late1")["outcome"], "NOT_DISPATCHED")
            # Recovery of a settled receipt never replays it (review finding R1).
            self.assertEqual(self.pool.recover("late1")["outcome"], "NOT_DISPATCHED")
        self.assertEqual(self.stored("late1")["state"], "CANCELED_BEFORE_DISPATCH")

    def test_nothing_is_settled_without_every_proof(self):
        cases = {
            "recent": dict(age=30),
            "accepted earlier": dict(accepted={"state": "STARTING"}),
            "unknown store": dict(identity=None),
        }
        for label, extra in cases.items():
            with self.subTest(label=label):
                identifier = "case" + str(abs(hash(label)) % 10**8)
                self.unconfirmed(identifier, **extra)
                remote, calls = self.transport(self.fenced_reply(identifier))
                with mock.patch.object(self.pool, "remote", side_effect=remote):
                    result = self.pool.status(identifier)
                self.assertEqual(calls, ["status"])
                self.assertEqual(result["state"], "UNKNOWN")
                self.assertEqual(self.stored(identifier)["state"], "SUBMISSION_UNCONFIRMED")
        replies = {
            "other store": (self.fenced_reply("x", {"machine_id": "m" * 32, "store_id": "t" * 32}), None),
            "other machine": (self.fenced_reply("x", {"machine_id": "n" * 32, "store_id": "s" * 32}), None),
            "known": ({"request_id": "x", "state": "KNOWN", "identity": self.IDENTITY}, None),
            "old agent": (None, RuntimeError("remote agent returned no valid response")),
            "transport": (None, OSError("ssh: connect timed out")),
        }
        for label, (reply, error) in replies.items():
            with self.subTest(label=label):
                identifier = "reply" + str(abs(hash(label)) % 10**8)
                self.unconfirmed(identifier)
                if reply is not None:
                    reply = {**reply, "request_id": identifier}
                remote, calls = self.transport(reply, error)
                with mock.patch.object(self.pool, "remote", side_effect=remote):
                    result = self.pool.status(identifier)
                self.assertEqual(calls, ["status", "fence"])
                self.assertEqual(result["state"], "UNKNOWN")
                self.assertEqual(self.stored(identifier)["state"], "SUBMISSION_UNCONFIRMED")
        self.assertTrue(self.reserved())

    def test_watchdog_sweep_settles_orphans_and_skips_what_it_cannot_prove(self):
        self.unconfirmed("orph1")
        self.unconfirmed("young1", age=30)
        write_json(self.pool.root / "jobs" / "prep1.json",
                   {"request_id": "prep1", "host": "mac", "state": "PREPARING",
                    "destination": {"host": "mac", "local": False, "root": "/r", "ssh": "mac"}})

        def remote(host, action, payload, timeout=45):
            if action == "status":
                raise RemoteRefusal("request not found", "NOT_FOUND")
            if action == "fence":
                return self.fenced_reply(payload["request_id"])
            raise AssertionError(action)

        with mock.patch.object(self.pool, "remote", side_effect=remote):
            report = self.pool.settle_reserving_receipts(budget_seconds=30)
        settled = {item["job"]: item["reason_code"] for item in report["settled"]}
        self.assertEqual(settled, {"orph1": "REMOTE_FENCED", "prep1": "TRANSFER_DEFERRED"})
        self.assertEqual(self.stored("young1")["state"], "SUBMISSION_UNCONFIRMED")  # inside its grace period
        self.assertTrue(self.reserved())  # young1 still holds the host, truthfully

    def test_stale_submitted_receipts_are_observed_only_on_a_reachable_host(self):
        # TQ-07-R1.7: five Windows receipts read RUNNING/QUEUED 9-13 days after
        # their attempts finished, because no batch observed them any more.
        old = time.time() - 2 * 3600
        receipts = {"stale1": {"last_status": {"state": "RUNNING"}},
                    "fresh1": {"last_status": {"state": "RUNNING"}},
                    "done1": {"last_status": {"state": "FINISHED", "outcome": "PASSED"}}}
        for name, extra in receipts.items():
            path = self.pool.root / "jobs" / (name + ".json")
            write_json(path, {"request_id": name, "host": "mac", "state": "SUBMITTED", "created": old, **extra})
            if name != "fresh1":
                os.utime(path, (old, old))
        observed = []

        def status_locked(identifier, *, observe_only=False):
            self.assertTrue(observe_only)
            observed.append(identifier)
            return {"state": "FINISHED", "outcome": "PASSED"}

        for state, expected in (("OFFLINE", []), ("ONLINE", ["stale1"])):
            with self.subTest(health=state):
                observed.clear()
                write_json(self.pool.root / "fleet-health.json", {"mac": {"state": state}})
                with mock.patch.object(self.pool, "_status_locked", side_effect=status_locked):
                    report = self.pool.refresh_stale_receipts(budget_seconds=30)
                self.assertEqual(observed, expected)
                self.assertEqual([item["job"] for item in report["finished"]], expected)

    def test_a_stale_refresh_never_turns_a_receipt_into_a_reservation(self):
        # Review finding: an inconclusive observation demoted SUBMITTED to the
        # host-reserving SUBMISSION_UNCONFIRMED, the state that wedged `angel`.
        write_json(self.pool.root / "fleet-health.json", {"mac": {"state": "ONLINE"}})
        old = time.time() - 2 * 3600
        for label, error in (("forgotten", RemoteRefusal("request not found", "NOT_FOUND")),
                             ("transport", RuntimeError("ssh: connection reset"))):
            with self.subTest(label=label):
                identifier = "stale" + label
                self.unconfirmed(identifier, age=2 * 3600, accepted={"accepted_at": old, "state": "STARTING"},
                                 state="SUBMITTED", last_status={"state": "RUNNING"})
                path = self.pool.root / "jobs" / (identifier + ".json")
                os.utime(path, (old, old))
                before = path.read_bytes()
                self.assertFalse(self.reserved())

                def remote(host, action, payload, timeout=45):
                    if action == "status":
                        raise error
                    raise RuntimeError("no reboot proof available")  # probe fails: R1.6 proves nothing

                with mock.patch.object(self.pool, "remote", side_effect=remote):
                    report = self.pool.refresh_stale_receipts(budget_seconds=30)
                self.assertEqual(report["observed"], 1)
                self.assertEqual(path.read_bytes(), before)  # content untouched
                # Second review: a touched mtime made an old RUNNING receipt count as live work.
                self.assertAlmostEqual(path.stat().st_mtime, old, delta=1)
                from tools.testqueue import agent_view
                active, unsettled = agent_view._pool_work(self.pool.root)
                self.assertNotIn("mac", active)
                self.assertEqual(unsettled["mac"]["count"], 1)
                self.assertFalse(self.reserved())
                with mock.patch.object(self.pool, "remote", side_effect=AssertionError("observed again")):
                    self.assertEqual(self.pool.refresh_stale_receipts(budget_seconds=30)["observed"], 0)
                os.remove(path)  # the next subtest starts with one receipt

    def test_the_coordinator_id_goes_only_to_agents_that_take_it(self):
        # TQ-07-R1.5: an older agent refuses an unknown field, and a refused run
        # would leave its receipt in doubt; so the ID follows the recorded probe.
        sent = []
        features = {"value": ["fence"], "coordinator": None}

        def run(argv, input=None, **kwargs):
            # argv[-1] is the remote command: "<python> <agent> <action> --root <root>".
            action = next(word for word in ("probe", "run", "fence", "status", "gc") if f" {word} " in f" {argv[-1]} ")
            sent.append((action, json.loads(input)))
            result = ({"features": features["value"], "coordinator": features["coordinator"]} if action == "probe"
                      else {"request_id": "c1", "state": "FENCED"})
            return subprocess.CompletedProcess(argv, 0, json.dumps({"ok": True, "result": result}), "")

        with mock.patch("tools.testqueue.pool.subprocess.run", side_effect=run):
            self.pool.remote(self.host, "probe", {"engine_path": None})
            self.pool.remote(self.host, "fence", {"request_id": "c1"})
            features["value"], features["coordinator"] = ["fence", "coordinator"], None
            self.pool.remote(self.host, "probe", {"engine_path": None})
            self.pool.remote(self.host, "fence", {"request_id": "c1"})
            self.pool.remote(self.host, "status", {"request_id": "c1"})
        self.assertNotIn("coordinator_id", sent[1][1])  # older agent: never sent
        mine = self.pool.coordinator_id()
        self.assertEqual(sent[3][1], {"request_id": "c1", "coordinator_id": mine})
        self.assertNotIn("coordinator_id", sent[4][1])  # reads carry nothing
        self.assertEqual(self.pool.coordinator_id(), mine)  # stable
        again = Pool(self.config)  # another process: the recorded probe and ID persist
        self.assertTrue(again._sends_coordinator(self.host))
        self.assertEqual(again.coordinator_id(), mine)
        (self.pool.root / "coordinator.json").write_text("{damaged", encoding="utf-8")
        with self.assertRaises(ValueError):
            Pool(self.config).coordinator_id()

    RAW_MAC_UUID = "43218F42-36E8-5DEA-8C29-97EC6C06D249"

    def forgotten(self, identifier, *, accepted_age=12 * 86400, bound=True):
        # An accepted job the agent no longer knows (TQ-07-R1.6). On 28 November
        # receipt 41c57b93, accepted on 16 November, reserved `angel` for 302 h.
        accepted = {"accepted_at": time.time() - accepted_age, "state": "STARTING",
                    "process": {"host": self.RAW_MAC_UUID.lower(), "boot": "1794153908:661504", "pid": 75356}}
        self.unconfirmed(identifier, age=accepted_age, identity=self.IDENTITY if bound else None, accepted=accepted)

    def reboot_transport(self, *, uptime, machine_id, fence_state="FENCED", volatile=True, boot="1795880000:120000",
                         clock_step=0):
        calls = []

        def remote(host, action, payload, timeout=45):
            calls.append(action)
            if action == "status":
                raise RemoteRefusal("request not found", "NOT_FOUND")
            if action == "probe":
                facts = {"clock": time.time() + clock_step, "uptime_seconds": uptime, "boot": boot} if volatile else {}
                return {"identity": {"machine_id": machine_id, "store_id": "s" * 32},
                        "features": ["fence", "describe"], "description": {"volatile": facts}}
            if action == "fence":
                return {"request_id": payload["request_id"], "state": fence_state,
                        "identity": {"machine_id": machine_id, "store_id": "s" * 32}}
            raise AssertionError("unexpected remote action " + action)
        return remote, calls

    def test_a_job_forgotten_across_a_reboot_is_settled_with_every_proof(self):
        mac = sorted(Pool._machine_digests(self.RAW_MAC_UUID))  # what the agent hashes: IOPlatformUUID as printed
        agent_digest = __import__("hashlib").sha256(("openrc-machine-v1:" + self.RAW_MAC_UUID).encode()).hexdigest()[:32]
        self.assertIn(agent_digest, mac)
        for bound in (False, True):  # legacy receipt (raw process ID) and one that binds its destination
            with self.subTest(bound=bound):
                identifier = "rebooted" + str(int(bound))
                self.forgotten(identifier, bound=bound)
                self.assertTrue(self.reserved())
                machine = agent_digest if not bound else self.IDENTITY["machine_id"]
                remote, calls = self.reboot_transport(uptime=11 * 3600, machine_id=machine)
                with mock.patch.object(self.pool, "remote", side_effect=remote):
                    result = self.pool.status(identifier)
                self.assertEqual(calls, ["status", "probe", "fence"])
                self.assertEqual((result["state"], result["outcome"], result["reason_code"], result["cleanup"]),
                                 ("FINISHED", "INFRA_FAILED", "HOST_REBOOTED_FORGOTTEN", "CONFIRMED"))
                stored = self.stored(identifier)
                self.assertEqual(stored["state"], "REBOOT_RECONCILED")
                self.assertTrue(stored["reconciliation"]["automatic"])
                self.assertFalse(self.reserved())
                with mock.patch.object(self.pool, "remote", side_effect=AssertionError("no further call")):
                    self.assertEqual(self.pool.recover(identifier)["reason_code"], "HOST_REBOOTED_FORGOTTEN")

    def test_a_forgotten_job_without_every_proof_keeps_its_host(self):
        agent_digest = __import__("hashlib").sha256(("openrc-machine-v1:" + self.RAW_MAC_UUID).encode()).hexdigest()[:32]
        recorded = "1794153908:661504"
        cases = {
            # The host booted before the job was accepted: its processes may still run.
            "no reboot since acceptance": dict(uptime=13 * 86400, machine_id=agent_digest),
            "boot inside the margin": dict(uptime=12 * 86400 - 300, machine_id=agent_digest),
            "another machine": dict(uptime=3600, machine_id="0" * 32),
            "agent without uptime": dict(uptime=3600, machine_id=agent_digest, volatile=False),
            "fence refused": dict(uptime=3600, machine_id=agent_digest, fence_state="KNOWN"),
            # Review finding: a wall-clock step forward moves macOS kern.boottime
            # (and the boot token with it) but not the uptime; nothing rebooted.
            "host clock stepped, no reboot": dict(uptime=12 * 86400 + 1200, machine_id=agent_digest,
                                                  clock_step=10 * 86400, boot="1795017908:661504"),
            "same boot token": dict(uptime=3600, machine_id=agent_digest, boot=recorded),
            "no boot token": dict(uptime=3600, machine_id=agent_digest, boot=None),
        }
        for label, transport in cases.items():
            with self.subTest(label=label):
                identifier = "keep" + str(abs(hash(label)) % 10**8)
                self.forgotten(identifier, bound=False)
                remote, _ = self.reboot_transport(**transport)
                with mock.patch.object(self.pool, "remote", side_effect=remote):
                    result = self.pool.status(identifier)
                self.assertNotEqual(result.get("reason_code"), "HOST_REBOOTED_FORGOTTEN")
                self.assertEqual(self.stored(identifier)["state"], "SUBMISSION_UNCONFIRMED")
                self.assertTrue(self.reserved())
        self.forgotten("young", accepted_age=60, bound=False)  # inside the grace period: not even probed
        remote, calls = self.reboot_transport(uptime=1, machine_id=agent_digest)
        with mock.patch.object(self.pool, "remote", side_effect=remote):
            self.pool.status("young")
        self.assertEqual(calls, ["status"])

    def test_watchdog_sweep_settles_a_job_forgotten_across_a_reboot(self):
        agent_digest = __import__("hashlib").sha256(("openrc-machine-v1:" + self.RAW_MAC_UUID).encode()).hexdigest()[:32]
        self.forgotten("sweep1", bound=False)
        remote, _ = self.reboot_transport(uptime=11 * 3600, machine_id=agent_digest)
        with mock.patch.object(self.pool, "remote", side_effect=remote):
            report = self.pool.settle_reserving_receipts(budget_seconds=30)
        self.assertEqual([(item["job"], item["reason_code"]) for item in report["settled"]],
                         [("sweep1", "HOST_REBOOTED_FORGOTTEN")])
        self.assertFalse(self.reserved())

    def test_reconcile_settles_with_the_tombstone_and_needs_no_operator(self):
        self.unconfirmed("rec1", age=30)  # reconcile is an explicit request; no grace period
        remote, calls = self.transport(self.fenced_reply("rec1"))
        with mock.patch.object(self.pool, "remote", side_effect=remote):
            result = self.pool.reconcile("rec1")
        self.assertEqual(calls, ["status", "fence"])
        self.assertEqual(result["reason_code"], "REMOTE_FENCED")
        self.assertFalse(self.stored("rec1")["reconciliation"]["automatic"])
        self.assertFalse(self.reserved())

    def test_operator_release_still_leaves_a_tombstone_when_possible(self):
        self.unconfirmed("op1", accepted={"state": "STARTING"})  # accepted once: only an operator may release
        remote, calls = self.transport(self.fenced_reply("op1"))
        with mock.patch.object(self.pool, "remote", side_effect=remote):
            with self.assertRaisesRegex(ValueError, "operator-confirm"):
                self.pool.reconcile("op1")
            result = self.pool.reconcile("op1", operator_confirm=True)
        self.assertEqual(result["outcome"], "NOT_DISPATCHED")
        stored = self.stored("op1")
        self.assertEqual(stored["state"], "OPERATOR_RECONCILED_ABSENT")
        self.assertEqual(stored["reconciliation"]["fence"]["state"], "FENCED")


if __name__ == "__main__":
    unittest.main()
