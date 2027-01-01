"""Graphics requests cannot pass by losing the runtime's rendered flag."""
from __future__ import annotations

import json
import hashlib
from pathlib import Path
import tempfile
import unittest

import frame_pacing
from analysis import _cadence_summary, _dynamic_resolution_problem, report
from godtest import _case_success, _tour_success
from runner import write_json
from test_godtest import artifacts, replace_stream


class RenderingEvidenceTests(unittest.TestCase):
    def test_cadence_requires_matching_session_scale_and_draw_progress(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "run"
            frames = artifacts(path)
            renderer = dict(rendering_method="gl_compatibility", rendering_driver="opengl3")
            for name in ("manifest.requested.json", "manifest.resolved.json"):
                manifest = json.loads((path / name).read_text())
                manifest.update(**renderer, dynamic_resolution_source="rendered_frame_interval",
                                dynamic_resolution_fps=30, render_scale=75, phases=["recover"])
                write_json(path / name, manifest)
            execution = json.loads((path / "execution.json").read_text())
            execution["rendering_requested"] = renderer
            write_json(path / "execution.json", execution)
            runtime = json.loads((path / "runtime.json").read_text())
            runtime["identity"]["diagnostics"].update(renderer)
            runtime["identity"]["effective_display"] = dict(dynamic_resolution_fps=30, render_scale=75)
            phase = runtime["phases"][0]
            phase.update(name="recover", id="0-0-recover", start_drawn=0, dynamic_resolution_session_id=7)
            scale = dict(scale=0.75, bilinear=True)
            status = dict(target_fps=30, configured_scale=0.75, saved_ceiling=0.75, session_id=7,
                          state="observing", source="rendered_frame_interval", reason="holding",
                          window=dict(accepted=100, accepted_usec=2000000, discarded=0, discarded_usec=0,
                                      elapsed_usec=2000000, p75_usec=20000, draw_fps=50.0,
                                      scale=0.75, mean_usec=20000, excess_ratio=0.0),
                          draw_count=1, observed_usec=1015000, output_size=[1920, 1080])
            first = dict(phase_id=phase["id"], observed_usec=1016000, status=status, flight_3d_scaling=scale)
            end = dict(draw_count=2, engine_draw_count=2, observed_usec=1032900, flight_3d_scaling=scale)
            phase.update(dynamic_resolution=[first], dynamic_resolution_end=end)

            def check(valid):
                write_json(path / "runtime.json", runtime)
                result = report(path, write=False)
                self.assertEqual(result["data"] == "valid", valid, result["issues"])
                return result["frame_pacing"]["cadence"]

            # A stable ceiling needs no transitions or synthetic GPU receipts.
            info = check(True)
            self.assertEqual(info, dict(target_fps=30, ceiling_pct=75, status="verified", min_pct=75, final_pct=75, changes=0))
            self.assertIn("auto recommends 30 FPS", frame_pacing.section(dict(cadence=dict(info, recommended_fps=30))))
            incomplete = dict(status, reason="insufficient_coverage",
                              window=dict(accepted=3, discarded=16, elapsed_usec=5000000, discarded_usec=4500000))
            phase["dynamic_resolution"] = [dict(first, status=incomplete)]
            info = check(False)
            self.assertEqual(info["status"], "observed_unverified")
            # The vehicle tour keeps such a flight and limits its timing. Any other controller fault still fails it.
            def tour(name, state):
                for file in ("manifest.requested.json", "manifest.resolved.json"):
                    write_json(path / file, dict(json.loads((path / file).read_text()), id=name))
                phase["dynamic_resolution"] = [dict(first, status=state)]
                write_json(path / "runtime.json", runtime)
                return report(path, write=False)
            named = manifest["id"]
            toured = tour("workout-jensen-das-ugly-stik-60", incomplete)
            self.assertFalse([issue for issue in toured["issues"] if "dynamic resolution" in issue], toured["issues"])
            self.assertIn("dynamic resolution not measured", " ".join(toured["performance_issues"]))
            self.assertEqual(toured["performance"], "not_qualified")
            fault = tour("workout-jensen-das-ugly-stik-60", dict(status, session_id=8))
            self.assertIn("dynamic resolution not verified", " ".join(fault["issues"]))
            tour(named, incomplete)
            self.assertNotIn("final_pct", info)
            pacing = dict(cadence=info)
            self.assertIn("3 accepted, 16 discarded", frame_pacing.section(pacing))
            self.assertIn("90.0% of time discarded", next(frame_pacing.lines(frame_pacing.compact(pacing))))
            phase["dynamic_resolution"] = [dict(first, status=dict(status, session_id=8))]
            self.assertEqual(check(False)["status"], "unverified")
            short = dict(status["window"], accepted=50, accepted_usec=1000000, elapsed_usec=1000000)
            for version, valid in ((1, False), (2, True), (3, False)):
                phase["dynamic_resolution"] = [dict(first, status=dict(status, window=dict(short, version=version)))]
                check(valid)
            lower = dict(short, version=2, trial_from=0.85, reference_usec=22000, reference_mean_usec=22000)
            for changes, valid in (({}, True), (dict(reference_mean_usec=20500), False),
                                   (dict(reference_usec=20500), False), (dict(trial_from=1.0), False),
                                   (dict(trial_from=0.67), False)):
                with self.subTest(changes=changes):
                    # 85% is a legal trial origin only with a higher ceiling.
                    test_manifest = dict(manifest, render_scale=85)
                    keep = dict(status, saved_ceiling=0.85, reason="trial_kept", window=dict(lower, **changes))
                    phase["dynamic_resolution"] = [dict(first, status=keep)]
                    self.assertEqual(_dynamic_resolution_problem(phase, test_manifest) == "", valid)
            for changes in (dict(session_id=8), dict(source="completed_gpu"), dict(state="fixed"),
                            dict(reason="warming", window=None), dict(window=dict(status["window"], accepted=0)),
                            dict(window=dict(status["window"], draw_fps=60.0)), dict(window=None),
                            dict(window=dict(status["window"], mean_usec=10000)),
                            dict(window=dict(status["window"], scale=0.67)),
                            dict(reason="testing_lower_scale"), dict(reason="unknown_decision"),
                            dict(configured_scale=0.67), dict(output_size=[1280, 720]), dict(completed_frame={}),
                            dict(reason="insufficient_coverage"), dict(reason="trial_timeout")):
                with self.subTest(changes=changes):
                    phase["dynamic_resolution"] = [dict(first, status=dict(status, **changes))]
                    check(False)
                    if changes.get("reason") in ("insufficient_coverage", "trial_timeout"):
                        self.assertIn("insufficient cadence evidence", _dynamic_resolution_problem(phase, manifest))
            phase["dynamic_resolution"] = [first]
            for changes in (dict(draw_count=0), dict(observed_usec=900000), dict(engine_draw_count=5),
                            dict(flight_3d_scaling=dict(scale=0.67, bilinear=True))):
                with self.subTest(changes=changes):
                    phase["dynamic_resolution_end"] = dict(end, **changes)
                    check(False)
            for lower, valid in ((0.67, True), (0.50, False)):
                scaled = dict(scale=lower, bilinear=True)
                move = dict(status, draw_count=2, observed_usec=1032910, configured_scale=lower, reason="testing_lower_scale")
                phase["dynamic_resolution"] = [first, dict(first, observed_usec=1033000, status=move, flight_3d_scaling=scaled)]
                phase["dynamic_resolution_end"] = dict(end, flight_3d_scaling=scaled)
                info = check(valid)
                if valid:
                    self.assertEqual((info["min_pct"], info["final_pct"], info["changes"]), (67, 67, 1))
            phase.update(dynamic_resolution=[first], dynamic_resolution_end=end)
            replace_stream(path, frames, [16000], [0])  # No complete draw interval inside the phase.
            check(False)

            replace_stream(path, frames, [16000, 17000], [0, 0])
            for name in ("manifest.requested.json", "manifest.resolved.json"):
                fixed = json.loads((path / name).read_text())
                fixed["dynamic_resolution_fps"] = 0
                write_json(path / name, fixed)
            runtime["identity"]["effective_display"]["dynamic_resolution_fps"] = 0
            phase.update(start_flight_3d_scaling=scale, end_flight_3d_scaling=scale)
            self.assertEqual(check(False)["status"], "unverified")
            for key in ("dynamic_resolution", "dynamic_resolution_end", "dynamic_resolution_session_id"):
                del phase[key]
            runtime["identity"]["backend"] = dict(backend="native")
            info = check(True)
            self.assertEqual((info["status"], info["physics_backend"]), ("fixed", "native"))
            runtime["identity"]["effective_display"]["dynamic_resolution_fps"] = False
            self.assertEqual(check(False)["status"], "unverified")
            runtime["identity"]["effective_display"]["dynamic_resolution_fps"] = 0
            phase["end_flight_3d_scaling"] = dict(scale=0.67, bilinear=True)
            self.assertEqual(check(False)["status"], "unverified")

    def test_cadence_restores_a_rejected_step_then_recovers(self):
        manifest = dict(resolution=[1920, 1080], dynamic_resolution_source="rendered_frame_interval",
                        dynamic_resolution_fps=30, render_scale=85)
        trace = []
        phase = dict(id="flight", start_usec=0, end_usec=38_000_000, start_drawn=0, rendered=True,
                     dynamic_resolution_session_id=7, dynamic_resolution=trace,
                     dynamic_resolution_end=dict(draw_count=950, engine_draw_count=950, observed_usec=38_000_000,
                                                 flight_3d_scaling=dict(scale=0.85, bilinear=True)))

        def event(second, reason, sampled, configured, period, **trial):
            count = 100
            window = dict(version=2, scale=sampled, accepted=count, accepted_usec=count * period, discarded=0,
                          discarded_usec=0, elapsed_usec=count * period, p75_usec=period, mean_usec=period,
                          draw_fps=1_000_000 / period, excess_ratio=max(0, 1 - 1_000_000 / (30 * period)), **trial)
            status = dict(state="observing", target_fps=30, session_id=7, source="rendered_frame_interval",
                          saved_ceiling=0.85, configured_scale=configured, output_size=manifest["resolution"],
                          observed_usec=second * 1_000_000, draw_count=second * 25, reason=reason, window=window)
            trace.append(dict(phase_id="flight", observed_usec=status["observed_usec"], status=status,
                              flight_3d_scaling=dict(scale=configured, bilinear=True)))
            return window

        event(0, "warming", 0.85, 0.85, 45_000)
        event(5, "testing_lower_scale", 0.85, 0.75, 45_000)
        event(10, "trial_kept", 0.75, 0.75, 40_000, trial_from=0.85, reference_usec=45_000, reference_mean_usec=45_000)
        event(14, "testing_lower_scale", 0.75, 0.67, 40_000)
        rejected = event(19, "no_measured_gain", 0.67, 0.75, 39_000, trial_from=0.75,
                         reference_usec=40_000, reference_mean_usec=40_000)
        event(33, "testing_higher_scale", 0.75, 0.85, 20_000)
        event(38, "trial_kept", 0.85, 0.85, 20_000, trial_from=0.75)
        self.assertEqual(_dynamic_resolution_problem(phase, manifest), "")
        result = dict(rendered=True, data="valid", coverage="complete", graphics={},
                      phases=[dict(phase, requested=True, name="recover", status="complete")])
        info = _cadence_summary(manifest, result, {7})
        self.assertEqual((info["last_trial"], info["min_pct"], info["final_pct"], info["changes"]),
                         ("trial_kept", 67, 85, 4))
        self.assertIn("last trial kept", frame_pacing.section(dict(cadence=info)))
        for changes in (dict(trial_from=0.85), dict(reference_usec=None), dict(version=1),
                        dict(reference_usec=45_000, reference_mean_usec=45_000)):
            with self.subTest(changes=changes):
                trace[4]["status"]["window"] = dict(rejected, **changes)
                self.assertTrue(_dynamic_resolution_problem(phase, manifest))

    def test_native_cadence_ladder_and_large_drop(self):
        manifest = dict(resolution=[1920, 1080], dynamic_resolution_source="rendered_frame_interval",
                        dynamic_resolution_fps=30, render_scale=100)

        def problem(reason, sampled, configured, period, version=2, **trial):
            window = dict(version=2, scale=sampled, accepted=100, accepted_usec=100 * period, discarded=0,
                          discarded_usec=0, elapsed_usec=100 * period, p75_usec=period, mean_usec=period,
                          draw_fps=1_000_000 / period, excess_ratio=max(0, 1 - 1_000_000 / (30 * period)), **trial)
            status = dict(state="observing", target_fps=30, session_id=7, source="rendered_frame_interval",
                          saved_ceiling=manifest["render_scale"] / 100, configured_scale=configured,
                          output_size=manifest["resolution"], observed_usec=0, draw_count=1, reason=reason, window=window)
            if version is not None:
                status["ladder_version"] = version
            scale = dict(scale=configured, bilinear=True)
            first = dict(phase_id="flight", observed_usec=0, status=status, flight_3d_scaling=scale)
            end = dict(draw_count=101, engine_draw_count=101, observed_usec=4_000_000, flight_3d_scaling=scale)
            phase = dict(id="flight", start_usec=0, end_usec=4_000_000, start_drawn=0, rendered=True,
                         dynamic_resolution_session_id=7, dynamic_resolution=[first], dynamic_resolution_end=end)
            return _dynamic_resolution_problem(phase, manifest)

        self.assertEqual(problem("testing_lower_scale", 1.0, 0.85, 34_500, version=None), "")
        self.assertTrue(problem("holding", 0.92, 0.92, 32_000, version=None))
        self.assertTrue(problem("holding", 1.0, 1.0, 32_000, version=3))
        self.assertEqual(problem("testing_lower_scale", 1.0, 0.92, 34_500), "")
        self.assertTrue(problem("testing_lower_scale", 1.0, 0.85, 34_500))
        self.assertEqual(problem("testing_lower_scale", 1.0, 0.85, 38_000), "")
        self.assertTrue(problem("testing_higher_scale", 0.85, 1.0, 20_000))
        self.assertEqual(problem("testing_higher_scale", 0.92, 1.0, 20_000), "")
        trial = dict(trial_from=1.0, reference_usec=38_000, reference_mean_usec=38_000)
        self.assertEqual(problem("trial_kept", 0.85, 0.85, 34_000, **trial), "")
        self.assertEqual(problem("no_measured_gain", 0.85, 1.0, 37_000, **trial), "")
        trial["reference_mean_usec"] = 34_500
        self.assertTrue(problem("trial_kept", 0.85, 0.85, 32_000, **trial))
        self.assertTrue(problem("no_measured_gain", 0.85, 1.0, 37_000, **trial))
        manifest["render_scale"] = 85
        self.assertTrue(problem("holding", 0.92, 0.92, 32_000))

    def test_cadence_decisions_distinguish_sampled_and_requested_scales(self):
        from analysis import _cadence_decision
        levels = [0.67, 0.75, 0.85, 1.0]
        for reason, sampled, configured in (
                ("holding", 0.75, 0.75), ("scale_floor", 0.67, 0.67),
                ("testing_lower_scale", 0.85, 0.75), ("testing_higher_scale", 0.67, 0.75),
                ("trial_kept", 0.75, 0.75), ("recovery_no_headroom", 0.85, 0.75)):
            with self.subTest(reason=reason):
                self.assertTrue(_cadence_decision(reason, sampled, configured, levels))
                self.assertFalse(_cadence_decision(reason, sampled, 1.0, levels))
        self.assertFalse(_cadence_decision("testing_lower_scale", 1.0, 0.67, levels))
        self.assertFalse(_cadence_decision("scale_floor", 0.75, 0.75, levels))

    def test_dynamic_resolution_uses_a_pixel_safe_floor_on_retina(self):
        output = [3456, 2234]
        scale = 1676.5 / 2234
        frame = {"frame_id": 4, "generation": 3, "recorded_usec": 3,
                 "input_size": [2593, 1676], "output_size": output}
        status = {"target_fps": 30, "configured_scale": scale, "state": "observing",
                  "completed_frame": frame}
        phase = {"id": "recover", "start_usec": 1, "end_usec": 100,
                 "dynamic_resolution": [{"phase_id": "recover", "observed_usec": 5, "status": status}],
                 "dynamic_resolution_end": dict(frame, frame_id=6, recorded_usec=99)}
        manifest = {"dynamic_resolution_fps": 30, "resolution": output, "render_scale": 85}
        self.assertEqual(_dynamic_resolution_problem(phase, manifest), "")
        frame["input_size"] = [2592, 1675]
        status["configured_scale"] = 0.75
        self.assertEqual(_dynamic_resolution_problem(phase, manifest),
                         "completed pixels do not match an allowed scale")

    def test_dynamic_resolution_requires_a_confirmed_frame_and_allows_holding_the_ceiling(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "run"
            artifacts(path)
            for name in ("manifest.requested.json", "manifest.resolved.json"):
                manifest = json.loads((path / name).read_text())
                manifest.update(dynamic_resolution_fps=60, render_scale=100, phases=["recover"])
                write_json(path / name, manifest)
            runtime = json.loads((path / "runtime.json").read_text())
            runtime["identity"]["effective_display"] = {"dynamic_resolution_fps": 60, "render_scale": 100}
            phase = runtime["phases"][0]
            phase.update(name="recover", id="0-0-recover", start_usec=1, end_usec=100, wall_seconds=99e-6)
            frame = {"frame_id": 4, "generation": 3, "recorded_usec": 3,
                     "input_size": [1920, 1080], "output_size": [1920, 1080]}
            phase["dynamic_resolution_end"] = dict(frame, frame_id=6, recorded_usec=99)
            for status, eligible in (
                ({"state": "observing", "completed_frame": frame}, True),
                ({"state": "observing", "source": "rendered_frame_interval", "completed_frame": frame}, False),
                ({"state": "observing"}, False),
                ({"state": "observing", "completed_frame": dict(frame, input_size=[1632, 918])}, False),
                ({"state": "fixed", "reason": "gpu_feedback_expired"}, False),
            ):
                with self.subTest(status=status):
                    phase["dynamic_resolution"] = [{"phase_id": phase["id"], "observed_usec": 5,
                                                     "status": {"target_fps": 60, "configured_scale": 1.0, **status}}]
                    write_json(path / "runtime.json", runtime)
                    result = report(path, write=False)
                    self.assertEqual(result["data"] == "valid", eligible, result["issues"])
                    if not eligible:
                        self.assertIn("dynamic resolution not verified", " ".join(result["issues"]))
            eligible_status = {"target_fps": 60, "configured_scale": 1.0, "state": "observing", "completed_frame": frame}
            phase["dynamic_resolution"] = [{"phase_id": phase["id"], "observed_usec": 5, "status": eligible_status}]
            for closing in (None, dict(frame, recorded_usec=0), dict(frame, generation=2)):
                phase["dynamic_resolution_end"] = closing
                write_json(path / "runtime.json", runtime)
                self.assertIn("dynamic resolution not verified", " ".join(report(path, write=False)["issues"]))
            phase["dynamic_resolution_end"] = dict(frame, frame_id=6, recorded_usec=99)
            waiting = {"phase_id": phase["id"], "observed_usec": 2,
                       "status": {"state": "awaiting_controller", "target_fps": 60}}
            phase["dynamic_resolution"].insert(0, waiting)
            write_json(path / "runtime.json", runtime)
            self.assertEqual(report(path, write=False)["data"], "valid")
            phase["dynamic_resolution"].append(dict(waiting, observed_usec=70))
            write_json(path / "runtime.json", runtime)
            self.assertIn("dynamic resolution not verified", " ".join(report(path, write=False)["issues"]))
            phase["dynamic_resolution"].pop()
            phase["dynamic_resolution"][1]["observed_usec"] = 110_000
            phase["end_usec"] = 160_000
            phase["dynamic_resolution_end"] = dict(frame, frame_id=6, recorded_usec=159_999)
            write_json(path / "runtime.json", runtime)
            self.assertIn("controller activation did not cover", " ".join(report(path, write=False)["issues"]))

    def test_explicit_render_scale_requires_matching_bilinear_receipts_at_both_boundaries(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "run"
            artifacts(path)
            for name in ("manifest.requested.json", "manifest.resolved.json"):
                manifest = json.loads((path / name).read_text())
                manifest.update(render_scale=67, phases=["recover"])
                write_json(path / name, manifest)
            runtime = json.loads((path / "runtime.json").read_text())
            phase = runtime["phases"][0]
            phase.update(name="recover", id="0-0-recover")
            phase["start_flight_3d_scaling"] = {"bilinear": True, "scale": 0.6700000166893005}
            for receipt, eligible in (
                (phase["start_flight_3d_scaling"], True),
                (None, False),
                ({"bilinear": True, "scale": 1.0}, False),
                ({"bilinear": False, "scale": 0.67}, False),
            ):
                with self.subTest(receipt=receipt):
                    phase["end_flight_3d_scaling"] = receipt
                    write_json(path / "runtime.json", runtime)
                    result = report(path, write=False)
                    self.assertEqual(result["data"] == "valid", eligible, result["issues"])
                    if not eligible:
                        self.assertIn("requested bilinear render scale not verified", " ".join(result["issues"]))

    def test_missing_false_or_non_boolean_runtime_receipt_fails_closed(self):
        for observed in (None, False, 1, "true"):
            with self.subTest(observed=observed), tempfile.TemporaryDirectory() as temporary:
                path = Path(temporary) / "run"
                artifacts(path)
                runtime = json.loads((path / "runtime.json").read_text())
                if observed is None:
                    runtime["metrics"].pop("rendered")
                else:
                    runtime["metrics"]["rendered"] = observed
                write_json(path / "runtime.json", runtime)
                result = report(path, write=False)
                self.assertEqual((result["data"], result["coverage"], result["performance"]),
                                 ("ineligible", "partial", "not_qualified"))
                self.assertFalse(result["requested_headless"])
                self.assertFalse(_case_success(result))
                self.assertIn("positive runtime render receipt", " ".join(result["issues"]))

    def test_global_receipt_cannot_hide_undrawn_requested_phase(self):
        for observed in (None, False, 1):
            with self.subTest(observed=observed), tempfile.TemporaryDirectory() as temporary:
                path = Path(temporary) / "run"
                artifacts(path)
                runtime = json.loads((path / "runtime.json").read_text())
                runtime["phases"][0]["rendered"] = observed
                write_json(path / "runtime.json", runtime)
                result = report(path, write=False)
                self.assertEqual(result["rendering"]["status"], "incomplete")
                self.assertFalse(result["rendered"])
                self.assertFalse(_case_success(result))
                self.assertIn("complete runtime draw progress", " ".join(result["issues"]))

    def test_non_boolean_phase_request_cannot_skip_its_render_receipt(self):
        for requested in (1, "true"):
            with self.subTest(requested=requested), tempfile.TemporaryDirectory() as temporary:
                path = Path(temporary) / "run"
                frames = artifacts(path)
                replace_stream(path, frames, [16000, 17000, 16000, 17000], [0, 0, 1, 1])
                manifest = json.loads((path / "manifest.resolved.json").read_text())
                manifest["phases"] = ["startup", "loading"]
                write_json(path / "manifest.resolved.json", manifest)
                runtime = json.loads((path / "runtime.json").read_text())
                runtime["phases"].append(dict(runtime["phases"][0], name="loading", id="0-1-loading",
                                              index=1, requested=requested, rendered=False))
                write_json(path / "runtime.json", runtime)
                result = report(path, write=False)
                self.assertEqual((result["data"], result["coverage"]), ("ineligible", "partial"))
                self.assertFalse(_case_success(result))
                self.assertIn("explicit booleans", " ".join(result["issues"]))

    def test_lost_render_flag_does_not_skip_resolution_renderer_or_backend_checks(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "run"
            artifacts(path)
            manifest = json.loads((path / "manifest.resolved.json").read_text())
            manifest["require_native"] = True
            write_json(path / "manifest.resolved.json", manifest)
            runtime = json.loads((path / "runtime.json").read_text())
            runtime["metrics"].update(rendered=False, requested_resolution_match=False)
            runtime["identity"]["diagnostics"]["adapter_name"] = "llvmpipe (LLVM)"
            runtime["identity"]["backend"] = {"backend": "reference"}
            write_json(path / "runtime.json", runtime)
            result = report(path, write=False)
            for reason in ("window dimensions", "native physics"):
                self.assertIn(reason, " ".join(result["issues"]))
            runtime["identity"]["physics"] = {"requested": "native", "reason": "native stage library not installed"}
            write_json(path / "runtime.json", runtime)
            self.assertIn("(native stage library not installed)", " ".join(report(path, write=False)["issues"]))
            # A software renderer is valid data that cannot stand for the target GPU.
            self.assertIn("software renderer", " ".join(result["performance_issues"]))
            self.assertEqual(result["performance"], "not_qualified")

    def test_explicit_headless_functional_run_remains_available_without_performance_claim(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "run"
            artifacts(path, rendered=False)
            result = report(path, write=False)
            self.assertTrue(_case_success(result))
            self.assertTrue(result["requested_headless"])
            self.assertEqual(result["rendering"]["status"], "not_requested")
            self.assertEqual(result["performance"], "not_qualified")
            self.assertTrue(_tour_success({"data": "valid", "coverage": "complete", "cases": [result]}))

    def test_positive_requested_render_evidence_is_accepted(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "run"
            artifacts(path)
            result = report(path, write=False)
            self.assertTrue(_case_success(result))
            self.assertEqual(result["rendering"]["status"], "complete")
            self.assertTrue(result["rendered"])

    def test_original_graphics_request_cannot_be_rewritten_as_headless(self):
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "run"
            artifacts(path)
            resolved = json.loads((path / "manifest.resolved.json").read_text())
            resolved["headless"] = True
            write_json(path / "manifest.resolved.json", resolved)
            runtime = json.loads((path / "runtime.json").read_text())
            runtime["metrics"]["rendered"] = False
            runtime["phases"][0]["rendered"] = False
            write_json(path / "runtime.json", runtime)
            result = report(path, write=False)
            self.assertFalse(result["requested_headless"])
            self.assertEqual((result["data"], result["coverage"]), ("ineligible", "partial"))
            self.assertFalse(_case_success(result))
            self.assertIn("original requested and resolved workloads differ", result["issues"])

    def test_positive_runtime_booleans_cannot_replace_raw_draw_evidence(self):
        for fault in ("undrawable", "no_draws", "missing"):
            with self.subTest(fault=fault), tempfile.TemporaryDirectory() as temporary:
                path = Path(temporary) / "run"
                frames = artifacts(path)
                stream_path = path / frames["stream"]["file"]
                rows = [json.loads(line) for line in stream_path.read_text().splitlines()]
                metrics = rows[1]["metrics"]
                if fault == "undrawable": metrics["render_window_drawable"] = [0, 0]
                elif fault == "no_draws":
                    metrics["render_frames_drawn"] = [0, 0]
                    metrics["render_interval_draws"] = [0, 0]
                else:
                    for key in tuple(metrics):
                        if key.startswith("render_"): metrics.pop(key)
                raw = b"".join((json.dumps(row) + "\n").encode() for row in rows)
                stream_path.write_bytes(raw)
                frames["stream"].update(bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest())
                write_json(path / "frametimes.json", frames)
                result = report(path, write=False)
                self.assertEqual(result["rendering"]["status"], "incomplete")
                self.assertFalse(_case_success(result))
                self.assertIn("raw draw evidence", " ".join(result["issues"]))

    def test_absent_or_invalid_requested_mode_never_becomes_a_headless_success(self):
        for requested in (None, 0, "false"):
            with self.subTest(requested=requested), tempfile.TemporaryDirectory() as temporary:
                path = Path(temporary) / "run"
                artifacts(path)
                manifest = json.loads((path / "manifest.resolved.json").read_text())
                if requested is None:
                    manifest.pop("headless")
                else:
                    manifest["headless"] = requested
                write_json(path / "manifest.resolved.json", manifest)
                result = report(path, write=False)
                self.assertFalse(_case_success(result))
                self.assertEqual(result["coverage"], "partial")

    def test_cli_rejects_ambiguous_summaries_and_missing_render_evidence(self):
        legacy = {"data": "valid", "coverage": "complete", "rendered": False}
        for case in (legacy, dict(legacy, requested_headless=False),
                     dict(legacy, requested_headless=False, rendered=True)):
            with self.subTest(case=case):
                self.assertFalse(_case_success(case))
                self.assertFalse(_tour_success({"data": "valid", "coverage": "complete",
                                               "performance": "screen_only", "cases": [case]}))


if __name__ == "__main__":
    unittest.main()
