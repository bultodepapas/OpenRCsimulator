"""NK-3 promotion regressions: disposable evidence, no compiler, library or Godot required."""

import ast
import contextlib
import copy
import importlib.util
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch


HERE = Path(__file__).resolve().parent


def load(name):
    spec = importlib.util.spec_from_file_location("nk3_test_" + name, HERE / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


builder = load("build")
runner = load("run")
windows = load("build_windows")
BINARY = "a" * 64
ENGINE_VERSION = "4.8-beta2 (official)"
ENGINE = "e" * 64
SOURCES = {"app/sim/flight_session.gd": "b" * 64}


def evidence(kind):
    """Synthetic completed run, including actual coverage and the independent checked-run receipt."""
    if kind == "stage_oracle":
        counts = {name: 12000 for name in (
            "stage_shape", "prop_loads", "hull_loads", "ground_evaluation_ok", "ground_up",
            "stage_bytes", "stage_loads", "stage_derivative", "stage_rotor_momentum",
            "ground_evaluation_loads", "ground_evaluation_derivative")}
    else:
        counts = {"trajectory_end": 5, "trajectory_fingerprint": 5,
                  **{name: 4800 for name in ("trajectory_tick_floats", "trajectory_tick_sizes", "trajectory_tick_modes")},
                  **{name: 5 for name in ("fault_path_end", "fault_path_bytes", "fault_path_sizes", "fault_path_modes")},
                  **{name: 2400 for name in ("checkpoint_tick_floats", "checkpoint_tick_sizes", "checkpoint_tick_modes")},
                  "checkpoint_pass_length": 2, "fallback_reference_kept": 1}
    components = {name: {"count": count, "identical": count} for name, count in counts.items()}
    compared = sum(counts.values())
    end = {"tick": 960, "fault": "", "crashed": False, "paused": False}
    case = {"ticks_requested": 960, "ticks_run": 960, "reference_end": end, "native_end": end.copy(),
            "completion_ok": True, "native_fingerprint": "c" * 64, "reference_fingerprint": "c" * 64,
            "first_divergence_tick": -1, "native_lost_install_ticks": 0, "native_uncovered_ticks": 0,
            "native_context_calls": 960, "native_stage_calls": 3840}
    return {
        "format": "openrc-nk3-stage-oracle v1" if kind == "stage_oracle" else "openrc-nk3-trajectory v2",
        "verdict": "pass", "failures": [], "run_valid": True,
        "engine": ENGINE_VERSION, "engine_sha256_before": ENGINE, "engine_sha256_after": ENGINE,
        "checked_run": {"ok": True, "complete": True, "reason": "passed", "process_exit": 0,
                        "counts": {"error": 0}, "missing_required_text": []},
        "build_receipt": {"binary_sha256": BINARY, "mutant": False, "cxxflags_appended": [],
                          "source_sha256": builder.source_digest(), "lock_sha256": builder.sha256_file(builder.locked.LOCK_PATH),
                          "builder_sha256": builder.sha256_file(Path(builder.__file__)),
                          "backend_version": builder.BACKEND_VERSION, "abi_version": builder.ABI_VERSION,
                          "reference_sources_sha256": copy.deepcopy(SOURCES)},
        "binary_sha256_before": BINARY, "binary_sha256_after": BINARY,
        "reference_sources_before": copy.deepcopy(SOURCES), "reference_sources_after": copy.deepcopy(SOURCES),
        "sources": {name.replace("app/", "res://", 1): digest for name, digest in SOURCES.items()},
        "sources_after": {name.replace("app/", "res://", 1): digest for name, digest in SOURCES.items()},
        "harness_sources": {str(path.relative_to(builder.ROOT)): builder.sha256_file(path) for path in
                            [*HERE.glob("*.gd"), HERE / "run.py", HERE / "build.py", builder.ROOT / "app/sim/native_stage.gd",
                             builder.ROOT / "tools/godot/run_checked.py"]},
        "components": components,
        "total": {"compared": compared, "identical": compared, "mismatched": 0},
        "coverage": {name: {"states": 4000, "malformed": 100, "stage_shaped": 4000}
                     for name in ("stage_air", "stage_ground", "stage_hull")},
        "trajectories": {name: copy.deepcopy(case) for name in builder.TRAJECTORY_CASES},
        "fault_paths": {
            name: {"advanced": False,
                   "reference": {"tick": 1200, "fault": reason, "paused": True, "crashed": False},
                   "native": {"tick": 1200, "fault": reason, "paused": True, "crashed": False}}
            for name, reason in {
                "state_nan_velocity": "step rejected: current state is nonfinite, malformed, or has a degenerate quaternion",
                "continuous_nan_wheel": "step rejected: input or auxiliary state is nonfinite or malformed",
                "overflow_velocity": "step rejected: pre-step produced nonfinite or malformed auxiliary state",
                "overflow_rates": "step rejected: pre-step produced nonfinite or malformed auxiliary state",
                "buried_state": "step rejected: joint stage evaluation is nonfinite or malformed",
            }.items()},
        "checkpoint": {"reference": {"restored": True, "resumed": True, "native_after_restore": False},
                       "native": {"restored": True, "resumed": True, "native_after_restore": True},
                       "passes": [{"ticks_reference": 1200, "ticks_native": 1200, "mismatches": 0} for _ in range(2)]},
        "fallback": {"aircraft": "jensen-das-ugly-stik-60", "rejected_configuration": "weather_pending_reset",
                     "refused": True, "reason": "unsupported session capability",
                     "reference_ticks": 960, "ticks": 960, "stage_after_attempt": "_wheel_evaluate", "fingerprint_equal": True},
    }


class PromotionEvidence(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="nk3-verification-")
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        patched = patch.object(builder, "TOOL_ROOT", self.root)
        patched.start()
        self.addCleanup(patched.stop)
        engine = patch.object(builder, "pinned_engine_identity", return_value=(ENGINE_VERSION, ENGINE))
        engine.start()
        self.addCleanup(engine.stop)

    def write(self, data, name="run-2.json"):
        path = self.root / name
        path.write_text(json.dumps(data))
        return path

    def find(self, kind):
        return builder.find_verification(kind, "run-*.json", BINARY, SOURCES)

    def rejected(self, kind, data):
        self.write(data)
        with self.assertRaises(SystemExit):
            self.find(kind)

    @staticmethod
    def retotal(data):
        compared = sum(row["count"] for row in data["components"].values())
        data["total"] = {"compared": compared, "identical": compared, "mismatched": 0}

    def test_propeller_coverage_requires_the_exact_catalog_including_stik_electric(self):
        data = evidence("stage_oracle")
        data["format"] = "openrc-nk3-propeller-oracle v1"
        ids = {"jensen-das-ugly-stik-60", "stik-electric-6s", "turbo-lumber-evolution",
               "moonrunner-x99", "p51d-mustang-120", "f4u-corsair-250", "extra-300-electric",
               "guaro3d-twin-porter", "impulso-xl", "big-gasser-123", "mega-stick",  # Mega Stick: flyable catalog since MGS (1ad7c3089)
               "mega-stick-low-wing", "mega-stick-forward-sweep", "mega-stick-aft-sweep", "mega-stick-glider", "mega-stick-biplane"}  # MGS-16 variants
        data["coverage"] = {"propeller_" + name: {"states": 1000} for name in ids}
        names = ("propeller_velocity", "propeller_thrust_torque", "propeller_loads", "propeller_rotor",
                 "propeller_normal", "propeller_pfactor", "propeller_flow_validity")
        count = len(ids) * 1000
        data["components"] = {name: {"count": count, "identical": count} for name in names}
        # FWU-44a: the electric aircraft also compare the stopped propeller on its three branches.
        stopped = builder.ELECTRIC_IDS | {"stik-electric-6s", "guaro3d-twin-porter", "impulso-xl"}
        for name in stopped:
            data["coverage"]["propeller_" + name].update(
                stopped_drag_stopped=1, stopped_drag_locked=1, stopped_drag_continuation=1)
        data["components"]["propeller_stopped_loads"] = {"count": len(stopped) * 1000, "identical": len(stopped) * 1000}
        self.retotal(data)
        self.assertEqual(builder.verification_error("propeller", data), "")
        for branch in ("stopped_drag_stopped", "stopped_drag_locked", "stopped_drag_continuation"):
            partial = copy.deepcopy(data)
            del partial["coverage"]["propeller_moonrunner-x99"][branch]
            self.assertEqual(builder.verification_error("propeller", partial), "incomplete stopped-propeller coverage")

        for aircraft in ("stik-electric-6s", "guaro3d-twin-porter", "impulso-xl", "big-gasser-123"):
            missing = copy.deepcopy(data)
            missing["coverage"].pop("propeller_" + aircraft)
            self.assertEqual(builder.verification_error("propeller", missing), "incomplete propeller catalog")
        unexpected = copy.deepcopy(data)
        unexpected["coverage"]["propeller_unexpected"] = {"states": 1000}
        self.assertEqual(builder.verification_error("propeller", unexpected), "incomplete propeller catalog")

    def test_wheel_profile_changes_invalidate_the_mirrored_source_identity(self):
        with patch.object(builder, "ROOT", self.root):
            for name in builder.REFERENCE_SOURCES:
                path = self.root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(name.encode("utf-8"))
            before = builder.mirrored_sources()
            wheel = self.root / "app/data/ground/wheel_profiles.json"
            wheel.write_bytes(b"changed wheel registry")
            after = builder.mirrored_sources()
        self.assertEqual({name for name in before if before[name] != after[name]},
                         {"app/data/ground/wheel_profiles.json"})

    def test_completed_runs_qualify_and_pin_the_evidence_bytes(self):
        for kind in ("stage_oracle", "trajectory"):
            with self.subTest(kind=kind):
                path = self.write(evidence(kind))
                selected = self.find(kind)
                self.assertEqual(selected["results_sha256"], builder.sha256_file(path))

    def test_empty_truncated_faulted_or_uncovered_trajectories_never_qualify(self):
        for field, value in (("ticks_run", 0), ("ticks_run", 959), ("ticks_run", "960"),
                             ("ticks_requested", 14400), ("completion_ok", False),
                             ("native_uncovered_ticks", 1), ("native_lost_install_ticks", 1),
                             ("native_stage_calls", 0), ("native_context_calls", 0),
                             ("first_divergence_tick", 42), ("native_fingerprint", "d" * 64)):
            with self.subTest(field=field, value=value):
                data = evidence("trajectory")
                data["trajectories"]["trim"][field] = value
                self.rejected("trajectory", data)
        for field, value in (("fault", "same fault in both"), ("paused", True), ("crashed", True)):
            with self.subTest(end_field=field):
                data = evidence("trajectory")
                for name in ("reference_end", "native_end"):
                    data["trajectories"]["trim"][name][field] = value
                self.rejected("trajectory", data)

    def test_only_declared_crash_cases_can_finish_early_after_the_minimum(self):
        for name in ("takeoff", "lake"):
            data = evidence("trajectory")
            case = data["trajectories"][name]
            case["ticks_requested"] = 14400
            for key in ("reference_end", "native_end"):
                case[key].update(crashed=True, paused=True)
            self.write(data)
            self.find("trajectory")
            for key in ("reference_end", "native_end"):
                case[key]["paused"] = False
            self.rejected("trajectory", data)
            for key in ("reference_end", "native_end"):
                case[key]["paused"] = True
            case["ticks_run"] = 959
            self.rejected("trajectory", data)

    def test_missing_cases_and_historical_trajectory_format_are_rejected(self):
        data = evidence("trajectory")
        del data["trajectories"]["lake"]
        self.rejected("trajectory", data)
        data = evidence("trajectory")
        data["format"] = "openrc-nk3-trajectory v1"
        self.rejected("trajectory", data)

    def test_fault_phases_require_all_cases_and_complete_matching_comparisons(self):
        names = list(evidence("trajectory")["fault_paths"])
        for name in names:
            with self.subTest(missing_case=name):
                data = evidence("trajectory")
                del data["fault_paths"][name]
                self.rejected("trajectory", data)
        for field, value in (("advanced", True), ("advanced", 0)):
            data = evidence("trajectory")
            data["fault_paths"][names[0]][field] = value
            self.rejected("trajectory", data)
        for field, value in (("tick", 1199), ("fault", ""), ("fault", "unexpected failure"),
                             ("paused", False), ("crashed", True)):
            with self.subTest(end_field=field, value=value):
                data = evidence("trajectory")
                for backend in ("reference", "native"):
                    data["fault_paths"][names[0]][backend][field] = value
                self.rejected("trajectory", data)
        data = evidence("trajectory")
        data["fault_paths"][names[0]]["native"]["fault"] += " mismatch"
        self.rejected("trajectory", data)
        for field, value in (("tick", 1200.0), ("paused", 1), ("crashed", 0)):
            with self.subTest(native_type=field):
                data = evidence("trajectory")
                data["fault_paths"][names[0]]["native"][field] = value
                self.rejected("trajectory", data)
        for name in ("fault_path_end", "fault_path_bytes", "fault_path_sizes", "fault_path_modes"):
            with self.subTest(component=name):
                data = evidence("trajectory")
                data["components"][name] = {"count": 4, "identical": 4}
                self.retotal(data)
                self.rejected("trajectory", data)

    def test_checkpoint_phase_requires_restore_and_both_full_matching_passes(self):
        for backend, field in (("reference", "restored"), ("reference", "resumed"),
                               ("native", "restored"), ("native", "resumed"),
                               ("native", "native_after_restore")):
            with self.subTest(backend=backend, field=field):
                data = evidence("trajectory")
                data["checkpoint"][backend][field] = False
                self.rejected("trajectory", data)
        data = evidence("trajectory")
        data["checkpoint"]["native"].update(native_after_restore=False, reinstalled=True)
        self.write(data)
        self.find("trajectory")
        for attempt in range(2):
            for field, value in (("ticks_reference", 1199), ("ticks_native", 0), ("mismatches", 1)):
                with self.subTest(attempt=attempt, field=field):
                    data = evidence("trajectory")
                    data["checkpoint"]["passes"][attempt][field] = value
                    self.rejected("trajectory", data)
        for name in ("checkpoint_tick_floats", "checkpoint_tick_sizes", "checkpoint_tick_modes", "checkpoint_pass_length"):
            with self.subTest(component=name):
                data = evidence("trajectory")
                data["components"][name]["count"] -= 1
                data["components"][name]["identical"] -= 1
                self.retotal(data)
                self.rejected("trajectory", data)

    def test_fallback_phase_requires_refusal_and_full_matching_reference(self):
        for field, value in (("aircraft", "wrong"), ("rejected_configuration", "weather_ready"),
                             ("refused", False), ("reason", ""), ("reason", " "),
                             ("reference_ticks", 959), ("ticks", 959), ("stage_after_attempt", "stage"),
                             ("stage_after_attempt", "evaluate"),
                             ("fingerprint_equal", False)):
            with self.subTest(field=field):
                data = evidence("trajectory")
                data["fallback"][field] = value
                self.rejected("trajectory", data)
        data = evidence("trajectory")
        del data["components"]["fallback_reference_kept"]
        self.retotal(data)
        self.rejected("trajectory", data)

    def test_missing_phase_or_truncated_tick_comparisons_cannot_pass(self):
        for phase, prefix in (("fault_paths", "fault_path_"), ("checkpoint", "checkpoint_"),
                              ("fallback", "fallback_")):
            with self.subTest(phase=phase):
                data = evidence("trajectory")
                del data[phase]
                for component in list(data["components"]):
                    if component.startswith(prefix):
                        del data["components"][component]
                self.retotal(data)
                self.rejected("trajectory", data)
        for name in ("trajectory_tick_floats", "trajectory_tick_sizes", "trajectory_tick_modes",
                     "trajectory_end", "trajectory_fingerprint"):
            with self.subTest(component=name):
                data = evidence("trajectory")
                data["components"][name]["count"] -= 1
                data["components"][name]["identical"] -= 1
                self.retotal(data)
                self.rejected("trajectory", data)

    def test_stage_requests_are_not_actual_coverage(self):
        for count in (0, 3333):
            data = evidence("stage_oracle")
            data["states"] = 12000
            for row in data["coverage"].values():
                row["states"] = count
            self.rejected("stage_oracle", data)
        data = evidence("stage_oracle")
        for row in data["coverage"].values():
            row["malformed"] = 0
        self.rejected("stage_oracle", data)
        data = evidence("stage_oracle")
        del data["components"]["stage_bytes"]
        self.rejected("stage_oracle", data)

    def test_process_errors_and_changed_inputs_cannot_promote_a_pass_label(self):
        for field, value in (("complete", False), ("ok", False), ("reason", "engine_error"),
                             ("process_exit", 1), ("counts", {"error": 1})):
            data = evidence("trajectory")
            data["checked_run"][field] = value
            self.rejected("trajectory", data)
        for field, value in (("binary_sha256_before", "d" * 64), ("binary_sha256_after", "d" * 64),
                             ("sources_after", {}), ("sources", {}), ("harness_sources", {}),
                             ("reference_sources_before", {}), ("reference_sources_after", {}),
                             ("run_valid", False), ("engine", "different engine"),
                             ("engine_sha256_before", "d" * 64), ("engine_sha256_after", "d" * 64)):
            data = evidence("trajectory")
            data[field] = value
            self.rejected("trajectory", data)
        data = evidence("trajectory")
        data["harness_sources"]["research/native-kernel/glow_oracle.gd"] = "stale"
        self.rejected("trajectory", data)
        data = evidence("trajectory")
        data["sources"]["res://physics/math3d.gd"] = "stale"
        data["sources_after"] = copy.deepcopy(data["sources"])
        self.rejected("trajectory", data)

    def test_release_and_negative_control_require_current_build_identities(self):
        for field in ("source_sha256", "lock_sha256", "builder_sha256", "backend_version", "abi_version",
                      "reference_sources_sha256"):
            data = evidence("stage_oracle")
            data["build_receipt"][field] = "stale"
            self.rejected("stage_oracle", data)
        mutant_path = self.root / "lib/libopenrc_native_kernel_mutant.so"
        mutant_path.parent.mkdir()
        mutant_path.write_bytes(b"intentional mutation")
        mutant_sha = builder.sha256_file(mutant_path)
        data = evidence("stage_oracle")
        data["build_receipt"].update(binary_sha256=mutant_sha, mutant=True, cxxflags_appended=["-DNK_MUTATION=1"])
        data["binary_sha256_before"] = data["binary_sha256_after"] = mutant_sha
        data["checked_run"].update(ok=False, reason="process_exit", process_exit=1)
        data["verdict"] = "fail"
        data["components"]["stage_bytes"]["identical"] -= 1
        data["total"]["identical"] -= 1
        data["total"]["mismatched"] = 1
        self.write(data, "run-1_mutant.json")
        self.assertEqual(self.find("negative_control")["verdict"], "fail")
        for change in (lambda row: row["checked_run"].update(complete=False),
                       lambda row: row["checked_run"].update(counts={"error": 1}),
                       lambda row: row["checked_run"].update(missing_required_text=["missing"]),
                       lambda row: row["build_receipt"].update(source_sha256="stale"),
                       lambda row: row["build_receipt"].update(mutant=False),
                       lambda row: row["build_receipt"].update(cxxflags_appended=[]),
                       lambda row: row["reference_sources_after"].clear(),
                       lambda row: row["components"]["stage_bytes"].update(identical=12000)):
            invalid = copy.deepcopy(data)
            change(invalid)
            self.write(invalid, "run-1_mutant.json")
            with self.assertRaises(SystemExit):
                self.find("negative_control")

    def test_malformed_newer_reports_do_not_hide_older_valid_evidence(self):
        self.write(evidence("trajectory"), "run-1.json")
        for invalid in (None, [], {}, {"build_receipt": None}, {"trajectories": None}):
            self.write(invalid)
            self.assertEqual(self.find("trajectory")["results"], "run-1.json")
        self.root.joinpath("run-2.json").write_text("{")
        self.assertEqual(self.find("trajectory")["results"], "run-1.json")


class CheckedRunner(unittest.TestCase):
    def test_custom_engine_child_refuses_loader_injection_and_clears_sanitizer_options(self):
        receipt = {"engine": {"research_engine": {"scope": "source-editor-local-custom-engine-research-v1"}}}
        with patch.dict(os.environ, {"DYLD_INSERT_LIBRARIES": "/tmp/injected"}, clear=True):
            self.assertIsNone(runner.research_child_environment({"engine": {}}))
            with self.assertRaisesRegex(ValueError, "without DYLD"):
                runner.research_child_environment(receipt)
        with patch.dict(os.environ, {"ASAN_OPTIONS": "bad", "HOME": "/fixture"}, clear=True):
            child = runner.research_child_environment(receipt)
            self.assertEqual(child["HOME"], "/fixture")
            self.assertNotIn("ASAN_OPTIONS", child)

    def test_options_cannot_override_artifact_identity_or_repeat_a_setting(self):
        runner.validate_options("trajectory.gd", ["ticks=960", "skip-timing=true"])
        for options in (["extension=other.gdextension"], ["output=other.json"], ["states=0"],
                        ["ticks=960", "ticks=0"], ["ticks"], ["ticks="]):
            with self.subTest(options=options), self.assertRaises(ValueError):
                runner.validate_options("trajectory.gd", options)

    def test_mutant_must_fail_cleanly_and_completely(self):
        report = evidence("trajectory")["checked_run"]
        self.assertTrue(runner.checked_run_matches(report, False))
        self.assertFalse(runner.checked_run_matches(report, True))
        report.update(ok=False, reason="process_exit", process_exit=1)
        self.assertTrue(runner.checked_run_matches(report, True))
        for field, value in (("complete", False), ("counts", {"error": 1}),
                             ("missing_required_text", ["NK3_ORACLE verdict=fail"]),
                             ("reason", "timeout"), ("process_exit", 139)):
            candidate = copy.deepcopy(report)
            candidate[field] = value
            self.assertFalse(runner.checked_run_matches(candidate, True))

    def test_binary_is_resolved_from_the_actual_descriptor(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "test.gdextension"
            path.write_text('[libraries]\nlinux.x86_64 = "lib/actual.so"\n')
            self.assertEqual(runner.selected_binary(path), path.parent / "lib/actual.so")
            path.write_text('[libraries]\nlinux.x86_64 = "res://native/kernel/actual.so"\n')
            self.assertEqual(runner.selected_binary(path), builder.ROOT / "app/native/kernel/actual.so")


class ManualLoadingInstallation(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="nk3-manual-loading-")
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.app = self.root / "app"
        self.app.mkdir()
        self.destination = self.app / "native/kernel"
        self.registry = self.app / ".godot/extension_list.cfg"
        self.own_entry = b"res://native/kernel/openrc_native_kernel.gdextension"

    def prepare(self):
        builder.prepare_manual_loading(self.app, self.destination)

    def test_fresh_install_excludes_descriptor_before_import(self):
        self.prepare()
        self.assertTrue((self.destination / ".gdignore").is_file())
        self.assertFalse(self.registry.exists())
        self.prepare()  # repeated installs are harmless

    def test_migration_removes_only_our_entries_and_preserves_other_bytes_and_mode(self):
        self.registry.parent.mkdir()
        other = b"res://native/ground_vehicle/ground.gdextension\r\n"
        remainder = b"res://another.gdextension\n"
        self.registry.write_bytes(other + self.own_entry + b"\r\n" + remainder + self.own_entry)
        self.registry.chmod(0o640)
        self.prepare()
        self.assertEqual(self.registry.read_bytes(), other + remainder)
        self.assertEqual(self.registry.stat().st_mode & 0o777, 0o640)
        self.assertTrue((self.destination / ".gdignore").is_file())
        self.prepare()
        self.assertEqual(self.registry.read_bytes(), other + remainder)

    def test_unrelated_registry_is_not_rewritten(self):
        self.registry.parent.mkdir()
        content = b"res://native/kernel/another.gdextension\n"
        self.registry.write_bytes(content)
        inode = self.registry.stat().st_ino
        self.prepare()
        self.assertEqual(self.registry.read_bytes(), content)
        self.assertEqual(self.registry.stat().st_ino, inode)

    def test_failed_atomic_replace_leaves_old_registry_intact(self):
        self.registry.parent.mkdir()
        original = self.own_entry + b"\nres://other.gdextension\n"
        self.registry.write_bytes(original)
        with patch.object(builder.os, "replace", side_effect=OSError("failed")):
            with self.assertRaises(OSError):
                self.prepare()
        self.assertEqual(self.registry.read_bytes(), original)
        self.assertEqual(list(self.registry.parent.glob(".nk3-extension-list-*")), [])

    def test_relocated_cache_without_our_entry_is_read_but_never_written(self):
        external = self.root / "relocated-cache"
        external.mkdir()
        content = b"res://native/ground_vehicle/openrc_ground_vehicle.gdextension\n"
        (external / "extension_list.cfg").write_bytes(content)
        try:
            (self.app / ".godot").symlink_to(external, target_is_directory=True)
        except OSError as error:
            self.skipTest(f"directory links unavailable: {error}")
        self.prepare()
        self.assertEqual((external / "extension_list.cfg").read_bytes(), content)
        (external / "extension_list.cfg").write_bytes(content + self.own_entry + b"\n")
        with self.assertRaises(SystemExit):
            self.prepare()  # removing our entry would write outside the app

    def test_refuses_external_destination_and_symlinked_registry(self):
        with self.assertRaises(SystemExit):
            builder.prepare_manual_loading(self.app, self.root / "outside")
        outside = self.root / "external-list"
        outside.write_bytes(self.own_entry + b"\n")
        self.registry.parent.mkdir()
        self.registry.symlink_to(outside)
        with self.assertRaises(SystemExit):
            self.prepare()
        self.assertEqual(outside.read_bytes(), self.own_entry + b"\n")

    def test_refuses_symlinked_native_directory_and_import_marker(self):
        self.destination.parent.mkdir()
        alternate = self.app / "other"
        alternate.mkdir()
        self.destination.symlink_to(alternate, target_is_directory=True)
        with self.assertRaises(SystemExit):
            self.prepare()
        self.assertFalse((alternate / ".gdignore").exists())
        self.destination.unlink()
        self.destination.mkdir()
        marker_target = self.root / "marker-target"
        marker_target.write_text("unchanged")
        (self.destination / ".gdignore").symlink_to(marker_target)
        with self.assertRaises(SystemExit):
            self.prepare()
        self.assertEqual(marker_target.read_text(), "unchanged")

    def test_refuses_symlinked_cache_directory(self):
        alternate = self.app / "other-cache"
        alternate.mkdir()
        alternate_registry = alternate / "extension_list.cfg"
        alternate_registry.write_bytes(self.own_entry + b"\n")
        (self.app / ".godot").symlink_to(alternate, target_is_directory=True)
        with self.assertRaises(SystemExit):
            self.prepare()
        self.assertEqual(alternate_registry.read_bytes(), self.own_entry + b"\n")


KERNEL = builder.locked.SOURCES / "nk_kernel.cpp"
# Command lines as SCons emits them with godot-cpp 10.0.0-stable flags (tools/common_compiler_flags.py, linux.py,
# windows.py) followed by the builders' appended policy; the kernel translation units share the pinned compile policy.
LINUX_COMPILE = ("g++ -o lib/obj/nk_kernel.cpp.linux.template_release.x86_64.os -c -std=c++17 -fno-exceptions "
                 "-fno-fast-math -ffp-contract=off -fexceptions --param=inline-unit-growth=1000 -std=c++17 -fPIC -Wwrite-strings "
                 "-m64 -march=x86-64 "
                 "-fvisibility=hidden -O3 -fPIC -DLINUX_ENABLED -DUNIX_ENABLED -DTHREADS_ENABLED -DNDEBUG "
                 "-DGDEXTENSION -I/t/godot-cpp/include -I/t/godot-cpp/gen/include -I/t/src " + KERNEL.as_posix())
LINUX_LINK = ("g++ -o lib/libopenrc_native_kernel.so -Wl,-R,'$ORIGIN' -m64 -march=x86-64 -static-libgcc "
              "-static-libstdc++ -fvisibility=hidden -s -shared lib/obj/nk_kernel.cpp.linux.template_release.x86_64.os "
              "/t/godot-cpp/bin/libgodot-cpp.linux.template_release.x86_64.a")
WINDOWS_COMPILE = ("g++ -o lib\\obj\\nk_kernel.cpp.windows.template_release.x86_64.o -c -std=c++17 -fno-exceptions "
                   "-fno-fast-math -ffp-contract=off -fexceptions --param=inline-unit-growth=1000 -std=c++17 -fno-builtin-sin "
                   "-fno-builtin-cos "
                   "-DNK_ENGINE_LERP_SOURCE_ORDER=1 -DNK_ENGINE_SQRT_SSE2=1 -Wwrite-strings -fvisibility=hidden -O3 "
                   '-DWINDOWS_ENABLED -DTHREADS_ENABLED -DNDEBUG -DGDEXTENSION "-ID:\\Open RC\\godot-cpp\\include" '
                   "-ID:\\t\\godot-cpp\\gen\\include -ID:\\t\\src D:\\t\\src\\nk_kernel.cpp")
# Layout of the observed MinGW link (2026-12-02 build of 7b41062c2): -o after -shared, then an import library.
WINDOWS_LINK = ("g++ -Wl,--no-undefined -static -static-libgcc -static-libstdc++ -fvisibility=hidden -s -static-libgcc "
                '-static-libstdc++ -shared -o "lib\\openrc_native_kernel.dll" lib\\obj\\nk_kernel.cpp.windows.template_release.x86_64.o  '
                "D:\\t\\godot-cpp\\bin\\libgodot-cpp.windows.template_release.x86_64.a -Wl,--out-implib,lib\\libopenrc_native_kernel.a")
TARGET = {"target_march": "x86-64", "target_mtune": "generic"}


class Reached(Exception):
    """The installer passed every receipt check before the oracle evidence."""


class EffectiveBuildFlags(unittest.TestCase):
    """NK-13: effective Linux/Windows compile and link options are pinned by the lock and receipts."""

    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix="nk13-flags-")
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.lock = builder.locked.load_lock()

    @staticmethod
    def kernel_rows(command):
        return [{"directory": str(KERNEL.parent), "file": unit.name,
                 "command": command.replace(KERNEL.name, unit.name)}
                for unit in sorted(KERNEL.parent.glob("*.cpp"))]

    def observed(self, compile_command, link_command, is_windows=False):
        database = self.root / "compile_commands.json"
        database.write_text(json.dumps([
            {"directory": str(self.root), "file": str(self.root / "godot-cpp/src/variant/variant.cpp"),
             "command": "g++ -O0 -c variant.cpp"},  # bindings are scanned for refusals but not compared
            *self.kernel_rows(compile_command)]))
        commands = builder.kernel_compile_commands(database, windows=is_windows)
        library = self.root / ("openrc_native_kernel.dll" if is_windows else "libopenrc_native_kernel.so")
        library.write_bytes(b"library")
        log = self.root / "build.log"
        log.write_text("scons: Building targets ...\n" + compile_command + "\n" + link_command + "\n")
        link = builder.link_command(log, library, self.root / "link-command.json", windows=is_windows)
        with patch.object(builder, "target_defaults", return_value=dict(TARGET)):
            return builder.observed_effective_flags(commands, link)

    def check(self, observed, platform="linux", allow_unpinned=False):
        with contextlib.redirect_stdout(io.StringIO()) as output:
            builder.check_effective_flags(observed, platform, self.lock, "test", allow_unpinned=allow_unpinned)
        return output.getvalue()

    def test_denylist_equals_the_macos_builders(self):
        tree = ast.parse((HERE / "build_macos.py").read_text(encoding="utf-8"))
        macos = [ast.literal_eval(node.value) for node in tree.body if isinstance(node, ast.Assign)
                 and any(getattr(target, "id", "") == "UNSAFE_FLAGS" for target in node.targets)]
        self.assertEqual(macos, [builder.UNSAFE_MATH_FLAGS])

    def test_lock_declares_every_key_and_the_godot_cpp_release_values(self):
        for platform in ("linux", "windows"):
            expected = self.lock["effective_flags"][platform]
            self.assertEqual(tuple(expected), builder.EFFECTIVE_FLAG_KEYS)
            self.assertEqual((expected["optimization"], expected["lto_compile"], expected["lto_link"],
                              expected["visibility"], expected["rtti"], expected["exceptions"], expected["std"]),
                             ("-O3", "unset", "unset", "-fvisibility=hidden", "unset", "-fexceptions", "-std=c++17"))
            self.assertEqual(expected["unsafe_math"], [])
            self.assertEqual(expected["inlining"], self.lock["linux"]["inlining_flags"])
        self.assertEqual(self.lock["linux"]["inlining_flags"], ["--param=inline-unit-growth=1000"])
        self.assertEqual(self.lock["effective_flags"]["linux"]["march"], "-march=x86-64")
        self.assertEqual(self.lock["effective_flags"]["windows"]["march"], "unset")

    def test_actual_linux_and_windows_commands_match_the_lock(self):
        linux = self.observed(LINUX_COMPILE, LINUX_LINK)
        self.assertEqual(linux["floating_point"], ["-fno-fast-math", "-ffp-contract=off"])
        self.assertNotIn("UNPINNED", self.check(linux))
        windows_flags = self.observed(WINDOWS_COMPILE, WINDOWS_LINK, is_windows=True)
        self.assertEqual(windows_flags["march"], "unset")
        self.assertNotIn("UNPINNED", self.check(windows_flags, "windows"))
        with self.assertRaises(SystemExit):
            self.check(dict(windows_flags, target_march="x86-64-v3"), "windows")
        with self.assertRaises(SystemExit):
            self.check(windows_flags, "linux")  # -march and floating-point options differ by platform

    def test_mismatched_optimization_march_lto_rtti_and_contraction_fail_the_build(self):
        for name, compile_command, link_command in (
                ("optimization", LINUX_COMPILE.replace(" -O3 ", " -O3 -O2 "), LINUX_LINK),
                ("march", LINUX_COMPILE.replace("-march=x86-64", "-march=x86-64 -march=native"), LINUX_LINK),
                ("mtune", LINUX_COMPILE.replace(" -O3 ", " -O3 -mtune=native "), LINUX_LINK),
                ("lto", LINUX_COMPILE.replace(" -O3 ", " -O3 -flto=auto "), LINUX_LINK.replace(" -s ", " -s -flto ")),
                ("lto link only", LINUX_COMPILE, LINUX_LINK.replace(" -s ", " -s -flto ")),
                ("rtti", LINUX_COMPILE.replace(" -O3 ", " -O3 -fno-rtti "), LINUX_LINK),
                ("visibility", LINUX_COMPILE.replace(" -O3 ", " -O3 -fvisibility=default "), LINUX_LINK),
                ("exceptions", LINUX_COMPILE.replace(" -fPIC -W", " -fno-exceptions -fPIC -W"), LINUX_LINK),
                ("contraction", LINUX_COMPILE.replace(" -O3 ", " -O3 -ffp-contract=fast "), LINUX_LINK),
                ("inlining pin missing", LINUX_COMPILE.replace(" --param=inline-unit-growth=1000", ""), LINUX_LINK),
                ("inlining pin overridden", LINUX_COMPILE.replace(" -O3 ", " -O3 --param=inline-unit-growth=40 "),
                 LINUX_LINK),
                ("inliner option added", LINUX_COMPILE.replace(" -O3 ", " -O3 -fno-inline-functions "), LINUX_LINK)):
            with self.subTest(name), self.assertRaises(SystemExit):
                self.check(self.observed(compile_command, link_command))

    def test_denylisted_option_fails_even_if_the_lock_were_to_allow_it(self):
        args = builder.split_command(LINUX_COMPILE.replace(" -O3 ", " -O3 -ffast-math "))
        observed = builder.effective_flags(args, builder.split_command(LINUX_LINK), TARGET)
        self.lock["effective_flags"]["linux"]["unsafe_math"] = ["-ffast-math"]
        self.lock["effective_flags"]["linux"]["floating_point"] = None
        with self.assertRaises(SystemExit):
            self.check(observed, allow_unpinned=True)

    def test_refused_options_fail_in_any_compiled_unit_and_the_link(self):
        options = [*sorted(builder.UNSAFE_MATH_FLAGS), "-fsingle-precision-constant", "-fcx-limited-range",
                   "-fcx-fortran-rules", "-mrecip", "-mrecip=all", "-mdaz-ftz", "-mfpmath=387", "-mfpmath=sse+387",
                   "-mfpmath=both", "-mno-sse", "-mno-sse2", "-mpc32", "-mpc64", "@/t/extra-options.rsp",
                   "-include /t/forced.h", "-include/t/forced.h", "-imacros /t/macros.h", "-specs=/t/custom.specs",
                   "-specs /t/custom.specs", "-fplugin=/t/plugin.so", "-fplugin-arg-plugin-key=1"]
        for option in options:
            for place in ("kernel", "bindings", "link"):
                compile_command = LINUX_COMPILE.replace(" -O3 ", f" -O3 {option} ") if place == "kernel" else LINUX_COMPILE
                link_command = LINUX_LINK.replace(" -s ", f" -s {option} ") if place == "link" else LINUX_LINK
                bindings = f"g++ -O3 {option} -c variant.cpp" if place == "bindings" else "g++ -O3 -c variant.cpp"
                database = self.root / "compile_commands.json"
                database.write_text(json.dumps([
                    {"directory": str(self.root), "file": "godot-cpp/src/variant/variant.cpp", "command": bindings},
                    *self.kernel_rows(LINUX_COMPILE)]))
                if place == "kernel":
                    entries = json.loads(database.read_text())
                    next(row for row in entries if row["file"] == KERNEL.name)["command"] = compile_command
                    database.write_text(json.dumps(entries))
                library = self.root / "libopenrc_native_kernel.so"
                library.write_bytes(b"library")
                log = self.root / "build.log"
                log.write_text(link_command + "\n")
                with self.subTest(option=option, place=place), self.assertRaises(SystemExit) as refused:
                    builder.kernel_compile_commands(database)
                    builder.link_command(log, library, self.root / "link-command.json")
                expected = {"kernel": KERNEL.name, "bindings": "variant.cpp", "link": "the link of"}[place]
                self.assertIn(expected, str(refused.exception))
        # The ordinary commands, including -I include paths and -Wl options, are not refused.
        self.assertEqual(builder.refused_options(builder.split_command(LINUX_COMPILE)), [])
        self.assertEqual(builder.refused_options(builder.split_command(LINUX_LINK)), [])
        self.assertEqual(builder.refused_options(builder.split_command(WINDOWS_COMPILE, True)), [])
        self.assertEqual(builder.refused_options(builder.split_command(WINDOWS_LINK, True)), [])

    def test_receipt_commands_hide_local_paths_but_checks_use_the_real_ones(self):
        posix = builder.split_command(
            "g++ -o /w/repo/tmp/nk/build/linux/lib/libx.so -I/w/repo/tmp/nk/godot-cpp/include "
            "-I/w/repo/research/native-kernel/src /w/repo/research/native-kernel/src/nk_kernel.cpp "
            "-Wl,-R,'$ORIGIN' /w/repo2/other.a /w/repo")
        anchors = [("<build>", "/w/repo/tmp/nk/build/linux"), ("<tool-root>", "/w/repo/tmp/nk"), ("<repo>", "/w/repo")]
        self.assertEqual(builder.portable_command(posix, anchors), [
            "g++", "-o", "<build>/lib/libx.so", "-I<tool-root>/godot-cpp/include",
            "-I<repo>/research/native-kernel/src", "<repo>/research/native-kernel/src/nk_kernel.cpp",
            "-Wl,-R,$ORIGIN", "/w/repo2/other.a", "<repo>"])  # a sibling directory is not an anchor
        windows_args = builder.split_command(
            'g++ -o lib\\obj\\nk.o "-ID:\\Open RC\\nk\\godot-cpp\\include" -Id:/open-rc/nk/gen '
            "-ID:\\OpenRC\\nk-dev\\research\\native-kernel\\src D:\\OpenRC\\nk-dev\\research\\native-kernel\\src\\nk.cpp",
            True)
        anchors = [("<tool-root>", "D:\\Open RC\\nk"), ("<tool-root>", "D:\\open-rc\\nk"), ("<repo>", "D:\\OpenRC\\nk-dev")]
        self.assertEqual(builder.portable_command(windows_args, anchors, windows=True), [
            "g++", "-o", "lib\\obj\\nk.o", "-I<tool-root>\\godot-cpp\\include", "-I<tool-root>/gen",
            "-I<repo>\\research\\native-kernel\\src", "<repo>\\research\\native-kernel\\src\\nk.cpp"])
        self.assertEqual({placeholder for placeholder, _ in builder.path_anchors(build=HERE, tool_root=HERE, repo=HERE)},
                         {"<build>", "<tool-root>", "<repo>"})

    def test_build_prints_a_null_lock_value_and_install_refuses_it(self):
        observed = self.observed(LINUX_COMPILE, LINUX_LINK)
        self.lock["effective_flags"]["linux"]["target_mtune"] = None
        printed = self.check(observed, allow_unpinned=True)
        self.assertIn('NK-13 UNPINNED effective_flags.linux.target_mtune = "generic"', printed)
        with self.assertRaises(SystemExit) as refused:
            self.check(observed)
        self.assertIn("unpinned", str(refused.exception))
        self.linux_tool_root(observed)
        with patch.object(builder.locked, "load_lock", return_value=self.lock), \
                self.assertRaises(SystemExit) as refused:
            self.install_linux()
        self.assertIn("unpinned", str(refused.exception))

    def test_missing_kernel_unit_repeated_link_and_stale_link_record_are_refused(self):
        database = self.root / "compile_commands.json"
        database.write_text(json.dumps([{"directory": str(self.root), "file": "other.cpp", "command": "g++ -c other.cpp"}]))
        with self.assertRaises(SystemExit):
            builder.kernel_compile_commands(database)
        library = self.root / "libopenrc_native_kernel.so"
        library.write_bytes(b"first")
        log, record = self.root / "build.log", self.root / "link-command.json"
        log.write_text(LINUX_LINK + "\n" + LINUX_LINK + "\n")
        with self.assertRaises(SystemExit):
            builder.link_command(log, library, record)
        log.write_text(LINUX_LINK + "\n")
        self.assertEqual(builder.link_command(log, library, record), builder.split_command(LINUX_LINK))
        log.write_text("scons: `.' is up to date.\n")  # SCons did not relink these exact bytes
        self.assertEqual(builder.link_command(log, library, record), builder.split_command(LINUX_LINK))
        library.write_bytes(b"different bytes")
        with self.assertRaises(SystemExit):
            builder.link_command(log, library, record)

    def linux_tool_root(self, effective):
        library = self.root / f"lib/lib{builder.NAME}.so"
        library.parent.mkdir(parents=True, exist_ok=True)
        library.write_bytes(b"library")
        receipt = {"mutant": False, "binary_sha256": builder.sha256_file(library),
                   "source_sha256": builder.source_digest(), "reference_sources_sha256": copy.deepcopy(SOURCES),
                   "builder_sha256": builder.sha256_file(Path(builder.__file__)),
                   "lock_sha256": builder.sha256_file(builder.locked.LOCK_PATH),
                   "backend_version": builder.BACKEND_VERSION, "abi_version": builder.ABI_VERSION}
        if effective is not None:
            receipt["effective_flags"] = effective
        (self.root / "build-receipt.json").write_text(json.dumps(receipt))

    def install_linux(self):
        with patch.object(builder, "TOOL_ROOT", self.root), \
                patch.object(builder, "mirrored_sources", return_value=copy.deepcopy(SOURCES)), \
                patch.object(builder, "find_verification", side_effect=Reached), \
                contextlib.redirect_stdout(io.StringIO()):
            builder.install_app()

    def test_install_app_refuses_missing_or_mismatched_effective_flags(self):
        matching = self.observed(LINUX_COMPILE, LINUX_LINK)
        self.linux_tool_root(matching)
        with self.assertRaises(Reached):
            self.install_linux()
        variants = {"missing": None, "optimization": dict(matching, optimization="-O2"),
                    "march": dict(matching, march="-march=native"),
                    "lto": dict(matching, lto_compile="-flto", lto_link="-flto"),
                    "denylisted": dict(matching, unsafe_math=["-ffast-math"]),
                    "incomplete": {key: value for key, value in matching.items() if key != "rtti"}}
        for name, effective in variants.items():
            with self.subTest(name):
                self.linux_tool_root(effective)
                with self.assertRaises(SystemExit) as refused:
                    self.install_linux()
                self.assertIn("effective", str(refused.exception))

    def test_windows_install_app_checks_the_windows_lock(self):
        matching = self.observed(WINDOWS_COMPILE, WINDOWS_LINK, is_windows=True)
        nk = windows.nk
        library = self.root / f"lib/{nk.NAME}.dll"
        library.parent.mkdir(parents=True, exist_ok=True)
        library.write_bytes(b"dll")
        lock = nk.locked.load_lock()
        flags = [*lock["linux"]["floating_point_flags"], *lock["linux"]["exception_flags"],
                 *lock["linux"]["inlining_flags"], *nk.EXTRA_FLAGS, *windows.WINDOWS_FLAGS]
        for name, effective in (("matching", matching), ("missing", None),
                                ("linux march", dict(matching, march="-march=x86-64")),
                                ("denylisted", dict(matching, unsafe_math=["-Ofast"]))):
            receipt = {"mutant": False, "platform": "windows", "cxxflags_appended": flags,
                       "binary_sha256": nk.sha256_file(library), "source_sha256": nk.source_digest(),
                       "reference_sources_sha256": copy.deepcopy(SOURCES),
                       "builder_sha256": nk.sha256_file(Path(windows.__file__)),
                       "lock_sha256": nk.sha256_file(nk.locked.LOCK_PATH),
                       "backend_version": nk.BACKEND_VERSION, "abi_version": nk.ABI_VERSION}
            if effective is not None:
                receipt["effective_flags"] = effective
            (self.root / "build-receipt.json").write_text(json.dumps(receipt))
            with self.subTest(name), patch.object(nk, "mirrored_sources", return_value=copy.deepcopy(SOURCES)), \
                    patch.object(windows, "find_verification", side_effect=Reached), \
                    contextlib.redirect_stdout(io.StringIO()):
                with self.assertRaises(Reached if name == "matching" else SystemExit):
                    windows.install_app(self.root)


if __name__ == "__main__":
    unittest.main()
