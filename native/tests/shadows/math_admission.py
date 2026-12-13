"""A1/A2 controls. Change only private copies of the reviewed inputs."""
import json
from pathlib import Path
import sys
import tempfile

from math_vectors import read_vectors, run


def check(executable, source):
    original = Path(source).read_text(encoding="utf-8")
    for mutation, message in [
        (lambda data: data.update(schema="unknown"), "invalid schema"),
        (lambda data: data["cases"].pop(), "invalid schema"),
        (lambda data: data["cases"].append(data["cases"][0]), "invalid schema"),
        (lambda data: data["cases"][0].update(abs_tol=-1), "negative tolerance"),
        (lambda data: data["cases"][1]["input"].update(near_m=float("nan")), "invalid number"),
        (lambda data: data["cases"][0]["expected"].update(old_pitch_m=float("inf")), "invalid number"),
        (lambda data: data["cases"][14]["input"].update(normal_ms=None), "invalid number"),
    ]:
        data = json.loads(original)
        mutation(data)
        try:
            read_vectors(json.dumps(data))
        except ValueError as error:
            if message in str(error):
                continue
            raise
        raise AssertionError(f"accepted invalid vector, expected {message}")

    with tempfile.TemporaryDirectory() as temp:
        target = Path(temp) / "altered.json"
        for name in ("M15", "M16"):
            data = json.loads(original)
            row = next(row for row in data["cases"] if row["id"] == name)
            if name == "M15":
                row["expected"]["difference_p95_vs_p95_difference_ms"][0].reverse()
            else:
                # Repeated looks cannot use the final fixed-sample false-positive rate.
                row["expected"]["false_positive_any_interim"] = row["expected"]["fair_tail"][-1]
            target.write_text(json.dumps(data), encoding="utf-8")
            try:
                run(executable, target, name)
            except ValueError as error:
                if str(error).startswith(f"{name} expected "):
                    continue
                raise
            raise AssertionError(f"accepted invalid inference for {name}")
    print("PASS seven malformed inputs and two false statistical conclusions")


if __name__ == "__main__":
    check(*sys.argv[1:])
