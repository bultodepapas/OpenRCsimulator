"""Offline negative controls for the Mac package smoke, without a Godot launch."""
import copy
import hashlib
import json
import os
import stat
import zipfile
from pathlib import Path
import tempfile
import unittest
from unittest import mock

from tools.release import macos_package_smoke as smoke, macos_reference_receipt as receipt, manifest
from tools.release.test_macos_reference_receipt import stage_club, write_fixture_zip


class MacPackageSmokeTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="openrc-mac-smoke-test-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.source = {"commit": "a" * 40, "tree": "b" * 40, "worktree_sha256": "c" * 64,
                       "version": "v1.2.3-4-g1234567", "commit_date": "2026-12-16T00:00:00+00:00",
                       "application_version": "1.2.3", "dirty": False, "tag": None, "channel": "development"}
        self.commit, self.run_id, self.repository = self.source["commit"], "123", "org/repo"
        self.snapshot = self.root / "snapshot.json"
        self.snapshot.write_text("fixture snapshot")
        probe = self.root / "research/performance/session_probe.gd"
        probe.parent.mkdir(parents=True)
        probe.write_text("fixture probe")
        stage = self.root / "stage.zip"
        write_fixture_zip(stage)
        self.dist = self.root / "dist"
        self.dist.mkdir()
        names = manifest.artifact_names(self.source["version"])
        self.archive = self.dist / names[2]
        with mock.patch.object(receipt, "_source_snapshot", return_value=self.source):
            identity = receipt.package_zip(stage, self.archive, self.snapshot, self.root)
        placeholder = {"sha256": "1" * 64, "bytes": 1}
        rows = [{"filename": name, "platform": system, "architecture": arch, "format": "zip", **placeholder}
                for name, (system, arch) in zip(names, manifest.TARGETS)]
        rows[2].update(manifest.file_info(self.archive))
        names_inputs = set(manifest.SOURCE_INPUTS) | {"template/" + n for n in manifest.TEMPLATES} | {
            "editor", "tool/zip", "tool/readelf", manifest.MACOS_OFFICIAL}
        ci = dict.fromkeys(manifest.CI_KEYS)
        ci.update(GITHUB_REPOSITORY=self.repository, GITHUB_RUN_ID=self.run_id, GITHUB_SHA=self.commit)
        self.data = {"format": manifest.FORMAT, "source": self.source,
                     "build": {"host": "linux", "python": "3.12", "ci": ci}, "engine_version": "4.x",
                     "inputs": {name: dict(placeholder) for name in names_inputs}, "artifacts": rows,
                     "reports": [{"filename": manifest.ABI_REPORT, **placeholder}],
                     "qualification": {"status": "not_platform_qualified", "pending": manifest.PENDING},
                     "macos_reference": {key: identity[key] for key in
                                         ("receipt_sha256", "source_receipt_sha256", "probe_sha256")}}
        self.write_metadata()

    def write_metadata(self):
        manifest_path = self.dist / manifest.MANIFEST
        manifest_path.write_text(manifest.json_text(self.data))
        records = self.data["artifacts"] + self.data["reports"] + [
            {"filename": manifest.MANIFEST, **manifest.file_info(manifest_path)}]
        (self.dist / manifest.CHECKSUMS).write_text("".join(
            f'{entry["sha256"]}  {entry["filename"]}\n' for entry in records))

    def verify(self):
        return smoke.validate_distribution(self.dist, self.commit, self.run_id, self.repository)

    def test_same_run_package_and_extracted_bundle_are_bound(self):
        archive, row, identity = self.verify()
        self.assertEqual(archive, self.archive)
        exe, extracted = smoke.extract_verified(archive, self.root / "extracted", identity)
        self.assertEqual(extracted["source_commit"], self.commit)
        self.assertEqual(extracted["executable_sha256"], identity["executable_sha256"])
        self.assertTrue(exe.stat().st_mode & 0o100)
        self.assertEqual(row["sha256"], hashlib.sha256(self.archive.read_bytes()).hexdigest())

    def test_club_extraction_is_bound_to_the_inspected_zip(self):
        runtime = self.root / "runtime"
        stage_club(runtime, self.commit)
        archive = self.root / "club.zip"
        with mock.patch.object(receipt, "_source_snapshot", return_value=self.source):
            identity = receipt.package_zip(self.root / "stage.zip", archive, self.snapshot, self.root, club_dir=runtime)
        exe, _ = smoke.extract_verified(archive, self.root / "extracted", identity)
        self.assertEqual(receipt.club_files(exe.parents[3] / receipt.CLUB), receipt.club_files(runtime))
        identity["club_sha256"] = "0" * 64
        with self.assertRaisesRegex(ValueError, "extracted Club differs"):
            smoke.extract_verified(archive, self.root / "mismatch", identity)
        del identity["club_sha256"]
        with self.assertRaisesRegex(ValueError, "unexpected Club"):
            smoke.extract_verified(archive, self.root / "injected", identity)

    @mock.patch.dict(os.environ, {}, clear=True)
    @mock.patch.object(receipt, "_codesign")
    def test_club_home_check_requires_both_signatures_and_uses_no_user_arguments(self, codesign):
        exe = self.root / "OpenRC Simulator.app/Contents/MacOS/OpenRC Simulator"
        def check(command, checks, label, required):
            self.assertEqual(codesign.call_args_list, [
                mock.call("--verify", "--strict", str(self.root / receipt.CLUB / name))
                for name in receipt.CLUB_LIBRARIES])
            self.assertEqual(os.environ["OPENRC_CLUB_PACKAGE_CHECK"], "installed")
            self.assertEqual(command, [str(exe), "--headless", "--audio-driver", "Dummy"])
            self.assertEqual(required, ["MP-PUB package installed=true home_return=true"])
            raise ValueError("missing marker")
        with mock.patch.object(smoke, "checked", side_effect=check), self.assertRaisesRegex(ValueError, "missing marker"):
            smoke.check_club(exe, self.root)
        self.assertNotIn("OPENRC_CLUB_PACKAGE_CHECK", os.environ)

    def test_wrong_commit_run_repository_dirty_and_stale_checksums_fail(self):
        for mutation in (
            lambda d: d["source"].update(commit="f" * 40),
            lambda d: d["source"].update(dirty=True),
            lambda d: d["build"]["ci"].update(GITHUB_SHA="f" * 40),
            lambda d: d["build"]["ci"].update(GITHUB_RUN_ID="124"),
            lambda d: d["build"]["ci"].update(GITHUB_REPOSITORY="other/repo"),
            lambda d: d["macos_reference"].update(probe_sha256="f" * 64),
        ):
            original = copy.deepcopy(self.data)
            mutation(self.data)
            self.write_metadata()
            with self.subTest(data=self.data), self.assertRaises(ValueError):
                self.verify()
            self.data = original
        self.write_metadata()
        (self.dist / manifest.CHECKSUMS).write_text("wrong\n")
        with self.assertRaisesRegex(ValueError, "checksum"):
            self.verify()

    def test_corrupted_zip_and_extracted_bundle_are_rejected(self):
        archive, _, identity = self.verify()
        exe, _ = smoke.extract_verified(archive, self.root / "extracted", identity)
        exe.write_bytes(exe.read_bytes() + b"bad")
        with self.assertRaises(ValueError):
            receipt.verify(exe, "arm64")
        self.archive.write_bytes(self.archive.read_bytes() + b"bad")
        with self.assertRaisesRegex(ValueError, "ZIP differs"):
            self.verify()

    def test_archive_changed_after_inspection_cannot_escape_or_extract_links(self):
        for name, mode in (("../escaped", stat.S_IFREG | 0o644),
                           ("OpenRC Simulator.app/Contents/link", stat.S_IFLNK | 0o777)):
            with self.subTest(name=name):
                archive, _, identity = self.verify()
                info = zipfile.ZipInfo(name)
                info.create_system = 3
                info.external_attr = mode << 16
                original = archive.read_bytes()
                with zipfile.ZipFile(archive, "a") as target:
                    target.writestr(info, b"unsafe")
                with self.assertRaisesRegex(ValueError, "extraction member"):
                    smoke.extract_verified(archive, self.root / ("extract-" + str(mode)), identity)
                self.assertFalse((self.root / "escaped").exists())
                archive.write_bytes(original)

    def test_enrolled_host_is_refused_before_unpacking(self):
        out = self.root / "out"
        out.mkdir()
        with mock.patch.object(smoke.sys, "platform", "darwin"), \
             mock.patch.object(smoke.platform, "machine", return_value="arm64"), \
             mock.patch.object(smoke, "queue_enabled", return_value=True), \
             mock.patch.object(smoke, "validate_distribution") as validate:
            with self.assertRaisesRegex(ValueError, "enrolled"):
                smoke.run(self.dist, out, self.commit, self.run_id, self.repository)
            validate.assert_not_called()

    def test_default_backend_requires_exactly_one_observed_reference(self):
        good = {"requested": "native", "identity": {"backend": "gdscript_reference"}, "reason": "unavailable"}
        line = "physics backend: " + json.dumps(good)
        self.assertEqual(smoke.parse_backend(line), good)
        for log in ("", line + "\n" + line,
                    line.replace("gdscript_reference", "native"),
                    line.replace('"native"', '"gdscript_reference"', 1)):
            with self.subTest(log=log), self.assertRaises(ValueError):
                smoke.parse_backend(log)

    def write_trace(self, rows):
        path = self.root / "flight.csv"
        path.write_text("# aircraft: " + smoke.AIRCRAFT + " (res://data.json)\n"
                        "# aircraft_input_format: openrc-aircraft v2\n"
                        "# aircraft_input_sha256: " + "e" * 64 + "\n"
                        "tick,t_s,north_m\n" + "".join(rows))
        return path

    def test_trace_requires_complete_finite_correctly_timed_stik_ticks(self):
        rows = [f"{tick},{tick / 240:.9f},1.5\n" for tick in range(smoke.TICKS + 1)]
        self.assertEqual(smoke.validate_trace(self.write_trace(rows))["ticks"], smoke.TICKS)
        for altered in (rows[:-1], rows[:3] + ["3,0.012500000,nan\n"] + rows[4:],
                        rows[:3] + ["4,0.012500000,1.5\n"] + rows[4:]):
            with self.assertRaises(ValueError):
                smoke.validate_trace(self.write_trace(altered))
        path = self.write_trace(rows)
        path.write_text(path.read_text().replace(smoke.AIRCRAFT, "other-aircraft"))
        with self.assertRaisesRegex(ValueError, "Ugly Stik"):
            smoke.validate_trace(path)

    def test_probe_rejects_wrong_backend_identity_incomplete_and_non_mac(self):
        _, _, zip_identity = self.verify()
        _, identity = smoke.extract_verified(self.archive, self.root / "extracted", zip_identity)
        data = {"format": "openrc-session-cost v2", "complete": True, "failure": "",
                "template_release": True, "aircraft_id": smoke.AIRCRAFT, "case_id": "runway",
                "requested": {"warmup_ticks": 0, "sample_ticks": smoke.TICKS},
                "completed": {"warmup_ticks": 0, "sample_ticks": smoke.TICKS}, "final_tick": smoke.TICKS,
                "backend": {"requested": "gdscript_reference", "actual": {"backend": "gdscript_reference"}},
                "solver_identity_kind": identity["kind"], "solver_sha256": identity["sha256"],
                "probe_sha256": identity["probe_sha256"], "machine": {"os": "macOS", "architecture": "arm64"}}
        smoke.validate_probe(data, identity)
        for mutation in (lambda d: d.update(complete=False), lambda d: d.update(final_tick=1),
                         lambda d: d["backend"]["actual"].update(backend="native"),
                         lambda d: d.update(solver_sha256="0" * 64),
                         lambda d: d["machine"].update(os="Linux")):
            bad = copy.deepcopy(data)
            mutation(bad)
            with self.assertRaises(ValueError):
                smoke.validate_probe(bad, identity)

    def test_failed_checked_run_cannot_pass_on_exit_zero_alone(self):
        with mock.patch.object(smoke, "run_checked", return_value={"ok": False, "complete": True,
                                                                   "reason": "engine_error", "log": "log"}):
            with self.assertRaisesRegex(ValueError, "engine_error"):
                smoke.checked(["engine"], self.root, "smoke")


if __name__ == "__main__":
    unittest.main()
