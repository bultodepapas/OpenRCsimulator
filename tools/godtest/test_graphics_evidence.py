"""GOD-13: missing lightweight policy fields must not look like verified Automatic."""
from __future__ import annotations

import copy
import tempfile
from pathlib import Path
import unittest

import catalog
from graphics_evidence import CAMERA_KEYS, FORMAT, validate_graphics


def fixture():
    manifest = catalog.scenario("runway-menus", {"graphics": "automatic", "scene_detail": "low",
                                                "window_mode": "borderless"})
    recommendation = {"tree_detail": "simple", "ground_detail": "simple", "lens_effects": "off",
                      "aircraft_lighting_show_vfx": False, "render_scale": 75,
                      "dynamic_resolution_fps": 30, "max_fps": 30,
                      "window_mode": "windowed", "window_resolution": "1920x1080"}
    overrides = {key: False for key in CAMERA_KEYS}
    overrides.update(window_mode="borderless", window_resolution="auto", scene_detail="low",
                     max_fps=0, vsync_mode="disabled", reconstruction="native",
                     dynamic_resolution_fps=0, master_volume=0, camera_view="pilot", camera_auto_zoom=False)
    applied = {k: v for k, v in recommendation.items() if k not in overrides}
    expected = {**applied, **overrides}
    receipt = dict(format=FORMAT, mode="automatic", inputs=dict(adapter="Intel UHD 630", output_pixels=1920*1080,
                   os_name="Linux", screen=[1920, 1080], usable=[1920, 1040], screen_scale=1, refresh_hz=60,
                   cpu_threads=6, arm64=False, forward_plus=False,
                   dynamic_resolution_supported=False, compatibility_adaptation_supported=True, metalfx_spatial_available=False),
                   recommendation=recommendation, overrides=overrides, applied=applied,
                   skipped={k: overrides[k] for k in recommendation if k in overrides},
                   expected=expected, readback=copy.deepcopy(expected))
    identity = dict(graphics=receipt, effective_display=copy.deepcopy(expected),
                    diagnostics=dict(adapter_name="Intel UHD 630", os_name="Linux", rendering_method="gl_compatibility"))
    phases = [dict(id="0-6-runway_circuit", name="runway_circuit", requested=True, status="complete",
                   graphics_preferences=copy.deepcopy(expected))]
    return manifest, identity, phases


