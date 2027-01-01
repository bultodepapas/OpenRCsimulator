"""Offline fixtures for VR pilot cards and cold repeats."""

from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

from tools.vr import pilot_trial


def diagnostics(**fields):
    return "VR_PILOT diagnostics " + json.dumps(fields)


class PilotTrialTests(unittest.TestCase):
    def test_blank_card_shares_the_checklist_without_log_results(self):
        blank = pilot_trial.blank_card()
        logged = pilot_trial.card(["VR_PILOT ready tick=0"])
        self.assertEqual(blank.split("## Setup to record")[1], logged.split("## Setup to record")[1])
        for fragment in ("unverified", "Manual observations", "per-eye", "9.3b", "9.3c", "owner evaluation"):
            self.assertIn(fragment, blank)
        for fragment in ("VR_PILOT", "Logged observation", "tick 0", "none logged", "[x]"):
            self.assertNotIn(fragment, blank)

    def test_runtime_snapshot_and_recovery_leave_physical_checks_open(self):
        report = pilot_trial.card([
            diagnostics(system=dict(XRRuntimeName="Oculus", XRRuntimeVersion="1.101.0"),
                        engine="4.8-beta2 (official)", template=True, debug=False, backend="native",
                        renderer="mobile", driver="vulkan", view_count=2, eye_size=[1920.0, 2064.0],
                        space=2, session=5, window_focused=True, use_xr=True),
            "VR_PILOT ready tick=0", "VR_PILOT resumed tick=0 paused=false",
            "VR_PILOT focus tick=52 session=4 window=true",
            "VR_PILOT hold tick=52 reason=Waiting for headset focus", "VR_PILOT paused tick=52",
            "VR_PILOT focus tick=52 session=5 window=false",
            "VR_PILOT hold tick=52 reason=Return to the OpenRC window",
            "VR_PILOT focus tick=52 session=5 window=true",
            "VR_PILOT recovered tick=52 paused=true", "VR_PILOT resumed tick=52 paused=false",
            "VR_PILOT restarted tick=0 paused=true", "VR_PILOT request_exit result=0",
            "VR_PILOT exit stopping_seen=true running=false",
        ])
        for fragment in ("Oculus", "1.101.0", "template yes, debug no", "mobile / vulkan", "native",
                         "1920 x 2064 px", "Local", "Ready marker | tick 0", "XR focus 1, window focus 1",
                         "XR unfocused 1, window unfocused 1", "paused 1, unpaused 0", "1, 2, 1",
                         "STOPPING seen true, session running false", "unverified", "50 m", "100 m", "200 m",
                         "desktop baseline", "compositor", "owner evaluation"):
            self.assertIn(fragment, report)
        self.assertNotIn("passed", report.lower())
        self.assertNotIn("[x]", report.lower())

    def test_device_comparison_uses_only_reported_values(self):
        report = pilot_trial.card([diagnostics(platform="Linux", build_commit="a" * 40, refresh_hz=89.91),
                                   "VR_PILOT menu_recalled tick=0"])
        for text in ("Platform | Linux", "Build commit | " + "a" * 40, "89.91 Hz", "Menu recalls logged | 1"):
            self.assertIn(text, report)
        for invalid in (None, True, 0, -1, 1200, "90", float("nan"), ["private"]):
            report = pilot_trial.card([diagnostics(platform="private", build_commit="private", refresh_hz=invalid)])
            self.assertIn("refresh reported at readiness | unknown", report)
            self.assertNotIn("private", report)

    def test_simulated_tracking_and_engine_only_are_distinct(self):
        report = pilot_trial.card([
            diagnostics(system={"XRRuntimeName": "Monado(XRT) by Collabora et al '25.0.0+dfsg-2'",
                                "OpenXRSystemName": "Monado: Remote HMD"}, space=4),
            "VR_PILOT location tick=0 flags=15", "VR_PILOT location tick=72 flags=7",
            "VR_PILOT hold tick=72 reason=Waiting for headset position",
            "VR_PILOT location tick=72 flags=15", "VR_PILOT request_exit result=-16",
        ])
        self.assertIn("Monado (remote simulator)", report)
        self.assertIn("fully tracked 2, incomplete or unavailable 1", report)
        self.assertIn("position 1", report)
        self.assertIn("Exit request result | -16", report)
        self.assertIn("Shutdown | unknown", report)
        report = pilot_trial.card([
            "VR_PILOT tracking=engine_only position_flags=unavailable",
            diagnostics(system={"XRRuntimeName": "OpenXR Simulator Runtime"}),
            "VR_PILOT exit=engine_teardown reason=helper_unavailable",
        ])
        self.assertIn("OpenXR Simulator Runtime", report)
        self.assertIn("engine only, position flags unavailable", report)
        self.assertIn("engine teardown", report)

    def test_skip_untrusted_text_and_malformed_fields_in_markdown(self):
        attack = "| [private](file:///C:/private) <script>\n# injected"
        report = pilot_trial.card([
            "VR_PROBE log=C:/private", "device=private", "VR_PILOT controller axes=private",
            diagnostics(system=dict(XRRuntimeName=attack, XRRuntimeVersion=attack, OpenXRVendorID=49273,
                                    OpenXRSystemName=attack), gpu=attack, offsets=[attack], projections=[attack],
                        driver=attack, renderer={}, engine=attack, backend=attack, eye_size=[True, 42],
                        session=[], space=[], view_count=attack, template="false", window_focused=attack),
            *("VR_PILOT hold tick=0 reason=" + attack).splitlines(),
        ])
        for private in ("private", "49273", "<script>", "injected", "True x 42", "device="):
            self.assertNotIn(private, report)
        self.assertIn("Runtime reported by OpenXR | unknown", report)
        self.assertIn("other 1", report)
        self.assertIn("template unknown", report)

    def test_refusal_does_not_publish_free_text(self):
        report = pilot_trial.card(["VR_PILOT refused: C:/private"])
        self.assertIn("launch refused", report)
        self.assertNotIn("private", report)
        self.assertIn("Shutdown | unknown", report)

    def test_recovery_diagnostics_allow_known_causes_only(self):
        for prefix, summary in (("OpenXR is unavailable.", "OpenXR unavailable"),
                                ("could not prepare pilot view.", "pilot view unavailable"),
                                ("This experiment requires two OpenXR views.", "two OpenXR views required")):
            report = pilot_trial.card(["VR_PILOT refused: " + prefix + " C:/private"])
            self.assertIn("Startup refusal reason | " + summary, report)
            self.assertNotIn("private", report)
        for cause in ("session_loss_pending", "session_stopping", "instance_exiting", "PRIVATE"):
            report = pilot_trial.card(["VR_PILOT ready tick=0", f"VR_PILOT stopped: {cause}. C:/private"])
            self.assertNotIn("private", report.lower())
            self.assertEqual(cause != "PRIVATE", cause in report)

    def test_segment_reports_only_whitelisted_measurements(self):
        metrics = dict(samples=320, p50=9, p95=11, p99=12.5, max=19)
        row = dict(start_tick=12, elapsed_usec=5_123_000, ended="pause", backend="gdscript_reference", backend_ok=True,
                   accepted_ticks=1200, native_ticks=0, interval_ms=metrics, cached_gpu_ms={"samples": 0},
                   frame_setup_cpu_ms=dict(metrics, p50=999), render_cpu_ms=metrics, device="private")
        def segment(**updates):
            return "VR_PILOT timing " + json.dumps(dict(row, **updates))

        report = pilot_trial.card(["VR_PILOT ready tick=0", segment(), segment(ended="quit", backend_ok=False)])
        self.assertIn("12 | 5.123 | pause | gdscript_reference | 0 / 1200", report)
        self.assertIn("quit | gdscript_reference (mismatch)", report)
        self.assertEqual(4, report.count("9.00 / 11.00 / 12.50 / 19.00 (320)"))
        self.assertIn("age is unknown", report)
        self.assertIn("| Setup CPU | unknown |", report)
        self.assertIn("| Cached GPU | unknown |", report)
        self.assertNotIn("999", report)
        self.assertNotIn("private", report)
        for bad in ("private", ["private"], True, float("nan"), -1, 10**20):
            report = pilot_trial.card(["VR_PILOT ready tick=0", segment(
                start_tick=bad, elapsed_usec=bad, ended=bad, backend=bad, native_ticks=bad, accepted_ticks=bad,
                interval_ms=dict(metrics, p99=bad), render_cpu_ms=dict(metrics, samples=bad))])
            self.assertIn("| unknown | unknown | unknown | unknown | unknown / unknown |", report)
            self.assertIn("| Process interval | unknown |", report)
            self.assertIn("| Viewport CPU | unknown |", report)
            self.assertNotIn("private", report)
        for bad in ([segment()], ["VR_PILOT ready tick=0", "VR_PILOT timing ["]):
            with self.assertRaises(ValueError):
                pilot_trial.card(bad)

    def test_comparison_keeps_launches_separate_including_a_failed_repeat(self):
        first = [diagnostics(platform="Linux", space=4, refresh_hz=90, eye_size=[1400, 1600], view_count=2),
                 "VR_PILOT ready tick=0", "VR_PILOT timing {}"]
        repeat = [diagnostics(platform="Linux", space=2, refresh_hz=72, eye_size=[700, 800], view_count=2),
                  "VR_PILOT ready tick=0"]
        report = pilot_trial.comparison(first, repeat)
        self.assertIn("| Platform | Linux | Linux | no |", report)
        self.assertIn("| 90.00 Hz | 72.00 Hz | yes |", report)
        self.assertIn("| 2, 1400 x 1600 px | 2, 700 x 800 px | yes |", report)
        self.assertIn("Application timing · first", report)
        self.assertNotIn("Application timing · repeat", report)
        failed = pilot_trial.comparison(first, ["VR_PILOT refused: OpenXR is unavailable. C:/private"])
        self.assertIn("tick 0 | launch refused | yes", failed)
        self.assertIn("| Linux | unknown | unknown |", failed)
        self.assertNotIn("private", failed)

    def test_cli_comparison_requires_different_files(self):
        with tempfile.TemporaryDirectory() as folder, redirect_stderr(StringIO()):
            first, second = (Path(folder) / f"pilot-{i}.log" for i in (1, 2))
            for path in (first, second):
                path.write_text("VR_PILOT ready tick=0\n")
            args = ["pilot_trial.py", str(first), "--repeat"]
            with patch("sys.argv", [*args, str(first)]), self.assertRaises(SystemExit):
                pilot_trial.main()
            with patch("sys.argv", [*args, str(second)]), redirect_stdout(StringIO()) as output:
                pilot_trial.main()
            self.assertIn("Two launches", output.getvalue())

    def test_reject_empty_malformed_and_combined_logs(self):
        ready = "VR_PILOT ready tick=0"
        for lines in ([], ["unrelated log"], ["VR_PILOT diagnostics ["], ["VR_PILOT diagnostics null"],
                      [diagnostics(), diagnostics()], [ready, ready], ["VR_PILOT refused: error", ready],
                      [ready, "VR_PILOT exit stopping_seen=true running=false", diagnostics()]):
            with self.subTest(lines=lines), self.assertRaises(ValueError):
                pilot_trial.card(lines)

    def test_cli_handles_bom_missing_file_and_existing_output(self):
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder) / "private.log"
            output = Path(folder) / "trial.md"
            stdout, stderr = StringIO(), StringIO()
            with patch("sys.argv", ["pilot_trial.py", str(log)]), redirect_stdout(stdout), redirect_stderr(stderr):
                with self.assertRaises(SystemExit):
                    pilot_trial.main()
                log.write_bytes(b"\xef\xbb\xbfVR_PILOT ready tick=0\r\n")
                pilot_trial.main()
            self.assertIn("Ready marker | tick 0", stdout.getvalue())
            with patch("sys.argv", ["pilot_trial.py", str(log), "--out", str(output)]), redirect_stderr(stderr):
                pilot_trial.main()
                self.assertEqual(output.read_text(encoding="utf-8"), stdout.getvalue())
                output.write_text("existing notes")
                with self.assertRaises(SystemExit):
                    pilot_trial.main()
                self.assertEqual(output.read_text(), "existing notes")
            self.assertNotIn("private.log", stderr.getvalue())


if __name__ == "__main__":
    unittest.main()
