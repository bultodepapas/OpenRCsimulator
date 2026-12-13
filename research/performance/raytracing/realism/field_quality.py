"""Check matched guarded Club screenshots before comparing local field budgets."""
import argparse
import hashlib
from importlib.metadata import version
import json
from pathlib import Path


def inputs(root, budget):
    def read(name):
        return json.loads((root / name).read_text(encoding="utf-8"))

    receipt = read("receipt.json")
    meta = read("stik.json")
    evidence = meta["visual_evidence"]
    log = (root / "engine.log").read_text(encoding="utf-8")
    statuses = [json.loads(line[12:])["engine_status"] for line in log.splitlines() if line.startswith("ray_tracing ")]
    if (receipt["engine_exit"] != 0 or receipt["stop_reason"] != "completed"
            or 'Inserted device layer "VK_LAYER_KHRONOS_validation"' not in log or not statuses
            or any(term in log for term in ("ERROR:", "SYNC-HAZARD", "Validation Error", "VUID-"))):
        raise ValueError(f"{root}: no clean validated capture")
    status = statuses[-1]
    digest = hashlib.sha256((root / "stik.png").read_bytes()).hexdigest()
    if (meta["sha256"] != digest or meta["adapter"] != receipt["gpu"]
            or evidence["camera"]["viewport"] != [1920, 1080] or evidence["render_settings"]["msaa_3d"] != 2
            or evidence["seed"]["requested"] != "VQ-RTL" or not status["active"]
            or status["frame_index"] != 0 or status["quad_azimuth"] or status["field_budget"] != budget
            or status["debug_flags"] != 3389128 or status["pending_builds"] or status["lit_instances"] <= 0
            or [status[k] for k in ("samples", "ambient_samples", "specular_samples")] != [16, 4, 1]
            or "--rt_realism=combined" not in meta["args"].split()):
        raise ValueError(f"{root}: unexpected image or lighting")
    identity = {k: receipt[k] for k in ("engine_sha256", "gpu", "driver")}
    identity.update({k: evidence[k] for k in ("camera", "pose", "exposure", "tonemapper", "seed", "simulation_tick")})
    identity.update({k: status[k] for k in ("lit_instances", "tlas_instances", "textured_instances")})
    identity["args"] = meta["args"]
    return identity, {"sha256": digest, "started_utc": receipt["started_utc"]}


def compare(control, mask, sun, both, lake=False):
    import flip_evaluator
    import numpy as np
    from PIL import Image

    if version("flip-evaluator") != "1.7":
        raise ValueError("Expected flip-evaluator 1.7")
    frames, captures = {}, {}
    common = None
    for path, budget in zip((control, mask, sun, both), ("", "mask", "sun", "both")):
        identity, captures[budget or "control"] = inputs(path, budget)
        if common is not None and common != identity:
            raise ValueError(f"{path}: different camera, exposure, coverage, engine or settings")
        common = identity
        with Image.open(path / "stik.png") as image:
            if image.size != (1920, 1080):
                raise ValueError("Not a 1080p capture")
            frames[budget] = np.asarray(image.convert("RGB"))
    if lake != ("--lake_target=level" in common["args"].split()):
        raise ValueError("Expected the matching lake or field setup")
    # Only unambiguous interior codes under the fixed noon exposure. They
    # bound visible coverage from below and cannot identify every MSAA edge.
    green = np.all(frames["mask"] == [112, 235, 61], axis=2)
    red = np.all(frames["mask"] == [248, 0, 13], axis=2)
    if not lake and (not green.any() or not red.any() or np.array_equal(frames[""], frames["both"])):
        raise ValueError("Expected eligible and excluded ground and a visible response")
    regions = {"frame": np.s_[:, :], "center": np.s_[360:720, 640:1280], "foreground": np.s_[810:, :]}
    if not lake:
        regions.update(eligible=green, excluded=red)
    result = {"metric": "LDR-FLIP 1.7", "ppd": 60, "inputs": common, "captures": captures}
    for budget in ("sun", "both"):
        delta = np.abs(frames[budget].astype(np.int16) - frames[""]).max(axis=2)
        if lake and delta.any():
            raise ValueError(f"{budget}: lake changed outside the field")
        error, _, _ = flip_evaluator.evaluate(frames[""].astype(np.float32) / 255,
                                              frames[budget].astype(np.float32) / 255, "LDR",
                                              applyMagma=False, parameters={"ppd": 60})
        if error.shape != (1080, 1920, 1) or not np.isfinite(error).all():
            raise ValueError("Invalid FLIP output")
        result[budget] = {name: {"pixels": int(delta[region].size),
                                 "changed": int(np.count_nonzero(delta[region])),
                                 "peak_code": int(delta[region].max()),
                                 "flip_mean": float(error[region].mean()),
                                 "flip_p95": float(np.percentile(error[region], 95))}
                          for name, region in regions.items()}
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for arm in ("control", "mask", "sun", "both"):
        parser.add_argument(arm, type=Path)
    parser.add_argument("--lake", action="store_true", help="Require an unchanged lake negative control")
    args = parser.parse_args()
    print(json.dumps(compare(**vars(args)), allow_nan=False, indent=2))
