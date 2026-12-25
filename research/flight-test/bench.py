#!/usr/bin/env python3
"""FT-06: configurable flight benchmarks. A plan names tests, aircraft and parameters; this flies it and writes the report.

Usage (repository root):
  python research/flight-test/bench.py --list                     plans, tests and parameters
  python research/flight-test/bench.py                            the `character` plan on the whole fixed-wing fleet
  python research/flight-test/bench.py --plan quick --aircraft p51d-mustang-120,f4u-corsair-250
  python research/flight-test/bench.py --plan speeds --set dive.altitude_m=2000 --set dive.throttles=0,0.5,1
  python research/flight-test/bench.py --tests roll_feel --set roll_feel.sticks=0.1,0.3,1 --aircraft gp-extra-300s-60
  python research/flight-test/bench.py --plan my-plan.json --baseline tmp/bench/earlier-run
  python research/flight-test/bench.py --report tmp/bench/earlier-run --lang es        report again, without flying

A plan is a JSON file in benchmarks/ or anywhere else:
  {"format": "openrc-flight-benchmark v1", "title": {"en", "es"}, "what": {"en", "es"}, "aircraft": "all" | [ids],
   "tests": "all" | [names], "params": {test: {parameter: value}}, "flaps": 0-1, "battery": "default"}    (the last two are optional)
The command line wins over the plan. The tests that place the others (trim sweep, power-off stall, top speed) are always
added, because stall speed and top speed set the speeds of the rest. Flights use the native kernel when it is installed.

run.py flies and checks; this file only chooses. Output: <out>/<aircraft>/profile.json and traces, run.json, plan.json,
report.html, report.md and report.json. Results are predictions of the simulator's model, not measurements of an aircraft.
"""
import argparse
import datetime
import json
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import character
import run as runner

PLANS = HERE / "benchmarks"
FORMAT = "openrc-flight-benchmark v1"
PLACING = ("trim_sweep", "stall_power_off", "vmax")
KEYS = {"format", "title", "what", "aircraft", "tests", "params", "flaps", "battery"}


def card_order():
    return re.findall(r'^\s*_run\("([^"]+)"', runner.SCRIPT.read_text(encoding="utf-8"), re.M)


def load_plan(name):
    path = PLANS / f"{name}.json"
    if not path.is_file():
        path = Path(name)
    if not path.is_file():
        sys.exit(f"no plan '{name}': use one of {', '.join(sorted(p.stem for p in PLANS.glob('*.json')))} or a JSON file")
    try:
        plan = json.loads(path.read_text(encoding="utf-8"))
    except ValueError as error:
        sys.exit(f"{path}: {error}")
    if not isinstance(plan, dict) or plan.get("format") != FORMAT:
        sys.exit(f"{path}: expected format '{FORMAT}'")
    if set(plan) - KEYS:
        sys.exit(f"{path}: unknown keys {sorted(set(plan) - KEYS)}")
    return plan


def parse_set(text, specs):
    """test.parameter=value[,value...] -> (test, parameter, value). The card checks the ranges."""
    match = re.fullmatch(r"(\w+)\.(\w+)=(.+)", text)
    if not match:
        sys.exit(f"--set takes test.parameter=value, not '{text}'")
    test, name, raw = match.groups()
    spec = specs.get(test, {}).get(name)
    if spec is None:
        sys.exit(f"--set {test}.{name}: no such parameter (see --list)")
    try:
        values = [float(x) for x in raw.split(",")]
    except ValueError:
        sys.exit(f"--set {test}.{name}: '{raw}' is not a number or a list of numbers")
    if not isinstance(spec["value"], list) and len(values) != 1:
        sys.exit(f"--set {test}.{name} takes one number")
    return test, name, values if isinstance(spec["value"], list) else values[0]


def resolve(plan, args, specs, order):
    """The plan with the command line applied: {aircraft, tests, params, flaps}."""
    tests = args.tests.split(",") if args.tests else plan.get("tests", "all")
    tests = list(order) if tests == "all" else tests
    unknown = [t for t in tests if t not in order]
    if unknown or not tests:
        sys.exit(f"unknown tests: {', '.join(unknown) or 'none given'} (see --list)")
    wanted = set(tests) | set(PLACING)
    params = {test: dict(values) for test, values in plan.get("params", {}).items()}
    for text in args.set or []:
        test, name, value = parse_set(text, specs)
        params.setdefault(test, {})[name] = value
    unused = sorted(set(params) - wanted)
    if unused:
        sys.exit(f"parameters given for tests that are not in the plan: {', '.join(unused)}")
    aircraft = args.aircraft or plan.get("aircraft", "all")
    return {"aircraft": aircraft if isinstance(aircraft, str) else ",".join(aircraft),
            "tests": [t for t in order if t in wanted], "params": params,
            "flaps": args.flaps if args.flaps is not None else plan.get("flaps"),
            "battery": args.battery or plan.get("battery", "default")}


def describe(binary, params_file=None):
    extra = [f"--params={params_file}"] if params_file else []
    result = runner.godot(binary, ["--describe"] + extra, 300)
    text = result.stdout + "\n" + result.stderr
    match = re.search(r"^FT-CARD (\{.*\})$", text, re.M)
    if result.returncode or not match:
        problem = re.search(r"--params: .*", text)
        sys.exit(problem.group(0) if problem else "the card did not describe itself:\n" + text)
    return json.loads(match.group(1))


