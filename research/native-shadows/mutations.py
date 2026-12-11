"""Source-level negative controls. Only writes temporary copies."""
from pathlib import Path
import os
import subprocess
import argparse
from concurrent.futures import ThreadPoolExecutor
import tempfile

CASES = [
    ("all-linear", "const double t = double(i) / count;", "lambda = 0; const double t = double(i) / count;"),
    ("snap-to-origin", "pitch*std::round(center/pitch)", "0.0"),
    ("nearest-even", "std::round(center/pitch)", "std::nearbyint(center/pitch)"),
    ("wrong-kernel", "kernel{1.,3.,4.,3.,1.}", "kernel{2.,2.,4.,2.,2.}"),
    ("phase-reversed", "double t=j/256.;", "double t=1.-j/256.;"),
    ("wrong-roof", "const double u=s*x-c*(y-h);", "if(y==16) y=0;\n        const double u=s*x-c*(y-h);"),
    ("no-gradient", "depth-(c/s)*(sample-u)-1e-10", "depth-1e-10"),
    ("overbias", "depth-(c/s)*(sample-u)-1e-10", "depth-(c/s)*(sample-u)-1e-3"),
    ("square-cloud", "energy*transmission*std::lerp", "energy*transmission*transmission*std::lerp"),
    ("square-fade", "std::lerp(1.,visible,weight)", "std::lerp(1.,visible,weight*weight)"),
    ("hard-only", "std::lerp(1.,visible,weight)", "std::lerp(1.,std::round(visible),weight)"),
    ("wrong-radius", "std::tan(rad(.53)*.5)", "std::tan(rad(.53))"),
]

# Check the expected diagnostic, not just a failure exit code.
EXPECTED = {
    "all-linear": "interior split",
    "snap-to-origin": "ties away from zero",
    "nearest-even": "ties away from zero",
    "wrong-kernel": "kernel impulse",
    "phase-reversed": "PASS",  # same set of phases, harmless iteration order
    "wrong-roof": "tile vs ray outside quantization band",
    "no-gradient": "horizontal plane correction",
    "overbias": "bias lost close contact",
    "square-cloud": "lit and occluded",
    "square-fade": "fractional visibility",
    "hard-only": "fractional visibility",
    "wrong-radius": "angular diameter",
}

# Frozen receipt for the original 29b5e52 source. Only used to reproduce
# the weaknesses of that version. The current suite always uses EXPECTED.
ORIGINAL = dict(EXPECTED)
ORIGINAL["snap-to-origin"] = "filter support"
for escaped in ("all-linear", "nearest-even", "wrong-kernel", "overbias",
                "square-fade", "hard-only"):
    ORIGINAL[escaped] = "PASS"


def run(source):
    compiler = os.environ.get("CXX", "g++")
    with tempfile.TemporaryDirectory() as out:
        cpp = Path(out) / "test.cpp"
        exe = Path(out) / ("test.exe" if os.name == "nt" else "test")
        cpp.write_text(source, encoding="utf-8")
        subprocess.run([compiler, "-std=c++20", "-O1", "-DNDEBUG", "-ffp-contract=off",
                        str(cpp), "-o", str(exe)], check=True, timeout=90)
        result = subprocess.run([str(exe)], capture_output=True, text=True, timeout=15)
        if result.returncode == 0 and result.stdout.splitlines()[-1].startswith("PASS "):
            return "PASS"
        if result.returncode == 1 and result.stderr.startswith("FAIL "):
            return result.stderr[5:].strip()
        raise RuntimeError(result)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--original", type=Path, help="check a copy of the 29b5e52 reference")
    args = parser.parse_args()
    source = args.original or Path(__file__).with_name("reference.cpp")
    expected = ORIGINAL if args.original else EXPECTED
    base = source.read_text(encoding="utf-8")
    if run(base) != "PASS":
        raise RuntimeError("Clean reference failed")

    def test(row):
        name, old, new = row
        if base.count(old) != 1:
            raise RuntimeError(f"Update mutation anchor for {name}")
        return name, run(base.replace(old, new))

    failures = 0
    with ThreadPoolExecutor(max_workers=3) as pool:
        for name, outcome in pool.map(test, CASES):
            matched = outcome == expected[name]
            print(name, outcome, "OK" if matched else "UNEXPECTED", flush=True)
            failures += int(not matched)
    if failures:
        raise SystemExit(f"{failures} unexpected results")
    if args.original:
        print("REPRODUCED original: 5 rejected faults, 6 escaped faults, 1 harmless control")
    else:
        print("PASS clean reference, 11 rejected faults, 1 harmless control")


if __name__ == "__main__":
    main()
