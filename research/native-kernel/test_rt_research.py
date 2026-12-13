"""Exercise the private RT route without an installed kernel or a GPU."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch


SPEC = importlib.util.spec_from_file_location("rt_gate", Path(__file__).with_name("rt_research.py"))
gate = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(gate)


class IsolatedProject(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        root = Path(scratch.name).resolve()
        self.project = root / "tmp/copy/app"
        for project in [root / "app", self.project]:
            project.mkdir(parents=True)
            for name in ("project.godot", "i18n/fonts.gd", "render/pipeline_cache_gate.gd"):
                (project / name).parent.mkdir(exist_ok=True)
                (project / name).write_text("project")
        context = patch.object(gate, "ROOT", root)
        context.start()
        self.addCleanup(context.stop)

    def test_only_a_fresh_private_project(self):
        gate.check_destination(self.project)
        for path in [gate.ROOT / "app", self.project / "../../../app"]:
            with self.assertRaises(ValueError):
                gate.check_destination(path)
        (self.project / ".godot").mkdir()
        for name in (".godot/extension_list.cfg", "override.cfg", "project.binary"):
            target = self.project / name
            target.touch()
            with self.subTest(name=name), self.assertRaises(ValueError):
                gate.check_destination(self.project)
            target.unlink()
        (self.project / "native").mkdir()
        with self.assertRaises(ValueError):
            gate.check_destination(self.project)

    def test_wrong_project_or_editor(self):
        settings = self.project / "project.godot"
        settings.write_text("different")
        with self.assertRaisesRegex(ValueError, "settings"):
            gate.check_destination(self.project)
        with self.assertRaisesRegex(ValueError, "frozen editor"):
            gate.validate_engine(settings, settings)

    def test_trial_binds_command_hashes_and_checked_run(self):
        key = "stage_oracle"
        editor = gate.ROOT / "editor"
        trial = self.project.parent / "reports"
        checks = trial / "checks"
        checks.mkdir(parents=True)
        (trial / "lib").mkdir()
        binary = trial / "lib" / ("lib" + gate.build.NAME + ".so")
        binary.write_text("library")
        path = trial / "stage-1.json"
        descriptor = trial / (gate.build.NAME + ".gdextension")
        descriptor.write_text("descriptor")
        (gate.ROOT / descriptor.name).write_text("descriptor")
        harness = self.project.parent / "research/native-kernel" / gate.build.ORACLE_SCRIPTS[key]
        harness.parent.mkdir(parents=True)
        harness.write_text("harness")
        log = checks / "run.log"
        log.write_text("run")
        report = checks / "report.json"
        command = [str(editor), "--headless", "--path", str(self.project), "--audio-driver", "Dummy",
                   "--script", str(harness), "--", f"--extension={descriptor}", f"--output={path}", "--states=12000"]
        checked = dict(command=command, report=str(report), log=str(log), log_sha256=gate.sha(log))
        report.write_text(json.dumps(checked))
        sha = gate.sha(binary)
        sources = {"res://project.godot": gate.sha(self.project / "project.godot")}
        data = dict(format="example", harness_sources={str(harness.relative_to(self.project.parent)): gate.sha(harness)},
                    sources=sources, sources_after=sources, reference_sources_before=sources, reference_sources_after=sources,
                    binary_sha256_before=sha, binary_sha256_after=sha, build_receipt={"mutant": False},
                    total={"compared": 1}, run_valid=True, verdict="pass", engine=gate.VERSION,
                    engine_sha256_before=gate.EDITOR, engine_sha256_after=gate.EDITOR,
                    engine_executable_sha256_before=gate.EDITOR, engine_executable_sha256_after=gate.EDITOR,
                    checked_run=checked, project=str(self.project))
        official = gate.ROOT / "stage-0.json"
        official.write_text(json.dumps(data))
        record = dict(results=official.name, results_sha256=gate.sha(official))

        def run(**changes):
            path.write_text(json.dumps({**data, **changes}))
            return gate.verify_trial(key, record, path, editor, self.project, gate.EDITOR)

        with patch.object(gate.build, "TOOL_ROOT", gate.ROOT), patch.object(gate.build, "verification_error", return_value="") as verify:
            self.assertEqual(run()["results_sha256"], gate.sha(path))
            verify.assert_called_once_with(key, data)
            for field in ("total", "sources", "harness_sources", "build_receipt", "binary_sha256_before",
                          "engine_executable_sha256_after", "engine_sha256_before", "project"):
                with self.subTest(field=field), self.assertRaises(ValueError):
                    run(**{field: "different"})
            for target in (harness, binary, descriptor, log, self.project / "project.godot", official):
                previous = target.read_text()
                target.write_text("changed")
                with self.subTest(file=target), self.assertRaises(ValueError):
                    run()
                target.write_text(previous)
            command[-1] = "--states=1"
            report.write_text(json.dumps(checked))
            with self.assertRaisesRegex(ValueError, "command"):
                run()


if __name__ == "__main__":
    unittest.main()
