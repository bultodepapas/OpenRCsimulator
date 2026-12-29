from __future__ import annotations
import hashlib
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest import mock
from types import SimpleNamespace

import catalog
from analysis import compare, report, rotor_receipt_valid, validate_stream
from godtest import parser, plan
from runner import environment, write_json
import runner


def artifacts(directory: Path, *, rendered=True, complete=True, aircraft=catalog.STIK):
    directory.mkdir(parents=True)
    manifest = catalog.scenario("startup", {"headless": not rendered, "aircraft": aircraft})
    write_json(directory / "manifest.requested.json", manifest)
    manifest["output_dir"] = str(directory)
    write_json(directory / "manifest.resolved.json", manifest)
    rows = [dict(type="header", format="openrc-frame-stream v1"),
            dict(type="chunk", sequence=0, start_frame=0, frames=2, wall_usec=[16000, 17000], end_usec=[1016000, 1033000], engine_delta_s=[.016, .017],
                 metrics={"phase_index": [0, 0], "render_frames_drawn": [1, 2] if rendered else [0, 0],
                          "render_interval_draws": [1, 1] if rendered else [0, 0], "render_window_drawable": [int(rendered)] * 2}),
            dict(type="trailer", complete=complete, frames=2, chunks=1)]
    raw = b"".join((json.dumps(item) + "\n").encode() for item in rows)
    (directory / "frametimes.json.frames.jsonl").write_bytes(raw)
    frames = dict(format="openrc-godtest-frames-v1", completion_kind="scenario_event", complete=complete, frames=2,
                  stream=dict(file="frametimes.json.frames.jsonl", frames=2, chunks=1, complete=complete, bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest()))
    write_json(directory / "frametimes.json", frames)
    diagnostic = {key: "matched" for key in ("cpu_model", "adapter_name", "adapter_vendor", "adapter_api_version", "os_name", "os_version", "rendering_method", "rendering_driver", "vsync_mode", "max_fps", "reconstruction_at_start")}
    phase = dict(name="startup", id="0-0-startup", index=0, cycle=0, requested=True, status="complete", reason="", start_usec=1000000, end_usec=1033000, start_tick=-1, end_tick=-1, wall_seconds=.033, sim_seconds=0, frames=2, rendered=rendered, frame_ms=dict(p50=16, p95=17, p99=17, max=17))
    runtime = dict(format="openrc-godtest-runtime-v1", complete=complete, execution="completed", data="complete" if complete else "partial", coverage="complete", flight="not_run", phases=[phase], metrics=dict(rendered=rendered, requested_resolution_match=True), identity=dict(actual_resolution=[1920, 1080], viewport_size=[1920, 1080], selection={}, backend={}, scenery_sha256="same", field={}, diagnostics=diagnostic,
                                flight_aircraft={key: manifest["aircraft"] for key in ("requested", "flight", "model")}))
    write_json(directory / "runtime.json", runtime)
    write_json(directory / "execution.json", dict(state="runtime_finished", failure="", source_changed=False, changed_frozen_files=[],
        log=dict(counts=dict(error=0, warning=0), missing_required_text=[]), shutdown=dict(stopped=True, forced=False, launcher_exit_code=0),
        engine_command_verified=True, engine_files_changed=[], engine_files={"godot": "a" * 64}, rendering_requested={}))
    return frames


def replace_stream(directory, frames, walls, phases, split=512):
    """Build real framed inputs with matching receipts for reducer boundary tests."""
    ends, end = [], 1_000_000
    for wall in walls:
        end += wall
        ends.append(end)
    rows = [dict(type="header", format="openrc-frame-stream v1")]
    for start in range(0, len(walls), split):
        stop = min(start + split, len(walls))
        metrics = {} if phases is None else {"phase_index": phases[start:stop],
                    "render_frames_drawn": list(range(start + 1, stop + 1)),
                    "render_interval_draws": [1] * (stop - start), "render_window_drawable": [1] * (stop - start)}
        rows.append(dict(type="chunk", sequence=len(rows)-1, start_frame=start, frames=stop-start,
                         wall_usec=walls[start:stop], end_usec=ends[start:stop],
                         engine_delta_s=[w/1_000_000 for w in walls[start:stop]], metrics=metrics))
    chunks = len(rows)-1
    rows.append(dict(type="trailer", complete=True, frames=len(walls), chunks=chunks))
    raw = b"".join((json.dumps(row) + "\n").encode() for row in rows)
    (directory / frames["stream"]["file"]).write_bytes(raw)
    frames["frames"] = len(walls)
    frames["stream"].update(frames=len(walls), chunks=chunks, bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest())
    write_json(directory / "frametimes.json", frames)


