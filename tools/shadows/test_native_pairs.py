"""I11, A/A, negative pair admission and CLI artifact retention. Invoked by CTest."""
from copy import deepcopy
from hashlib import sha256
import json
from pathlib import Path
import subprocess
import sys
import tempfile

if __package__:
    from . import native_pairs as pairs
else:
    import native_pairs as pairs


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def encode(value):
    return json.dumps(value).encode()


def fixture(a, b, noise=0.1):
    # Three comparisons and one control, two warmup presentations then two timed samples.
    plan = {
        "schema": "openrc.shadow.pairs.v1", "channel": "gpu_ms", "changes": ["mode", "passes"],
        "context": {k: "test-"+k for k in pairs.CONTEXT},
        "A": dict(mode="off", build="test-build", shader="test-shader", passes=["eye"]),
        "B": dict(mode="hard", build="test-build", shader="test-shader", passes=["depth", "eye"]),
        "frames": [[3, "pose1", "camera"], [4, "pose2", "camera"]],
        "pairs": [["first", "AB"], ["second", "BA"], ["third", "AB"], ["control", "AA"]]
    }
    plan["context"]["warmup"] = 2
    digest = sha256(encode(plan)).hexdigest()
    runs = []
    for i, (pair, order) in enumerate(plan["pairs"]):
        for slot, arm in enumerate(order):
            value = 1+slot*noise if order == "AA" else (a if arm == "A" else b)[i]
            samples = [dict(frame=frame, completion=seq, passes=dict.fromkeys(plan[arm]["passes"], seq),
                            gpu_ms=value) for seq, frame in enumerate(plan["frames"], 10)]
            runs.append(deepcopy(dict(plan_sha256=digest, pair=pair, arm=arm, session=str(len(runs)),
                                     success=True, fallback=False, context=plan["context"],
                                     variant=plan[arm], samples=samples)))
    return encode(plan), runs


def check(stats):
    plan, runs = fixture([1, 20, 21], [2, 21, 4])
    def score(rows):
        return pairs.analyze(plan, encode(rows), stats)

    report = score(runs)
    require(report["status"] == "exploratory", report)
    metric = report["metrics"]["median"]
    require([p["delta"] for p in metric["pairs"]] == [1, 1, -17] and metric["median_delta"] == 1,
            "subtracted group medians")
    require(metric["unresolved"], "order effect lost")
    require(list(metric["order_medians"]) == ["AB", "BA"], "unstable report order")
    _, projected = fixture([1, 1.2, 1.1], [1.3, 1.2, 1.6])
    require(abs(score(projected)["metrics"]["median"]["median_delta"]-.3) < 1e-10, "second I11 vector")
    _, noisy = fixture([3]*3, [2]*3, noise=1.2)
    require(score(noisy)["metrics"]["p95"]["unresolved"], "A/A noise ignored")
    _, stable = fixture([3]*3, [2]*3)
    require(not score(stable)["metrics"]["p95"]["unresolved"], "consistent exploratory sign lost")
    for sample, value in zip(stable[1]["samples"], [1, 5]):
        sample["gpu_ms"] = value
    metrics = score(stable)["metrics"]
    require([metrics[k]["pairs"][0]["b"] for k in ("p50", "median", "p95")] == [1, 3, 5],
            "nearest-rank p50 or p95 changed")

    for reason, mutate in [
        ("device", lambda r: r[1]["context"].update(device="substituted")),
        ("device", lambda r: r[1]["context"].update(renderer="different")),
        ("declaration", lambda r: r[1].update(plan_sha256="wrong")),
        ("reused", lambda r: r[1].update(session=r[0]["session"])),
        ("order", lambda r: r.reverse()),
        ("order", lambda r: r[1].update(arm="A")),
        ("missing", lambda r: r.pop()),
        ("fallback", lambda r: r[0].update(fallback=True)),
        ("fallback", lambda r: r[-1].update(success=False)),
        ("build", lambda r: r[0]["variant"].update(shader="different")),
        ("window", lambda r: r[0]["samples"].pop()),
        ("pose", lambda r: r[0]["samples"][0].update(frame=[3, "wrong", "camera"])),
        ("completion", lambda r: r[1]["samples"][1].update(completion=10)),
        ("receipt", lambda r: r[1]["samples"][0]["passes"].pop("depth")),
        ("receipt", lambda r: r[1]["samples"][0]["passes"].update(depth=9)),
        ("timing", lambda r: r[1]["samples"][1].pop("gpu_ms")),
        ("timing", lambda r: r[1]["samples"][1].update(gpu_ms=float("nan"))),
    ]:
        changed = deepcopy(runs)
        mutate(changed)
        rejected = score(changed)
        require(rejected["status"] == "rejected" and reason in rejected["exclusions"][0] and
                "metrics" not in rejected, (reason, rejected))

    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        (base/"plan").write_bytes(plan)
        raw = encode(runs[:-1])
        (base/"runs").write_bytes(raw)
        out = base/"out"
        result = subprocess.run([sys.executable, "-B", pairs.__file__, base/"plan", base/"runs",
                                 "--stats", stats, "--out", out], capture_output=True, timeout=30)
        require(result.returncode == 1 and (out/"runs.json").read_bytes() == raw and
                (out/"plan.json").read_bytes() == plan and json.loads((out/"report.json").read_bytes())["exclusions"],
                "lost failed comparison")
    print("PASS paired I11 examples, order and noise, invalid arms and raw exclusion log")


if __name__ == "__main__":
    check(sys.argv[1])
