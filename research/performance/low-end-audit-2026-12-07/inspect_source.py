#!/usr/bin/env python3
"""Reproduce the dated audit's source identities and mechanical witnesses.

This reads Git objects, not a running game. It reports no timing, allocation,
draw-call, GPU-utilization, or FPS measurements. Missing objects in a partial
clone may be fetched by Git from its already configured promisor remote.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
from pathlib import Path

BASE = "1c7bcdd9189acf895a98c269478e1ab80282eddd"
RELEASE = "d2203ae6201db9bfaed8649d77181bb6d54869f0"
PATHS = """
app/project.godot
app/app_root.gd
app/main.gd
app/app_state/display_preferences.gd
app/render/auto_graphics_policy.gd
app/render/auto_calibration.gd
app/render/flight_dynamic_resolution.gd
app/render/flight_compatibility_resolution.gd
app/render/ground.gdshader
app/render/grass_surface.gdshaderinc
app/render/sky.gdshader
app/render/cloud_field.gdshaderinc
app/render/cloud_relief.gdshaderinc
app/render/cloud_shadow_map.gd
app/render/field.gd
app/render/near_grass.gd
app/render/near_grass.gdshader
app/scenery/imported_near_grass.gd
app/render/field_tree_detail.gd
app/render/treeline.gd
app/render/treeline.gdshader
app/render/scene_detail.gd
app/scenery/collision_setup.gd
app/render/aircraft_detail.gd
app/render/aircraft_flight_shell.gd
app/render/airplane.gd
app/aircraft/ugly_stik_model.gd
app/aircraft/ugly_stik_equipment.gd
app/data/aircraft_models/jensen-das-ugly-stik-60.json
app/render/lake/lake_world.gd
app/render/lake/water.gdshader
app/render/lake/lake_reflection.gd
app/render/lake/lake_planar_reflection.gd
app/render/shadow_settings.gd
app/render/lens/lens_settings.gd
app/render/lens/lens_stack.gd
app/render/camera/magnifier.gd
app/sim/simulation.gd
app/sim/flight_session.gd
app/sim/native_stage.gd
app/sim/native_macos_domain.gd
app/sim/helicopter_flight_session.gd
app/sim/native/helicopter_stage_adapter.gd
app/sim/ground_vehicle/session.gd
app/sim/flight_log.gd
app/sim/recorder.gd
app/ai/companions/config.gd
app/ai/companions/agent.gd
app/ai/companions/manager.gd
app/statistics/service.gd
app/statistics/writer.gd
app/statistics/detector.gd
app/statistics/fixed_wing_adapter.gd
app/statistics/schema.gd
app/economy/incident.gd
app/audio/flight_audio.gd
app/render/hud.gd
app/render/overlays/overlay_manager.gd
app/telemetry/telemetry_service.gd
app/landscapes/catalog.gd
app/landscapes/phoenix_library.gd
app/landscapes/phoenix_flight.gd
""".split()


def git(root: Path, *args: str) -> bytes:
    return subprocess.check_output(["git", "-C", str(root), *args])


def tree(root: Path, ref: str) -> dict[str, str]:
    result = {}
    for row in git(root, "ls-tree", "-r", "-z", ref).split(b"\0"):
        if not row:
            continue
        header, path = row.split(b"\t", 1)
        _mode, kind, oid = header.split()
        if kind == b"blob":
            result[path.decode()] = oid.decode()
    return result


def build_report(root: Path, base: str, release: str) -> dict:
    identities = {
        role: git(root, "rev-parse", "--verify", "--end-of-options", f"{ref}^{{commit}}").decode().strip()
        for role, ref in [("base", base), ("release", release)]
    }
    trees = {role: tree(root, ref) for role, ref in identities.items()}
    blobs: dict[str, bytes] = {}
    sources: dict[str, str] = {}
    rows = []
    for path in PATHS:
        row = {"path": path}
        for role in ["base", "release"]:
            oid = trees[role].get(path)
            if oid is None:
                if role == "base":
                    raise ValueError(f"Audited base path is missing: {path}")
                row[role] = None
                continue
            if oid not in blobs:
                blobs[oid] = git(root, "cat-file", "blob", oid)
            raw = blobs[oid]
            row[role] = {"git_blob": oid, "sha256": hashlib.sha256(raw).hexdigest(),
                         "bytes": len(raw), "lines": len(raw.splitlines())}
            if role == "base":
                sources[path] = raw.decode("utf-8")
        row["comparison"] = ("absent_in_release" if row["release"] is None else
                             "identical" if row["base"]["git_blob"] == row["release"]["git_blob"] else "changed")
        rows.append(row)

    witnesses = []

    def contains(label: str, path: str, *needles: str) -> None:
        text = sources[path]
        witnesses.append({"name": label, "path": path, "ok": all(n in text for n in needles),
                          "lines": [text[:text.index(n)].count("\n") + 1 if n in text else None for n in needles]})

    contains("fixed_clock_and_catchup", "app/project.godot",
             "common/physics_ticks_per_second=240", "common/max_physics_steps_per_frame=12")
    contains("fresh_or_restore_lightweight_bundle", "app/render/auto_graphics_policy.gd",
             '"tree_detail": "simple", "ground_detail": "simple"', '"lens_effects": "off"')
    contains("existing_lightweight_preferences_preserved", "app/app_root.gd",
             "(fresh_install or not recommends_light_graphics) and display_preferences.apply_gpu_defaults")
    contains("five_simulated_second_statistics_schedule", "app/statistics/service.gd",
             "observed_time - checkpoint_time >= 5.0", "snapshot.records = data.records.duplicate(false)",
             "snapshot.sessions = data.sessions.duplicate(true)")
    contains("statistics_worker_already_owns_commit", "app/statistics/writer.gd",
             "var worker := Thread.new()", 'store.call("commit", candidate)', "if not _pending or _thread.is_alive():")
    contains("incident_empty_batch_enters_validation", "app/economy/incident.gd",
             "JSON.stringify(events).to_utf8_buffer().size()", "fresh.sort_custom(")
    contains("simple_ground_has_early_return", "app/render/grass_surface.gdshaderinc",
             "if (openrc_ground_simple)", "return texture(grass, uv).rgb;")
    contains("aircraft_detail_binding_is_imported_only", "app/render/airplane.gd",
             'if manifest.asset.kind == "imported_glb":\n\t\tAircraftDetail.bind(airplane.root, family)')
    contains("calibration_missing_auxiliary_samples_become_zero", "app/render/auto_calibration.gd",
             "_p95(cpu_samples) if cpu_samples.size() >= MIN_SAMPLES else 0.0",
             "_p95(interval_samples) if interval_samples.size() >= MIN_SAMPLES else 0.0")
    contains("compatibility_controller_rejects_no_gain_trial", "app/render/flight_compatibility_resolution.gd",
             "_GAIN_RATIO := 0.95", '_park(viewport, "no_measured_gain")')
    sim = sources["app/sim/simulation.gd"]
    commit = sim[sim.index("func _commit_step("):sim.index("func _native_integrator(")]
    witnesses.append({"name": "step_timer_excludes_publication", "path": "app/sim/simulation.gd",
                      "ok": commit.index("step_usec =") < commit.index("_remember_valid_state()") < commit.index("stepped.emit(")})
    ticks = int(re.search(r"^common/physics_ticks_per_second=(\d+)$", sources["app/project.godot"], re.M).group(1))
    catchup = int(re.search(r"^common/max_physics_steps_per_frame=(\d+)$", sources["app/project.godot"], re.M).group(1))
    return {
        "format": "openrc-low-end-source-audit-v1", "date": "2026-12-07", "identities": identities,
        "method": "Git object identities, SHA-256, source-string witnesses and configuration arithmetic only",
        "runtime_executed": False, "hardware_performance_measured": False,
        "sources": rows, "witnesses": witnesses,
        "derived_not_measured": {
            "configured_physics_hz": ticks, "max_physics_steps_per_frame": catchup,
            "theoretical_catchup_render_fps_floor": ticks / catchup,
            "ticks_per_rendered_frame_at_steady_realtime": {str(fps): ticks / fps for fps in [60, 30, 20]},
            "nominal_pixel_area_fraction": {str(scale): (scale / 100) ** 2 for scale in [100, 85, 75, 67, 50]},
        },
        "ok": all(w["ok"] for w in witnesses),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, default=Path(__file__).resolve().parents[3])
    parser.add_argument("--base", default=BASE)
    parser.add_argument("--release", default=RELEASE)
    parser.add_argument("--out", type=Path, help="New JSON path; existing files are never replaced")
    args = parser.parse_args()
    report = build_report(args.repo, args.base, args.release)
    encoded = json.dumps(report, indent=2, sort_keys=True) + "\n"
    if args.out:
        with args.out.open("x", encoding="utf-8") as target:
            target.write(encoded)
        counts = {kind: sum(r["comparison"] == kind for r in report["sources"])
                  for kind in ["identical", "changed", "absent_in_release"]}
        print(json.dumps({"ok": report["ok"], "sources": len(report["sources"]),
                          "witnesses": len(report["witnesses"]), "comparison": counts,
                          "runtime_executed": False, "out": str(args.out)}))
    else:
        print(encoded, end="")
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
