"""Offline fixtures for single-launch VR pilot cards."""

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
