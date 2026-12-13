"""Compare three matched V1d exposures in display space. Requires flip-evaluator 1.7."""
import argparse
import ast
import json
from pathlib import Path

from pass_compare import measure


def matched(paths, balanced_pair=False):
    """One fixed 16/4/1 control, then either a ray-count sweep or two matched 4/3/1 trials."""
    reports = [measure(path) for path in paths]
    for report in reports:
        if report["flags"] != 3389128 or report["hits"]["changed"] or report["pilot"]["changed"]:
            raise ValueError("Require stationary repeats and matching hit masks")
        for key in ("path", "camera", "centre", "fov", "hits"):
            if reports[0][key] != report[key]:
                raise ValueError(f"Mismatched {key}")
    trials = (["--rt_realism=balanced"], ["--rt_realism=balanced"]) if balanced_pair else (
        ["--rt_realism=reduced"], ["--rt_realism=reduced", "--rt_ambient=3"])
    for report, overrides in zip(reports, (["--rt_realism=combined"], *trials), strict=True):
        base = [a for a in report["args"] if a not in overrides]
        if (base != [a for a in reports[0]["args"] if a != "--rt_realism=combined"]
                or not all(report["args"].count(a) == 1 for a in overrides)
                or "--rt_quality=high" not in base or any(a.startswith(("--rt_ambient=", "--rt_samples=",
                    "--rt_specular=", "--rt_realism=", "--rt_debug_flags=")) for a in base)):
            raise ValueError(f"Expected High combined and trials {trials}")
    return reports


def bounds(projected):
    x, y = (round(v) for v in ast.literal_eval(projected))
    x -= 512
    y -= 400
    if not (96 <= x <= 800 and 72 <= y <= 392):
        raise ValueError("Aircraft window leaves crop")
    return slice(y - 72, y + 72), slice(x - 96, x + 96)


def compare(paths, ppd, balanced_pair=False):
    import flip_evaluator
    import numpy as np
    from importlib.metadata import version

    if version("flip-evaluator") != "1.7" or not np.isfinite(ppd) or ppd <= 0:
        raise ValueError("Expected flip-evaluator 1.7 and positive finite pixels per degree")
    reports = matched(paths, balanced_pair)
    frames = [json.loads((path / "result.json").read_text())["frames"] for path in paths]
    output = {"path": reports[0]["path"], "ppd": ppd, "metric": "LDR-FLIP 1.7",
              "pilot_sha256": [r["pilot"]["ordered_sha256"] for r in reports]}
    labels = ("baseline", "candidate") if balanced_pair else ("one", "three")
    for trial, label in enumerate(labels, start=1):
        regions = {"crop": [], "aircraft_window": [], "foreground": []}
        for i in range(-12, 13):
            key = f"0_{i}"
            for field in ("cg_px", "root", "offset_m"):
                if frames[0][key][field] != frames[trial][key][field]:
                    raise ValueError(f"Different pose at {key}")
            reference, candidate = (str(paths[j] / (key + ".png")) for j in (0, trial))
            error, _, _ = flip_evaluator.evaluate(reference, candidate, "LDR", applyMagma=False,
                                                  parameters={"ppd": ppd})
            if error.shape != (464, 896, 1) or not np.isfinite(error).all():
                raise ValueError("Invalid FLIP result")
            regions["crop"].append(error)
            regions["aircraft_window"].append(error[bounds(frames[0][key]["cg_px"])])
            regions["foreground"].append(error[368:])
        output[label] = {}
        for name, errors in regions.items():
            means = np.mean(errors, axis=(1, 2, 3), dtype=np.float64)
            output[label][name] = {"mean": float(means.mean()), "p95": float(np.percentile(errors, 95)),
                                   "worst_mean": float(means.max()), "worst_position": int(means.argmax()) - 12}
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ppd", type=float, required=True)
    parser.add_argument("--balanced-pair", action="store_true",
                        help="Compare two balanced arms against combined High. Verify external switches separately.")
    parser.add_argument("paths", type=Path, nargs=3)
    args = parser.parse_args()
    print(json.dumps(compare(args.paths, args.ppd, args.balanced_pair), indent=2, allow_nan=False))
