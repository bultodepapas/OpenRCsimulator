#!/usr/bin/env python3
"""NK-10 ledger: reducer arithmetic on synthetic probe output (partition, closure, coverage, Gate P, overheads) and
the identity check."""
from __future__ import annotations

import copy
import importlib.util
import json
import os
from pathlib import Path
import sys
import tempfile
import unittest

HERE = Path(__file__).resolve().parent


def _load(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


reduce = _load("nk10_reduce", HERE / "reduce.py")
verify = _load("nk10_verify", HERE / "verify_identical.py")
TICKS = 240


def bucket(index, ident, group, kernel=()):
    return {"index": index, "id": ident, "group": group, "file": "app/x.gd", "function": ident.split(".")[-1],
            "kernel_methods": list(kernel)}


def set_method(probe: dict, name: str, **values) -> None:
    stats = probe["nk10_ledger"]["method_stats"]
    i = stats["names"].index(name)
    for key, value in values.items():
        stats[key][i] = value


def synthetic() -> dict:
    """Exclusive per tick: root 50, tick_context 8, endpoint_compressions 6, rotor 3 (a kernel callback, entered
    directly under the root), observer 30 under the root; session 20 outside it (the tick entry). Root inclusive 97;
    samples 120 x 89 then 120 x 105. integrate_tick per tick: total 40, callback 4, engine 1 (self 35)."""
    buckets = [bucket(0, "simulation.step", "transaction", ["integrate_tick", "state_valid"]),
               bucket(1, "native_stage.tick_context", "crossing", ["set_tick_context", "state_valid"]),
               bucket(2, "native_stage.endpoint_compressions", "crossing", ["stage_compressions"]),
               bucket(3, "flight_session.rotor_momentum", "callback"),
               bucket(4, "flight_session._on_sim_stepped", "observer"),
               bucket(5, "flight_session._physics_process", "session")]
    exclusive = [50 * TICKS, 8 * TICKS, 6 * TICKS, 3 * TICKS, 30 * TICKS, 20 * TICKS]
    inclusive = [97 * TICKS] + exclusive[1:]
    methods = {  # name: calls, total, max, callback, engine, nested (ns over the window)
        "integrate_tick": (TICKS, 40000 * TICKS, 60000, 4000 * TICKS, 1000 * TICKS, 0),
        "state_valid": (2 * TICKS, 500 * 2 * TICKS, 900, 0, 0, 0),
        "set_tick_context": (TICKS, 5000 * TICKS, 7000, 0, 0, 0),
        "stage_compressions": (TICKS, 4000 * TICKS, 5000, 0, 0, 0),
        "stage_stats": (0, 0, 0, 0, 0, 0),
        "stage_glow_audio_keys": (10, 10000, 1500, 0, 0, 0),
    }
    names = list(methods)
    stats = {"enabled": True, "names": names, "overflow": 0}
    for column, key in enumerate(("calls", "total_ns", "max_ns", "callback_ns", "engine_ns", "nested_ns")):
        stats[key] = [methods[n][column] for n in names]
    ledger = {
        "format": reduce.LEDGER_FORMAT, "enabled": True, "root": 0, "tick_entries": [5],
        "names": [b["id"] for b in buckets], "buckets": buckets, "calls": [TICKS] * 6,
        "inclusive_usec": inclusive, "exclusive_usec": exclusive, "max_inclusive_usec": [150, 20, 15, 10, 60, 40],
        "root_calls": [TICKS] * 5 + [0], "root_inclusive_usec": inclusive[:5] + [0],
        "root_exclusive_usec": exclusive[:5] + [0], "root_child_calls": [0, TICKS, TICKS, TICKS, TICKS, 0],
        "root_child_inclusive_usec": [0] + exclusive[1:5] + [0],
        "root_samples_usec": [89] * 120 + [105] * 120, "root_samples_dropped": 0, "unbalanced": 0,
        "off_thread_calls": 0, "open_depth": 0, "reset_open_depth": 0, "resets": 1,
    }
    return {
        "format": "openrc-session-cost v2", "complete": True, "failure": "", "aircraft_id": "corsair",
        "case_id": "trim", "observer": True, "fingerprint": "ab" * 32, "final_tick": 2640,
        "completed": {"warmup_ticks": 2400, "sample_ticks": TICKS}, "requested": {"warmup_ticks": 2400, "sample_ticks": TICKS},
        "simulation_usec": [100] * TICKS, "tick_usec": [121] * TICKS, "backend": {"actual": {"backend": "native"}},
        "nk10_ledger": {"format": reduce.PROBE_FORMAT, "complete": True, "ledger": ledger, "method_stats": stats,
                        "method_stats_source": "NativeStage", "kernel_timing": "on"},
    }


def control(probe: dict, simulation: float, ledger_on: bool) -> dict:
    """A matching control run: kernel timers off; GDScript timing on or off."""
    out = copy.deepcopy(probe)
    extra = out["nk10_ledger"]
    extra["kernel_timing"] = "off"
    for key in ("calls", "total_ns", "max_ns", "callback_ns", "engine_ns", "nested_ns"):
        extra["method_stats"][key] = [0] * len(extra["method_stats"]["names"])
    extra["method_stats"]["enabled"] = False
    ledger = extra["ledger"]
    ledger["enabled"] = ledger_on
    if not ledger_on:
        for key in ("calls", "inclusive_usec", "exclusive_usec", "root_calls", "root_inclusive_usec",
                    "root_exclusive_usec", "root_child_calls", "root_child_inclusive_usec"):
            ledger[key] = [0] * 6
        ledger["root_samples_usec"] = []
    out["simulation_usec"] = [simulation] * TICKS
    return out


class Statistics(unittest.TestCase):
    def test_nearest_rank_percentile_and_gate_p(self):
        self.assertEqual(reduce.percentile([5, 1, 3], 50), 3)
        self.assertEqual(reduce.percentile(list(range(1, 101)), 95), 95)
        gate = reduce.gate_p([float(1 + i // 120) for i in range(20 * 120 + 7)])
        self.assertEqual((gate["batches"], gate["dropped_ticks"]), (20, 7))
        self.assertEqual(gate["p95_batch_mean_usec"], 19.0)  # rank ceil(0.95 * 20) = 19
        self.assertEqual(gate["max_batch_mean_usec"], 20.0)
        self.assertIsNone(reduce.gate_p([1.0] * 119))


class Row(unittest.TestCase):
    def setUp(self):
        self.row = reduce.reduce(synthetic())

    def test_buckets_and_groups_per_tick(self):
        rows = {r["id"]: r for r in self.row["buckets"]}
        self.assertEqual(rows["simulation.step"]["inclusive_usec_per_tick"], 97.0)
        self.assertEqual(rows["simulation.step"]["exclusive_usec_per_tick"], 50.0)
        self.assertEqual(rows["flight_session.rotor_momentum"]["root_child_inclusive_usec_per_tick"], 3.0)
        groups = self.row["groups"]
        self.assertEqual(groups["crossing"]["exclusive_usec_per_tick"], 14.0)
        self.assertEqual(groups["session"]["outside_root_exclusive_usec_per_tick"], 20.0)

    def test_partition_separates_step_crossings_from_transaction(self):
        split = self.row["split"]
        lines = {k: v["usec_per_tick"] for k, v in split["lines"].items()}
        self.assertAlmostEqual(lines["kernel_from_transaction"], 36.0)  # integrate_tick self 35 + engine 1
        self.assertAlmostEqual(split["lines"]["kernel_from_transaction"]["self_usec_per_tick"], 35.0)
        self.assertAlmostEqual(lines["step_callback_transition"], 1.0)  # callback 4 - rotor entered 3
        self.assertAlmostEqual(lines["kernel_from_crossing"], 9.0)
        self.assertAlmostEqual(lines["kernel_from_other"], 0.0)
        self.assertAlmostEqual(lines["crossing_and_marshalling"], 5.0)
        self.assertAlmostEqual(lines["transaction_gdscript_upper_bound"], 13.0)  # 50 - 36 - 1
        self.assertAlmostEqual(lines["session_gdscript"], 20.0)
        self.assertAlmostEqual(lines["callback_gdscript"], 3.0)
        self.assertAlmostEqual(lines["observer_gdscript"], 30.0)
        self.assertAlmostEqual(split["partition_sum_usec_per_tick"], 117.0)
        self.assertAlmostEqual(split["ledger_exclusive_usec_per_tick"], 117.0)
        self.assertAlmostEqual(split["direct_kernel_crossings_from_step"]["usec_per_tick"], 37.0)
        self.assertEqual(split["lines"]["transaction_gdscript_upper_bound"]["kind"], "upper bound")
        self.assertEqual(split["lines"]["step_callback_transition"]["kind"], "upper bound")
        kernel = self.row["kernel"]
        self.assertEqual(kernel["ambiguous_methods"], ["state_valid"])
        self.assertEqual(kernel["unmapped_methods"], ["stage_glow_audio_keys"])
        self.assertNotIn("stage_stats", kernel["methods"])
        self.assertAlmostEqual(kernel["self_usec_per_tick"],
                               (35 * TICKS * 1000 + 240_000 + 1_200_000 + 960_000 + 10_000) / 1000 / TICKS)
        self.assertEqual(self.row["errors"], [])

    def test_negative_residual_is_an_error_not_clamped(self):
        probe = synthetic()
        set_method(probe, "integrate_tick", callback_ns=2000 * TICKS)  # less callback time than the rotor bucket took
        row = reduce.reduce(probe)
        self.assertAlmostEqual(row["split"]["lines"]["step_callback_transition"]["usec_per_tick"], -1.0)
        self.assertTrue(any("negative" in e and "transition" in e.lower() for e in row["errors"]))
        self.assertFalse(row["valid_for_record"])

    def test_without_kernel_timing(self):
        probe = synthetic()
        probe["nk10_ledger"]["kernel_timing"] = "off"
        row = reduce.reduce(probe)
        self.assertIsNone(row["kernel"])
        lines = row["split"]["lines"]
        self.assertIsNone(lines["kernel_from_transaction"]["usec_per_tick"])
        self.assertEqual(lines["transaction_gdscript_upper_bound"]["usec_per_tick"], 50.0)
        self.assertAlmostEqual(row["split"]["partition_sum_usec_per_tick"], 117.0)
        self.assertTrue(any("kernel method timing was off" in w for w in row["warnings"]))

    def test_tick_statistics_and_pristine_gate_p(self):
        tick = self.row["tick"]
        self.assertEqual(tick["gate_p_root"]["p95_batch_mean_usec"], 105.0)
        self.assertEqual(tick["root_ledger"]["p50_usec"], 89.0)
        self.assertEqual(tick["gate_p_probe_simulation"]["p95_batch_mean_usec"], 100.0)
        pristine = copy.deepcopy(synthetic())
        del pristine["nk10_ledger"]
        pristine["simulation_usec"] = [92] * 120 + [94] * 120
        pristine["tick_usec"] = [110] * TICKS
        row = reduce.reduce(synthetic(), pristine=pristine)
        self.assertEqual(row["tick"]["gate_p_pristine_simulation"]["p95_batch_mean_usec"], 94.0)
        self.assertEqual(row["tick"]["gate_p_pristine_tick"]["p95_batch_mean_usec"], 110.0)
        text = reduce.markdown(row)
        self.assertIn("Pristine Simulation stopwatch", text)
        self.assertIn("Probe Simulation stopwatch", text)

    def test_closure_and_coverage(self):
        closure = self.row["closure"]
        self.assertEqual(closure["within_root"]["relative_difference"], 0.0)
        self.assertAlmostEqual(closure["independent"]["relative_difference"], -0.03)
        coverage = closure["coverage"]
        self.assertEqual(coverage["tick_entries"], ["flight_session._physics_process"])
        self.assertAlmostEqual(coverage["covered_usec_per_tick"], 117.0)
        self.assertAlmostEqual(coverage["uncovered_usec_per_tick"], 4.0)
        self.assertAlmostEqual(coverage["root_inline_self_usec_per_tick"], 13.0)
        self.assertEqual(coverage["root_inline_self_share_limit"], reduce.ROOT_SELF_SHARE_LIMIT)
        self.assertFalse(closure["flag"])
        self.assertTrue(self.row["valid_for_record"])
        self.assertIn(f"limit {reduce.ROOT_SELF_SHARE_LIMIT:.0%}", reduce.markdown(self.row))

        probe = synthetic()
        probe["nk10_ledger"]["ledger"]["root_inclusive_usec"][0] = int(97 * TICKS * 1.1)
        self.assertTrue(reduce.reduce(probe)["closure"]["within_root"]["flag"])
        probe = synthetic()
        probe["simulation_usec"] = [110] * TICKS
        self.assertTrue(reduce.reduce(probe)["closure"]["independent"]["flag"])
        probe = synthetic()
        probe["tick_usec"] = [140] * TICKS  # 23 us/tick uncovered: 16 %
        row = reduce.reduce(probe)
        self.assertTrue(row["closure"]["coverage"]["uncovered_flag"])
        self.assertFalse(row["valid_for_record"])
        probe = synthetic()
        set_method(probe, "integrate_tick", total_ns=30000 * TICKS)  # root inline 23 us of 121: 19 %
        row = reduce.reduce(probe)
        self.assertTrue(row["closure"]["coverage"]["root_inline_flag"])
        self.assertTrue(row["closure"]["flag"])
        probe = synthetic()
        probe["tick_usec"] = [110] * TICKS  # coverage 117 > stopwatch 110
        self.assertTrue(any("exceeds the whole-tick stopwatch" in e for e in reduce.reduce(probe)["errors"]))

    def test_errors_invalidate_the_row(self):
        probe = synthetic()
        probe["nk10_ledger"]["ledger"]["calls"][0] = TICKS - 1
        probe["nk10_ledger"]["ledger"]["unbalanced"] = 2
        row = reduce.reduce(probe)
        self.assertEqual(len(row["errors"]), 2)
        self.assertFalse(row["valid_for_record"])
        with self.assertRaisesRegex(reduce.ReduceError, "disabled"):
            reduce.reduce(control(synthetic(), 95, False))

    def test_three_overheads_from_the_run_set(self):
        probe = synthetic()
        pristine = copy.deepcopy(probe)
        del pristine["nk10_ledger"]
        pristine["simulation_usec"] = [92] * TICKS
        row = reduce.reduce(probe, control(probe, 95, False), pristine, control(probe, 97, True))
        overhead = row["overhead"]
        self.assertAlmostEqual(overhead["kernel_timers_usec_per_tick"]["simulation_mean"], 3.0)
        self.assertAlmostEqual(overhead["gdscript_timing_usec_per_tick"]["simulation_mean"], 2.0)
        self.assertAlmostEqual(overhead["gdscript_wrappers_usec_per_tick"]["simulation_mean"], 3.0)
        self.assertAlmostEqual(overhead["total_usec_per_tick"]["simulation_mean"], 8.0)
        partial = reduce.reduce(probe, off=control(probe, 95, False))["overhead"]
        self.assertIsNone(partial["kernel_timers_usec_per_tick"]["simulation_mean"])
        with self.assertRaisesRegex(reduce.ReduceError, "kernel-off"):
            reduce.reduce(probe, kernel_off=control(probe, 95, False))  # ledger off is not the kernel-off run
        with self.assertRaisesRegex(reduce.ReduceError, "--off"):
            reduce.reduce(probe, off=control(probe, 97, True))
        other = control(probe, 95, False)
        other["fingerprint"] = "cd" * 32
        with self.assertRaisesRegex(reduce.ReduceError, "fingerprint"):
            reduce.reduce(probe, other)

    def test_markdown_and_cli(self):
        text = reduce.markdown(self.row)
        for heading in ("## Tick", "## Split", "## Groups", "## Kernel methods", "## Closure and coverage",
                        "## Not covered", "Direct kernel crossings from `Simulation.step`"):
            self.assertIn(heading, text)
        with tempfile.TemporaryDirectory(dir=os.environ.get("OPENRC_LEDGER_SCRATCH") or None) as directory:
            base = Path(directory)
            probe = synthetic()
            (base / "probe.json").write_text(json.dumps(probe))
            (base / "kernel-off.json").write_text(json.dumps(control(probe, 97, True)))
            self.assertEqual(reduce.main(["--probe", str(base / "probe.json"), "--kernel-off",
                                          str(base / "kernel-off.json"), "--json", str(base / "row.json"),
                                          "--markdown", str(base / "row.md")]), 0)
            self.assertTrue(json.loads((base / "row.json").read_text())["valid_for_record"])
            self.assertEqual(reduce.main(["--probe", str(base / "probe.json"), "--json", str(base / "row.json")]), 1)


class Identity(unittest.TestCase):
    def pair(self):
        instrumented = synthetic()
        instrumented["probe_sha256"] = "1" * 64
        pristine = copy.deepcopy(instrumented)
        del pristine["nk10_ledger"]
        pristine["probe_sha256"] = "2" * 64
        return pristine, instrumented

    def test_identical_runs_pass_and_expected_differences_are_reported(self):
        verdict = verify.compare(*self.pair())
        self.assertTrue(verdict["identical"], verdict["differences"])
        self.assertEqual(verdict["expected_to_differ"]["probe_sha256"]["pristine"], "2" * 64)

    def test_any_difference_fails_with_both_values(self):
        pristine, instrumented = self.pair()
        instrumented["fingerprint"] = "ff" * 32
        instrumented["backend"]["actual"] = {"backend": "gdscript_reference"}
        verdict = verify.compare(pristine, instrumented)
        self.assertFalse(verdict["identical"])
        fields = {d["field"]: d for d in verdict["differences"]}
        self.assertEqual(fields["fingerprint"]["pristine"], "ab" * 32)
        self.assertEqual(fields["fingerprint"]["instrumented"], "ff" * 32)
        self.assertIn("backend.actual", fields)
        pristine, instrumented = self.pair()
        instrumented["complete"] = False
        instrumented["failure"] = "native stage or context did not cover tick 3"
        self.assertFalse(verify.compare(pristine, instrumented)["identical"])
        self.assertFalse(verify.compare(instrumented, instrumented)["identical"])  # pristine must be uninstrumented

    def test_missing_or_empty_fingerprints_fail(self):
        for value in (None, ""):
            pristine, instrumented = self.pair()
            pristine["fingerprint"] = value
            instrumented["fingerprint"] = value
            verdict = verify.compare(pristine, instrumented)
            self.assertFalse(verdict["identical"])
            self.assertTrue(any("fingerprint missing" in d["field"] for d in verdict["differences"]))

    def test_compare_cli_exit_codes(self):
        pristine, instrumented = self.pair()
        with tempfile.TemporaryDirectory(dir=os.environ.get("OPENRC_LEDGER_SCRATCH") or None) as directory:
            base = Path(directory)
            (base / "p.json").write_text(json.dumps(pristine))
            (base / "i.json").write_text(json.dumps(instrumented))
            self.assertEqual(verify.main(["compare", "--pristine", str(base / "p.json"),
                                          "--instrumented", str(base / "i.json"), "--json", str(base / "v.json")]), 0)
            instrumented["final_tick"] += 1
            (base / "i.json").write_text(json.dumps(instrumented))
            self.assertEqual(verify.main(["compare", "--pristine", str(base / "p.json"),
                                          "--instrumented", str(base / "i.json")]), 1)


class MacOptIn(unittest.TestCase):
    """run and kernel pass the Mac research opt-in to every probe only when asked."""

    def captured(self, extra: list[str]) -> dict:
        seen = {}
        original_run, original_kernel = verify.run, verify.kernel
        verify.run = lambda args: seen.setdefault("run", verify.probe_arguments(args)) and 0
        verify.kernel = lambda args: seen.setdefault("kernel", verify.probe_arguments(args)) and 0
        try:
            case = ["--godot", "g", "--source", "s", "--out", "o", "--aircraft", "f4u-corsair-250", "--case", "trim"]
            self.assertEqual(verify.main(["run", *case, "--copy", "c", *extra]), 0)
            self.assertEqual(verify.main(["kernel", *case, *extra]), 0)
        finally:
            verify.run, verify.kernel = original_run, original_kernel
        return seen

    def test_opt_in_reaches_every_probe(self):
        for command, arguments in self.captured(["--experimental-native-macos"]).items():
            self.assertEqual(arguments.count("--experimental-native-macos=true"), 1, command)
        for command, arguments in self.captured([]).items():
            self.assertFalse(any("experimental-native-macos" in a for a in arguments), command)


def pristine_pair() -> tuple[dict, dict]:
    """The synthetic case on the pristine app: timers off (tick 120 us) and on (tick 121 us)."""
    timed = synthetic()
    timed["kernel_method_stats"] = timed.pop("nk10_ledger")["method_stats"]
    timed["kernel_timing"] = "on"
    untimed = copy.deepcopy(timed)
    untimed["kernel_timing"] = "off"
    untimed["kernel_method_stats"] = None
    untimed["tick_usec"] = [120] * TICKS
    return timed, untimed


class KernelRow(unittest.TestCase):
    def test_partition_of_the_pristine_tick(self):
        timed, untimed = pristine_pair()
        row = reduce.kernel_row(timed, untimed)
        lines = {k: v["usec_per_tick"] for k, v in row["lines"].items()}
        self_us = (35 * TICKS * 1000 + 240_000 + 1_200_000 + 960_000 + 10_000) / 1000 / TICKS
        self.assertAlmostEqual(lines["kernel_self"], self_us)
        self.assertAlmostEqual(lines["kernel_engine_reads"], 1.0)
        self.assertAlmostEqual(lines["gdscript_in_kernel_callbacks"], 4.0)
        self.assertAlmostEqual(lines["rest"], 121.0 - self_us - 1.0 - 4.0)
        self.assertAlmostEqual(sum(lines.values()), row["whole_tick_usec_per_tick"])
        it = row["integrate_tick"]
        self.assertEqual((it["total_usec_per_tick"], it["self_usec_per_tick"], it["engine_usec_per_tick"],
                          it["callbacks_gdscript_usec_per_tick"]), (40.0, 35.0, 1.0, 4.0))
        self.assertEqual(list(row["methods"])[0], "integrate_tick")
        self.assertAlmostEqual(row["timer_cost"]["tick_mean_usec"], 1.0)
        self.assertTrue(row["identical_to_untimed"])
        self.assertEqual(row["errors"], [])
        self.assertTrue(row["valid_for_record"])
        self.assertEqual(row["tick"]["gate_p_untimed_tick"]["p95_batch_mean_usec"], 120.0)
        self.assertIn("GDScript callbacks 4.00", reduce.kernel_markdown(row))

    def test_nested_kernel_time_is_not_gdscript(self):
        timed, untimed = pristine_pair()
        stats = timed["kernel_method_stats"]
        stats["nested_ns"][stats["names"].index("integrate_tick")] = 1000 * TICKS
        row = reduce.kernel_row(timed, untimed)
        self.assertAlmostEqual(row["lines"]["gdscript_in_kernel_callbacks"]["usec_per_tick"], 3.0)
        self.assertAlmostEqual(row["integrate_tick"]["callbacks_nested_kernel_usec_per_tick"], 1.0)

    def test_identity_and_residual_failures(self):
        timed, untimed = pristine_pair()
        untimed["fingerprint"] = "cd" * 32
        row = reduce.kernel_row(timed, untimed)
        self.assertFalse(row["identical_to_untimed"])
        self.assertFalse(row["valid_for_record"])
        timed, untimed = pristine_pair()
        timed["tick_usec"] = [40] * TICKS
        row = reduce.kernel_row(timed, untimed)
        self.assertTrue(any("negative residual line rest" in e for e in row["errors"]))
        timed, _ = pristine_pair()
        row = reduce.kernel_row(timed)
        self.assertFalse(row["valid_for_record"])
        self.assertTrue(any("no untimed pristine run" in w for w in row["warnings"]))

    def test_inputs_are_checked(self):
        timed, untimed = pristine_pair()
        with self.assertRaisesRegex(reduce.ReduceError, "kernel-timing=on"):
            reduce.kernel_row(untimed)
        with self.assertRaisesRegex(reduce.ReduceError, "pristine"):
            reduce.kernel_row(synthetic())
        with self.assertRaisesRegex(reduce.ReduceError, "timers off"):
            reduce.kernel_row(timed, timed)
        timed["kernel_method_stats"] = {}
        with self.assertRaisesRegex(reduce.ReduceError, "no kernel method rows"):
            reduce.kernel_row(timed, untimed)

    def test_cli_kernel_row_and_ledger_row_with_exact_callbacks(self):
        timed, untimed = pristine_pair()
        with tempfile.TemporaryDirectory(dir=os.environ.get("OPENRC_LEDGER_SCRATCH") or None) as directory:
            base = Path(directory)
            (base / "timed.json").write_text(json.dumps(timed))
            (base / "untimed.json").write_text(json.dumps(untimed))
            (base / "probe.json").write_text(json.dumps(synthetic()))
            self.assertEqual(reduce.main(["--pristine-timed", str(base / "timed.json"), "--pristine",
                                          str(base / "untimed.json"), "--json", str(base / "k.json"),
                                          "--markdown", str(base / "k.md")]), 0)
            self.assertEqual(json.loads((base / "k.json").read_text())["format"], reduce.KERNEL_ROW_FORMAT)
            self.assertEqual(reduce.main(["--probe", str(base / "probe.json"), "--pristine-timed",
                                          str(base / "timed.json"), "--json", str(base / "l.json"),
                                          "--markdown", str(base / "l.md")]), 0)
            ledger = json.loads((base / "l.json").read_text())
            self.assertAlmostEqual(ledger["pristine_kernel"]["integrate_tick"]["callbacks_gdscript_usec_per_tick"], 4.0)
            self.assertIn("kernel row (pristine app)", (base / "l.md").read_text(encoding="utf-8"))
            self.assertEqual(reduce.main(["--off", str(base / "probe.json")]), 1)
            self.assertEqual(reduce.main(["--pristine-timed", str(base / "timed.json"), "--off",
                                          str(base / "probe.json")]), 1)


class TimerIdentity(unittest.TestCase):
    def test_timers_on_and_off_must_fly_the_same_case(self):
        timed, untimed = pristine_pair()
        verdict = verify.compare_timers(untimed, timed)
        self.assertTrue(verdict["identical"], verdict["differences"])
        self.assertEqual(verdict["labels"], ["untimed", "timed"])
        timed["fingerprint"] = "ff" * 32
        verdict = verify.compare_timers(untimed, timed)
        fields = {d["field"]: d for d in verdict["differences"]}
        self.assertEqual((fields["fingerprint"]["untimed"], fields["fingerprint"]["timed"]), ("ab" * 32, "ff" * 32))
        timed, untimed = pristine_pair()
        self.assertFalse(verify.compare_timers(timed, untimed)["identical"])  # swapped roles
        timed["kernel_method_stats"] = {}
        self.assertFalse(verify.compare_timers(untimed, timed)["identical"])
        self.assertFalse(verify.compare_timers(*map(lambda r: dict(r, nk10_ledger={}), pristine_pair()[::-1]))["identical"])

    def test_compare_timers_cli(self):
        timed, untimed = pristine_pair()
        with tempfile.TemporaryDirectory(dir=os.environ.get("OPENRC_LEDGER_SCRATCH") or None) as directory:
            base = Path(directory)
            (base / "t.json").write_text(json.dumps(timed))
            (base / "u.json").write_text(json.dumps(untimed))
            self.assertEqual(verify.main(["compare-timers", "--untimed", str(base / "u.json"),
                                          "--timed", str(base / "t.json")]), 0)
            self.assertEqual(verify.main(["compare-timers", "--untimed", str(base / "t.json"),
                                          "--timed", str(base / "u.json")]), 1)


if __name__ == "__main__":
    unittest.main()