class ManifestTests(unittest.TestCase):
    def test_graphics_standard_measures_four_complete_routes(self):
        cases = plan(parser().parse_args(["graphics-standard"]))
        self.assertEqual([c["aircraft"] for c in cases], [catalog.STIK, catalog.JET, catalog.DRONE, catalog.AIRSHIP])
        for case in cases:
            catalog.validate(case)
            self.assertEqual((case["seed"], case["window_mode"], case["resolution"]), (1253, "borderless", [1920, 1080]))
            self.assertEqual((case["max_fps"], case["vsync_mode"], case["render_scale"]), (0, "disabled", 100))
            self.assertEqual(case["phases"][-2:], ["home", "shutdown"])
            self.assertTrue(case["monitor_hardware"] and case["watch_frames"])
        for case in cases[:2]:
            self.assertTrue(case["require_native"])
            self.assertIn("runway_circuit", case["phases"])
        self.assertEqual([c["sample_s"] for c in cases[2:]], [8, 8])
        with self.assertRaises(ValueError):
            plan(parser().parse_args(["graphics-standard", "--phase", "recover"]))

    def test_rc_circuit_is_explicit_wherever_native_physics_is_required(self):
        # NK-15: a Home flight has the circuit by default; a workload states which flight it measures.
        cases = plan(parser().parse_args(["performance-tour"])) + plan(parser().parse_args(["graphics-standard"]))[:2]
        cases += plan(parser().parse_args(["campaign", "smoke", "--cadence-pair", "30"]))
        for case in cases:
            self.assertTrue(case["require_native"])
            self.assertEqual(case["rc_track"], "off")
        circuit = plan(parser().parse_args(["run", "club-circuit"]))[0]
        self.assertEqual((circuit["rc_track"], circuit.get("require_native")), ("on", None))
        self.assertIn("runway_circuit", circuit["phases"])
        self.assertNotIn("rc_track", catalog.scenario("smoke"))
        self.assertEqual(plan(parser().parse_args(["run", "drone-hover", "--rc-track", "off"]))[0]["rc_track"], "off")
        with_circuit = catalog.scenario("runway-menus", {"rc_track": "on"})
        self.assertEqual((with_circuit["rc_track"], with_circuit["require_native"]), ("on", True))
        for name, options in (("bisonte-drive", {"rc_track": "off"}), ("blimp-cruise", {"rc_track": "on"}),
                              ("green-paradise", {"rc_track": "on"}), ("smoke", {"rc_track": True})):
            with self.subTest(name=name, options=options), self.assertRaisesRegex(ValueError, "circuit|rc_track"):
                catalog.scenario(name, options)

    def test_stock_paint_requires_a_supported_vehicle_and_loaded_model(self):
        case = plan(parser().parse_args(["run", "big-gasser-pass", "--paint", "diamond_gp123"]))[0]
        self.assertEqual(case["paint"], "diamond_gp123")
        isolated = plan(parser().parse_args(["run", "big-gasser-pass", "--paint", "diamond_gp123",
                                             "--entry", "isolated", "--phase", "recover"]))[0]
        self.assertEqual(isolated["phases"], ["recover"])
        for scenario, paint in (("startup", "diamond_gp123"), ("drone-hover", "diamond_gp123"),
                                ("big-gasser-pass", "../custom"), ("big-gasser-pass", True)):
            with self.subTest(scenario=scenario, paint=paint), self.assertRaises(ValueError):
                catalog.scenario(scenario, {"paint": paint})

    def test_boat_paint_is_checked_against_the_selected_drive(self):
        for route, paint in (("manta-electric-oval", "caoba_nautica"), ("manta-electric-waves", "arrecife"),
                             ("manta-electric-oval", "pulso_boreal"), ("sprint-waves", "laton_remachado"),
                             ("sprint-oval", "marea_electrica")):
            with self.subTest(route=route, paint=paint):
                case = plan(parser().parse_args(["run", route, "--paint", paint]))[0]
                self.assertEqual(case["paint"], paint)
                self.assertIn("boat_oval", case["phases"])
        for route, paint in (("manta-nitro-oval", "arrecife"), ("sprint-oval", "caoba_nautica"),
                             ("manta-electric-waves", "laton_remachado"), ("manta-electric-oval", "missing")):
            with self.subTest(route=route, paint=paint), self.assertRaisesRegex(ValueError, "paint"):
                plan(parser().parse_args(["run", route, "--paint", paint]))
        with self.assertRaisesRegex(ValueError, "paint"):
            plan(parser().parse_args(["run", "manta-electric-oval", "--paint", "arrecife", "--phase", "selection"]))

    def test_new_cases_are_uncapped_and_older_manifests_still_validate(self):
        for name in catalog.SCENARIOS:
            case = catalog.scenario(name)
            self.assertEqual((case["max_fps"], case["vsync_mode"]), (0, "disabled"), name)
        legacy = catalog.scenario("smoke")
        del legacy["max_fps"], legacy["vsync_mode"]
        catalog.validate(legacy)
        paced = catalog.scenario("smoke", {"max_fps": 60, "vsync_mode": "enabled"})
        self.assertEqual((paced["max_fps"], paced["vsync_mode"]), (60, "enabled"))

    def test_quick_flies_three_families_and_admits_takeoff_prefix(self):
        quick = plan(parser().parse_args(["quick", "--headless", "--pause-s", "7"]))
        self.assertEqual([case["aircraft"] for case in quick], [catalog.STIK, catalog.HELICOPTER, catalog.DRONE])
        self.assertTrue(all(case["headless"] and case["pause_s"] == 7 for case in quick))
        self.assertEqual(quick[-1]["camera"], "fpv")
        for name in catalog.QUICK[1:]:
            prefix = plan(parser().parse_args(["run", name, "--phase", "rotor_takeoff"]))[0]
            self.assertIn("rotor_takeoff", prefix["phases"])
            self.assertNotIn("rotor_hover", prefix["phases"])
            for overrides in ({"start": "airborne"}, {"weather": "gusty"}, {"phases": ["rotor_hover"]},
                              {"phases": ["roll"]}, {"dynamic_resolution_fps": 0}, {"sample_s": 181}):
                with self.subTest(name=name, overrides=overrides), self.assertRaises(ValueError):
                    catalog.scenario(name, overrides)

    def test_hover_gates_duration_identity_and_entire_sampled_window(self):
        manifest = catalog.scenario("drone-hover")
        pilot = dict(family="drone", phase="rotor_hover", takeoff_observed=True, done=True, failed=False,
                     tick=1500, hover_window_start_tick=300, hover_window_end_tick=1500,
                     required_hover_ticks=1200, inside_hover_ticks=1200, observation_stride_ticks=4,
                     target_agl_m=1.5, agl_m=1.55, min_agl_m=1.4, max_agl_m=1.6,
                     max_horizontal_displacement_m=2.0, max_speed_mps=1.0, hover_window_min_agl_m=1.4,
                     hover_window_max_agl_m=1.6, hover_window_max_horizontal_m=2.0, hover_window_max_speed_mps=1.0)
        phase = dict(name="rotor_hover", start_tick=200, end_tick=1504, pilot=pilot)
        self.assertTrue(rotor_receipt_valid(phase, manifest))
        for change in (dict(family="helicopter"), dict(hover_window_min_agl_m=0.1), dict(hover_window_max_speed_mps=2),
                       dict(hover_window_start_tick=400), dict(inside_hover_ticks=1199), dict(hover_window_max_horizontal_m=4)):
            self.assertFalse(rotor_receipt_valid(dict(phase, pilot=dict(pilot, **change)), manifest))

    def test_enrolled_resume_is_refused_before_reading_or_retrying_cases(self):
        import godtest
        from tools.testqueue import common
        with mock.patch.object(common, "enabled", return_value=True), \
                mock.patch.object(common, "inherited", return_value=False), \
                mock.patch.object(godtest, "resume_suite") as resume:
            self.assertEqual(godtest.main(["resume", "missing-suite", "--out", "unused"]), 2)
            resume.assert_not_called()

    def test_rejects_nonfinite_bool_and_unknown_fields(self):
        for overrides in ({"timeout_s": float("nan")}, {"cycles": True}, {"surprise": 1}, {"seed": -1}, {"resolution": [720, 1280]}, {"phases": ["pretend"]}, {"id": "../outside"}, {"landscape": "green_paradise", "phases": ["flag"]}):
            with self.subTest(overrides=overrides), self.assertRaises(ValueError):
                catalog.scenario("smoke", overrides)

    def test_unsupported_aircraft_maneuvers_and_isolated_landing_refused(self):
        with self.assertRaisesRegex(ValueError, "profile"):
            catalog.scenario("ugly-standard", {"aircraft": catalog.JET})
        with self.assertRaisesRegex(ValueError, "isolated"):
            catalog.scenario("ugly-standard", {"entry": "isolated"})

    def test_full_route_contains_both_landmarks_and_pause(self):
        value = catalog.scenario("ugly-standard")
        for required in ("farmhouse", "flag", "pause", "roll", "large_loop", "landing", "stop", "environment"):
            self.assertIn(required, value["phases"])
        self.assertEqual(value["resolution"], [1920, 1080])

    def test_partial_continuous_includes_dependencies(self):
        args = parser().parse_args(["run", "ugly-standard", "--phase", "pause", "--dry-run"])
        value = plan(args)[0]
        self.assertIn("farmhouse", value["phases"])
        self.assertIn("flag", value["phases"])
        self.assertNotIn("roll", value["phases"])

    def test_suites_expand_and_reject_unsupported_combination(self):
        self.assertEqual(len(plan(parser().parse_args(["all", "--dry-run"]))), len(catalog.ALL_V1))
        self.assertEqual(len(plan(parser().parse_args(["fleet", "--dry-run"]))), len(catalog.AIRCRAFT))
        with self.assertRaises(ValueError):
            plan(parser().parse_args(["all", "--start", "runway"]))

    def test_twin_porter_is_selectable_for_the_experimental_fleet(self):
        aircraft = "guaro3d-twin-porter"
        selected = plan(parser().parse_args(["run", "jet-circuit", "--aircraft", aircraft, "--dry-run"]))
        self.assertEqual(selected[0]["aircraft"], aircraft)
        fleet = plan(parser().parse_args(["fleet", "--dry-run"]))
        self.assertEqual(sum(case["aircraft"] == aircraft for case in fleet), 1)
        with self.assertRaisesRegex(ValueError, "profile"):
            catalog.scenario("ugly-standard", {"aircraft": aircraft})

    def test_environment_restored_after_exception(self):
        name = "OPENRC_GODTEST_UNIT_TEST"
        previous = os.environ.get(name)
        with self.assertRaises(RuntimeError):
            with environment({name: "temporary"}):
                self.assertEqual(os.environ[name], "temporary")
                raise RuntimeError("expected")
        self.assertEqual(os.environ.get(name), previous)


