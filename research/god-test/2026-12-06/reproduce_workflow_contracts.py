#!/usr/bin/env python3
"""Offline GOD TEST workflow probes; no app, engine, GPU, or subprocess launch.

Usage: python3 reproduce_workflow_contracts.py --repo /path/to/OpenRCsimulator
All fixture files are created under a temporary directory and then removed. The
only imports beyond the Python standard library are from the specified checkout.
Stdout is a single JSON object; errors that prevent a probe are included there.
"""
from __future__ import annotations

import argparse
import contextlib
import hashlib
import io
import json
from pathlib import Path
import sys
import tempfile
from types import SimpleNamespace
from unittest import mock


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=Path, required=True)
    args = parser.parse_args()
    repo = args.repo.resolve()
    sys.dont_write_bytecode = True
    sys.path.insert(0, str(repo))
    sys.path.insert(0, str(repo / "tools" / "godtest"))
    import catalog
    import godtest
    import runner
    from analysis import report as real_report

    def run_cli(argv):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = godtest.main(argv)
        return code, json.loads(out.getvalue()), err.getvalue().strip()

    def startup_fixture(path, wrapper, engine, *, rendered=False, stopped=False, failure=""):
        """Make a real minimal ineligible report, not a fabricated report result."""
        path.mkdir(parents=True)
        manifest = catalog.scenario("startup", {"headless": not rendered})
        runner.write_json(path / "manifest.requested.json", manifest)
        runner.write_json(path / "manifest.resolved.json", dict(manifest, output_dir=str(path)))
        rows = [
            dict(type="header", format="openrc-frame-stream v1"),
            dict(type="chunk", sequence=0, start_frame=0, frames=2,
                 wall_usec=[16000, 17000], end_usec=[1016000, 1033000],
                 engine_delta_s=[.016, .017],
                 metrics={"phase_index": [0, 0], "render_frames_drawn": [1, 2] if rendered else [0, 0],
                          "render_interval_draws": [int(rendered)] * 2, "render_window_drawable": [int(rendered)] * 2}),
            dict(type="trailer", complete=True, frames=2, chunks=1),
        ]
        raw = b"".join((json.dumps(row) + "\n").encode() for row in rows)
        (path / "frametimes.json.frames.jsonl").write_bytes(raw)
        runner.write_json(path / "frametimes.json", dict(
            format="openrc-godtest-frames-v1", completion_kind="scenario_event", complete=True,
            frames=2, stream=dict(file="frametimes.json.frames.jsonl", frames=2, chunks=1,
                                  complete=True, bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest())))
        phase = dict(name="startup", id="0-0-startup", index=0, cycle=0, requested=True,
                     status="complete", reason="", start_usec=1000000, end_usec=1033000,
                     start_tick=-1, end_tick=-1, wall_seconds=.033, sim_seconds=0,
                     frames=2, rendered=rendered, frame_ms=dict(p50=16, p95=17, p99=17, max=17))
        diagnostics = {key: "matched" for key in (
            "cpu_model", "adapter_name", "adapter_vendor", "adapter_api_version", "os_name",
            "os_version", "rendering_method", "rendering_driver", "vsync_mode", "max_fps",
            "reconstruction_at_start")}
        runner.write_json(path / "runtime.json", dict(
            format="openrc-godtest-runtime-v1", complete=True, execution="completed", data="complete",
            coverage="complete", flight="not_run", phases=[phase],
            metrics=dict(rendered=rendered, requested_resolution_match=True),
            identity=dict(actual_resolution=[1920, 1080], viewport_size=[1920, 1080],
                          selection={}, backend={}, scenery_sha256="same", field={}, diagnostics=diagnostics)))
        runner.write_json(path / "execution.json", dict(
            state="runtime_finished", failure=failure, source_changed=False,
            log=dict(counts=dict(error=0, warning=0), missing_required_text=[]),
            shutdown=dict(stopped=stopped, forced=False, launcher_exit_code=0 if stopped else None),
            engine_files={str(engine): hashlib.sha256(engine.read_bytes()).hexdigest()},
            engine_command_verified=True, engine_files_changed=[], rendering_requested={},
            command=[str(wrapper), "-a", "-s", "screen", str(engine)] if wrapper else [str(engine)], resource_sampling=False))
        frozen = path / "source"
        (frozen / "app/.godot/imported").mkdir(parents=True)
        (frozen / "app/project.godot").write_bytes(b'[application]\nconfig/name="OpenRC Simulator"\n')
        (frozen / "app/.godot/imported/fixture").write_bytes(b"offline import fixture")
        digest = lambda name: hashlib.sha256((frozen / name).read_bytes()).hexdigest()
        files = {"app/project.godot": digest("app/project.godot")}
        imports = {"app/.godot/imported/fixture": digest("app/.godot/imported/fixture")}
        snapshot = dict(format="openrc-godtest-source-v1", root=str(frozen), files=files, imports=imports,
                        source_digest=hashlib.sha256(json.dumps(files, sort_keys=True).encode()).hexdigest(),
                        imported_digest=hashlib.sha256(json.dumps(imports, sort_keys=True).encode()).hexdigest())
        runner.write_json(path / "snapshot.json", snapshot)
        assert runner.check_frozen(snapshot) == []
        return manifest

    with tempfile.TemporaryDirectory(prefix="godtest-workflow-probe-") as tmp:
        root = Path(tmp).resolve()
        suite = root / "suite"
        suite.mkdir()
        wrapper, engine = root / "xvfb-run", root / "fixture-godot"
        wrapper.write_text("fixture; never executed", encoding="utf-8")
        engine.write_text("fixture; never executed", encoding="utf-8")
        original = suite / "001-startup"
        manifest = startup_fixture(original, None, engine)
        prior = real_report(original, write=False)
        entry = dict(run_dir=str(original), scenario="startup", aircraft=manifest["aircraft"])
        index = dict(format="openrc-godtest-suite-v1", suite="quick", complete=False,
                     planned_cases=[manifest], cases=[entry])
        runner.write_json(suite / "suite.json", index)
        calls = []

        def fake_run(item, output, **kwargs):
            calls.append(kwargs)
            return output, {}

        def report_for_retry(path, **kwargs):
            if Path(path).resolve() == original:
                return real_report(path, write=False)
            return dict(run_dir=str(path), scenario="startup", aircraft=manifest["aircraft"],
                        execution="completed", data="valid", coverage="complete", flight="not_run",
                        performance="not_qualified", issues=[], requested_headless=True,
                        rendered=False, rendering=dict(status="not_requested"))

        with mock.patch.object(godtest, "run", side_effect=fake_run), \
             mock.patch.object(godtest, "report", side_effect=report_for_retry), \
             contextlib.redirect_stdout(io.StringIO()):
            try:
                retry_exit = godtest.resume_suite(SimpleNamespace(suite=suite, out=root / "retry"))
                retry_error = None
            except Exception as error:
                retry_exit, retry_error = None, f"{type(error).__name__}: {error}"
        resume_result = dict(
            prior_data=prior["data"], prior_issues=prior["issues"],
            original_shutdown_stopped=False, mock_retry_called=bool(calls),
            selected_wrapper_as_engine=bool(calls and calls[0]["godot"] == str(wrapper)),
            selected_actual_engine=bool(calls and calls[0]["godot"] == str(engine)),
            retry_exit=retry_exit, retry_error=retry_error,
            note="Only the retry call and its new report were mocked; original reducer ran on synthetic artifacts.")

        wrapped_suite = root / "wrapped-suite"
        wrapped_suite.mkdir()
        wrapped_original = wrapped_suite / "001-startup"
        wrapped_manifest = startup_fixture(wrapped_original, wrapper, engine, rendered=True, stopped=True,
                                           failure="offline fixture: retained unsuccessful attempt")
        wrapped_entry = dict(run_dir=str(wrapped_original), scenario="startup", aircraft=wrapped_manifest["aircraft"])
        runner.write_json(wrapped_suite / "suite.json", dict(format="openrc-godtest-suite-v1", suite="quick",
                          complete=True, planned_cases=[wrapped_manifest], cases=[wrapped_entry]))
        wrapped_calls = []

        def wrapped_run(item, output, **kwargs):
            wrapped_calls.append(kwargs)
            return output, {}

        def wrapped_report(path, **kwargs):
            if Path(path).resolve() == wrapped_original:
                return real_report(path, write=False)
            return report_for_retry(path, **kwargs)

        with mock.patch.object(godtest, "run", side_effect=wrapped_run), \
             mock.patch.object(godtest, "report", side_effect=wrapped_report), \
             contextlib.redirect_stdout(io.StringIO()):
            godtest.resume_suite(SimpleNamespace(suite=wrapped_suite, out=root / "wrapped-retry"))
        wrapped_result = dict(original_rendered=True, original_shutdown_stopped=True,
                              selected_wrapper_as_engine=bool(wrapped_calls and wrapped_calls[0]["godot"] == str(wrapper)),
                              selected_actual_engine=bool(wrapped_calls and wrapped_calls[0]["godot"] == str(engine)),
                              note="Valid frozen hashes; retry itself mocked, no wrapper or engine executed.")

        index["planned_cases"] = [manifest, manifest]
        runner.write_json(suite / "suite.json", index)
        try:
            godtest.resume_suite(SimpleNamespace(suite=suite, out=root / "partial-retry"))
            partial_error = None
        except Exception as error:
            partial_error = f"{type(error).__name__}: {error}"

        render_code, render_plan, _ = run_cli([
            "performance-tour", "--rendering-method", "gl_compatibility", "--rendering-driver", "vulkan", "--dry-run"])
        try:
            runner.rendering_options(render_plan["cases"][0], host_platform="linux")
            rendering_error = None
        except ValueError as error:
            rendering_error = str(error)
        matrix_code, matrix_plan, _ = run_cli(["matrix", "--time", "night", "--dry-run"])
        first = matrix_plan["cases"][0]

        car_manifest = root / "car.json"
        runner.write_json(car_manifest, catalog.scenario("nitro-drive"))
        manifest_code, manifest_plan, _ = run_cli(["run", "smoke", "--manifest", str(car_manifest), "--dry-run"])

        result = dict(
            method="Python-only temporary artifacts and mocked retry; no app/process launched",
            repository=str(repo), resume=resume_result, wrapped_engine_resume=wrapped_result,
            incomplete_quick_suite=dict(planned_count=2, recorded_case_count=1, resume_error=partial_error),
            invalid_renderer_dry_run=dict(exit=render_code,
                managed_admission=render_plan["managed_admission"], runner_validation_error=rendering_error),
            matrix_override=dict(exit=matrix_code, case_id=first["id"], actual_time=first["time"]),
            manifest_precedence=dict(exit=manifest_code, positional_scenario="smoke",
                                     effective_scenario=manifest_plan["cases"][0]["id"],
                                     effective_vehicle=manifest_plan["cases"][0]["aircraft"]))
        print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