def show_list(card, order, lang):
    print(f"Plans ({PLANS.relative_to(runner.ROOT).as_posix()}):")
    for path in sorted(PLANS.glob("*.json")):
        plan = load_plan(path.stem)
        count = len(order) if plan["tests"] == "all" else len(set(plan["tests"]) | set(PLACING))
        print(f"  {path.stem:12} {count:3} tests  {plan['what'][lang]}")
    print("\nTests of " + card["version"] + " (* takes parameters):")
    print("  " + ", ".join(t + ("*" if t in card["params"] else "") for t in order))
    print("\nParameters (--set test.parameter=value):")
    for test in order:
        for name, spec in card["params"].get(test, {}).items():
            value = ",".join(f"{x:g}" for x in spec["value"]) if isinstance(spec["value"], list) else f"{spec['value']:g}"
            print(f"  {test + '.' + name:32} {value:22} {spec['min']:g} to {spec['max']:g} {spec['unit']}: {spec['what']}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--plan", default="character")
    parser.add_argument("--aircraft", help="catalog ids separated by commas, or all")
    parser.add_argument("--tests", help="fly these tests instead of the plan's")
    parser.add_argument("--set", action="append", metavar="TEST.PARAMETER=VALUE")
    parser.add_argument("--flaps", type=float, help="fly the whole plan with the flaps at this fraction (0-1)")
    parser.add_argument("--battery", choices=("default", "ideal", "pack"), help="electric aircraft: what a player gets (default), a constant source or the finite pack")
    parser.add_argument("--backend", choices=("auto", "native", "gdscript_reference"), default="auto")
    parser.add_argument("--jobs", type=int, default=4)
    parser.add_argument("--out", help="new or empty directory (default: tmp/bench/<plan>-<time>)")
    parser.add_argument("--baseline", help="an earlier run: the report shows what changed, and changes.md lists every value")
    parser.add_argument("--lang", choices=("en", "es"), default="en", help="language of the report")
    parser.add_argument("--godot")
    parser.add_argument("--source-commit", help="for a copy without Git on another machine: the commit it was made from")
    parser.add_argument("--list", action="store_true", help="show plans, tests and parameters")
    parser.add_argument("--report", metavar="DIR", help="write the report of an existing run again, without flying")
    args = parser.parse_args()

    if args.report:
        print(character.write(Path(args.report), args.lang, args.baseline))
        return
    binary = runner.find_godot(args.godot)
    order = card_order()
    card = describe(binary)
    if args.list:
        show_list(card, order, args.lang)
        return
    plan = load_plan(args.plan)
    chosen = resolve(plan, args, card["params"], order)
    out = Path(args.out) if args.out else runner.ROOT / "tmp" / "bench" / f"{Path(args.plan).stem}-{datetime.datetime.now():%Y%m%d-%H%M%S}"
    if out.exists() and (not out.is_dir() or any(out.iterdir())):
        parser.error("--out must be a new or empty directory; existing evidence is preserved")
    if args.baseline and not (Path(args.baseline) / "run.json").is_file():
        parser.error("--baseline must name an earlier run directory")
    out.parent.mkdir(parents=True, exist_ok=True)
    backend = args.backend if args.backend != "auto" else ("native" if card["native_available"] else "gdscript_reference")
    params_file = out.with_name(out.name + ".params.json")
    command = [sys.executable, str(HERE / "run.py"), "--out", str(out), "--aircraft", chosen["aircraft"], "--jobs", str(args.jobs),
               "--only", ",".join(chosen["tests"]), "--physics-backend", backend, "--battery", chosen["battery"], "--godot", binary]
    try:
        if chosen["params"]:
            params_file.write_text(json.dumps(chosen["params"]), encoding="utf-8")
            describe(binary, params_file.resolve()) # refuses a wrong parameter before anything flies
            command += ["--params", str(params_file)]
        if args.source_commit:
            command += ["--source-commit", args.source_commit]
        if chosen["flaps"] is not None:
            command += ["--flaps", str(chosen["flaps"])]
        print(f"{plan['title'][args.lang]}: {len(chosen['tests'])} tests, aircraft {chosen['aircraft']}, {backend}", flush=True)
        code = subprocess.run(command).returncode
    finally:
        params_file.unlink(missing_ok=True)
    if not (out / "run.json").is_file():
        sys.exit(code or 1)
    (out / "plan.json").write_text(json.dumps({**plan, **chosen, "name": Path(args.plan).stem}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(character.write(out, args.lang, args.baseline))
    if args.baseline:
        compared = subprocess.run([sys.executable, str(HERE / "compare.py"), args.baseline, str(out), "--shared-tests", "--shared-aircraft", "--allow-card-change", "--allow-parameter-change", "--out", str(out / "changes.md")],
                                  capture_output=True, text=True)
        print(compared.stderr.strip() if compared.returncode else f"changes against {args.baseline}: {out / 'changes.md'}")
        code = code or compared.returncode
    sys.exit(code)


if __name__ == "__main__":
    main()
