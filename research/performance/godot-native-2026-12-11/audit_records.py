"""Replay the two audit drivers' saved captures. No writes or engine invocations."""
from datetime import datetime
from hashlib import sha256
import importlib.util
import json
from pathlib import Path
import re

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
LEDGER = ROOT / "research/native-kernel/ledger"


def _load(name):
    spec = importlib.util.spec_from_file_location("nk10_" + name, LEDGER / (name + ".py"))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


verify = _load("verify_identical")
reducer = _load("reduce")
SESSION_SHA = sha256((HERE.parent / "session_probe.gd").read_bytes()).hexdigest()
LEDGER_SHA = sha256((LEDGER / "ledger_probe.gd").read_bytes()).hexdigest()


def require(ok, where, reason):
    if not ok:
        raise ValueError(f"{where}: {reason}")


def read(path):
    def unique(items):
        result = dict(items)
        require(len(result) == len(items), path, "duplicate JSON key")
        return result

    data = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique)
    require(isinstance(data, dict), path, "expected JSON object")
    return data


def match(actual, expected, path, description):
    # Keep booleans distinct from 0/1 and reject nonfinite JSON numbers.
    def encoded(obj):
        return json.dumps(obj, sort_keys=True, allow_nan=False)
    require(encoded(actual) == encoded(expected), path, description)


def vector(values, size, path, key):
    require(isinstance(values, list) and len(values) == size
            and all(type(v) is int and v >= 0 for v in values), path, f"invalid {key}")


def methods(stats, ticks, enabled, path):
    names = stats["names"]
    require(stats["enabled"] is enabled and stats["overflow"] == 0 and len(set(names)) == len(names)
            and "integrate_tick" in names, path, "method timing state")
    for key in reducer.METHOD_COLUMNS:
        vector(stats[key], len(names), path, key)
    require(stats["calls"][names.index("integrate_tick")] == (ticks if enabled else 0),
            path, "integrator calls")
    for n, total, peak, callback, engine, nested in zip(*(stats[k] for k in reducer.METHOD_COLUMNS)):
        require((enabled or n == 0) and (n or not total) and peak <= total
                and nested <= callback <= total - engine, path, "inconsistent method times")


def session(raw, path, aircraft, regime, label, warmup, samples):
    end = warmup + samples
    counts = {"sample_ticks": samples, "warmup_ticks": warmup}
    backend = raw["backend"]
    stats = backend["native_stats"]
    require(raw["format"] == "openrc-session-cost v2" and raw["complete"] is True and raw["failure"] == ""
            and raw["observer"] is True and raw["tick_hz"] == 240 and raw["aircraft_id"] == aircraft
            and raw["case_id"] == regime and raw["requested"] == raw["completed"] == counts
            and raw["final_tick"] == raw["input_reads"] == end and raw["fingerprint_boundaries"] == end + 1
            and backend["requested"] == backend["actual"]["backend"] == "native"
            and stats["context_calls"] == end and stats["stage_calls"] == 4 * end, path, "session counters or identity")
    if aircraft == "stik-electric-6s":
        require(raw["battery"]["mode"] == "pack" and raw["battery"]["dynamic"] is True, path, "finite pack")
    require(raw["probe_sha256"] == (LEDGER_SHA if label == "instrumented" else SESSION_SHA)
            and all(re.fullmatch("[0-9a-f]{64}", h) for h in
                    (raw["fingerprint"], raw["solver_sha256"], raw["aircraft_sha256"],
                     backend["actual"]["binary_sha256"])), path, "probe or identity hash")
    for key in ("tick_usec", "input_usec", "simulation_usec"):
        vector(raw[key], samples, path, key)
    require(all(t == i + s for t, i, s in zip(raw["tick_usec"], raw["input_usec"], raw["simulation_usec"])),
            path, "tick partition")
    timed = label == "timed"
    require(raw["kernel_timing"] == ("on" if timed else "off"), path, "session timer arm")
    if timed:
        methods(raw["kernel_method_stats"], samples, True, path)
    else:
        require(raw["kernel_method_stats"] is None, path, "unexpected session method stats")