class ArtifactTests(unittest.TestCase):
    def test_missing_final_log_cannot_pass(self):
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root) / "run"
            artifacts(directory)
            execution = runner.read_json(directory / "execution.json")
            del execution["log"]
            write_json(directory / "execution.json", execution)
            result = report(directory, write=False)
            self.assertEqual(result["data"], "ineligible")
            self.assertIn("final engine log inspection is unavailable", result["issues"])

    def test_only_focus_losses_after_startup_question_session_equivalence(self):
        message = "native focus loss observed; session equivalence requires diagnosis"
        for total, in_startup, flagged in ((2, 2, False), (3, 2, True), (1, 0, True), (0, 0, False)):
            with self.subTest(total=total, in_startup=in_startup), tempfile.TemporaryDirectory() as root:
                directory = Path(root) / "run"
                artifacts(directory)
                runtime = json.loads((directory / "runtime.json").read_text())
                runtime["metrics"]["focus_losses"] = total
                runtime["phases"][0]["focus_losses"] = in_startup
                write_json(directory / "runtime.json", runtime)
                self.assertEqual(message in report(directory, write=False)["issues"], flagged)

    def test_phase_pacing_uses_assigned_intervals_and_breaks_runs_at_phase_changes(self):
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root) / "run"
            frames = artifacts(directory)
            replace_stream(directory, frames, [20_000, 20_000, 10_000, 20_000], [0, 0, 1, 0], split=2)
            value = validate_stream(directory, frames)
            phase = value["phase_pacing"]["0"]
            self.assertEqual((phase["frames"], phase["sample_wall_ms"], phase["fps_mean"]), (3, 60, 50))
            slow = value["phase_hitches"]["0"]["16.667"]
            self.assertEqual((slow["frames"], slow["runs"], slow["max_consecutive"]), (3, 2, 2))
            self.assertEqual((slow["max_run_ms"], slow["slow_time_ms"], slow["slow_time_percent"]), (40, 60, 100))
            self.assertEqual(value["phase_hitches"]["1"]["16.667"]["frames"], 0)

    def test_phase_slow_share_is_time_weighted_and_equality_is_within_budget(self):
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root) / "run"
            frames = artifacts(directory)
            replace_stream(directory, frames, [20_000, 10_000, 20_000], [0, 0, 0])
            value = validate_stream(directory, frames)
            slow = value["phase_hitches"]["0"]["16.667"]
            self.assertEqual(slow["slow_time_percent"], 80)
            self.assertAlmostEqual(slow["over_budget_percent"], 200/3)
            self.assertEqual(value["phase_pacing"]["0"]["fps_mean"], 60)
            replace_stream(directory, frames, [16_667, 16_668], [0, 0])
            self.assertEqual(validate_stream(directory, frames)["phase_hitches"]["0"]["16.667"]["frames"], 1)

    def test_missing_phase_channel_never_becomes_zero_ms_or_a_pass(self):
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root) / "run"
            frames = artifacts(directory)
            replace_stream(directory, frames, [16_000, 17_000], None)
            with self.assertRaisesRegex(ValueError, "phase_index"):
                validate_stream(directory, frames)
            runtime = json.loads((directory / "runtime.json").read_text())
            runtime["phases"][0].update(name="takeoff", frame_statistics="offline_from_verified_stream")
            write_json(directory / "runtime.json", runtime)
            value = report(directory)
            self.assertEqual(value["data"], "ineligible")
            self.assertIsNone(value["phases"][0]["frame_ms"]["p95"])
            self.assertIsNone(value["targets"][0]["p95_within_18ms"])
            self.assertEqual(value["targets"][0]["pacing_target"], "unavailable")
            self.assertIn("unavailable", (directory / "report.html").read_text())
            self.assertFalse(compare(directory, directory, "startup")["eligible"])

    def test_completed_phase_without_samples_is_ineligible(self):
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root) / "run"
            artifacts(directory)
            runtime = json.loads((directory / "runtime.json").read_text())
            runtime["phases"][0].update(index=1, frames=0, frame_statistics="offline_from_verified_stream")
            write_json(directory / "runtime.json", runtime)
            value = report(directory)
            self.assertEqual(value["data"], "ineligible")
            self.assertEqual(value["phases"][0]["pacing"], {})
            self.assertTrue(any("no verified frame samples" in issue for issue in value["issues"]))

    def test_report_uses_verified_reduction_instead_of_supplied_zero_statistics(self):
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root) / "run"
            frames = artifacts(directory)
            replace_stream(directory, frames, [40_000, 50_000], [0, 0])
            runtime = json.loads((directory / "runtime.json").read_text())
            runtime["phases"][0]["frame_ms"] = dict(p50=0, p95=0, p99=0, max=0)
            write_json(directory / "runtime.json", runtime)
            value = report(directory)
            self.assertEqual(value["phases"][0]["frame_ms"]["p95"], 50)

    def test_runway_excursion_is_visible_without_erasing_performance(self):
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root) / "run"
            artifacts(directory)
            runtime = json.loads((directory / "runtime.json").read_text())
            stop = dict(runtime["phases"][0], name="stop", id="0-1-stop", index=1, requested=False,
                        pilot=dict(touchdown={"roll_deg": 2}, minimum_wheel_runway_margin_m=-4.5))
            runtime["phases"].append(stop)
            write_json(directory / "runtime.json", runtime)
            value = report(directory)
            self.assertEqual(value["data"], "valid")
            self.assertTrue(value["flight_observations"][0]["wheel_outside_runway_observed"])
            self.assertIn("outside the runway", (directory / "report.html").read_text())

    def test_missing_and_substituted_paint_are_reported(self):
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root) / "run"
            artifacts(directory, aircraft=catalog.BIG_GASSER)
            case = catalog.scenario("big-gasser-pass", {"paint": "diamond_gp123"})
            write_json(directory / "manifest.requested.json", case)
            write_json(directory / "manifest.resolved.json", dict(case, output_dir=str(directory)))
            self.assertIn("loaded stock paint was not verified", report(directory)["issues"])
            runtime = json.loads((directory / "runtime.json").read_text())
            runtime["identity"]["flight_aircraft"] = None
            runtime["phases"][0]["name"] = "loading"
            write_json(directory / "runtime.json", runtime)
            self.assertIn("loaded stock paint was not verified", report(directory)["issues"])
            write_json(directory / "manifest.resolved.json", dict(case, paint="diamond", output_dir=str(directory)))
            self.assertIn("resolved stock paint differs from the requested paint", report(directory)["issues"])

    def test_valid_stream_and_report(self):
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root) / "run"
            frames = artifacts(directory)
            self.assertTrue(validate_stream(directory, frames)["valid"])
            value = report(directory)
            self.assertEqual(value["data"], "valid")
            self.assertFalse(value["hardware_qualified"])
            self.assertTrue((directory / "report.html").is_file())

    def test_experimental_aircraft_report(self):
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root) / "run"
            artifacts(directory, aircraft=catalog.BIG_GASSER)
            value = report(directory)
            self.assertEqual(value["data"], "valid")
            self.assertEqual(value["vehicle_note"], "Experimental aircraft")
            self.assertIn("Experimental aircraft", (directory / "report.html").read_text())

    def test_corruption_and_truncated_prefix_are_rejected(self):
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root) / "run"
            frames = artifacts(directory)
            path = directory / frames["stream"]["file"]
            raw = path.read_bytes()
            path.write_bytes(raw.replace(b"17000", b"18000"))
            with self.assertRaises(ValueError): validate_stream(directory, frames)
            path.write_bytes(b"\n".join(raw.splitlines()[:-1]) + b"\n")
            with self.assertRaisesRegex(ValueError, "prefix"): validate_stream(directory, frames)

    def test_valid_hash_cannot_hide_clock_discontinuity(self):
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root) / "run"
            frames = artifacts(directory)
            path = directory / frames["stream"]["file"]
            raw = path.read_bytes().replace(b"1033000", b"1034000")
            path.write_bytes(raw)
            frames["stream"].update(bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest())
            with self.assertRaisesRegex(ValueError, "noncontiguous"): validate_stream(directory, frames)

    def test_partial_data_and_forced_shutdown_are_not_passes(self):
        with tempfile.TemporaryDirectory() as root:
            directory = Path(root) / "run"
            artifacts(directory, complete=False)
            self.assertEqual(report(directory)["data"], "ineligible")
            other = Path(root) / "other"
            artifacts(other)
            execution = json.loads((other / "execution.json").read_text())
            execution["shutdown"]["forced"] = True
            write_json(other / "execution.json", execution)
            self.assertEqual(report(other)["data"], "ineligible")

    def test_comparison_admits_only_matched_complete_transitions(self):
        with tempfile.TemporaryDirectory() as root:
            left, right = Path(root) / "left", Path(root) / "right"
            artifacts(left)
            artifacts(right)
            self.assertTrue(compare(left, right, "startup")["eligible"])
            self.assertFalse(compare(left, right)["eligible"])
            runtime = json.loads((right / "runtime.json").read_text())
            runtime["identity"]["actual_resolution"] = [1280, 720]
            write_json(right / "runtime.json", runtime)
            self.assertFalse(compare(left, right, "startup")["eligible"])


