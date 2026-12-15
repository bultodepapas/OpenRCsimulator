"""VQ-04b-S11. Admit matched standalone lab observations before computing paired deltas."""
import argparse
from hashlib import sha256
import json
import math
import re
from pathlib import Path
import statistics
import subprocess
import sys
from tempfile import TemporaryFile

METRICS = ("median", "p50", "p95", "p99", "maximum")
CONTEXT = ("device", "driver", "backend", "renderer", "aa", "power", "clocks", "monitors",
           "timer", "content", "quality", "tape", "internal", "drawable", "output", "warmup")
VARIANT = ("mode", "build", "shader", "passes")
DIRECT = "shelter-direct-api-v1"
TIMING = "shelter-direct-timing-v1"
BUFFERED = "shelter-buffered-timing-v1"
DIRECT_PATHS = (DIRECT,TIMING,BUFFERED)
DIRECT_TIMER = "steady-ns/prepare-to-completion/direct"


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def unique(pairs):
    data = dict(pairs)
    require(len(data) == len(pairs), "duplicate JSON field")
    return data


def decode(raw):
    return json.loads(raw, object_pairs_hook=unique)


def named(value):
    return isinstance(value, str) and value.strip().lower() not in ("", "unknown", "unavailable", "n/a")


def schedule(plan):
    context = plan["context"]
    buffered = context["renderer"]==BUFFERED
    require(plan["schema"] == ("openrc.shadow.cycles.v1" if buffered else "openrc.shadow.pairs.v1"),
            "wrong schedule schema")
    identities = CONTEXT[:-1]
    if context["renderer"]=="shelter-checked-api-v1":
        identities += ("host",)
    if context["renderer"] in DIRECT_PATHS:
        identities += ("host","format","presentation")
        require(context["timer"]==DIRECT_TIMER and plan["channel"]=="frame_ms", "wrong direct timer")
        if context["presentation"]=="offscreen":
            require(context["output"]==context["drawable"]=="offscreen", "wrong offscreen target")
        else:
            require(context["backend"]=="vk" and re.fullmatch(r"fifo/[1-9][0-9]*",context["presentation"]) and
                    context["output"]=="presentation-queued-unmeasured" and context["drawable"]==context["internal"],
                    "wrong FIFO target")
        reference = plan.get("reference")
        require(isinstance(reference,dict) and set(reference)=={"A","B"} and
                all(isinstance(images,list) and len(images)==19 and
                    all(isinstance(h,str) and re.fullmatch("[a-f0-9]{64}",h) for h in images)
                    for images in reference.values()), "missing shelter color reference")
        require(reference["A"]!=reference["B"], "no visible shelter mode change")
    require(set(context) == {*identities,"warmup"} and all(named(context[k]) for k in identities), "missing identity")
    warmup = context["warmup"]
    require(type(warmup) is int and warmup >= 0, "invalid warmup")
    require(plan["channel"] in ("frame_ms", "cpu_ms", "gpu_ms"), "unknown timing channel")
    for key in ("A", "B"):
        variant = plan[key]
        require(set(variant) == set(VARIANT) and all(named(variant[k]) for k in VARIANT[:-1]), "invalid variant")
        passes = variant["passes"]
        require(isinstance(passes, list) and passes and all(map(named, passes)) and
                len(passes) == len(set(passes)), "invalid pass inventory")
    changed = {key for key in VARIANT if plan["A"][key] != plan["B"][key]}
    require(isinstance(plan["changes"], list) and changed and set(plan["changes"]) == changed, "undeclared arm change")
    frames = plan["frames"]
    require(isinstance(frames, list) and frames, "missing measurement window")
    for seq, frame in enumerate(frames, warmup+1):
        require(isinstance(frame, list) and len(frame) == 3 and type(frame[0]) is int and
                frame[0] == seq and all(map(named, frame[1:])), "invalid presentation schedule")
    orders = plan["pairs"]
    require(isinstance(orders, list) and 1 <= len(orders) <= 1000 and
            len(orders)*len(frames) <= 1000000, "invalid pair dimensions")
    if buffered:
        cycles = plan["cycles"]
        require(type(cycles) is int and 1<=cycles<=100000 and len(frames)==19 and
                19<=warmup<=1900000 and warmup%19==0 and context["presentation"]=="offscreen" and
                len(orders)*(warmup+19*cycles)<=12000000, "invalid buffered window")
        require(orders[0]==["control","AA"] and
                all(order==("AB" if i%2==0 else "BA") for i,(_,order) in enumerate(orders[1:])),
                "invalid buffered order")
    else:
        require("cycles" not in plan, "unexpected cycle count")
    seen = set()
    for pair, order in orders:
        require(named(pair) and pair not in seen and order in ("AB", "BA", "AA"), "invalid pair order or ID")
        seen.add(pair)
    comparisons = [order for _, order in orders if order != "AA"]
    require(len(comparisons) >= 3 and all(a != b for a, b in zip(comparisons, comparisons[1:])),
            "expected at least three alternating comparisons")


