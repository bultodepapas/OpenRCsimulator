#!/usr/bin/env python3
"""NK-15b. Cost of a Club flight with the RC car circuit off and on, with the backend that really flew."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
from statistics import median
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(ROOT))
import reduce

PROBE = HERE / "circuit_probe.gd"
AIRCRAFT = ("jensen-das-ugly-stik-60", "p51d-mustang-120", "gp-extra-300s-60")
REGIMES = ("cruise", "low-pass", "parked")
ARMS = ("off", "on")
BUDGET_USEC = 500  # Gate P, per tick
FORMAT = "openrc-circuit-rows v1"


class RowError(ValueError):
    pass


def schedule(aircraft: list[str], regimes: list[str], repeats: int) -> list[tuple[str, str, str, int]]:
    """Both arms side by side, with the order reversed on every other repeat."""
    return [(vehicle, regime, arm, repeat) for repeat in range(repeats) for vehicle in aircraft
            for regime in regimes for arm in (ARMS if repeat % 2 == 0 else ARMS[::-1])]


def check(report: dict, vehicle: str, regime: str, arm: str, samples: int) -> None:
    """The flight must be the requested one, over the circuit, with the circuit really installed or absent."""
    circuit = report.get("circuit") or {}
    if report.get("complete") is not True or len(report.get("tick_usec") or []) != samples:
        raise RowError(f"incomplete flight: {report.get('failure')}")
    if (report.get("aircraft_id"), circuit.get("regime"), circuit.get("arm")) != (vehicle, regime, arm):
        raise RowError("report belongs to another row")
    if bool(circuit.get("installed")) != (arm == "on"):
        raise RowError("installed circuit differs from the requested arm")
    clearance = circuit.get("min_clearance_m")
    if regime == "parked" and circuit.get("ends_on_dirt") is not True:
        raise RowError("the parked aircraft left the dirt")
    if regime == "low-pass" and not (circuit.get("ticks_over_circuit") == samples and 1.0 < clearance < 8.0):
        raise RowError("the low pass left the circuit; use fewer sample ticks for a fast aircraft")
    if regime == "cruise" and not clearance > 20.0:
        raise RowError("the cruise lost its height")


def row(reports: list[dict]) -> dict:
    """One aircraft, regime and arm, from its repeated processes."""
    first = reports[0]
    backends = {report["backend"]["actual"].get("backend") for report in reports}
    if len(backends) != 1 or len({report["fingerprint"] for report in reports}) != 1:
        raise RowError("repeats flew different backends or trajectories")
    ticks = [reduce.tick_stats(report["tick_usec"]) for report in reports]
    gates = [reduce.gate_p(report["tick_usec"]) for report in reports]
    p95 = median(gate["p95_batch_mean_usec"] for gate in gates)
    return {"aircraft": first["aircraft_id"], "regime": first["circuit"]["regime"], "circuit": first["circuit"]["arm"],
            "backend_requested": first["backend"]["requested"], "backend": backends.pop(),
            "backend_reason": first["circuit"]["backend_reason"], "circuit_identity": first["circuit"]["installed"],
            "repeats": len(reports), "p50_usec": median(t["p50_usec"] for t in ticks),
            "p99_usec": median(t["p99_usec"] for t in ticks), "max_usec": max(t["max_usec"] for t in ticks),
            "p95_batch_mean_usec": p95, "within_gate_p_budget": p95 <= BUDGET_USEC,
            "fingerprint": first["fingerprint"]}


def markdown(rows: list[dict]) -> str:
    lines = ["| Aircraft | Regime | Circuit | Backend | p50 µs | p99 µs | Max µs | p95 of 120-tick means, µs |",
             "| --- | --- | --- | --- | ---: | ---: | ---: | ---: |"]
    for item in rows:
        lines.append(f"| {item['aircraft']} | {item['regime']} | {item['circuit']} | {item['backend']} | {item['p50_usec']:.0f} "
                     f"| {item['p99_usec']:.0f} | {item['max_usec']:.0f} | {item['p95_batch_mean_usec']:.0f} |")
    return "\n".join(lines) + "\n"


def run(args: argparse.Namespace) -> int:
    from tools.godot.run_checked import run_checked
    from tools.testqueue import common as admission
    admission.require_exclusive("headless")
    if args.samples < reduce.BATCH_TICKS or args.samples % reduce.BATCH_TICKS or args.repeats < 1:
        raise RowError(f"samples must be a multiple of {reduce.BATCH_TICKS}, repeats positive")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    flown: dict[tuple[str, str, str], list[dict]] = {}
    for vehicle, regime, arm, repeat in schedule(args.aircraft, args.regime, args.repeats):
        label = f"{vehicle}-{regime}-{arm}-{repeat + 1}"
        output = out / f"{label}.json"
        case = "runway" if regime == "parked" else "trim"
        options = [f"--aircraft={vehicle}", f"--case={case}", f"--regime={regime}", f"--circuit={arm}",
                   "--physics-backend=native", f"--warmup-ticks={args.warmup}", f"--sample-ticks={args.samples}",
                   f"--output={output}"]
        if args.experimental_native_macos:
            options.append("--experimental-native-macos=true")
        result = run_checked([str(args.godot.resolve()), "--headless", "--path", str(args.app.resolve()),
                              "--audio-driver", "Dummy", "--script", str(PROBE), "--", *options],
                             out / "checks", label=label, timeout=120,
                             required=[f"session probe: {vehicle} / {case} / {args.samples} samples / complete"])
        if not result["ok"]:
            raise RowError(f"{label} failed, see {result['log']}")
        report = json.loads(output.read_bytes())
        try:
            check(report, vehicle, regime, arm, args.samples)
        except RowError as error:
            raise RowError(f"{label}: {error}") from error
        flown.setdefault((vehicle, regime, arm), []).append(report)
        print(f"flown {label}", flush=True)
    rows = [row(flown[key]) for key in sorted(flown, key=lambda k: (args.aircraft.index(k[0]), REGIMES.index(k[1]), ARMS.index(k[2])))]
    machine = next(iter(flown.values()))[0]["machine"]
    (out / "rows.json").write_text(json.dumps({"format": FORMAT, "machine": machine, "warmup_ticks": args.warmup,
                                               "sample_ticks": args.samples, "rows": rows}, indent=2) + "\n", encoding="utf-8")
    text = markdown(rows)
    (out / "rows.md").write_text(text, encoding="utf-8")
    print(text, end="")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, required=True)
    parser.add_argument("--app", type=Path, default=ROOT / "app")
    parser.add_argument("--out", type=Path, required=True, help="a new directory")
    parser.add_argument("--aircraft", nargs="+", default=list(AIRCRAFT))
    parser.add_argument("--regime", nargs="+", choices=REGIMES, default=list(REGIMES))
    parser.add_argument("--repeats", type=int, default=3)
    parser.add_argument("--warmup", type=int, default=120)
    parser.add_argument("--samples", type=int, default=240)
    parser.add_argument("--experimental-native-macos", action="store_true")
    try:
        return run(parser.parse_args())
    except (RowError, FileExistsError) as error:
        print(f"circuit rows: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