class SupervisionTests(unittest.TestCase):
    def setUp(self):
        # Standalone supervision contracts must not depend on this host's queue enrollment.
        enrollment = mock.patch("tools.testqueue.common.enabled", return_value=False)
        enrollment.start()
        self.addCleanup(enrollment.stop)

    def test_declared_authoring_input_remains_required_when_sparse_checkout_omits_it(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            manifest = root / "app/data/aircraft_models/fixture.json"
            manifest.parent.mkdir(parents=True)
            manifest.write_text(json.dumps({"authoring": {"path": "assets/aircraft/missing.json"}}))
            helper = root / "research/performance/sustained_input.gd"
            helper.parent.mkdir(parents=True)
            helper.write_bytes(b"input conversion helper")
            responses = [b"fixture-commit\n", b"", b"app/data/aircraft_models/fixture.json\0"]
            with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner.subprocess, "check_output", side_effect=responses):
                identity = runner.source_identity()
            self.assertEqual(identity["excluded_or_missing"], ["assets/aircraft/missing.json"])
            self.assertEqual(identity["files"]["research/performance/sustained_input.gd"], hashlib.sha256(helper.read_bytes()).hexdigest())
            with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner, "source_identity", return_value=identity), mock.patch.object(runner, "_bridge") as bridge:
                with self.assertRaisesRegex(ValueError, "required snapshot inputs"):
                    runner.run(catalog.scenario("smoke", {"headless": True}), root / "run")
                bridge.assert_not_called()

    def native_fixture(self, root: Path) -> None:
        kernel = root / "app/native/kernel"
        kernel.mkdir(parents=True)
        (root / "app/physics").mkdir(parents=True)
        (root / "app/physics/law.gd").write_bytes(b"law\r\n")
        binary = kernel / "openrc_native_kernel.dll"
        binary.write_bytes(b"kernel")
        (root / "Godot_win64.exe").write_bytes(b"gui engine")
        (root / "Godot_win64_console.exe").write_bytes(b"console wrapper")
        write_json(kernel / "build-receipt-windows.json", {"platforms": {"windows": {
            "binary_sha256": hashlib.sha256(b"kernel").hexdigest(),
            "engine_sha256": hashlib.sha256(b"gui engine").hexdigest(),
            "mirrored_sources": {"app/physics/law.gd": hashlib.sha256(b"law\r\n").hexdigest()}}}})

    def test_native_preflight_detects_stale_installs_from_raw_bytes(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            self.assertIn("no readable", runner.native_install_problem(root, "win32"))
            self.native_fixture(root)
            self.assertEqual(runner.native_install_problem(root, "win32"), "")
            # The console wrapper launches the GUI executable the receipt binds.
            console = root / "Godot_win64_console.exe"
            self.assertEqual(runner.native_install_problem(root, "win32", console), "")
            custom_console = root / "Godot_win64.console.exe"
            custom_console.write_bytes(b"experimental console wrapper")
            self.assertEqual(runner.native_install_problem(root, "win32", custom_console), "")
            (root / "Godot_win64.exe").write_bytes(b"upgraded engine")
            self.assertIn("another Godot executable", runner.native_install_problem(root, "win32", console))
            # Only the runtime receipt applies where a separate domain pin exists.
            self.assertEqual(runner.native_install_problem(root, "darwin"), "")
            # A line-ending rewrite alone makes native_stage.gd refuse the kernel.
            (root / "app/physics/law.gd").write_bytes(b"law\n")
            self.assertIn("app/physics/law.gd", runner.native_install_problem(root, "win32"))
            (root / "app/physics/law.gd").write_bytes(b"law\r\n")
            (root / "app/native/kernel/openrc_native_kernel.dll").write_bytes(b"other build")
            self.assertIn("binary", runner.native_install_problem(root, "win32"))

    def test_rendered_native_workload_refuses_stale_install_before_freezing(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            self.native_fixture(root)
            (root / "app/physics/law.gd").write_bytes(b"edited after the native build\r\n")
            identity = dict(files={}, digest="same", commit="fixture", excluded_or_missing=[])
            manifest = catalog.scenario("smoke", {"require_native": True})
            self.assertFalse(manifest["headless"])
            with mock.patch.object(runner.sys, "platform", "win32"), mock.patch.object(runner, "ROOT", root), \
                    mock.patch.object(runner, "source_identity", return_value=identity) as collect, \
                    mock.patch.object(runner, "acquire_snapshot") as freeze, mock.patch.object(runner, "_bridge") as bridge:
                with self.assertRaisesRegex(ValueError, "requires actual native physics: 1 mirrored"):
                    runner.run(manifest, root / "run", godot=str(root / "Godot_win64_console.exe"))
            collect.assert_not_called()
            freeze.assert_not_called()
            bridge.assert_not_called()
            # A refusal leaves no half-created output, so the same --out can be retried.
            self.assertFalse((root / "run").exists())

    def test_source_identity_refuses_links_inside_checkout_but_not_above_it(self):
        with tempfile.TemporaryDirectory() as temporary:
            real = Path(temporary).resolve() / "real"
            (real / "outside").mkdir(parents=True)
            linked = Path(temporary).resolve() / "linked"
            try:
                linked.symlink_to(real, target_is_directory=True)
                # A checkout below an OS link, as macOS temp paths sit below /var.
                root = linked / "deep" / "checkout"
                (root / "research/performance").mkdir(parents=True)
                (root / "research/performance/sustained_input.gd").write_bytes(b"input")
                (root / "app/data").mkdir(parents=True)
                (root / "app/data/real.gd").write_bytes(b"inside")
                (root / "app/linked").symlink_to(real / "outside", target_is_directory=True)
            except (OSError, NotImplementedError) as error:
                self.skipTest(f"directory symlinks unavailable: {error}")
            (real / "outside/escaped.gd").write_bytes(b"external")
            responses = [b"fixture-commit\n", b"", b"app/data/real.gd\0app/linked/escaped.gd\0"]
            with mock.patch.object(runner, "ROOT", root), mock.patch.object(runner.subprocess, "check_output", side_effect=responses):
                identity = runner.source_identity()
            self.assertEqual(sorted(identity["files"]), ["app/data/real.gd", "research/performance/sustained_input.gd"])
            self.assertEqual(identity["excluded_or_missing"], ["app/linked/escaped.gd"])

    def test_snapshot_rejects_source_changed_after_identity_collection(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            source = root / "app/project.godot"
            source.parent.mkdir()
            source.write_bytes(b"changed after source identity")
            imported = root / "app/.godot/imported"
            imported.mkdir(parents=True)
            (imported / "fixture.ctex").write_bytes(b"import")
            output = root / "run"
            output.mkdir()
            identity = {"files": {"app/project.godot": hashlib.sha256(b"original identity").hexdigest()}}
            with mock.patch.object(runner, "ROOT", root):
                with self.assertRaisesRegex(ValueError, "source changed after identity collection"):
                    runner.freeze_inputs(output, identity)
            self.assertFalse((output / "snapshot.json").exists())
            self.assertEqual(identity["files"]["app/project.godot"], hashlib.sha256(b"original identity").hexdigest())

    def test_reuse_receipt_rejects_escaping_paths(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            receipt = dict(format="openrc-godtest-source-v1", root=str(root), files={"app/project.godot": "0"*64, "../outside": "0"*64}, imports={})
            with self.assertRaisesRegex(ValueError, "invalid snapshot"):
                runner.check_frozen(receipt)

    def test_frozen_inputs_survive_live_edits_and_detect_snapshot_edits(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            files = {"app/project.godot": b"project", "research/performance/sustained_input.gd": b"input", "app/.godot/imported/fixture.ctex": b"import"}
            for relative, raw in files.items():
                path = root / relative
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(raw)
            output = root / "output"
            output.mkdir()
            identity = {"files": {"app/project.godot": hashlib.sha256(b"project").hexdigest()}}
            with mock.patch.object(runner, "ROOT", root):
                frozen = runner.freeze_inputs(output, identity)
                (root / "app/project.godot").write_bytes(b"independent developer edit")
                self.assertEqual(runner.check_frozen(frozen), [])
                (Path(frozen["root"]) / "app/project.godot").write_bytes(b"bad frozen edit")
                self.assertEqual(runner.check_frozen(frozen), ["app/project.godot"])

    def test_early_process_exit_stops_only_the_owned_session(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            engine = root / "engine.bin"
            engine.write_bytes(b"engine")
            stopped = []
            def launch(arguments):
                self.assertNotIn("--", arguments)
                self.assertIn("--profile", arguments)
                self.assertEqual(os.environ.get("OPENRC_GODOT"), str(engine))
                print(json.dumps(dict(ok=True, port=49001, pid=10001)))
                return 0
            def stop(arguments):
                stopped.append((os.environ.get("OPENRC_DEBUG_BRIDGE"), arguments))
                print(json.dumps(dict(stopped=True, forced=False, launcher_exit_code=0)))
                return 0
            bridge = SimpleNamespace(launch=launch, stop=stop, godot=lambda: str(engine), alive=lambda pid: False, session_for=lambda port: dict(command=[str(engine)]))
            identity = dict(files={}, digest="same", commit="fixture")
            frozen = dict(root=str(root / "source"), files={}, imports={})
            with mock.patch.object(runner.sys, "platform", "linux"), mock.patch.object(runner, "ROOT", root), mock.patch.object(runner, "source_identity", return_value=identity), mock.patch.object(runner, "acquire_snapshot", return_value=(frozen, {"reused": False})), mock.patch.object(runner, "check_frozen", return_value=[]), mock.patch.object(runner, "_bridge", return_value=bridge):
                path, result = runner.run(catalog.scenario("smoke", {"headless": True}), root / "run")
            self.assertIn("exited before", result["failure"])
            self.assertEqual(stopped, [("49001", [])])
            self.assertTrue((path / "execution.json").is_file())

    def test_launched_command_and_final_engine_bytes_must_match_the_pinned_engine(self):
        for damage in ("command", "bytes"):
            with self.subTest(damage=damage), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary).resolve()
                engine = root / "engine.bin"
                engine.write_bytes(b"original engine")
                stopped = []
                output = root / "run"
                def launch(arguments):
                    self.assertEqual(os.environ.get("OPENRC_GODOT"), str(engine))
                    if damage == "bytes": engine.write_bytes(b"replaced engine")
                    write_json(output / "runtime.json", {"complete": True})
                    print(json.dumps(dict(ok=True, port=49003, pid=10003)))
                    return 0
                def stop(arguments):
                    stopped.append(arguments)
                    print(json.dumps(dict(stopped=True, forced=False, launcher_exit_code=0)))
                    return 0
                bridge = SimpleNamespace(launch=launch, stop=stop, godot=lambda: str(engine), alive=lambda pid: False,
                    session_for=lambda port: dict(command=[str(root / "different-engine" if damage == "command" else engine)]))
                identity = dict(files={}, digest="same", commit="fixture")
                frozen = dict(root=str(root / "source"), files={}, imports={})
                with mock.patch.object(runner.sys, "platform", "linux"), mock.patch.object(runner, "ROOT", root), mock.patch.object(runner, "source_identity", return_value=identity), mock.patch.object(runner, "acquire_snapshot", return_value=(frozen, {"reused": False})), mock.patch.object(runner, "check_frozen", return_value=[]), mock.patch.object(runner, "_bridge", return_value=bridge):
                    _, result = runner.run(catalog.scenario("smoke", {"headless": True}), output)
                self.assertEqual(stopped, [[]])
                if damage == "command":
                    self.assertFalse(result["engine_command_verified"])
                    self.assertIn("pinned engine", result["failure"])
                else:
                    self.assertTrue(result["engine_command_verified"])
                    self.assertEqual(result["engine_files_changed"], [str(engine)])

    def test_headless_cannot_establish_rendered_comparison(self):
        with tempfile.TemporaryDirectory() as root:
            left, right = Path(root) / "left", Path(root) / "right"
            artifacts(left, rendered=False)
            artifacts(right, rendered=False)
            self.assertFalse(compare(left, right, "startup")["eligible"])

    def test_busy_progress_read_does_not_cancel_a_completed_run(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary).resolve()
            engine = root / "engine.bin"
            engine.write_bytes(b"engine")
            output = root / "run"
            def launch(arguments):
                print(json.dumps(dict(ok=True, port=49002, pid=10002)))
                return 0
            def stop(arguments):
                print(json.dumps(dict(stopped=True, forced=False, launcher_exit_code=0)))
                return 0
            def progress_busy(path, *args, **kwargs):
                raise PermissionError("Windows replacement is temporarily busy")
            def complete_after_retry(seconds):
                write_json(output / "runtime.json", {"complete": True})
            bridge = SimpleNamespace(launch=launch, stop=stop, godot=lambda: str(engine), alive=lambda pid: True, session_for=lambda port: dict(command=[str(engine)]))
            identity = dict(files={}, digest="same", commit="fixture")
            frozen = dict(root=str(root / "source"), files={}, imports={})
            with mock.patch.object(runner.sys, "platform", "linux"), mock.patch.object(runner, "ROOT", root), mock.patch.object(runner, "source_identity", return_value=identity), mock.patch.object(runner, "acquire_snapshot", return_value=(frozen, {"reused": False})), mock.patch.object(runner, "check_frozen", return_value=[]), mock.patch.object(runner, "_bridge", return_value=bridge), mock.patch.object(runner, "read_json", side_effect=progress_busy), mock.patch.object(runner.time, "sleep", side_effect=complete_after_retry):
                path, result = runner.run(catalog.scenario("smoke", {"headless": True}), output)
            self.assertEqual(result["failure"], "")
            self.assertEqual(result["state"], "runtime_finished")
            self.assertEqual(result["progress_read_retries"], 1)


if __name__ == "__main__":
    unittest.main()
