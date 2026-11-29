"""Exercise the CAM-FPV-07c reduction against small synthetic frame streams."""

import hashlib
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from fpv_summary import BACKENDS, ROLES, summarize
from test_native_summary import valid_report, write_stream_run


def write_json(path, value):
    data = json.dumps(value).encode()
    path.write_bytes(data)
    return hashlib.sha256(data).hexdigest()


class FpvSummaryTests(unittest.TestCase):
    def setUp(self):
        scratch = TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.folder = Path(scratch.name)
        for role in ROLES:
            for backend in BACKENDS:
                self.make_run(role, backend)

    def make_run(self, role, backend):
        path = self.folder / f"{role}-{backend}"
        checked = path / "checked" / "run"
        checked.mkdir(parents=True)
        frame = valid_report(route="benchmark-fpv-" + role)
        frame.update(capture_id=path.name, os_version="fixture", adapter="fixture", graphics_profile={},
                     vsync_mode=1, max_fps=60, screen_refresh_hz=60,
                     scene_at_report=dict(scope="fixture endpoint", landscape_id="club_field", scenery_present=True,
                                          installed_scenery_quality="balanced", requested_scene_detail="medium",
                                          collision_world_status="installed", collision_world_identity="c" * 64,
                                          mesh_lod_threshold_px=1.0))
        frame["raw_metrics"].update(render_cpu_ms=[1., 2., 3., 4.], render_gpu_ms=[0., 2., 3., 4.])
        frame_path, _ = write_stream_run(path, "frames", frame)
        frame_hash = hashlib.sha256(frame_path.read_bytes()).hexdigest()
        resources = write_json(checked / "resources.json", {"capture_id": path.name, "required_coverage": "complete"})
        write_json(checked / "report.json", dict(capture_id=path.name, ok=True, exit_code=0,
                   command=["godot", "--script", "fixture", "--"], resources={"sha256": resources}))
        case = dict(role=role, requested_optics=backend, tape_sha256="a" * 64, tape_ticks=7200, mount="front",
                    consumed_ticks=6240, camera={}, native_optics_loaded=role != "exterior" and backend == BACKENDS[1],
                    main_window_surface_at_start=[2560, 1600], main_window_surface_at_seal=[2560, 1600],
                    post_seal_color_texture_px=[1920, 1200], post_seal_color_texture_msaa=True)
        proof = dict(identity={"backend": "native"}, backend_unchanged=True, backend_domain_guard=True,
                     experimental_native_macos=False, native_coverage_checks=6240, initial_simulation_checkpoint_sha256="start")
        render = dict(start={}, stable=True, contiguous=True, seal_observed=True)
        scenario = dict(seed=1, effective_render=render, solved_start_sha256="trim", collision_world_identity="field",
                        arguments=["--fpv-mount=front", "--fpv-optics=" + backend])
        write_json(path / "health.json", dict(fpv_case=case, backend_proof=proof, scenario=scenario, complete=True,
                   capture_id=path.name, frame_report_sha256=frame_hash, frame_stream_sha256=json.loads(frame_path.read_bytes())["stream"]["sha256"],
                   timing_eligible=True, source_unchanged=True, violations={}, source_digest="source",
                   checkpoints=[{"end_tick": 6000, "sha256": "window"}]))

    def test_positive_timers_and_bound_windows(self):
        result = summarize(self.folder)
        self.assertEqual(result["matched_ticks"], 6000)
        self.assertEqual(len(result["runs"]), 8)
        self.assertEqual(result["runs"][0]["post_seal_color_texture_px"], [1920, 1200])
        self.assertIsNone(result["acquired_drawable_texture_pixels"])
        self.assertEqual(result["runs"][0]["viewport_positive_poll_ms"]["render_gpu_ms"],
                         {"p50": 3., "p95": 4., "p99": 4., "positive_polls": 3, "total_polls": 4})

    def test_refuses_a_diverging_state_window(self):
        path = self.folder / "manual-native_gdextension" / "health.json"
        health = json.loads(path.read_bytes())
        health["checkpoints"][0]["sha256"] = "changed"
        write_json(path, health)
        with self.assertRaisesRegex(ValueError, "checkpoint differs at 6000"):
            summarize(self.folder)

    def test_refuses_a_different_command_tape(self):
        path = self.folder / "fixed-gdscript_reference" / "health.json"
        health = json.loads(path.read_bytes())
        health["fpv_case"]["tape_sha256"] = "b" * 64
        write_json(path, health)
        with self.assertRaisesRegex(ValueError, "tape.*differs"):
            summarize(self.folder)

    def test_refuses_changed_window_surface(self):
        path = self.folder / "fixed-gdscript_reference" / "health.json"
        health = json.loads(path.read_bytes())
        health["fpv_case"]["main_window_surface_at_seal"] = [2880, 1800]
        write_json(path, health)
        with self.assertRaisesRegex(ValueError, "surface changed"):
            summarize(self.folder)


if __name__ == "__main__":
    unittest.main()
