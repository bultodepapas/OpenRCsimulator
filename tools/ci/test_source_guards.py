"""Focused source guard controls; no engine or generated files are modified."""
from __future__ import annotations

import hashlib
import contextlib
import io
import json
from pathlib import Path
import shutil
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest import mock

try:
    from . import source_guards as guard
except ImportError:
    import source_guards as guard


class ReviewedFingerprintTests(unittest.TestCase):
    def test_admission_logic_fingerprints_match_the_tree(self) -> None:
        # A stale fingerprint silently turns every proven refusal into an observation.
        # Review how the changed file admits data, then record its new hash.
        for name, path in (("VERIFIED_LOADER", guard.LOADER), ("VERIFIED_PARSER", guard.PARSER)):
            with self.subTest(path=path):
                self.assertEqual(getattr(guard, name), guard.actual_digest(guard.ROOT, path, afc=True))


class SourceGuardTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory(prefix="openrc-source-guards-")
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        for resource in guard.owner_paths(guard.ROOT):
            self.copy(guard.safe_resource(resource))
        for path in (guard.MANIFEST, guard.PROFILE):
            self.copy(path)
        for name, path in (("VERIFIED_LOADER", guard.LOADER), ("VERIFIED_PARSER", guard.PARSER)):
            patcher = mock.patch.object(guard, name, guard.actual_digest(self.root, path, afc=True))
            patcher.start()
            self.addCleanup(patcher.stop)
        # Bind the disposable fixture to its own copied sources. The developer's
        # working tree may independently contain an unrelated AFC edit.
        manifest = json.loads((self.root / guard.MANIFEST).read_text(encoding="utf-8"))
        for resource in manifest["sources"]:
            local = guard.safe_resource(resource)
            assert local is not None
            manifest["sources"][resource] = guard.actual_digest(self.root, local, afc=True)
        self.write(guard.MANIFEST, json.dumps(manifest, indent=2) + "\n")
        profile = json.loads((self.root / guard.PROFILE).read_text(encoding="utf-8"))
        profile["behavior_manifest"]["sha256"] = guard.actual_digest(self.root, guard.MANIFEST, afc=True)
        for folder in ("sim", "failures"):
            (self.root / "app" / folder).mkdir(exist_ok=True)
        profile["solver"]["sha256"] = hashlib.sha256(
            b"res://physics/a.gdextends RefCounted\nres://physics/nested/b.gdextends RefCounted\n"
        ).hexdigest()
        self.write(guard.PROFILE, json.dumps(profile, indent=2) + "\n")
        self.write("app/physics/a.gd", "extends RefCounted\n")
        self.write("app/physics/nested/b.gd", "extends RefCounted\n")
        self.write("app/data/ground/wheel_profiles.json", "{}\n")
        self.write("app/project.godot", "config/version=1\n")
        self.write(guard.GENERATOR, 'const QUALIFIED_SOLVER_SHA256 := "' + "0" * 64 + '"\n')
        self.write(guard.UPDATER, 'QUALIFIED_SOLVER_SHA256 = "' + "0" * 64 + '"\n')
        self.pin_inventory()

    def write(self, path: str, data: str) -> None:
        dest = self.root / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_text(data, encoding="utf-8")

    def copy(self, path: str | None) -> None:
        assert path is not None
        dest = self.root / path
        dest.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(guard.ROOT / path, dest)

    def repin_solver(self) -> None:
        profile = guard.load_json(self.root / guard.PROFILE)
        profile["solver"]["sha256"] = guard.solver_digest(self.root)
        self.write(guard.PROFILE, json.dumps(profile))

    def pin_inventory(self) -> None:
        paths = {p.relative_to(self.root).as_posix() for p in (self.root / "app/physics").rglob("*.gd")}
        paths.update({"app/data/ground/wheel_profiles.json", "app/project.godot", guard.GENERATOR})
        entries = {p: guard.actual_digest(self.root, p, afc=False) for p in paths}
        pin = guard.inventory_digest(entries)
        self.write(guard.GENERATOR, f'const QUALIFIED_SOLVER_SHA256 := "{pin}"\n')
        self.write(guard.UPDATER, f'QUALIFIED_SOLVER_SHA256 = "{pin}"\n')
        entries[guard.GENERATOR] = guard.actual_digest(self.root, guard.GENERATOR, afc=False)
        report = {"schema": "d11g-rate-derivatives-v2", "derivation_identity": {
            "solver_sources": [{"path": p, "sha256": v} for p, v in sorted(entries.items())]}}
        self.write(f"{guard.D11G_EVIDENCE}/fixture-report.json", json.dumps(report))

    def run_cli(self, *args: str) -> SimpleNamespace:
        output = io.StringIO()
        with mock.patch.object(sys, "argv", ["source_guards.py", "--root", str(self.root), *args]):
            with contextlib.redirect_stdout(output):
                status = guard.main()
        return SimpleNamespace(returncode=status, stdout=output.getvalue())

    def test_clean_and_crlf_are_admitted(self) -> None:
        self.assertEqual(guard.inspect_afc(self.root), ([], []))
        self.assertEqual(guard.inspect_d11g(self.root), ([], []))
        for path in ("app/physics/a.gd", "app/ai/companions/agent.gd"):
            file = self.root / path
            file.write_bytes(file.read_bytes().replace(b"\n", b"\r\n"))
        self.assertEqual(guard.inspect_afc(self.root), ([], []))
        self.assertEqual(guard.inspect_d11g(self.root), ([], []))
        self.assertEqual(self.run_cli("--enforce").returncode, 0)

    def test_solver_pin_catches_new_sources_and_falls_back_for_unknown_loader(self) -> None:
        (self.root / "app/physics/a.gd").write_bytes(b"extends RefCounted\r")
        self.assertEqual(guard.inspect_afc(self.root), ([], []))
        for folder in ("physics", "sim", "failures"):
            with self.subTest(folder=folder):
                path = f"app/{folder}/new.gd"
                self.write(path, "extends RefCounted\n")
                report = self.run_cli("--enforce")
                self.assertEqual(report.returncode, 1)
                self.assertIn("solver.sha256", report.stdout)
                self.assertIn("test_companions_profiles.gd", report.stdout)
                self.assertEqual(self.run_cli().returncode, 0)
                (self.root / path).unlink()
        self.write("app/sim/step.gd", "extends RefCounted\n")
        self.write(guard.LOADER, "# unrecognized loader\n")
        self.assertEqual(self.run_cli("--enforce").returncode, 0)

    def test_incomplete_solver_inventory_cannot_prove_refusal(self) -> None:
        self.write("app/physics/.hidden.gd", "extends RefCounted\n")
        findings, notes = guard.inspect_afc(self.root)
        self.assertEqual(findings, [])
        self.assertTrue(any("solver inventory incomplete" in note for note in notes))

    def test_all_afc_mismatches_observe_then_refuse(self) -> None:
        with (self.root / "app/ai/companions/agent.gd").open("a", encoding="utf-8") as file:
            file.write("# mutation\n")
        (self.root / "app/ai/companions/airspace.gd").unlink()
        findings, notes = guard.inspect_afc(self.root)
        self.assertEqual(len(findings), 2)
        self.assertTrue(all(f.proven and f.expected and f.actual and f.reproduce for f in findings))
        self.assertEqual(notes, [])
        observe = self.run_cli()
        enforce = self.run_cli("--enforce")
        self.assertEqual(observe.returncode, 0)
        self.assertEqual(enforce.returncode, 1)
        self.assertIn("agent.gd", observe.stdout)
        self.assertIn("airspace.gd", observe.stdout)

    def test_manifest_digest_is_checked_against_profile(self) -> None:
        path = self.root / guard.MANIFEST
        path.write_bytes(path.read_bytes() + b"\n")
        findings, _ = guard.inspect_afc(self.root)
        self.assertEqual([(f.path, f.proven) for f in findings], [(guard.MANIFEST, True)])

    def test_profile_and_manifest_schema_mismatches_are_all_reported(self) -> None:
        manifest = json.loads((self.root / guard.MANIFEST).read_text(encoding="utf-8"))
        manifest["normalization"] = "none"
        del manifest["sources"]["res://ai/companions/agent.gd"]
        self.write(guard.MANIFEST, json.dumps(manifest))
        profile = json.loads((self.root / guard.PROFILE).read_text(encoding="utf-8"))
        profile["behavior_manifest"]["path"] = "res://wrong.json"
        profile["behavior_manifest"]["sha256"] = "ABC"
        self.write(guard.PROFILE, json.dumps(profile))
        findings, _ = guard.inspect_afc(self.root)
        self.assertTrue(all(f.proven for f in findings))
        self.assertEqual({f.path for f in findings}, {
            f"{guard.MANIFEST}:normalization", "res://ai/companions/agent.gd",
            f"{guard.PROFILE}:behavior_manifest.path", f"{guard.PROFILE}:behavior_manifest.sha256"})
        self.assertEqual(self.run_cli("--enforce").returncode, 1)

    def test_changed_owner_does_not_claim_proven_refusal(self) -> None:
        with (self.root / guard.LOADER).open("a", encoding="utf-8") as file:
            file.write("# unknown admission implementation\n")
        with (self.root / "app/ai/companions/agent.gd").open("a", encoding="utf-8") as file:
            file.write("# mutation\n")
        findings, notes = guard.inspect_afc(self.root)
        self.assertGreaterEqual(len(findings), 2)
        self.assertFalse(any(f.proven for f in findings))
        self.assertTrue(any("observational" in note for note in notes))
        self.assertEqual(self.run_cli("--enforce").returncode, 0)

    def test_d11g_reports_added_removed_and_changed_sources_without_refusal(self) -> None:
        self.write("app/project.godot", "config/version=2\n")
        (self.root / "app/physics/a.gd").unlink()
        # Isolate D11g drift from a separate companion refusal.
        self.write("app/physics/new.gd", "extends RefCounted\n")
        self.repin_solver()
        findings, notes = guard.inspect_d11g(self.root)
        self.assertEqual({f.path for f in findings}, {"qualified solver inventory", "app/project.godot",
                                                    "app/physics/a.gd", "app/physics/new.gd"})
        self.assertFalse(any(f.proven for f in findings))
        self.assertTrue(any("current-law provenance may be valid" in note for note in notes))
        self.assertEqual(self.run_cli("--enforce").returncode, 0)

    def test_new_matching_pin_does_not_require_old_report(self) -> None:
        self.write("app/physics/a.gd", "# new derivation input\n")
        self.repin_solver()
        self.pin_inventory()
        self.assertEqual(guard.inspect_d11g(self.root), ([], []))
        (self.root / guard.D11G_EVIDENCE / "fixture-report.json").unlink()
        findings, notes = guard.inspect_d11g(self.root)
        self.assertEqual(findings, [])
        self.assertTrue(any("no retained report" in note for note in notes))
        self.assertEqual(self.run_cli("--enforce").returncode, 0)

    def test_generator_change_is_reported_even_when_aggregate_matches(self) -> None:
        with (self.root / guard.GENERATOR).open("a", encoding="utf-8") as file:
            file.write("# generator changed\n")
        findings, notes = guard.inspect_d11g(self.root)
        self.assertEqual([(f.path, f.proven) for f in findings], [(guard.GENERATOR, False)])
        self.assertTrue(any("generator differs" in note for note in notes))
        self.assertEqual(self.run_cli("--enforce").returncode, 0)

    def test_missing_report_and_disagreeing_pins_are_uncertain(self) -> None:
        (self.root / guard.D11G_EVIDENCE / "fixture-report.json").unlink()
        self.write("app/project.godot", "changed\n")
        self.write(guard.UPDATER, 'QUALIFIED_SOLVER_SHA256 = "' + "f" * 64 + '"\n')
        findings, notes = guard.inspect_d11g(self.root)
        self.assertEqual({f.path for f in findings}, {guard.UPDATER, "qualified solver inventory"})
        self.assertFalse(any(f.proven for f in findings))
        self.assertTrue(any("per-file differences unavailable" in note for note in notes))

    def test_malformed_manifest_is_incomplete_not_a_guessed_refusal(self) -> None:
        self.write(guard.MANIFEST, '{"sources":{},"sources":{}}')
        findings, notes = guard.inspect_afc(self.root)
        self.assertEqual(findings, [])
        self.assertTrue(any("duplicate JSON key" in note for note in notes))
        self.assertEqual(self.run_cli("--enforce").returncode, 0)

    def test_manifest_does_not_read_path_aliases(self) -> None:
        manifest = json.loads((self.root / guard.MANIFEST).read_text(encoding="utf-8"))
        manifest["sources"]["res://../outside"] = hashlib.sha256(b"secret").hexdigest()
        self.write(guard.MANIFEST, json.dumps(manifest))
        findings, _ = guard.inspect_afc(self.root)
        extra = next(f for f in findings if f.path == "res://../outside")
        self.assertEqual(extra.expected, "<not in loader inventory>")
        self.assertTrue(extra.proven)


if __name__ == "__main__":
    unittest.main()