def admit(plan, runs, digest, read_arm=None):
    schedule(plan)
    require(isinstance(runs, list) and len(runs) == 2*len(plan["pairs"]), "missing or extra arm")
    sessions = set()
    pairs = []
    for i, (pair, order) in enumerate(plan["pairs"]):
        values = []
        for slot, arm in enumerate(order):
            run = runs[2*i+slot]
            require(run["plan_sha256"] == digest, "wrong declaration")
            require(run["pair"] == pair and run["arm"] == arm, "wrong pair or order")
            require(named(run["session"]) and run["session"] not in sessions, "reused process")
            sessions.add(run["session"])
            require(run["success"] is True and run["fallback"] is False, "failed or fallback arm")
            require(run["context"] == plan["context"] and type(run["context"]["warmup"]) is int,
                    "mismatched device, workload or timing method")
            require(run["variant"] == plan[arm], "wrong build, shader, mode or passes")
            if plan["context"]["renderer"] in DIRECT_PATHS:
                require(run.get("audit")==plan["reference"][arm], "missing or mismatched direct color audit")
            if plan["context"]["renderer"]==BUFFERED:
                require(read_arm is not None, "buffered timings require original process streams")
                times = read_arm(2*i+slot+1,run)
                require(len(times)==plan["cycles"]*19, "incomplete buffered window")
                values.append(times)
                continue
            samples = run["samples"]
            require(len(samples) == len(plan["frames"]), "incomplete window")
            times = []
            last_token = 0
            for expected, sample in zip(plan["frames"], samples):
                require(sample["frame"] == expected and type(sample["frame"][0]) is int,
                        "presentation, pose or camera mismatch")
                token = sample["completion"]
                require(type(token) is int and token > last_token, "stale completion")
                last_token = token
                passes = sample["passes"]
                require(set(passes) == set(plan[arm]["passes"]) and all(
                    type(t) is int and t == token for t in passes.values()), "incomplete pass receipt")
                time = sample.get(plan["channel"])
                require(type(time) in (int, float) and math.isfinite(time) and 0 <= time <= 3600000,
                        "unavailable or invalid timing")
                if plan["context"]["renderer"] in (DIRECT,TIMING):
                    require(token==expected[0] and time>0, "wrong direct completion")
                    if plan["context"]["presentation"]=="offscreen":
                        require("acquire_ns" not in sample and "present_ns" not in sample, "unexpected FIFO calls")
                    else:
                        calls = [sample.get(k) for k in ("acquire_ns","present_ns")]
                        require(all(type(t) is int and t>=0 for t in calls) and sum(calls)<=round(time*1e6),
                                "invalid FIFO call intervals")
                times.append(time)
            values.append(times)
        if order == "BA":
            values.reverse()
        pairs.append((pair, order, values))
    return pairs