def ledger(extra, path, mode, warmup, samples, bucket_ids):
    enabled, kernel = mode != "off", mode == "on"
    switches = {"OPENRC_LEDGER": str(int(enabled)), "OPENRC_LEDGER_KERNEL": str(int(kernel))}
    data = extra["ledger"]
    window = extra["window"]
    require(extra["format"] == reducer.PROBE_FORMAT and data["format"] == reducer.LEDGER_FORMAT
            and extra["complete"] is True and extra["ledger_probe_sha256"] == LEDGER_SHA
            and extra["session_probe_sha256"] == SESSION_SHA and data["enabled"] is enabled
            and extra["kernel_timing"] == ("on" if kernel else "off")
            and extra["ledger_switch"] == switches["OPENRC_LEDGER"]
            and extra["kernel_switch"] == switches["OPENRC_LEDGER_KERNEL"]
            and window["first_tick"] == warmup and window["last_tick"] == warmup + samples
            and window["sample_ticks"] == samples, path, "ledger arm or window")
    require(data["names"] == [b["id"] for b in data["buckets"]] == bucket_ids,
            path, "bucket map")
    expected = samples if enabled else 0
    for key in ("calls", "inclusive_usec", "exclusive_usec", "max_inclusive_usec", "root_calls",
                "root_inclusive_usec", "root_exclusive_usec", "root_child_calls", "root_child_inclusive_usec"):
        vector(data[key], len(bucket_ids), path, key)
        require(enabled or not any(data[key]), path, "activity with ledger disabled")
    require(data["root"] == 0 and data["resets"] == 1 and data["calls"][0] == expected
            and all(data[k] == 0 for k in
            ("unbalanced", "root_samples_dropped", "open_depth", "reset_open_depth", "off_thread_calls")),
            path, "ledger counters")
    vector(data["root_samples_usec"], expected, path, "root samples")
    require(sum(data["root_samples_usec"]) == data["inclusive_usec"][0], path, "root time mismatch")
    methods(extra["method_stats"], samples, kernel, path)
    return switches


def capture(folder, verdict, label, arguments):
    check = verdict["checked_runs"][label]
    require(check["ok"] is True and check["reason"] == "passed" and check["process_exit"] == 0,
            folder, f"failed {label} capture")
    # Resolve only inside this capture, even if the evidence directory has moved.
    reports = list((folder / "checks").glob(label + "-*/report.json"))
    require(len(reports) == 1, folder, f"expected one {label} report")
    report = read(reports[0])
    log = reports[0].with_name("engine.log").read_bytes()
    output = verdict["outputs"][label]
    command = report["command"]
    require(report["label"] == label and report["complete"] is True and report["exit_code"] == 0
            and not report["missing_required_text"] and not report["counts"]["error"]
            and sha256(log).hexdigest() == report["log_sha256"]
            and output.replace("\\", "/").endswith("/" + label + ".json")
            and command[command.index("--") + 1:] == [*arguments, "--output=" + output]
            and all(check[k] == report[k] for k in ("ok", "reason", "process_exit", "log", "report")),
            folder, f"capture mismatch for {label}")
    return datetime.fromisoformat(report["started_utc"])


def pair(folder, aircraft, regime, *, order=None, mode=None, bucket_ids=None):
    """Validate both checked runs and reconstruct every field produced by compare*."""
    timers = order is not None
    warmup, samples = (2400, 14400) if timers else (480, 2400)
    labels = ("untimed", "timed") if timers else ("pristine", "instrumented")
    verdict = read(folder / "verdict.json")
    require(set(verdict["checked_runs"]) == set(labels) == set(verdict["outputs"]),
            folder, "expected exactly both checked runs")
    args = [f"--aircraft={aircraft}", f"--case={regime}", "--physics-backend=native",
            f"--warmup-ticks={warmup}", f"--sample-ticks={samples}", "--observer=on"]
    if aircraft == "stik-electric-6s":
        args.append("--battery=pack")
    require(verdict["probe_arguments"] == args, folder, "probe arguments")
    records = []
    started = {}
    for label in labels:
        path = folder / (label + ".json")
        raw = read(path)
        session(raw, path, aircraft, regime, label, warmup, samples)
        extra = ["--kernel-timing=" + raw["kernel_timing"]] if timers else []
        started[label] = capture(folder, verdict, label, args + extra)
        records.append(raw)
    expected_order = verdict["order"] if timers else list(labels)
    require(sorted(started, key=started.get) == expected_order, folder, "capture order")
    a, b = records
    require(a["machine"] == b["machine"], folder, "machine drift")
    if timers:
        require(verdict["order"] == (list(labels) if order == "off-on" else list(reversed(labels)))
                and a["solver_sha256"] == b["solver_sha256"], folder, "timer order or solver drift")
        rebuilt = verify.compare_timers(a, b)
    else:
        switches = ledger(b["nk10_ledger"], folder, mode, warmup, samples, bucket_ids)
        require(verdict["switches"] == switches, folder, "ledger switches")
        rebuilt = verify.compare(a, b)
    require(rebuilt["identical"], folder, f"raw identity differences {rebuilt['differences']}")
    match({k: verdict[k] for k in rebuilt}, rebuilt, folder, "stale verdict")
    return a, b


def checked_row(folder, row):
    match(read(folder / "row.json"), row, folder, "stale reduction")
    require(row["valid_for_record"] and not row["errors"], folder, "invalid reduction")
    return row
