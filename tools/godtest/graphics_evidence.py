"""Reconcile the complete automatic recommendation with benchmark-owned overrides.

This checks producer/consumer consistency tied to frozen source, not visual effects
or an independent implementation of Godot's hardware policy.
"""
from __future__ import annotations

import math

from catalog import RENDER_SCALES, SHADOW_CHOICES

FORMAT = "openrc-godtest-graphics-v2"
CAMERA_KEYS = {"camera_view", "camera_fov", "camera_auto_zoom", "camera_zoom_law",
               "camera_horizon_bias", "camera_overhead_smoothing", "camera_magnifier",
               "camera_chase_distance", "camera_sensitivity", "camera_invert_y", "camera_sun_afterimage"}
OWNED_KEYS = {"window_mode", "window_resolution", "scene_detail", "max_fps", "vsync_mode",
              "reconstruction", "dynamic_resolution_fps", "master_volume"} | CAMERA_KEYS


def finite_number(value):
    if type(value) not in (int, float):
        return False
    try:
        return math.isfinite(value)
    except OverflowError:
        return False


def same(a, b):
    if type(a) in (int, float) and type(b) in (int, float):
        return finite_number(a) and finite_number(b) and math.isclose(a, b, rel_tol=1e-9, abs_tol=1e-9)
    return type(a) is type(b) and a == b


def validate_graphics(manifest: dict, identity: dict, phases: list[dict]) -> dict:
    if manifest.get("graphics", "fixed") != "automatic":
        return {"status": "not_requested", "issues": []}
    receipt = identity.get("graphics") if isinstance(identity, dict) else None
    if not isinstance(receipt, dict) or receipt.get("format") != FORMAT:
        return {"status": "unavailable_legacy", "issues": ["complete automatic graphics receipt is unavailable (legacy or missing)"]}
    issues = []
    maps = ("inputs", "recommendation", "overrides", "applied", "skipped", "expected", "readback")
    if receipt.get("mode") != "automatic" or any(not isinstance(receipt.get(k), dict) for k in maps):
        return {"status": "incomplete", "issues": ["invalid automatic graphics receipt shape"]}
    recommended, overrides = receipt["recommendation"], receipt["overrides"]
    allowed = OWNED_KEYS | (manifest.keys() & SHADOW_CHOICES.keys()) | ({"render_scale"} if "render_scale" in manifest else set())
    # Earlier v2 captures predate this camera control. Home records the entire
    # display configuration, independently of the benchmark overrides.
    effective = identity.get("effective_display", {})
    if isinstance(effective, dict) and "camera_sun_afterimage" not in effective:
        allowed.discard("camera_sun_afterimage")
    if set(overrides) != allowed:
        issues.append("automatic graphics override keys differ from the benchmark contract")
    required = {"window_mode": manifest.get("window_mode", "windowed"),
                "window_resolution": "auto" if manifest.get("window_mode") == "borderless" else "%dx%d" % tuple(manifest["resolution"]),
                "scene_detail": manifest["scene_detail"], "max_fps": manifest.get("max_fps", 0),
                "vsync_mode": manifest.get("vsync_mode", "enabled"), "reconstruction": "native",
                "dynamic_resolution_fps": manifest.get("dynamic_resolution_fps", 0), "master_volume": 0,
                "camera_view": manifest.get("camera", "pilot"), "camera_auto_zoom": False}
    required.update({key: manifest[key] for key in SHADOW_CHOICES if key in manifest})
    if "render_scale" in manifest:
        required["render_scale"] = manifest["render_scale"]
    for key, value in required.items():
        if key not in overrides or not same(overrides[key], value):
            issues.append("automatic graphics benchmark override differs: " + key)
    applied = {key: value for key, value in recommended.items() if key not in overrides}
    skipped = {key: overrides[key] for key in recommended if key in overrides}
    expected = {**applied, **overrides}
    scale = expected.get("render_scale", 100)
    # Godot JSON numbers decode as floats; require an exact admitted integer value.
    if not finite_number(scale) or scale not in RENDER_SCALES:
        issues.append("automatic graphics render scale is not an admitted integer percentage")
    for name, wanted in (("applied", applied), ("skipped", skipped), ("expected", expected), ("readback", expected)):
        actual = receipt[name]
        if set(actual) != set(wanted) or any(not same(actual[k], v) for k, v in wanted.items() if k in actual):
            issues.append("automatic graphics " + name + " does not account for the complete policy")
    if not isinstance(effective, dict) or any(k not in effective or not same(effective[k], v) for k, v in expected.items()):
        issues.append("automatic graphics differ from the product Home readback")
    inputs = receipt["inputs"]
    headless = manifest.get("headless") is True
    def pixels(key):
        value = inputs.get(key)
        minimum = 0 if headless or key == "usable" else 1
        return (isinstance(value, list) and len(value) == 2
                and all(finite_number(n) and n == int(n) and n >= minimum for n in value))
    if (not finite_number(inputs.get("output_pixels"))
            or not same(inputs["output_pixels"], manifest["resolution"][0] * manifest["resolution"][1])
            or any(type(inputs.get(k)) is not bool for k in ("arm64", "forward_plus", "dynamic_resolution_supported",
                                                           "compatibility_adaptation_supported", "metalfx_spatial_available"))
            or not isinstance(inputs.get("adapter"), str) or (not headless and not inputs["adapter"].strip())
            or not isinstance(inputs.get("os_name"), str) or not inputs["os_name"].strip()
            or not pixels("screen") or not pixels("usable")
            or not finite_number(inputs.get("screen_scale")) or inputs["screen_scale"] < (0 if headless else 1e-9)
            or not finite_number(inputs.get("refresh_hz")) or inputs["refresh_hz"] < -1
            or not finite_number(inputs.get("cpu_threads")) or inputs["cpu_threads"] < 1
            or inputs["cpu_threads"] != int(inputs["cpu_threads"])):
        issues.append("automatic graphics policy hardware/output inputs are incomplete or differ")
    method = manifest.get("rendering_method")
    if method in ("gl_compatibility", "mobile", "forward_plus") and inputs.get("forward_plus") is not (method == "forward_plus"):
        issues.append("automatic graphics policy renderer differs from the requested method")
    if not headless:
        diagnostic = identity.get("diagnostics", {})
        if (not isinstance(diagnostic, dict) or diagnostic.get("adapter_name") != inputs.get("adapter")
                or diagnostic.get("os_name") != inputs.get("os_name")
                or diagnostic.get("rendering_method") not in ("gl_compatibility", "mobile", "forward_plus")
                or inputs.get("forward_plus") is not (diagnostic.get("rendering_method") == "forward_plus")):
            issues.append("automatic graphics hardware inputs differ from runtime diagnostics")
    for phase in phases:
        if not isinstance(phase, dict):
            issues.append("invalid phase in automatic graphics evidence")
            continue
        if phase.get("requested") and phase.get("status") == "complete":
            actual = phase.get("graphics_preferences")
            if (not isinstance(actual, dict) or set(actual) != set(expected)
                    or any(not same(actual[k], v) for k, v in expected.items() if k in actual)):
                issues.append("automatic graphics readback differs or is missing at " + str(phase.get("id")))
    return {"status": "complete" if not issues else "incomplete", "issues": issues,
            "expected": expected, "scope": "policy/override/persisted/loaded consistency; physical presentation and individual rendered effects not qualified"}


