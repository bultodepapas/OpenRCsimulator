"""Exercise the queue boundary without starting an editor or a native build."""
from hashlib import sha256
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from tools.graphics.raytracing import windows_export as lane
from tools.testqueue import adapter


class ExportQueue(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.attempt = Path(temp.name).resolve()
        self.root = self.attempt / "source"
        self.inputs = self.attempt / "temp/rt-inputs"
        self.inputs.parent.mkdir()
        self.output = self.attempt / lane.PART
        self.stage = self.root / "stage"
        self.stage.mkdir(parents=True)
        self.request = {"preset": "suite", "options": {"headless": False, "argv": []},
                        "environment": {"OPENRC_TEST_PART": lane.PART}}
        self.save_request()
        for mock in (patch.object(lane, "ROOT", self.root), patch.object(lane, "STAGE", self.stage),
                     patch.object(lane, "DRIVES", {self.attempt.drive.upper()}),
                     patch.dict(os.environ, OPENRC_TESTQUEUE_ATTEMPT_DIR=str(self.attempt),
                                OPENRC_TESTQUEUE_CONTEXT="owned-test", OPENRC_TESTQUEUE_ROOT=str(self.attempt))):
            mock.start()
            self.addCleanup(mock.stop)

    def save_request(self):
        (self.attempt / "request.json").write_text(json.dumps(self.request))

    def test_fixed_partition_prepares_history_and_rejects_overrides(self):
        with patch.object(adapter, "inherited", return_value=True), patch.object(adapter, "prepare_history") as history, \
                patch.object(lane, "run_partition", return_value={"package": "test"}) as run:
            self.assertEqual(adapter.main(self.attempt), 0)
            history.assert_called_once_with("suite", self.attempt, self.request)
            run.assert_called_once_with(self.attempt)
            self.request["options"]["argv"].append("other.exe")
            self.save_request()
            self.assertEqual(adapter.main(self.attempt), 2)
            self.request["options"]["argv"].clear()
            self.request["environment"]["OPENRC_UNIT_SHARD"] = "1"
            self.save_request()
            self.assertEqual(adapter.main(self.attempt), 2)
            self.assertEqual(run.call_count, 1)

    def test_admission_and_output_are_bound_to_attempt(self):
        args = [self.attempt, self.output, self.inputs / lane.PAIR, self.inputs / "nk"]
        with patch.object(lane.sys, "platform", "win32"), patch.object(lane.common, "inherited") as owns:
            owns.side_effect = lambda name: name == "headless"
            with self.assertRaises(ValueError):
                lane.require_attempt(*args)
            owns.side_effect = lambda name: True
            lane.require_attempt(*args)
            for i in range(4):
                with self.assertRaises(ValueError):
                    lane.require_attempt(*[p / "wrong" if n == i else p for n, p in enumerate(args)])
            self.request["environment"]["OPENRC_TEST_PART"] = "rt-wing"
            self.save_request()
            with self.assertRaises(ValueError):
                lane.require_attempt(*args)

    def test_checked_child_keeps_only_queue_identity_and_explicit_build_settings(self):
        with patch.dict(os.environ, OPENRC_RT_ARGS="--rt=off", OPENRC_TESTQUEUE_OWNER="other",
                        GITHUB_REF="refs/tags/testing", OPENRC_TELEMETRY_DISABLE="0"):
            env = lane.rt.export_environment({"OPENRC_BUILD_DIRTY": "0"})
        self.assertEqual(env["OPENRC_TESTQUEUE_CONTEXT"], "owned-test")
        self.assertEqual(env["OPENRC_TESTQUEUE_ROOT"], str(self.attempt))
        self.assertEqual(env["OPENRC_TESTQUEUE_ATTEMPT_DIR"], str(self.attempt))
        self.assertEqual(env["OPENRC_TELEMETRY_DISABLE"], "1")
        self.assertEqual(env["OPENRC_BUILD_DIRTY"], "0")
        self.assertFalse({"OPENRC_TESTQUEUE_OWNER", "OPENRC_RT_ARGS", "GITHUB_REF"} & env.keys())

    def test_archive_excludes_unrequested_members_and_rechecks_notices(self):
        gate = dict(results="stage-1.json")
        receipt = {"platforms": {"windows": {"verification": {"stage": gate}}}}
        installed = self.root / "app/native/kernel/build-receipt-windows.json"
        installed.parent.mkdir(parents=True)
        installed.write_text(json.dumps(receipt))
        with ZipFile(self.stage / "inputs.zip", "x") as archive:
            for name in [lane.PAIR, *lane.BINARIES, *("godot/" + n for n in lane.rt.NOTICES),
                         "nk/" + lane.MUTANT, "nk/stage-1.json"]:
                archive.writestr(name, b"sample")
        lane.unpack(self.inputs)
        self.assertEqual((self.inputs / "nk" / lane.MUTANT).read_bytes(), b"sample")
        notice = "LICENSE.txt"
        with patch.dict(lane.rt.NOTICES, {notice: sha256(b"sample").hexdigest()}):
            self.assertEqual(lane.rt.engine_notice(self.inputs / lane.PAIR, notice), b"sample")
        with self.assertRaisesRegex(ValueError, "differs from pinned"):
            lane.rt.engine_notice(self.inputs / lane.PAIR, notice)
        with ZipFile(self.stage / "inputs.zip", "a") as archive:
            archive.writestr("../other", b"extra")
        with self.assertRaisesRegex(ValueError, "unexpected RT export"):
            lane.unpack(self.attempt / "other")
        gate["results"] = "../other.json"
        with self.assertRaises(ValueError):
            lane.evidence_files(receipt)

    def test_stale_source_stops_before_unpack_and_copy_must_pass_verify(self):
        lane.common.write_json(self.stage / "source.json", {"commit": "selected"})
        def export(output, *_):
            folder = output / "portable"
            folder.mkdir(parents=True)
            (folder / lane.rt.RECEIPT).write_text("{}")

        with patch.object(lane, "require_attempt"), patch.object(lane, "unpack") as unpack, \
                patch.object(lane.rt, "build_env"), patch.object(lane.rt.release, "source_identity") as identity, \
                patch.object(lane.rt, "export", side_effect=export), \
                patch.object(lane.rt, "verify", side_effect=ValueError("mixed copy")) as verify:
            identity.return_value = {"commit": "changed"}
            with self.assertRaisesRegex(ValueError, "checkout changed"):
                lane.run_partition(self.attempt)
            unpack.assert_not_called()
            identity.return_value = {"commit": "selected"}
            with self.assertRaisesRegex(ValueError, "mixed copy"):
                lane.run_partition(self.attempt)
            verify.assert_called_once_with(self.output / "copy-in-progress", self.inputs / lane.PAIR)
            self.assertFalse((self.output / "verified-copy").exists())


if __name__ == "__main__":
    unittest.main()
