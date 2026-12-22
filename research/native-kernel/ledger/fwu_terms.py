#!/usr/bin/env python3
"""FWU-61. Compare installed and reduced aircraft data on one pristine NK-10 build."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
from pathlib import Path
from statistics import median
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(ROOT))
from research.performance import session_baseline
from tools.godot.run_checked import run_checked
from tools.testqueue import common as admission
import reduce
import soft_cut
import verify_identical

PROBE = HERE / "fwu_terms.gd"
SESSION = ROOT / "research/performance/session_probe.gd"
STIK = "jensen-das-ugly-stik-60"
PROP = "propulsion.propeller."
STIK_TERMS = tuple(PROP + key for key in ("slipstream", "normal_force", "pfactor_moment"))
ELECTRIC_TERMS = (*STIK_TERMS, "aero.ground_effect")
# Reproduce the December 18 experiment. An empty list is a repeat-only control.
TERMS = {
    STIK: STIK_TERMS,
    "stik-glow-61fx-2t": STIK_TERMS,
    "stik-electric-6s": STIK_TERMS,
    "extra-300-electric": ELECTRIC_TERMS,
    "turbo-lumber-evolution": ELECTRIC_TERMS,
    "gp-extra-300s-60": (PROP + "hover_h_force", PROP + "slipstream.wing_stations"),
    "p51d-mustang-120": (),
    "big-gasser-123": (),
    "f4u-corsair-250": (),
    "sebart-avanti-s-a200-p100rx": (),
}
BUDGET = 500
WARMUP = 2400
PRODUCTION_CASES = ("airborne", "soft_cut", "hull")
WITNESSED_CASES = ("rolling", *PRODUCTION_CASES)
RECEIPTS = {"linux": "build-receipt.json", "win32": "build-receipt-windows.json",
            "darwin": "build-receipt-macos.json"}


def sha(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def without_terms(source: bytes, aircraft: str) -> bytes:
    data = json.loads(source)
    if data["id"] != aircraft or not TERMS[aircraft]:
        raise ValueError("expected a matching aircraft with removable terms")
    for path in TERMS[aircraft]:
        parent = data
        *keys, name = path.split(".")
        for key in keys:
            parent = parent[key]
        if name not in parent:
            raise ValueError(f"missing campaign term {path}")
        del parent[name]
    return (json.dumps(data, ensure_ascii=False, allow_nan=False, indent=2) + "\n").encode()


def identity(report: dict) -> dict:
    # Aircraft bytes and trajectory can differ between arms. Everything here must match.
    keys = ("machine", "world", "solver_identity_kind", "solver_sha256", "probe_sha256",
            "aircraft_id", "case_id", "tick_hz", "requested", "experimental_native_macos")
    if "trim_profile" in report:
        keys += ("trim_profile",)
    return {**{k: report[k] for k in keys}, "native": report["backend"]["actual"],
            "battery": report["battery"]["mode"]}


def check_receipt(receipt: dict, engine_sha256: str, report: dict) -> None:
    platform = report["machine"]["os"].lower()
    row = receipt["platforms"].get(platform, {})
    actual = report["backend"]["actual"]
    if row.get("engine_sha256") != engine_sha256 or any(
        row.get(key) != actual[key]
        for key in ("binary_sha256", "source_sha256", "lock_sha256", "backend_version", "abi_version")
    ):
        raise ValueError("native identity differs from the selected build receipt")


def case_options(case: str, percent: int | None, witness: bool = False) -> list[str]:
    if case == "rolling":
        if type(percent) is not int or not 1 <= percent <= 100:
            raise ValueError("rolling requires --roll-percent in 1..100")
        return ["--case=runway", f"--roll-percent={percent}"] + (["--roll-witness=on"] if witness else [])
    if percent is not None:
        raise ValueError("--roll-percent requires --case rolling")
    if case == "airborne":
        return ["--case=trim", "--airborne=witness" if witness else "--airborne=on"]
    if case in ("soft_cut", "hull"):
        return ["--case=runway", f"--{case.replace('_', '-')}={'witness' if witness else 'on'}"]
    return [f"--case={case}"]


def check_native_window(report: dict, samples: int) -> None:
    if report.get("native_window") != dict(calls=samples, answers=samples, faults=0):
        raise ValueError("expected a successful native integration for every sampled tick")


def check_airborne(row: dict, source: bytes) -> None:
    prop = json.loads(source)["propulsion"].get("propeller", {})
    for key in ("min_height_m", "min_airspeed_m_s", "min_disc_w_m_s"):
        value = row.get(key)
        if type(value) not in (int, float) or not math.isfinite(value):
            raise ValueError(f"invalid airborne witness: {key}")
    if row["min_height_m"] <= 5 or row["min_airspeed_m_s"] <= 0:
        raise ValueError("insufficient airborne clearance or airspeed")
    wake = row["min_disc_w_m_s"]
    if wake < 0 or (wake > 0) != ("slipstream" in prop):
        raise ValueError("disc wake does not match installed slipstream")


def check_rolling(row: dict) -> None:
    for key in ("min_speed_m_s", "max_speed_m_s", "min_load_n", "min_rpm", "min_thrust_n",
                "min_ground_speed_m_s", "ground_distance_m"):
        value = row.get(key)
        if type(value) not in (float, int) or not math.isfinite(value) or value <= 0:
            raise ValueError(f"invalid rolling witness: {key}")
    slip = row.get("max_slip_ratio")
    if type(slip) not in (float, int) or not 0 <= slip <= 0.1:
        raise ValueError("invalid rolling slip ratio")
    if row["max_speed_m_s"] < row["min_speed_m_s"]:
        raise ValueError("invalid rolling speed range")


def check_hull(row: dict, warmup: int) -> dict:
    points = row.get("endpoints")
    if not isinstance(points, list) or not points or len(points) != row["ticks"]:
        raise ValueError("incomplete hull trace")
    totals = []
    counts = []
    ids = set()
    for tick, point in enumerate(points, warmup + 1):
        if not isinstance(point, dict) or point.get("tick") != tick:
            raise ValueError("nonconsecutive hull trace")
        loads = point.get("loads_n")
        if not isinstance(loads, dict) or not loads:
            raise ValueError(f"no hull support at tick {tick}")
        for key, force in loads.items():
            if not key or type(force) not in (float, int) or not math.isfinite(force) or force <= 0:
                raise ValueError(f"invalid normal force at tick {tick}")
        for key in ("depth_m", "speed_m_s", "rate_rad_s"):
            value = point.get(key)
            if type(value) not in (float, int) or not math.isfinite(value) or value < 0:
                raise ValueError(f"invalid {key} at tick {tick}")
        # Same rest criteria as test_airframe_contacts.gd, required on every sampled tick.
        if point["depth_m"] <= 0 or point["speed_m_s"] >= 0.02 or point["rate_rad_s"] >= 0.05:
            raise ValueError(f"lost hull rest at tick {tick}")
        ids.update(loads)
        counts.append(len(loads))
        totals.append(math.fsum(loads.values()))
    return dict(ticks=len(points), loaded_ids=sorted(ids), min_contacts=min(counts), max_contacts=max(counts),
                min_total_normal_n=min(totals), max_total_normal_n=max(totals),
                max_depth_m=max(p["depth_m"] for p in points),
                max_speed_m_s=max(p["speed_m_s"] for p in points),
                max_rate_rad_s=max(p["rate_rad_s"] for p in points))


def summarize(first: dict, repeat: dict, timed: dict, witness: dict | None = None,
              *, source: bytes | None = None) -> dict:
    evidence = {}
    if first.get("trim_profile") == "production":
        evidence["trim_start"] = first["trim_start"]
    case = first.get("case_id")
    if case in WITNESSED_CASES:
        if witness is None:
            raise ValueError(f"missing {case} witness")
        if any(r.get("cost_observations_enabled") is not True for r in (first, repeat, timed, witness)):
            raise ValueError(f"{case} requires contact observations")
        verdict = verify_identical.compare_timers(witness, timed)
        if not verdict["identical"]:
            raise ValueError(f"{case} witness differs: {verdict['differences']}")
        row = witness.get(case)
        if not isinstance(row, dict) or row.get("ticks") != timed["requested"]["sample_ticks"]:
            raise ValueError(f"incomplete {case} witness")
        if case == "rolling":
            percent = first.get("roll_percent")
            case_options(case, percent)
            if any(r.get("roll_percent") != percent for r in (repeat, timed, witness)):
                raise ValueError("different rolling throttle")
            check_rolling(row)
        else:
            if first.get("trim_profile") != "production" or source is None \
                    or hashlib.sha256(source).hexdigest() != first["aircraft_sha256"]:
                raise ValueError(f"{case} requires production trim and matching aircraft data")
            if case == "airborne":
                check_airborne(row, source)
            elif case == "hull":
                warmup = first["requested"]["warmup_ticks"]
                strike = first.get("strike_tick")
                if (type(strike) is not int or not -1 <= strike <= warmup
                        or any(r.get("strike_tick") != strike for r in (repeat, timed, witness))):
                    raise ValueError("late or inconsistent propeller strike")
                row = dict(check_hull(row, warmup), strike_tick=strike)
            else:
                row = soft_cut.check(row, source, first["requested"]["warmup_ticks"])
        evidence[case] = row
    elif witness is not None:
        raise ValueError("unexpected witness")
    for report in (first, repeat):
        verdict = verify_identical.compare_timers(report, timed)
        if not verdict["identical"]:
            raise ValueError(f"flight changed on repeat or timing: {verdict['differences']}")
    row = reduce.kernel_row(timed, first)
    if not row["valid_for_record"] or row["warnings"]:
        raise ValueError(f"invalid kernel row: {row['errors'] + row['warnings']}")
    if row["integrate_tick"]["calls_per_tick"] != 1:
        raise ValueError("expected one native integration per sampled tick")
    samples = [r["tick_usec"] for r in (first, repeat)]
    batches = [reduce.gate_p(ticks) for ticks in samples]
    if any(not b or b["dropped_ticks"] for b in batches):
        raise ValueError("need complete 120-tick batches")
    if case == "soft_cut":
        # Report actual timer-off ticks, never the cost of querying telemetry.
        index = evidence[case]["cut_tick"] - first["requested"]["warmup_ticks"] - 1
        evidence["cut_usec"] = [ticks[index] for ticks in samples]
        evidence["next_tick_usec"] = [ticks[index + 1] for ticks in samples]
    p95 = [b["p95_batch_mean_usec"] for b in batches]
    return {**evidence, "aircraft_sha256": first["aircraft_sha256"], "fingerprint": first["fingerprint"],
            "individual_ticks": [reduce.tick_stats(ticks) for ticks in samples],
            "batches": batches, "median_of_run_p95_usec": median(p95),
            "runs_over_budget": sum(value > BUDGET for value in p95),
            "timed_usec_per_tick": {k: v["usec_per_tick"] for k, v in row["lines"].items()},
            "timer_mean_delta_usec": row["timer_cost"]["tick_mean_usec"]}


def check_paths(app: Path, out: Path) -> None:
    # A temporary aircraft under a real checkout would change the fleet inventory.
    for path in (app, out):
        if path.drive.lower() == "c:" or path.as_posix().lower().startswith("/c/"):
            raise ValueError("use a scratch drive off C: for the disposable app and output")
    if (app.parent / ".git").exists() or (app / ".git").exists():
        raise ValueError("--app must be a disposable copy of the project")
    if out.is_relative_to(app) or not (app / "data/aircraft").resolve().is_relative_to(app):
        raise ValueError("keep output outside the project and aircraft data inside it")


def run(args: argparse.Namespace) -> None:
    admission.require_exclusive("headless")
    if not 0 < args.samples <= 72000 or args.samples % reduce.BATCH_TICKS:
        raise ValueError("samples must be a positive multiple of 120 up to 72000")
    if args.case in PRODUCTION_CASES and args.trim_profile != "production":
        raise ValueError(f"{args.case} requires --trim-profile production")
    if args.case == "soft_cut" and (args.aircraft != soft_cut.AIRCRAFT or args.battery != "pack"):
        raise ValueError("soft_cut requires --aircraft stik-electric-6s --battery pack")
    base_case = case_options(args.case, args.roll_percent)
    witnessed = args.case in WITNESSED_CASES
    out = args.out.resolve()
    app = args.app.resolve()
    check_paths(app, out)
    out.mkdir(parents=True, exist_ok=False)
    engine = args.godot.resolve()
    expected = dict(aircraft_id=args.aircraft, case_id=args.case, battery=args.battery, observer=True,
                    trim_profile=args.trim_profile,
                    physics_backend="native", godot=session_baseline.REQUIRED_GODOT_REPORT,
                    requested=dict(warmup_ticks=WARMUP, sample_ticks=args.samples))
    inputs = {"engine": engine, "session_probe": SESSION, "probe": PROBE,
              "receipt": app / "native/kernel" / RECEIPTS[sys.platform], "driver": Path(__file__),
              "reducer": HERE / "reduce.py", "verifier": HERE / "verify_identical.py",
              "validator": ROOT / "research/performance/session_baseline.py"}
    if args.case == "soft_cut":
        inputs.update(catalog=app / soft_cut.CATALOG, esc_checker=Path(soft_cut.__file__))
    hashes = {key: sha(path) for key, path in inputs.items()}
    receipt = json.loads(inputs["receipt"].read_bytes())
    reports = {}

    def fly(label: str, variant: Path | None = None) -> dict:
        output = out / f"{label}.json"
        case = case_options(args.case, args.roll_percent, True) if label.endswith("-witness") else base_case
        options = [f"--aircraft={args.aircraft}", f"--battery={args.battery}", *case,
                   "--physics-backend=native", f"--warmup-ticks={WARMUP}", f"--sample-ticks={args.samples}",
                   f"--output={output}"]
        if args.trim_profile is not None:
            options.append(f"--trim-profile={args.trim_profile}")
        if label.endswith("-timed"):
            options.append("--kernel-timing=on")
        if args.experimental_native_macos:
            options.append("--experimental-native-macos=true")
        if variant:
            options.append("--fixture=res://" + variant.relative_to(app).as_posix())
        result = run_checked([str(engine), "--headless", "--path", str(app), "--audio-driver", "Dummy",
                              "--script", str(PROBE), "--", *options], out / "checks", label=label, timeout=300,
                             required=[f"session probe: {args.aircraft} / {args.case} / {args.samples} samples / complete"])
        if not result["ok"]:
            raise ValueError(f"{label} failed, see {result['log']}")
        report = json.loads(output.read_bytes())
        errors = session_baseline.validate_probe_report(report, expected=expected)
        if report.get("roll_percent") != args.roll_percent or (witnessed and (args.case in report) != label.endswith("-witness")):
            errors.append("command or witness selection differs from request")
        if errors:
            raise ValueError(f"{label}: {errors}")
        check_native_window(report, args.samples)
        check_receipt(receipt, hashes["engine"], report)
        if report["experimental_native_macos"] != args.experimental_native_macos:
            raise ValueError(f"{label}: Mac opt-in differs from request")
        if report["probe_sha256"] != hashes["probe"] or (reports and identity(report) != identity(reports["current-1"])):
            raise ValueError(f"{label}: changed probe, host or simulation identity")
        reports[label] = report
        print(f"{label} complete", flush=True)
        return report

    with tempfile.TemporaryDirectory(prefix="fwu61-", dir=app / "data/aircraft") as temp:
        fixture = None
        if args.case == "soft_cut":
            fixture = Path(temp) / "current.json"
            source = soft_cut.fixture(inputs["catalog"].read_bytes())
            fixture.write_bytes(source)
            (out / "current.json").write_bytes(source)
        current = fly("current-1", fixture)
        stock = app / current["battery"]["data_path"].removeprefix("res://")
        if fixture is None:
            source = stock.read_bytes()
        if hashlib.sha256(source).hexdigest() != current["aircraft_sha256"]:
            raise ValueError("current aircraft data changed")
        arms = ["current"]
        if TERMS[args.aircraft]:
            reduced = without_terms(source, args.aircraft)
            (out / "without.json").write_bytes(reduced)
            variant = Path(temp) / "without.json"
            variant.write_bytes(reduced)
            without = fly("without-1", variant)
            if without["aircraft_sha256"] != hashlib.sha256(reduced).hexdigest():
                raise ValueError("session did not load the reduced data")
            fly("without-2", variant)
            fly("current-2", fixture)
            fly("current-timed", fixture)
            fly("without-timed", variant)
            if witnessed:
                fly("without-witness", variant)
            arms.append("without")
        else:
            fly("current-2", fixture)
            fly("current-timed", fixture)
        if witnessed:
            fly("current-witness", fixture)
        if stock.read_bytes() != source:
            raise ValueError("aircraft changed during measurement")
    if any(sha(path) != hashes[key] for key, path in inputs.items()):
        raise ValueError("inputs changed during measurement")
    summary = {"format": "openrc-fwu61 v1", **identity(current), "removed": TERMS[args.aircraft],
               "input_sha256": hashes, "budget_usec": BUDGET, "native_window": current["native_window"]}
    if args.case == "rolling":
        summary["roll_percent"] = args.roll_percent
    if witnessed:
        summary["cost_observations_enabled"] = current["cost_observations_enabled"]
    for arm in arms:
        summary[arm] = summarize(reports[f"{arm}-1"], reports[f"{arm}-2"], reports[f"{arm}-timed"],
                                 reports.get(f"{arm}-witness"), source=source if arm == "current" else reduced)
    if "without" in summary:
        a, b = summary["current"], summary["without"]
        summary["current_minus_without_usec"] = {
            "batch_p95": a["median_of_run_p95_usec"] - b["median_of_run_p95_usec"],
            "kernel_self": a["timed_usec_per_tick"]["kernel_self"] - b["timed_usec_per_tick"]["kernel_self"]}
    (out / "summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    print(f"FWU-61 complete: {out / 'summary.json'}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", required=True, type=Path)
    parser.add_argument("--app", type=Path, required=True, help="disposable imported project with native installed")
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--aircraft", choices=TERMS, default=STIK)
    parser.add_argument("--battery", choices=("ideal", "pack"), default="ideal")
    parser.add_argument("--experimental-native-macos", action="store_true")
    parser.add_argument("--case", choices=(*session_baseline.CASES, *WITNESSED_CASES), default="trim")
    parser.add_argument("--roll-percent", type=int, help="required for rolling only, throttle in 1..100")
    parser.add_argument("--trim-profile", choices=("reference", "production"),
                        help="production solves the Home/Quick Flight cruise trim before runway placement")
    parser.add_argument("--samples", type=int, default=14400)
    run(parser.parse_args())