def validate_shadows(manifest: dict, identity: dict, phases: list[dict]) -> dict:
    """Reconcile display overrides and phase-end policy without inferring visible pixels."""
    overrides = {k: manifest[k] for k in SHADOW_CHOICES if k in manifest}
    issues, samples = [], []
    home = identity.get("effective_display") if isinstance(identity, dict) else None
    for phase in phases:
        if not phase.get("requested") or phase.get("status") != "complete":
            continue
        name = str(phase.get("id"))
        receipt = phase.get("shadows")
        if receipt is None and not overrides:
            continue  # Older runs did not observe shadows.
        if not isinstance(receipt, dict) or not all(isinstance(receipt.get(k), dict)
                for k in ("display", "requested", "effective", "installed")):
            issues.append("missing shadow receipt at " + name)
            continue
        requested, effective, installed = (receipt[k] for k in ("requested", "effective", "installed"))
        if (not isinstance(home, dict) or receipt["display"] != requested
                or any(requested.get(k) not in values or home.get(k) != requested.get(k)
                       for k, values in SHADOW_CHOICES.items())
                or any(requested.get(k) != v for k, v in overrides.items())):
            issues.append("shadow display or policy differs at " + name)
            continue
        technique = requested["shadow_technique"]
        core = technique == "shadowcore"
        projected = technique in ("auto", "projected", "shadowcore")
        quality = requested["shadow_quality"]
        if core and quality == "current":
            quality = "high" if effective.get("high_profile") else "medium"
        distance = requested["shadow_distance"]
        softness = requested["shadow_softness"]
        if (receipt.get("rendering_available") is not (not manifest["headless"])
                or effective.get("technique") != technique or effective.get("quality") != quality
                or effective.get("projected") is not projected
                or type(effective.get("native")) is not bool
                or (not manifest["headless"] and effective["native"] != (technique in ("auto", "native")))
                or effective.get("aircraft_cue") != (requested["shadow_aircraft_cue"] if projected else "off")
                or effective.get("softness") not in ("soft", "hard")
                or (softness != "auto" and effective["softness"] != softness)
                or not finite_number(effective.get("distance_m")) or effective["distance_m"] <= 0
                or (distance != "auto" and effective["distance_m"] != {"near": 100, "field": 300, "far": 600}[distance])
                or effective.get("cloud_shadows") is not (requested.get("shadow_cloud") == "on")
                or (core and effective.get("shadow_core_fit") not in ("C++", "GDScript"))
                or not all(type(installed.get(k)) is int and installed[k] >= 0
                           for k in ("depth_projectors", "native_projectors", "field_maps"))
                or installed["native_projectors"] > installed["depth_projectors"]
                or (installed["native_projectors"] and effective.get("shadow_core_fit") != "C++")
                or (not core and (installed["depth_projectors"] or installed["field_maps"]))):
            issues.append("invalid effective shadow evidence at " + name)
            continue
        observed = {key: effective[key] for key in ("technique", "quality", "distance_m", "softness",
                                                    "aircraft_cue", "cloud_shadows", "native", "projected")}
        samples.append(dict(phase=name, **observed, fitter=effective.get("shadow_core_fit"),
                            depth_projectors=installed["depth_projectors"], native_projectors=installed["native_projectors"],
                            field_maps=installed["field_maps"]))
    if overrides and not samples:
        issues.append("no completed phase with shadow evidence")
    return dict(status="incomplete" if issues else "observed" if samples else "unavailable",
                overrides=overrides, samples=samples, issues=issues)