class GraphicsEvidenceTests(unittest.TestCase):
    def test_complete_policy_and_explicit_benchmark_exceptions(self):
        self.assertEqual(validate_graphics(*fixture())["status"], "complete")

    def test_afterimage_override_tracks_home_camera_support(self):
        manifest, identity, phases = fixture()
        for key in ("overrides", "expected", "readback"):
            identity["graphics"][key].pop("camera_sun_afterimage")
        phases[0]["graphics_preferences"].pop("camera_sun_afterimage")
        self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "incomplete")
        identity["effective_display"].pop("camera_sun_afterimage")
        self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "complete")

    def test_old_filtered_subset_is_not_a_complete_automatic_profile(self):
        for key in ("tree_detail", "ground_detail", "lens_effects", "aircraft_lighting_show_vfx"):
            with self.subTest(key=key):
                manifest, identity, phases = fixture()
                receipt = identity["graphics"]
                for field in ("applied", "expected", "readback"):
                    receipt[field].pop(key)
                identity["effective_display"].pop(key)
                phases[0]["graphics_preferences"].pop(key)
                result = validate_graphics(manifest, identity, phases)
                self.assertEqual(result["status"], "incomplete")
                self.assertTrue(any("complete policy" in x for x in result["issues"]))

    def test_persisted_home_and_phase_readbacks_are_separate_proofs(self):
        for boundary in ("persisted", "Home", "flight"):
            with self.subTest(boundary=boundary):
                manifest, identity, phases = fixture()
                target = (identity["graphics"]["readback"] if boundary == "persisted" else
                          identity["effective_display"] if boundary == "Home" else phases[0]["graphics_preferences"])
                target["tree_detail"] = "full"
                self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "incomplete")

    def test_policy_cannot_claim_unauthorized_tree_override(self):
        manifest, identity, phases = fixture()
        identity["graphics"]["overrides"]["tree_detail"] = "full"
        self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "incomplete")

    def test_pacing_and_dynamic_defaults_cannot_silently_change(self):
        for key, value in (("dynamic_resolution_fps", 30), ("max_fps", 30), ("max_fps", False)):
            with self.subTest(key=key, value=value):
                manifest, identity, phases = fixture()
                identity["graphics"]["overrides"][key] = value
                self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "incomplete")

    def test_explicit_scale_and_dynamic_target_override_recommendation(self):
        manifest, identity, phases = fixture()
        manifest.update(render_scale=85, dynamic_resolution_fps=60)
        r = identity["graphics"]
        for target in (r["overrides"], r["expected"], r["readback"], identity["effective_display"], phases[0]["graphics_preferences"]):
            target.update(render_scale=85, dynamic_resolution_fps=60)
        r["applied"].pop("render_scale")
        r["skipped"].update(render_scale=85, dynamic_resolution_fps=60)
        self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "complete")

    def test_absent_high_end_recommendations_do_not_force_low_end_settings(self):
        manifest, identity, phases = fixture()
        r = identity["graphics"]
        r["recommendation"] = {}
        r["applied"] = {}
        r["skipped"] = {}
        r["expected"] = copy.deepcopy(r["overrides"])
        r["readback"] = copy.deepcopy(r["overrides"])
        identity["effective_display"] = copy.deepcopy(r["overrides"])
        phases[0]["graphics_preferences"] = copy.deepcopy(r["overrides"])
        self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "complete")

    def test_output_budget_and_capability_inputs_are_required(self):
        for key, value in (("output_pixels", True), ("output_pixels", 3840*2160),
                           ("compatibility_adaptation_supported", 1)):
            with self.subTest(key=key):
                manifest, identity, phases = fixture()
                identity["graphics"]["inputs"][key] = value
                self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "incomplete")

    def test_consistent_but_invalid_policy_scale_cannot_reach_arithmetic(self):
        for value in ("75", None, True, float("nan"), 76, 10**400):
            with self.subTest(value=value):
                manifest, identity, phases = fixture()
                r = identity["graphics"]
                for target in (r["recommendation"], r["applied"], r["expected"], r["readback"],
                               identity["effective_display"], phases[0]["graphics_preferences"]):
                    target["render_scale"] = value
                result = validate_graphics(manifest, identity, phases)
                self.assertEqual(result["status"], "incomplete")
                self.assertTrue(any("render scale" in x for x in result["issues"]))

    def test_all_policy_inputs_are_required(self):
        for key in fixture()[1]["graphics"]["inputs"]:
            with self.subTest(key=key):
                manifest, identity, phases = fixture()
                identity["graphics"]["inputs"].pop(key)
                self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "incomplete")

    def test_invalid_policy_input_domains_and_renderer_mismatch(self):
        for key, value in (("screen", [0, 1080]), ("usable", [1920]), ("screen_scale", 0),
                           ("refresh_hz", float("nan")), ("cpu_threads", 0), ("cpu_threads", 1.5),
                           ("arm64", 0), ("os_name", ""), ("adapter", "")):
            with self.subTest(key=key, value=value):
                manifest, identity, phases = fixture()
                identity["graphics"]["inputs"][key] = value
                self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "incomplete")
        manifest, identity, phases = fixture()
        manifest["rendering_method"] = "forward_plus"
        self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "incomplete")

    def test_headless_keeps_unknown_display_facts_without_gpu_qualification(self):
        manifest, identity, phases = fixture()
        manifest["headless"] = True
        identity["graphics"]["inputs"].update(adapter="", screen=[0, 0], usable=[0, 0], screen_scale=0, refresh_hz=-1)
        self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "complete")

    def test_rendered_usable_rect_can_be_unavailable(self):
        manifest, identity, phases = fixture()
        identity["graphics"]["inputs"]["usable"] = [0, 0]
        self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "complete")

    def test_policy_inputs_match_actual_runtime_even_with_auto_renderer(self):
        for key, value in (("adapter_name", "other GPU"), ("rendering_method", "forward_plus"), ("os_name", "Windows")):
            with self.subTest(key=key):
                manifest, identity, phases = fixture()
                manifest["rendering_method"] = "auto"
                identity["diagnostics"][key] = value
                self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "incomplete")

    def test_legacy_automatic_is_unverified_but_fixed_is_unchanged(self):
        manifest, identity, phases = fixture()
        identity["graphics"] = dict(mode="automatic", applied={"render_scale": 75})
        self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "unavailable_legacy")
        manifest["graphics"] = "fixed"
        self.assertEqual(validate_graphics(manifest, identity, phases)["status"], "not_requested")

    def test_case_reducer_rejects_missing_automatic_contract(self):
        from test_tour_report import fixture as tour_fixture, read
        from runner import write_json
        from analysis import report
        with tempfile.TemporaryDirectory() as directory:
            suite, _ = tour_fixture(Path(directory), headless=True)
            case = next(suite.glob("001-*"))
            for name in ("manifest.requested.json", "manifest.resolved.json"):
                data = read(case / name);data["graphics"] = "automatic";write_json(case / name, data)
            result = report(case, write=False)
            self.assertEqual(result["data"], "ineligible")
            self.assertEqual(result["graphics"]["status"], "unavailable_legacy")
            self.assertTrue(any("automatic graphics" in x for x in result["issues"]))


if __name__ == "__main__":
    unittest.main()
