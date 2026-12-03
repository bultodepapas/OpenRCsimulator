#!/usr/bin/env python3
"""NK-10 ledger: transform fixtures for every supported shape and refusal, plus an optional real Godot run.

The Godot run needs OPENRC_LEDGER_GODOT (engine path) and OPENRC_LEDGER_SCRATCH (an existing directory outside
the repository, not on C:); it builds a tiny disposable project there and runs it through the checked runner.
"""
from __future__ import annotations

import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]


def _load(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


instrument = _load("nk10_instrument", HERE / "instrument.py")
InstrumentError = instrument.InstrumentError


def temporary() -> tempfile.TemporaryDirectory:
    """Small fixture trees; OPENRC_LEDGER_SCRATCH keeps them off C: on the owner's workstation."""
    return tempfile.TemporaryDirectory(prefix="nk10-test-", dir=os.environ.get("OPENRC_LEDGER_SCRATCH") or None)


class AnyDrive:
    """Fixture copies may live in a C: temporary directory on Windows CI; the rule itself is tested separately."""

    def __enter__(self):
        self.saved = instrument.FORBIDDEN_DRIVES
        instrument.FORBIDDEN_DRIVES = ()

    def __exit__(self, *_):
        instrument.FORBIDDEN_DRIVES = self.saved


def wrap(text: str, *names: str) -> str:
    return instrument.transform_source(text, [(n, i, f"fixture.{n}") for i, n in enumerate(names)], "fixture.gd").text


class TransformShapes(unittest.TestCase):
    def test_simple_typed_return_and_header_const(self):
        out = wrap("extends Node\n\nfunc f(a: int, b := 2) -> int:\n\treturn a + b\n", "f")
        self.assertEqual(out.splitlines()[1], instrument.CONST_LINE)
        self.assertIn("func f(a: int, b := 2) -> int:\n\t__Ledger.enter(0)\n"
                      "\tvar __ledger_value: int = __ledger_f(a, b)\n\t__Ledger.leave(0)\n\treturn __ledger_value\n", out)
        self.assertIn("func __ledger_f(a: int, b := 2) -> int:\n\treturn a + b", out)
        self.assertEqual(out.count(instrument.CONST_LINE), 1)

    def test_void_static_untyped_and_variant(self):
        text = ("class_name Thing\nextends RefCounted\n\n"
                "static func s(x: float) -> void:\n\tpass\n\n"
                "func u(x):\n\treturn x\n\n"
                "func v() -> Variant:\n\treturn null\n")
        out = wrap(text, "s", "u", "v")
        lines = out.splitlines()
        self.assertEqual(lines[2], instrument.CONST_LINE)
        self.assertIn("static func s(x: float) -> void:\n\t__Ledger.enter(0)\n\t__ledger_s(x)\n\t__Ledger.leave(0)\n\n", out)
        self.assertIn("static func __ledger_s(x: float) -> void:", out)
        self.assertIn("\tvar __ledger_value: Variant = __ledger_u(x)\n", out)
        self.assertIn("\tvar __ledger_value: Variant = __ledger_v()\n", out)

    def test_multiline_signature_defaults_with_brackets_and_strings(self):
        text = ('extends Node\n\n'
                'func g(a: Array[Dictionary],  # first\n'
                '\t\tb: String = "x, y)",\n'
                '\t\tc := Vector2(1, 2),\n'
                '\t) -> Array[Dictionary]:\n'
                '\treturn a\n')
        out = wrap(text, "g")
        self.assertIn('func g(a: Array[Dictionary],  # first\n\t\tb: String = "x, y)",\n\t\tc := Vector2(1, 2),\n'
                      '\t) -> Array[Dictionary]:\n\t__Ledger.enter(0)\n'
                      '\tvar __ledger_value: Array[Dictionary] = __ledger_g(a, b, c)\n', out)
        self.assertIn("func __ledger_g(a: Array[Dictionary],  # first", out)

    def test_doc_comments_and_annotations_stay_with_the_original(self):
        text = ("extends Node\n\nvar x := 1\n\n## Docs.\n@warning_ignore(\"unused_parameter\")\n"
                "func h(_p: int) -> void:\n\tpass\n")
        out = wrap(text, "h")
        wrapper = out.index("func h(")
        original = out.index("func __ledger_h(")
        self.assertLess(wrapper, out.index("## Docs."))
        self.assertLess(out.index("## Docs."), original)
        self.assertLess(out.index("@warning_ignore"), original)
        self.assertGreater(out.index("@warning_ignore"), wrapper)

    def test_space_indentation_is_reused(self):
        out = wrap("extends Node\nfunc f() -> void:\n    pass\n", "f")
        self.assertIn("func f() -> void:\n    __Ledger.enter(0)\n    __ledger_f()\n", out)

    def test_inline_body_and_tool_annotation(self):
        out = wrap("@tool\nextends Node\nfunc f() -> int: return 1\n", "f")
        self.assertEqual(out.splitlines()[:3], ["@tool", "extends Node", instrument.CONST_LINE])
        self.assertIn("func __ledger_f() -> int: return 1", out)

    def test_nested_function_in_an_inner_class_does_not_count_as_top_level(self):
        text = "extends Node\nfunc f() -> void:\n\tpass\nclass Inner:\n\tfunc f() -> void:\n\t\tpass\n"
        out = wrap(text, "f")
        self.assertIn("class Inner:\n\tfunc f() -> void:", out)
        self.assertEqual(out.count("func __ledger_f("), 1)

    def test_strings_and_lambdas_do_not_confuse_the_scanner(self):
        text = ('extends Node\nconst DOC := """\nfunc f():\n"""\n'
                'func f() -> void:\n\tvar l := func(x): return x\n\tprint("await super(")\n')
        out = wrap(text, "f")
        self.assertEqual(out.count("func __ledger_f("), 1)

    def test_crlf_is_preserved(self):
        out = wrap("extends Node\r\nfunc f() -> void:\r\n\tpass\r\n", "f")
        self.assertNotIn("\n", out.replace("\r\n", ""))

    def test_kernel_calls_are_reported(self):
        result = instrument.transform_source(
            "extends Node\nfunc f() -> bool:\n\treturn _native.has_method(&\"x\") and _native.stage_hull_guard(1) \\\n"
            "\t\tand checker.state_valid(2)\n", [("f", 0, "f")], "k.gd")
        self.assertEqual(result.functions[0]["kernel_calls"], ["stage_hull_guard", "state_valid"])

    def test_multiple_functions_keep_their_indices(self):
        out = wrap("extends Node\nfunc a() -> void:\n\tb()\nfunc b() -> void:\n\tpass\n", "a", "b")
        self.assertIn("__Ledger.enter(0)\n\t__ledger_a()", out)
        self.assertIn("__Ledger.enter(1)\n\t__ledger_b()", out)


class TransformRefusals(unittest.TestCase):
    def refused(self, text: str, name: str, fragment: str):
        with self.assertRaises(InstrumentError) as caught:
            wrap(text, name)
        self.assertIn("fixture.gd", str(caught.exception))
        self.assertIn(fragment, str(caught.exception))

    def test_not_found(self):
        self.refused("extends Node\nfunc g() -> void:\n\tpass\n", "f", "not found")

    def test_found_twice(self):
        self.refused("extends Node\nfunc f() -> void:\n\tpass\nfunc f() -> void:\n\tpass\n", "f", "2 times")

    def test_await(self):
        self.refused("extends Node\nfunc f() -> void:\n\tawait get_tree().process_frame\n", "f", "await")

    def test_inner_class_only(self):
        self.refused("extends Node\nclass Inner:\n\tfunc f() -> void:\n\t\tpass\n", "f", "inner class")

    def test_already_instrumented(self):
        once = wrap("extends Node\nfunc f() -> void:\n\tpass\n", "f")
        self.refused(once, "f", "already instrumented")

    def test_setter_and_getter(self):
        self.refused("extends Node\nvar x: int:\n\tset = _set_x\nfunc _set_x(v: int) -> void:\n\tx = v\n",
                     "_set_x", "setter/getter")
        self.refused("extends Node\nvar x: int: get = _get_x\nfunc _get_x() -> int:\n\treturn 1\n",
                     "_get_x", "setter/getter")

    def test_implicit_super_call(self):
        self.refused("extends Node\nfunc _ready() -> void:\n\tsuper()\n", "_ready", "super()")

    def test_rpc_and_variadic(self):
        self.refused("extends Node\n@rpc(\"any_peer\")\nfunc f() -> void:\n\tpass\n", "f", "@rpc")
        self.refused("extends Node\nfunc f(a, ...rest: Array) -> void:\n\tpass\n", "f", "variadic")

    def test_refusal_writes_nothing(self):
        with temporary() as directory, AnyDrive():
            source = Path(directory) / "src"
            (source / "app").mkdir(parents=True)
            (source / "app/project.godot").write_text("config_version=5\n")
            (source / "app/a.gd").write_text("extends Node\nfunc ok() -> void:\n\tpass\n")
            (source / "app/b.gd").write_text("extends Node\nfunc bad() -> void:\n\tawait get_tree().process_frame\n")
            buckets = Path(directory) / "buckets.json"
            buckets.write_text(json.dumps({"format": instrument.BUCKETS_FORMAT, "root": "a.ok", "buckets": [
                {"id": "a.ok", "group": "transaction", "file": "app/a.gd", "function": "ok"},
                {"id": "b.bad", "group": "session", "file": "app/b.gd", "function": "bad"}]}))
            dest = Path(directory) / "copy"
            code = instrument.main(["--source", str(source), "--dest", str(dest), "--buckets", str(buckets)])
            self.assertEqual(code, 1)
            self.assertFalse(dest.exists())
            self.assertEqual((source / "app/a.gd").read_text(), "extends Node\nfunc ok() -> void:\n\tpass\n")


class CopyAndTable(unittest.TestCase):
    def test_copy_manifest_table_and_receipt_rebinding(self):
        with temporary() as directory, AnyDrive():
            source = Path(directory) / "src"
            (source / "app/sim").mkdir(parents=True)
            (source / "app/native/kernel").mkdir(parents=True)
            (source / "research/performance").mkdir(parents=True)
            (source / "research/performance/session_probe.gd").write_text("extends SceneTree\n")
            (source / "app/project.godot").write_text("config_version=5\n")
            sim = "extends Node\nfunc step() -> void:\n\t_native.integrate_tick()\n"
            (source / "app/sim/s.gd").write_bytes(sim.encode())
            digest = instrument.sha256_bytes(sim.encode())
            receipt = {"format": "openrc-native-kernel-receipt", "platforms": {"windows": {
                "mirrored_sources": {"app/sim/s.gd": digest, "app/other.gd": "f" * 64}}}}
            (source / "app/native/kernel/build-receipt-windows.json").write_text(json.dumps(receipt))
            buckets = Path(directory) / "buckets.json"
            buckets.write_text(json.dumps({"format": instrument.BUCKETS_FORMAT, "root": "sim.step", "buckets": [
                {"id": "sim.step", "group": "transaction", "file": "app/sim/s.gd", "function": "step",
                 "kernel_methods": ["state_valid"]}]}))
            dest = Path(directory) / "copy"
            self.assertEqual(instrument.main(["--source", str(source), "--dest", str(dest), "--buckets", str(buckets)]), 0)
            manifest = json.loads((dest / "ledger-manifest.json").read_text())
            self.assertEqual(manifest["files"]["app/sim/s.gd"]["before_sha256"], digest)
            after = manifest["files"]["app/sim/s.gd"]["after_sha256"]
            self.assertEqual(instrument.sha256_file(dest / "app/sim/s.gd"), after)
            self.assertEqual(manifest["buckets"][0]["kernel_methods"], ["integrate_tick", "state_valid"])
            rebound = json.loads((dest / "app/native/kernel/build-receipt-windows.json").read_text())
            self.assertEqual(rebound["platforms"]["windows"]["mirrored_sources"],
                             {"app/sim/s.gd": after, "app/other.gd": "f" * 64})
            self.assertEqual((source / "app/sim/s.gd").read_bytes(), sim.encode())
            table = (dest / "app/__ledger/ledger_table.gd").read_text()
            self.assertIn("const ROOT := 0", table)
            for name in ("ledger_runtime.gd", "ledger_probe.gd", "session_probe.gd"):
                self.assertTrue((dest / "app/__ledger" / name).is_file())
            # A second copy into the same place is refused, as is a stale receipt.
            self.assertEqual(instrument.main(["--source", str(source), "--dest", str(dest), "--buckets", str(buckets)]), 1)
            receipt["platforms"]["windows"]["mirrored_sources"]["app/sim/s.gd"] = "0" * 64
            (source / "app/native/kernel/build-receipt-windows.json").write_text(json.dumps(receipt))
            self.assertEqual(instrument.main(["--source", str(source), "--dest", str(Path(directory) / "copy2"),
                                              "--buckets", str(buckets)]), 1)

    def test_destination_rules(self):
        with temporary() as directory:
            source = Path(directory)
            with self.assertRaises(InstrumentError):
                instrument.validate_destination(source, source / "inside")
            with self.assertRaisesRegex(InstrumentError, "C:"):
                instrument.validate_destination(source, Path("C:/openrc-ledger-copy"))

    def test_committed_bucket_table_matches_the_source(self):
        table = instrument.load_buckets(HERE / "buckets.json")
        results, _ = instrument.plan_copy(ROOT, table)
        groups = {row["group"] for row in table["buckets"]}
        self.assertEqual(groups, set(instrument.GROUPS))
        self.assertEqual(sum(len(r.functions) for r in results.values()), len(table["buckets"]))
        root = next(row for row in table["buckets"] if row["id"] == table["root"])
        self.assertEqual((root["file"], root["function"]), ("app/sim/simulation.gd", "step"))
        self.assertEqual(table["tick_entries"], ["flight_session._physics_process"])
        text, _ = instrument.generated_table(table, results)
        index = [row["id"] for row in table["buckets"]].index("flight_session._physics_process")
        self.assertIn(f"const TICK_ENTRIES := [{index}]", text)

    def test_tick_entries_must_name_non_root_buckets(self):
        with temporary() as directory:
            path = Path(directory) / "buckets.json"
            for entries in (["a.root"], ["missing"]):
                path.write_text(json.dumps({"format": instrument.BUCKETS_FORMAT, "root": "a.root",
                                            "tick_entries": entries, "buckets": [
                                                {"id": "a.root", "group": "transaction", "file": "app/a.gd",
                                                 "function": "root"}]}))
                with self.assertRaisesRegex(InstrumentError, "tick_entries"):
                    instrument.load_buckets(path)


def make_link(link: Path, target: Path) -> None:
    """A directory symlink, or on Windows a junction when symlinks need a privilege; SkipTest if neither works."""
    try:
        os.symlink(target, link, target_is_directory=target.is_dir())
        return
    except (OSError, NotImplementedError):
        pass
    if os.name == "nt" and target.is_dir():
        try:
            import _winapi
            _winapi.CreateJunction(str(target), str(link))
            return
        except (ImportError, OSError):
            pass
    raise unittest.SkipTest("this OS user cannot create symbolic links or junctions")


class Links(unittest.TestCase):
    def source_tree(self, base: Path) -> tuple[Path, Path]:
        source = base / "src"
        (source / "app/native/kernel").mkdir(parents=True)
        (source / "app/.godot").mkdir()
        (source / "research/performance").mkdir(parents=True)
        (source / "research/performance/session_probe.gd").write_text("extends SceneTree\n")
        (source / "app/project.godot").write_text("config_version=5\n")
        (source / "app/a.gd").write_bytes(b"extends Node\nfunc root() -> void:\n\tpass\n")
        buckets = base / "buckets.json"
        buckets.write_text(json.dumps({"format": instrument.BUCKETS_FORMAT, "root": "a.root", "buckets": [
            {"id": "a.root", "group": "transaction", "file": "app/a.gd", "function": "root"}]}))
        return source, buckets

    def test_links_under_native_or_the_import_cache_are_refused(self):
        for where in ("app/native/kernel/linked", "app/.godot/imported", "app/native"):
            with temporary() as directory, AnyDrive():
                base = Path(directory)
                source, buckets = self.source_tree(base)
                outside = base / "outside"
                outside.mkdir()
                link = source / where
                if link.exists():
                    shutil.rmtree(link)
                make_link(link, outside)
                self.assertTrue(instrument.is_link(link))
                with self.assertRaisesRegex(InstrumentError, "symbolic link or junction"):
                    instrument.refuse_links(source / "app")
                dest = base / "copy"
                self.assertEqual(instrument.main(["--source", str(source), "--dest", str(dest),
                                                  "--buckets", str(buckets)]), 1)
                self.assertFalse(dest.exists())
                self.assertEqual(list(outside.iterdir()), [])

    def test_a_plain_tree_has_no_links(self):
        with temporary() as directory:
            source, _ = self.source_tree(Path(directory))
            instrument.refuse_links(source / "app")
            self.assertFalse(instrument.is_link(source / "app/native"))

    def test_writes_must_resolve_inside_dest(self):
        with temporary() as directory:
            base = Path(directory)
            dest = base / "dest"
            (dest / "app").mkdir(parents=True)
            self.assertEqual(instrument.ensure_inside(dest, dest / "app/new.gd"), dest / "app/new.gd")
            with self.assertRaisesRegex(InstrumentError, "outside --dest"):
                instrument.ensure_inside(dest, dest / ".." / "escape.gd")
            outside = base / "outside"
            outside.mkdir()
            make_link(dest / "app/native", outside)
            with self.assertRaisesRegex(InstrumentError, "outside --dest"):
                instrument.ensure_inside(dest, dest / "app/native/kernel/build-receipt.json")


@unittest.skipUnless(os.environ.get("OPENRC_LEDGER_GODOT") and os.environ.get("OPENRC_LEDGER_SCRATCH"),
                     "set OPENRC_LEDGER_GODOT and OPENRC_LEDGER_SCRATCH for the real Godot run")
class GodotRuntime(unittest.TestCase):
    NAMES = ["root", "child", "leaf", "static_child", "untyped_nothing", "untyped_value", "threaded"]

    # No callback-group bucket runs directly under the root here: the stub's kernel figures are invented, so a
    # callback child of the root would make the transition residual meaningless.
    GROUPS = ["transaction", "session", "session", "crossing", "session", "callback", "session"]

    @classmethod
    def setUpClass(cls):
        cls.godot = Path(os.environ["OPENRC_LEDGER_GODOT"]).resolve()
        scratch = Path(os.environ["OPENRC_LEDGER_SCRATCH"]).resolve()
        if scratch.is_relative_to(ROOT) or scratch.drive.upper() == "C:":
            raise unittest.SkipTest("OPENRC_LEDGER_SCRATCH must be outside the repository and off C:")
        cls.project = project = Path(tempfile.mkdtemp(prefix="nk10-fixture-", dir=scratch))
        (project / "project.godot").write_text('config_version=5\n[application]\nconfig/name="NK10 ledger fixture"\n')
        table = {"format": instrument.BUCKETS_FORMAT, "root": "fixture.root", "tick_entries": ["fixture.threaded"],
                 "buckets": [{"id": f"fixture.{n}", "group": g, "file": "app/fixture.gd", "function": n,
                              "kernel_methods": ["integrate_tick"] if n == "root" else
                              ["state_valid"] if n == "static_child" else []}
                             for n, g in zip(cls.NAMES, cls.GROUPS)]}
        result = instrument.transform_source((HERE / "fixtures/ledger_fixture.gd").read_text(),
                                             [(n, i, f"fixture.{n}") for i, n in enumerate(cls.NAMES)], "fixture.gd")
        (project / "fixture.gd").write_text(result.text)
        ledger = project / "__ledger"
        ledger.mkdir()
        text, _ = instrument.generated_table(table, {"app/fixture.gd": result})
        (ledger / "ledger_table.gd").write_text(text)
        shutil.copy2(HERE / "ledger_runtime.gd", ledger / "ledger_runtime.gd")
        shutil.copy2(HERE / "ledger_probe.gd", ledger / "ledger_probe.gd")
        shutil.copy2(HERE / "fixtures/session_probe_stub.gd", ledger / "session_probe.gd")
        shutil.copy2(HERE / "fixtures/ledger_fixture_runner.gd", project / "runner.gd")
        cls.runner = _load("nk10_run_checked", ROOT / "tools/godot/run_checked.py")

    @classmethod
    def tearDownClass(cls):
        if not os.environ.get("OPENRC_LEDGER_KEEP"):
            shutil.rmtree(cls.project, ignore_errors=True)

    def run_godot(self, script: str, switch: str | None, required: str, *user: str, project: Path | None = None,
                  kernel: str | None = None) -> dict:
        switches = {"OPENRC_LEDGER": switch, "OPENRC_LEDGER_KERNEL": kernel}
        previous = {key: os.environ.get(key) for key in switches}
        for key, value in switches.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value
        try:
            command = [str(self.godot), "--headless", "--path", str(project or self.project), "--audio-driver", "Dummy",
                       "--script", script]
            report = self.runner.run_checked(command + (["--", *user] if user else []), self.project / "checks",
                                             label=f"ledger-{switch}-{kernel}", timeout=120, required=[required])
        finally:
            for key, value in previous.items():
                if value is None:
                    os.environ.pop(key, None)
                else:
                    os.environ[key] = value
        log = Path(report["log"]).read_text(encoding="utf-8", errors="replace")
        self.assertTrue(report["ok"], f"checked run failed ({report['reason']}):\n{log[-4000:]}")
        return report

    def test_wrappers_run_and_exclusive_times_close(self):
        for switch in ("1", "0"):
            self.run_godot("res://runner.gd", switch,
                           f"LEDGER_FIXTURE PASS enabled={'true' if switch == '1' else 'false'}")

    def test_ledger_probe_run_set_reduces_with_three_overheads(self):
        reduce = _load("nk10_reduce", HERE / "reduce.py")
        args = ("--sample-ticks=360", "--warmup-ticks=10")
        runs = {"probe": ("1", None), "kernel_off": ("1", "0"), "off": ("0", None)}
        outputs = {}
        for label, (switch, kernel) in runs.items():
            output = self.project / f"probe-{label}.json"
            self.run_godot("res://__ledger/ledger_probe.gd", switch, "ledger probe: complete",
                           f"--output={output}", *args, kernel=kernel)
            outputs[label] = reduce.load(output)
        pristine_path = self.project / "pristine.json"
        self.run_godot("res://__ledger/session_probe.gd", None, "session probe:", f"--output={pristine_path}", *args)
        pristine = json.loads(pristine_path.read_text())
        self.assertEqual([outputs[k]["nk10_ledger"]["kernel_timing"] for k in runs], ["on", "off", "off"])
        timed = outputs["probe"]
        extra = timed["nk10_ledger"]
        self.assertEqual(timed["completed"]["sample_ticks"], 360)
        self.assertEqual(extra["window"]["sample_ticks"], 360)
        self.assertEqual(extra["method_stats_source"], "NativeStage")
        self.assertEqual(extra["ledger"]["calls"][0], 360)  # warmup excluded by the reset
        self.assertEqual(extra["ledger"]["calls"][6], 360)  # threaded(): the stub's session work, outside the root
        self.assertEqual(extra["ledger"]["root_calls"][6], 0)
        self.assertEqual(extra["method_stats"]["calls"], [360, 360])
        self.assertEqual(outputs["kernel_off"]["nk10_ledger"]["method_stats"]["calls"], [0, 0])
        for other in (outputs["kernel_off"], outputs["off"], pristine):
            self.assertEqual(timed["fingerprint"], other["fingerprint"])
        row = reduce.reduce(timed, outputs["off"], pristine, outputs["kernel_off"])
        self.assertEqual(row["errors"], [])
        self.assertFalse(row["closure"]["within_root"]["flag"])
        self.assertEqual(row["closure"]["within_root"]["relative_difference"], 0)
        self.assertEqual(row["tick"]["gate_p_root"]["batches"], 3)
        self.assertEqual(row["tick"]["gate_p_pristine_tick"]["batches"], 3)
        self.assertAlmostEqual(row["kernel"]["self_usec_per_tick"], 30.5)  # 40 - 10 - 0.5, plus 1
        lines = row["split"]["lines"]
        self.assertAlmostEqual(lines["kernel_from_transaction"]["usec_per_tick"], 30.0)
        self.assertAlmostEqual(lines["step_callback_transition"]["usec_per_tick"], 10.0)
        self.assertAlmostEqual(lines["kernel_from_crossing"]["usec_per_tick"], 1.0)
        self.assertAlmostEqual(row["split"]["partition_sum_usec_per_tick"], row["split"]["ledger_exclusive_usec_per_tick"])
        coverage = row["closure"]["coverage"]
        self.assertEqual(coverage["tick_entries"], ["fixture.threaded"])
        self.assertTrue(coverage["root_inline_flag"])  # busy(200) in the root's own body is about a quarter of the tick
        overhead = row["overhead"]
        for key in ("gdscript_wrappers_usec_per_tick", "gdscript_timing_usec_per_tick", "kernel_timers_usec_per_tick"):
            self.assertIsNotNone(overhead[key]["simulation_mean"], key)
        with self.assertRaisesRegex(reduce.ReduceError, "kernel-off"):
            reduce.reduce(timed, kernel_off=outputs["off"])
        self.assertIn("Gate P", reduce.markdown(row))

    # Instrumented app files whose preload closure holds scripts only, so a tiny project needs no import.
    SUBSET = ["sim/simulation.gd", "physics/glow/flight.gd", "render/engine_audio.gd",
              "sim/rotorcraft_recorder.gd", "statistics/fixed_wing_adapter.gd"]

    @staticmethod
    def preload_closure(starts: list[str]) -> set[str]:
        pattern = re.compile(r'(?:preload|load)\(\s*"([^"]+)"')
        seen, todo = set(), list(starts)
        while todo:
            relative = todo.pop()
            if relative in seen:
                continue
            seen.add(relative)
            if not relative.endswith(".gd"):
                raise AssertionError(f"closure reaches a non-script resource: {relative}")
            for found in pattern.findall((ROOT / "app" / relative).read_text(encoding="utf-8")):
                todo.append(found[len("res://"):] if found.startswith("res://")
                            else (Path(relative).parent / found).as_posix())
        return seen

    def test_real_app_subset_compiles_and_steps_identically(self):
        table = instrument.load_buckets(HERE / "buckets.json")
        results, _ = instrument.plan_copy(ROOT, table)
        table_text, _ = instrument.generated_table(table, results)
        closure = self.preload_closure(self.SUBSET + ["physics/math3d.gd", "physics/rigid_body.gd"])
        outputs = {}
        for label in ("pristine", "instrumented"):
            project = self.project / f"subset-{label}"
            for relative in closure:
                target = project / relative
                target.parent.mkdir(parents=True, exist_ok=True)
                transformed = results.get(f"app/{relative}") if label == "instrumented" else None
                target.write_bytes(transformed.text.encode() if transformed else (ROOT / "app" / relative).read_bytes())
            (project / "project.godot").write_text('config_version=5\n[application]\nconfig/name="NK10 subset"\n')
            shutil.copy2(HERE / "fixtures/app_subset_runner.gd", project / "runner.gd")
            if label == "instrumented":
                (project / "__ledger").mkdir()
                (project / "__ledger/ledger_table.gd").write_text(table_text)
                shutil.copy2(HERE / "ledger_runtime.gd", project / "__ledger/ledger_runtime.gd")
            report = self.run_godot("res://runner.gd", "1", "APP_SUBSET ",
                                    "--scripts=" + ",".join(f"res://{s}" for s in self.SUBSET), project=project)
            log = Path(report["log"]).read_text(encoding="utf-8", errors="replace")
            line = next(l for l in log.splitlines() if l.startswith("APP_SUBSET "))
            outputs[label] = json.loads(line[len("APP_SUBSET "):])
        pristine, instrumented = outputs["pristine"], outputs["instrumented"]
        self.assertEqual(pristine["compiled"], {f"res://{s}": True for s in self.SUBSET})
        self.assertEqual(instrumented["compiled"], pristine["compiled"])
        self.assertEqual((pristine["tick"], pristine["fault"], pristine["observed"]), (480, "", 481))  # reset publishes
        self.assertEqual(instrumented["fingerprint"], pristine["fingerprint"])
        self.assertEqual((instrumented["tick"], instrumented["fault"], instrumented["observed"]), (480, "", 481))
        ledger = instrumented["ledger"]
        index = {name: i for i, name in enumerate(ledger["names"])}
        for name in ("simulation.step", "simulation._commit_step", "simulation._remember_valid_state",
                     "simulation._configuration_is_valid", "simulation._refresh_inertia_inverse"):
            self.assertEqual(ledger["calls"][index[name]], 480, name)
        self.assertEqual(len(ledger["root_samples_usec"]), 480)
        self.assertEqual(sum(ledger["root_exclusive_usec"]), ledger["root_inclusive_usec"][ledger["root"]])
        self.assertEqual((ledger["unbalanced"], ledger["open_depth"]), (0, 0))


if __name__ == "__main__":
    unittest.main()