def reduce_pairs(executable, pairs, scratch):
    # AA retains launch order. For BA, the admission pass already restored A then B.
    with TemporaryFile(mode="w+", dir=scratch) as source:
        print(len(pairs),len(pairs[0][2][0]),file=source)
        for _, _, arms in pairs:
            for values in arms:
                for start in range(0,len(values),8192):
                    print(" ".join(map(str,values[start:start+8192])),file=source)
        source.seek(0)
        result = subprocess.run([executable], stdin=source, text=True, capture_output=True,
                                check=True, timeout=120)
    numbers = [list(map(float, line.split())) for line in result.stdout.splitlines()]
    require(len(numbers) == len(pairs)+1 and len(numbers[-1]) == len(METRICS) and
            all(len(row) == 3*len(METRICS) for row in numbers[:-1]) and
            all(math.isfinite(x) for row in numbers for x in row), "invalid statistics output")
    return numbers[:-1], numbers[-1]


def analyze(plan_bytes, raw_bytes, executable, read_arm=None, scratch=None):
    digest = sha256(plan_bytes).hexdigest()
    report = {"plan_sha256": digest, "runs_sha256": sha256(raw_bytes).hexdigest(), "exclusions": []}
    try:
        plan = decode(plan_bytes)
        admitted = admit(plan, decode(raw_bytes), digest, read_arm)
        comparisons = [pair for pair in admitted if pair[1] != "AA"]
        controls = [pair for pair in admitted if pair[1] == "AA"]
        rows, medians = reduce_pairs(executable, comparisons, scratch)
        noise = reduce_pairs(executable, controls, scratch)[0] if controls else []
        report.update(channel=plan["channel"], metrics={})
        for q, metric in enumerate(METRICS):
            series = [{"pair": pair, "order": order, "a": row[3*q], "b": row[3*q+1], "delta": row[3*q+2]}
                      for (pair, order, _), row in zip(comparisons, rows)]
            deltas = [row["delta"] for row in series]
            by_order = {order: statistics.median(row["delta"] for row in series if row["order"] == order)
                        for order in sorted({row["order"] for row in series})}
            variation = {pair: row[3*q+2] for (pair, _, _), row in zip(controls, noise)}
            unresolved = len(by_order) < 2 or not variation or min(by_order.values())*max(by_order.values()) <= 0 \
                or max(map(abs, variation.values())) >= abs(medians[q])
            report["metrics"][metric] = dict(pairs=series, median_delta=medians[q], order_medians=by_order,
                                             minimum=min(deltas), maximum=max(deltas), aa=variation,
                                             unresolved=unresolved)
            if plan["context"]["renderer"]==BUFFERED:
                report["metrics"][metric]["control_arms"] = noise[0][3*q:3*q+2]
        # Fixed-tape checks alone never qualify a sustained or live comparison.
        report["status"] = ("diagnostic" if plan["context"]["renderer"] in
                            (*DIRECT_PATHS,"shelter-checked-api-v1") else "exploratory")
    except (KeyError, TypeError, ValueError, IndexError, AttributeError, OverflowError, subprocess.SubprocessError, OSError) as error:
        report.pop("metrics", None)
        report["status"] = "rejected"
        report["exclusions"].append(str(error))
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("plan", type=Path)
    parser.add_argument("runs", type=Path)
    parser.add_argument("--stats", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    plan, raw = args.plan.read_bytes(), args.runs.read_bytes()
    args.out.mkdir(exist_ok=False)
    (args.out / "plan.json").write_bytes(plan)
    (args.out / "runs.json").write_bytes(raw)
    report = analyze(plan, raw, args.stats.resolve(),scratch=args.out)
    (args.out / "report.json").write_text(json.dumps(report, indent=2, allow_nan=False)+"\n", encoding="utf-8")
    print(report["status"], *report["exclusions"])
    return int(report["status"] == "rejected")


if __name__ == "__main__":
    sys.exit(main())
